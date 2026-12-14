-- =====================================================================
-- Échange de deux joueurs au round 1 de la qualification (demande de Sim du 14/12/2026)
--
-- - Format « Qualification puis élimination directe », tournoi en cours, phase finale non générée.
-- - Les deux joueurs n'ont pas encore joué leur premier match : chacun a un match du round 1
--   à jouer (ou est l'exempté du round 1), et ce ne sont pas des adversaires l'un de l'autre.
-- - Deux matchs à jouer : chacun prend la place de l'autre (domicile/extérieur, horaire et lieu
--   restent attachés au match). Aucun résultat ne change : la qualification n'est pas relancée.
-- - L'exempté du round 1 avec un joueur : reprise de « Changer l'exempté »
--   (admin_swap_qualification_bye, mêmes contrôles).
-- - Les joueurs dont l'adversaire change (comptes actifs, sauf l'admin qui fait l'échange) reçoivent
--   une notification « opponent_changed » (match concerné) ; l'ex-exempté reçoit « bye_cancelled ».
-- =====================================================================

alter table public.notifications
  drop constraint notifications_kind_check,
  add constraint notifications_kind_check
    check (kind in ('announcement', 'ranked_match', 'bye_cancelled', 'opponent_changed')),
  drop constraint notifications_match_check,
  add constraint notifications_match_check
    check (kind not in ('bye_cancelled', 'opponent_changed') or match_id is not null);

-- Notification d'un joueur (compte actif, sauf l'auteur de l'action) au sujet d'un match.
create function public.notify_player_match(p_player_id uuid, p_kind text, p_match_id uuid)
returns void
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_profile uuid;
begin
  if p_player_id is null then
    return;
  end if;
  select p.profile_id into v_profile
  from public.players p join public.profiles pr on pr.id = p.profile_id and pr.status = 'active'
  where p.id = p_player_id;
  if v_profile is not null and v_profile is distinct from auth.uid() then
    insert into public.notifications (recipient_id, kind, match_id, actor_id)
    values (v_profile, p_kind, p_match_id, auth.uid());
  end if;
end;
$$;
revoke all on function public.notify_player_match(uuid, text, uuid) from public, anon, authenticated;

create function public.admin_swap_qualification_players(p_tournament_id uuid, p_player_a uuid, p_player_b uuid)
returns void
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_t public.tournaments;
  v_round_id uuid;
  v_a public.matches;
  v_b public.matches;
  v_bye public.matches;
  v_other public.matches;
  v_mover uuid;
  v_opp_a uuid;
  v_opp_b uuid;
begin
  if not public.is_admin() then
    raise exception 'FORBIDDEN' using errcode = '42501';
  end if;
  select * into v_t from public.tournaments where id = p_tournament_id for update;
  if not found then
    raise exception 'NOT_FOUND' using errcode = 'P0001';
  end if;
  if v_t.status <> 'in_progress' then
    raise exception 'NOT_IN_PROGRESS' using errcode = 'P0001';
  end if;
  if v_t.format::text <> 'qualification_knockout' then
    raise exception 'PLAYER_SWAP_NOT_ALLOWED' using errcode = 'P0001', detail = 'tournoi sans qualification';
  end if;
  if public.has_final_phase(p_tournament_id) then
    raise exception 'FINAL_PHASE_EXISTS' using errcode = 'P0001';
  end if;
  if p_player_a is null or p_player_b is null or p_player_a = p_player_b then
    raise exception 'PLAYER_SWAP_NOT_ALLOWED' using errcode = 'P0001', detail = 'deux joueurs différents attendus';
  end if;

  select r.id into v_round_id from public.tournament_rounds r
  where r.tournament_id = p_tournament_id and r.bracket::text = 'qualification' and r.round_number = 1;

  -- Match du round 1 de chaque joueur : à jouer ou exempt (premier match pas encore joué).
  select m.* into v_a from public.matches m
  where m.round_id = v_round_id and p_player_a in (m.home_player_id, m.away_player_id)
  for update;
  select m.* into v_b from public.matches m
  where m.round_id = v_round_id and p_player_b in (m.home_player_id, m.away_player_id)
  for update;
  if v_a.id is null or v_b.id is null then
    raise exception 'PLAYER_SWAP_NOT_ALLOWED' using errcode = 'P0001', detail = 'joueur sans match au round 1';
  end if;
  if v_a.status not in ('pending', 'bye') or v_b.status not in ('pending', 'bye') then
    raise exception 'PLAYER_SWAP_NOT_ALLOWED' using errcode = 'P0001', detail = 'premier match déjà joué';
  end if;
  if v_a.id = v_b.id then
    raise exception 'PLAYER_SWAP_NOT_ALLOWED' using errcode = 'P0001', detail = 'adversaires du même match';
  end if;

  if v_a.status = 'bye' or v_b.status = 'bye' then
    -- L'exempté joue le match de l'autre joueur, qui devient exempté (contrôles de « Changer l'exempté »).
    if v_a.status = 'bye' then
      v_bye := v_a; v_other := v_b; v_mover := p_player_b;
    else
      v_bye := v_b; v_other := v_a; v_mover := p_player_a;
    end if;
    perform public.admin_swap_qualification_bye(v_bye.id, v_mover);
    perform public.notify_player_match(v_bye.home_player_id, 'bye_cancelled', v_other.id);
    perform public.notify_player_match(v_mover, 'opponent_changed', v_bye.id);
    perform public.notify_player_match(
      case when v_other.home_player_id = v_mover then v_other.away_player_id else v_other.home_player_id end,
      'opponent_changed', v_other.id);
    return;
  end if;

  -- Deux matchs à jouer : chacun prend la place de l'autre. Seuls les joueurs changent : le
  -- déclencheur de qualification (statut, vainqueur) n'est pas concerné.
  v_opp_a := case when v_a.home_player_id = p_player_a then v_a.away_player_id else v_a.home_player_id end;
  v_opp_b := case when v_b.home_player_id = p_player_b then v_b.away_player_id else v_b.home_player_id end;
  update public.matches
  set home_player_id = case when home_player_id = p_player_a then p_player_b else home_player_id end,
      away_player_id = case when away_player_id = p_player_a then p_player_b else away_player_id end
  where id = v_a.id;
  update public.matches
  set home_player_id = case when home_player_id = p_player_b then p_player_a else home_player_id end,
      away_player_id = case when away_player_id = p_player_b then p_player_a else away_player_id end
  where id = v_b.id;

  perform public.notify_player_match(p_player_a, 'opponent_changed', v_b.id);
  perform public.notify_player_match(p_player_b, 'opponent_changed', v_a.id);
  perform public.notify_player_match(v_opp_a, 'opponent_changed', v_a.id);
  perform public.notify_player_match(v_opp_b, 'opponent_changed', v_b.id);
end;
$$;

revoke all on function public.admin_swap_qualification_players(uuid, uuid, uuid) from public, anon;
grant execute on function public.admin_swap_qualification_players(uuid, uuid, uuid) to authenticated;
