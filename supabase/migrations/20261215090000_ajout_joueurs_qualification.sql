-- =====================================================================
-- Ajout de joueurs pendant la qualification (étude et arbitrages de Sim du 14/12/2026,
-- doc « 09-ajout-joueurs-qualification »)
--
-- - Format « Qualification puis élimination directe », tournoi en cours, phase finale non générée,
--   et au moins un match du round 1 encore à jouer.
-- - Nombre de joueurs libre, tant qu'il ne reste personne d'exempté au round 1 :
--   exempt présent → nombre impair (le 1er nouveau affronte l'exempté, les autres entre eux) ;
--   pas d'exempt → nombre pair (les nouveaux s'affrontent). Appariement et domicile/extérieur au hasard.
-- - L'exempt transformé en match = victoire retirée (comme un effacement de résultat) : les matchs
--   suivants non joués de l'exempté sont supprimés puis la qualification reprend
--   (qualification_progress) ; refusé si l'exempté a déjà joué depuis.
-- - L'ex-exempté (compte actif) reçoit une notification « bye_cancelled ».
-- - Tant qu'un match du round 1 reste à jouer, aucun exempt n'a encore été donné dans un autre bilan
--   (des joueurs peuvent encore y arriver) : seul l'exempt du round 1 est concerné.
-- =====================================================================

-- ---------------------------------------------------------------------
-- Notification : « tu n'es plus exempté »
-- ---------------------------------------------------------------------
alter table public.notifications
  drop constraint notifications_kind_check,
  add constraint notifications_kind_check check (kind in ('announcement', 'ranked_match', 'bye_cancelled')),
  add column match_id uuid references public.matches (id) on delete cascade,
  add constraint notifications_match_check check (kind <> 'bye_cancelled' or match_id is not null);
create index notifications_match_idx on public.notifications (match_id) where match_id is not null;

-- ---------------------------------------------------------------------
-- Ajout de joueurs au round 1 de la qualification
-- ---------------------------------------------------------------------
create function public.admin_add_qualification_players(p_tournament_id uuid, p_player_ids uuid[])
returns integer
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_t public.tournaments;
  v_round_id uuid;
  v_bye public.matches;
  v_new uuid[];
  v_rest uuid[];
  v_count integer;
  v_created integer := 0;
  v_newcomer uuid;
  v_home_first boolean;
  v_profile uuid;
  i integer;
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
    raise exception 'LATE_ENTRY_CLOSED' using errcode = 'P0001', detail = 'tournoi sans qualification';
  end if;
  if public.has_final_phase(p_tournament_id) then
    raise exception 'FINAL_PHASE_EXISTS' using errcode = 'P0001';
  end if;

  select r.id into v_round_id from public.tournament_rounds r
  where r.tournament_id = p_tournament_id and r.bracket::text = 'qualification' and r.round_number = 1;
  if v_round_id is null or not exists (
    select 1 from public.matches m where m.round_id = v_round_id and m.status = 'pending'
  ) then
    raise exception 'LATE_ENTRY_CLOSED' using errcode = 'P0001', detail = 'round 1 terminé';
  end if;

  -- Joueurs : au moins un, sans doublon, existants, pas déjà inscrits, compte actif s'il y en a un.
  v_count := coalesce(cardinality(p_player_ids), 0);
  if v_count = 0 or (select count(distinct x) from unnest(p_player_ids) x where x is not null) <> v_count then
    raise exception 'LATE_ENTRY_COUNT' using errcode = 'P0001', detail = 'liste vide ou doublon';
  end if;
  if (select count(*) from public.players p where p.id = any (p_player_ids)) <> v_count then
    raise exception 'NOT_FOUND' using errcode = 'P0001';
  end if;
  if exists (
    select 1 from public.tournament_entries e
    where e.tournament_id = p_tournament_id and e.player_id = any (p_player_ids)
  ) then
    raise exception 'ALREADY_ENTERED' using errcode = 'P0001';
  end if;
  if exists (
    select 1 from public.players p join public.profiles pr on pr.id = p.profile_id
    where p.id = any (p_player_ids) and pr.status <> 'active'
  ) then
    raise exception 'LATE_ENTRY_PLAYER_INACTIVE' using errcode = 'P0001';
  end if;

  -- Exempt du round 1 (au plus un) : il devient le match du 1er nouveau joueur.
  select m.* into v_bye from public.matches m
  where m.round_id = v_round_id and m.status = 'bye'
  order by m.position
  limit 1
  for update;
  if (v_count - (case when v_bye.id is null then 0 else 1 end)) % 2 <> 0 then
    raise exception 'LATE_ENTRY_ODD' using errcode = 'P0001',
      detail = case when v_bye.id is null then 'pas d''exempt : nombre pair attendu' else 'exempt : nombre impair attendu' end;
  end if;
  if v_bye.id is not null and exists (
    select 1 from public.matches m join public.tournament_rounds r on r.id = m.round_id
    where m.tournament_id = p_tournament_id and r.bracket::text = 'qualification' and r.round_number > 1
      and v_bye.home_player_id in (m.home_player_id, m.away_player_id) and m.status in ('played', 'walkover')
  ) then
    raise exception 'LATE_ENTRY_BYE_PLAYED' using errcode = 'P0001';
  end if;

  insert into public.tournament_entries (tournament_id, player_id)
  select p_tournament_id, x from unnest(p_player_ids) x;

  -- Ordre tiré au sort : appariements et domicile/extérieur.
  select array_agg(x order by random()) into v_new from unnest(p_player_ids) x;
  v_rest := case when v_bye.id is null then v_new else v_new[2:] end;

  -- Les nouveaux entre eux d'abord (insertions : pas de déclencheur), puis l'exempt transformé :
  -- son déclencheur relance la qualification alors que tous les nouveaux ont déjà un match.
  i := 1;
  while i < coalesce(cardinality(v_rest), 0) loop
    perform public.qualification_create_match(p_tournament_id, 1, v_rest[i], v_rest[i + 1]);
    v_created := v_created + 1;
    i := i + 2;
  end loop;

  if v_bye.id is not null then
    v_newcomer := v_new[1];
    v_home_first := random() < 0.5;
    -- Victoire de l'exemption retirée : ses matchs suivants (non joués) sont supprimés. Le déclencheur
    -- de qualification ignore cette mise à jour (changement de joueurs) : la reprise est faite ici.
    perform public.qualification_invalidate_after(p_tournament_id, 1, array[v_bye.home_player_id], true);
    update public.matches
    set home_player_id = case when v_home_first then v_bye.home_player_id else v_newcomer end,
        away_player_id = case when v_home_first then v_newcomer else v_bye.home_player_id end,
        winner_player_id = null,
        status = 'pending'
    where id = v_bye.id;
    v_created := v_created + 1;
    -- Adversaires libérés (match suivant supprimé) : nouvel appariement selon le mode du tournoi.
    perform public.qualification_progress(p_tournament_id, false);

    -- Notification à l'ex-exempté (compte actif, sauf l'admin qui fait l'ajout).
    select p.profile_id into v_profile
    from public.players p join public.profiles pr on pr.id = p.profile_id and pr.status = 'active'
    where p.id = v_bye.home_player_id;
    if v_profile is not null and v_profile is distinct from auth.uid() then
      insert into public.notifications (recipient_id, kind, match_id, actor_id)
      values (v_profile, 'bye_cancelled', v_bye.id, auth.uid());
    end if;
  end if;

  return v_created;
end;
$$;

revoke all on function public.admin_add_qualification_players(uuid, uuid[]) from public, anon;
grant execute on function public.admin_add_qualification_players(uuid, uuid[]) to authenticated;
