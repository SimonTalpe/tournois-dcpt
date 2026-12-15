-- =====================================================================
-- Repêchage tiré pendant le round 1 de la qualification (demande de Sim du 15/12/2026)
--
-- - Réglages 1 victoire / 2 défaites, création des matchs « à la fin du round » ou « par l'admin »
--   (refusé au fil de l'eau : les perdants y sont appariés dès qu'ils sont libres).
-- - Bouton admin, tant que le repêchage n'a aucun match : chaque match du round 1 (à jouer ou joué)
--   reçoit une case « perdant de ce match » dans un match du repêchage, tirée au sort. Nombre impair
--   de matchs : une case exempte (le perdant qui y arrive est qualifié d'office).
--   Pas de revanche possible : deux perdants de matchs différents ne se sont jamais affrontés.
-- - Les perdants arrivent par le mécanisme du tableau (loser_next_match_id, place_in_match) : saisie,
--   correction, effacement, forfait et compteur suivent sans changement. Correction refusée si le
--   match du repêchage est joué (même règle que le tableau).
-- - Une fois le repêchage tiré, qualification_progress ne crée plus rien ; les cases tirées ne sont
--   jamais supprimées par qualification_invalidate_after.
-- - Ajout de joueurs au round 1 (doc 09) : les nouveaux matchs reçoivent leur case ; la case exempte
--   éventuelle devient un vrai match (son occupant, s'il y en a un, est notifié « bye_cancelled »).
-- - « Changer l'exempté » du repêchage : les liens « perdant de » sont échangés avec les joueurs.
-- =====================================================================

-- Repêchage tiré d'avance : un match du round 1 a un lien « perdant → repêchage ».
create function public.qualification_repechage_drawn(p_tournament_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1 from public.matches m
    join public.tournament_rounds r on r.id = m.round_id
    where m.tournament_id = p_tournament_id and r.bracket::text = 'qualification' and r.round_number = 1
      and m.loser_next_match_id is not null
  );
$$;

-- Relie le perdant d'un match du round 1 à une case du repêchage ; perdant déjà connu : placé tout de suite.
create function public.qualification_repechage_attach(p_source_id uuid, p_target_id uuid, p_slot text)
returns void
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_source public.matches;
begin
  update public.matches set loser_next_match_id = p_target_id, loser_next_slot = p_slot
  where id = p_source_id
  returning * into v_source;
  if v_source.status in ('played', 'walkover') and v_source.winner_player_id is not null then
    perform public.place_in_match(p_target_id, p_slot,
      case when v_source.winner_player_id = v_source.home_player_id then v_source.away_player_id
           else v_source.home_player_id end);
  end if;
end;
$$;

-- Case vide du repêchage (match à jouer, ou exempt si p_bye). Renvoie son identifiant.
create function public.qualification_repechage_slot(p_tournament_id uuid, p_round_id uuid, p_bye boolean)
returns uuid
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_position integer;
  v_id uuid;
begin
  select coalesce(max(m.position), 0) + 1 into v_position from public.matches m where m.round_id = p_round_id;
  insert into public.matches (tournament_id, round_id, position, plan_key, status)
  values (p_tournament_id, p_round_id, v_position, format('qualification-2-%s', v_position),
    (case when p_bye then 'bye' else 'pending' end)::public.match_status)
  returning id into v_id;
  return v_id;
end;
$$;

-- Donne une case du repêchage à chaque match du round 1 qui n'en a pas encore (ordre tiré au sort).
-- Case exempte déjà tirée : elle devient un vrai match avec le 1er nouveau perdant.
-- Renvoie le nombre de matchs du repêchage créés ou complétés (exempt compris).
create function public.qualification_repechage_link(p_tournament_id uuid)
returns integer
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_round_id uuid;
  v_sources uuid[];
  v_bye public.matches;
  v_target uuid;
  v_count integer := 0;
  v_n integer;
  i integer := 1;
begin
  select r.id into v_round_id from public.tournament_rounds r
  where r.tournament_id = p_tournament_id and r.bracket::text = 'qualification' and r.round_number = 2;
  if v_round_id is null then
    raise exception 'INVALID_PLAN' using errcode = 'P0001', detail = 'round de repêchage absent';
  end if;

  select coalesce(array_agg(m.id order by random()), '{}') into v_sources
  from public.matches m
  join public.tournament_rounds r on r.id = m.round_id
  where m.tournament_id = p_tournament_id and r.bracket::text = 'qualification' and r.round_number = 1
    and m.status in ('pending', 'played', 'walkover') and m.loser_next_match_id is null;
  v_n := cardinality(v_sources);
  if v_n = 0 then
    return 0;
  end if;

  select m.* into v_bye from public.matches m
  where m.round_id = v_round_id and m.status = 'bye'
    and exists (select 1 from public.matches s where s.loser_next_match_id = m.id)
  limit 1
  for update;
  if v_bye.id is not null then
    -- Exemption retirée (comme un ajout de joueur au round 1) : le déclencheur de qualification
    -- n'a rien à refaire (repêchage tiré, aucun round après).
    update public.matches set status = 'pending', winner_player_id = null where id = v_bye.id;
    perform public.qualification_repechage_attach(v_sources[1], v_bye.id, 'away');
    perform public.notify_player_match(v_bye.home_player_id, 'bye_cancelled', v_bye.id);
    v_count := 1;
    i := 2;
  end if;

  while i < v_n loop
    v_target := public.qualification_repechage_slot(p_tournament_id, v_round_id, false);
    perform public.qualification_repechage_attach(v_sources[i], v_target, 'home');
    perform public.qualification_repechage_attach(v_sources[i + 1], v_target, 'away');
    v_count := v_count + 1;
    i := i + 2;
  end loop;
  if i = v_n then
    v_target := public.qualification_repechage_slot(p_tournament_id, v_round_id, true);
    perform public.qualification_repechage_attach(v_sources[i], v_target, 'home');
    v_count := v_count + 1;
  end if;
  return v_count;
end;
$$;

-- Bouton admin « Tirer le repêchage ». Renvoie le nombre de matchs du repêchage (exempt compris).
create function public.admin_draw_qualification_repechage(p_tournament_id uuid)
returns integer
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_t public.tournaments;
  v_count integer;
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
    raise exception 'REPECHAGE_DRAW_NOT_ALLOWED' using errcode = 'P0001', detail = 'tournoi sans qualification';
  end if;
  if v_t.qualification_wins <> 1 or v_t.qualification_losses <> 2 then
    raise exception 'REPECHAGE_DRAW_NOT_ALLOWED' using errcode = 'P0001', detail = 'réglages autres que 1 victoire / 2 défaites';
  end if;
  if v_t.qualification_pairing::text = 'continuous' then
    raise exception 'REPECHAGE_DRAW_NOT_ALLOWED' using errcode = 'P0001', detail = 'création au fil de l''eau';
  end if;
  if public.has_final_phase(p_tournament_id) then
    raise exception 'FINAL_PHASE_EXISTS' using errcode = 'P0001';
  end if;
  if public.qualification_repechage_drawn(p_tournament_id) then
    raise exception 'REPECHAGE_ALREADY_DRAWN' using errcode = 'P0001';
  end if;
  if exists (
    select 1 from public.matches m join public.tournament_rounds r on r.id = m.round_id
    where m.tournament_id = p_tournament_id and r.bracket::text = 'qualification' and r.round_number >= 2
  ) then
    raise exception 'REPECHAGE_ALREADY_STARTED' using errcode = 'P0001';
  end if;

  v_count := public.qualification_repechage_link(p_tournament_id);
  if v_count = 0 then
    raise exception 'NOTHING_TO_PAIR' using errcode = 'P0001';
  end if;
  return v_count;
end;
$$;

-- ---------------------------------------------------------------------
-- Reprises : création des matchs, matchs suivants à refaire, changement d'exempté, ajout de joueurs
-- ---------------------------------------------------------------------
create or replace function public.qualification_progress(p_tournament_id uuid, p_force boolean)
returns integer
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_t public.tournaments;
  v_mode text;
  v_bucket record;
  v_closed boolean;
  v_created integer := 0;
  v_step integer;
  v_level integer;
  v_guard integer := 0;
begin
  select * into v_t from public.tournaments where id = p_tournament_id for update;
  if not found or v_t.format::text <> 'qualification_knockout' then
    return 0;
  end if;
  if v_t.status <> 'in_progress' then
    if p_force then raise exception 'NOT_IN_PROGRESS' using errcode = 'P0001'; end if;
    return 0;
  end if;
  if public.has_final_phase(p_tournament_id) then
    if p_force then raise exception 'FINAL_PHASE_EXISTS' using errcode = 'P0001'; end if;
    return 0;
  end if;
  -- Repêchage tiré d'avance : plus rien à apparier (les perdants du round 1 arrivent dans leurs cases).
  if public.qualification_repechage_drawn(p_tournament_id) then
    if p_force then raise exception 'REPECHAGE_DRAWN' using errcode = 'P0001'; end if;
    return 0;
  end if;
  v_mode := v_t.qualification_pairing::text;
  if v_mode = 'manual' and not p_force then
    return 0;
  end if;

  loop
    v_guard := v_guard + 1;
    if v_guard > 50 then
      raise exception 'QUALIFICATION_LOOP' using errcode = 'P0001';
    end if;

    -- Par round (fin de round / admin) : seulement le niveau le moins avancé (nombre de matchs joués),
    -- et seulement quand tous ses joueurs ont fini leur match.
    v_level := null;
    if v_mode in ('end_of_round', 'manual') then
      select min(q.wins + q.losses) into v_level
      from public.qualification_records(p_tournament_id) q
      where q.wins < v_t.qualification_wins and q.losses < v_t.qualification_losses;
      exit when v_level is null;
      if exists (
        select 1 from public.qualification_records(p_tournament_id) q
        where q.wins < v_t.qualification_wins and q.losses < v_t.qualification_losses
          and q.wins + q.losses = v_level and q.busy
      ) then
        if p_force and v_created = 0 then
          raise exception 'ROUND_NOT_FINISHED' using errcode = 'P0001';
        end if;
        exit;
      end if;
    end if;

    v_step := 0;
    for v_bucket in
      select q.wins, q.losses, array_agg(q.player_id order by random()) as waiting
      from public.qualification_records(p_tournament_id) q
      where q.wins < v_t.qualification_wins and q.losses < v_t.qualification_losses and not q.busy
        and (v_level is null or q.wins + q.losses = v_level)
      group by q.wins, q.losses
      order by q.wins + q.losses, q.wins desc
    loop
      -- Bilan « fermé » : plus aucun joueur en lice ne peut encore y arriver (exempt possible).
      v_closed := not exists (
        select 1 from public.qualification_records(p_tournament_id) o
        where o.wins < v_t.qualification_wins and o.losses < v_t.qualification_losses
          and o.wins <= v_bucket.wins and o.losses <= v_bucket.losses
          and not (o.wins = v_bucket.wins and o.losses = v_bucket.losses)
      );
      v_step := v_step + public.qualification_pair_bucket(
        p_tournament_id, v_bucket.wins, v_bucket.losses, v_bucket.waiting, v_closed);
    end loop;
    exit when v_step = 0;
    v_created := v_created + v_step;
  end loop;

  if p_force and v_created = 0 then
    raise exception 'NOTHING_TO_PAIR' using errcode = 'P0001';
  end if;
  return v_created;
end;
$$;

create or replace function public.qualification_invalidate_after(
  p_tournament_id uuid, p_round_number integer, p_players uuid[], p_result_removed boolean)
returns void
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_wins integer;
  v_losses integer;
  -- Joueurs concernés et round à partir duquel leurs matchs sont à refaire (strictement après).
  v_targets jsonb;
begin
  select coalesce(jsonb_agg(jsonb_build_object('player', x, 'after', p_round_number)), '[]')
  into v_targets from unnest(p_players) x;
  if p_result_removed and cardinality(p_players) > 0 then
    select b.wins, b.losses into v_wins, v_losses
    from public.qualification_record_before(p_tournament_id, p_players[1], p_round_number) b;
    -- Exempts donnés depuis dans un bilan que ces joueurs peuvent encore atteindre : l'exempt
    -- et les matchs suivants de l'exempté sont à refaire.
    select v_targets || coalesce(jsonb_agg(jsonb_build_object('player', m.home_player_id, 'after', r.round_number - 1)), '[]')
    into v_targets
    from public.matches m
    join public.tournament_rounds r on r.id = m.round_id
    cross join lateral public.qualification_record_before(p_tournament_id, m.home_player_id, r.round_number) b
    where m.tournament_id = p_tournament_id and r.bracket::text = 'qualification' and r.round_number > p_round_number
      and m.status = 'bye' and b.wins >= v_wins and b.losses >= v_losses;
  end if;
  if exists (
    select 1
    from jsonb_array_elements(v_targets) t
    join public.matches m on (t ->> 'player')::uuid in (m.home_player_id, m.away_player_id)
    join public.tournament_rounds r on r.id = m.round_id
    where m.tournament_id = p_tournament_id and r.bracket::text = 'qualification'
      and r.round_number > (t ->> 'after')::integer and m.status in ('played', 'walkover')
  ) then
    raise exception 'NEXT_MATCH_PLAYED' using errcode = 'P0001';
  end if;
  delete from public.matches m
  using public.tournament_rounds r, jsonb_array_elements(v_targets) t
  where r.id = m.round_id and m.tournament_id = p_tournament_id and r.bracket::text = 'qualification'
    and (t ->> 'player')::uuid in (m.home_player_id, m.away_player_id)
    and r.round_number > (t ->> 'after')::integer
    -- Cases du repêchage tiré d'avance : gardées (le joueur en est retiré par place_in_match).
    and not exists (select 1 from public.matches s where s.loser_next_match_id = m.id);
end;
$$;

create or replace function public.admin_swap_qualification_bye(p_match_id uuid, p_player_id uuid)
returns void
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_bye public.matches;
  v_other public.matches;
  v_round integer;
  v_bye_player uuid;
  v_wins_a integer;
  v_losses_a integer;
  v_wins_b integer;
  v_losses_b integer;
  v_source_bye uuid;
  v_source_other uuid;
begin
  v_bye := public.check_admin_match_action(p_match_id);
  select r.round_number into v_round from public.tournament_rounds r
  where r.id = v_bye.round_id and r.bracket::text = 'qualification';
  if v_round is null or v_bye.status <> 'bye' then
    raise exception 'NOT_A_BYE' using errcode = 'P0001';
  end if;
  v_bye_player := v_bye.home_player_id;
  -- Case exempte du repêchage tiré d'avance pas encore attribuée : rien à échanger.
  if v_bye_player is null or p_player_id is null then
    raise exception 'BYE_SWAP_NOT_ALLOWED' using errcode = 'P0001', detail = 'exempt pas encore attribué';
  end if;
  if p_player_id = v_bye_player then
    return;
  end if;
  select m.* into v_other from public.matches m
  where m.round_id = v_bye.round_id and m.status = 'pending' and p_player_id in (m.home_player_id, m.away_player_id)
  for update;
  if not found then
    raise exception 'BYE_SWAP_NOT_ALLOWED' using errcode = 'P0001', detail = 'match pas en attente';
  end if;
  -- L'ancien exempté ne doit pas avoir de match après son exemption.
  if exists (
    select 1 from public.matches m join public.tournament_rounds r on r.id = m.round_id
    where m.tournament_id = v_bye.tournament_id and r.bracket::text = 'qualification' and r.round_number > v_round
      and v_bye_player in (m.home_player_id, m.away_player_id)
  ) then
    raise exception 'BYE_SWAP_NOT_ALLOWED' using errcode = 'P0001', detail = 'exempté déjà engagé plus loin';
  end if;
  -- Même bilan avant ce round (l'exempté a une victoire de plus, celle de l'exemption).
  select q.wins, q.losses into v_wins_a, v_losses_a from public.qualification_records(v_bye.tournament_id) q
  where q.player_id = v_bye_player;
  select q.wins, q.losses into v_wins_b, v_losses_b from public.qualification_records(v_bye.tournament_id) q
  where q.player_id = p_player_id;
  if v_wins_a - 1 <> v_wins_b or v_losses_a <> v_losses_b then
    raise exception 'BYE_SWAP_NOT_ALLOWED' using errcode = 'P0001', detail = 'bilans différents';
  end if;

  -- Repêchage tiré d'avance : chaque joueur arrive par le lien « perdant de » de son match du round 1.
  -- Les liens sont échangés avec les joueurs, pour qu'une correction du round 1 vise la bonne case.
  select s.id into v_source_bye from public.matches s where s.loser_next_match_id = v_bye.id;
  if v_source_bye is not null then
    select s.id into v_source_other from public.matches s
    where s.loser_next_match_id = v_other.id
      and s.loser_next_slot = case when v_other.home_player_id = p_player_id then 'home' else 'away' end;
    if v_source_other is null then
      raise exception 'BYE_SWAP_NOT_ALLOWED' using errcode = 'P0001', detail = 'case du repêchage sans origine';
    end if;
    update public.matches
    set loser_next_match_id = v_other.id,
        loser_next_slot = case when v_other.home_player_id = p_player_id then 'home' else 'away' end
    where id = v_source_bye;
    update public.matches set loser_next_match_id = v_bye.id, loser_next_slot = 'home' where id = v_source_other;
  end if;

  update public.matches
  set home_player_id = case when home_player_id = p_player_id then v_bye_player else home_player_id end,
      away_player_id = case when away_player_id = p_player_id then v_bye_player else away_player_id end
  where id = v_other.id;
  update public.matches set home_player_id = p_player_id, winner_player_id = p_player_id where id = v_bye.id;
end;
$$;

create or replace function public.admin_add_qualification_players(p_tournament_id uuid, p_player_ids uuid[])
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

  -- Repêchage déjà tiré : les nouveaux matchs du round 1 y reçoivent une case.
  if public.qualification_repechage_drawn(p_tournament_id) then
    perform public.qualification_repechage_link(p_tournament_id);
  end if;

  return v_created;
end;
$$;


revoke all on function
  public.qualification_repechage_drawn(uuid),
  public.qualification_repechage_attach(uuid, uuid, text),
  public.qualification_repechage_slot(uuid, uuid, boolean),
  public.qualification_repechage_link(uuid)
from public, anon, authenticated;

revoke all on function public.admin_draw_qualification_repechage(uuid) from public, anon;
grant execute on function public.admin_draw_qualification_repechage(uuid) to authenticated;
