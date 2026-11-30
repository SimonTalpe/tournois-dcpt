-- Forfait dans les parties à plusieurs (campagne de tests du 30/11/2026).
-- Un joueur déclaré forfait (compte désactivé ou supprimé, forfait global de l'admin) est marqué
-- forfait dans ses parties pas encore jouées : il y est classé d'office derrière les autres, n'est pas
-- dans la partie au compteur, et la carte « comptes désactivés » compte aussi ses parties à jouer.

alter table public.match_group_players add column forfeit boolean not null default false;
comment on column public.match_group_players.forfeit is 'Joueur déclaré forfait : classé d''office derrière les autres joueurs de la partie.';

-- ---------------------------------------------------------------------
-- Forfait global : matchs non joués (comme avant) + parties pas encore jouées.
create or replace function public.admin_forfeit_player(p_tournament_id uuid, p_player_id uuid)
returns integer
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_match_id uuid;
  v_count integer := 0;
  v_groups integer;
begin
  if not public.is_admin() then
    raise exception 'FORBIDDEN' using errcode = '42501';
  end if;
  if not exists (select 1 from public.tournament_entries where tournament_id = p_tournament_id and player_id = p_player_id) then
    raise exception 'NOT_ENTERED' using errcode = 'P0001';
  end if;
  loop
    select m.id into v_match_id
    from public.matches m
    where m.tournament_id = p_tournament_id
      and m.status = 'pending'
      and p_player_id in (m.home_player_id, m.away_player_id)
      and not (m.pool_id is not null and public.has_final_phase(p_tournament_id))
    order by m.created_at, m.position
    limit 1;
    exit when v_match_id is null;
    perform public.admin_set_walkover(v_match_id, p_player_id);
    v_count := v_count + 1;
    v_match_id := null;
    if v_count > 200 then
      raise exception 'FORFEIT_LOOP' using errcode = 'P0001';
    end if;
  end loop;
  update public.match_group_players gp
  set forfeit = true
  from public.match_groups g
  where g.id = gp.group_id and g.tournament_id = p_tournament_id and g.status = 'pending'
    and gp.player_id = p_player_id and not gp.forfeit;
  get diagnostics v_groups = row_count;
  return v_count + v_groups;
end;
$$;

-- ---------------------------------------------------------------------
-- Classement d'une partie : les joueurs forfait sont forcément derrière les autres.
create or replace function public.submit_group_result(p_group_id uuid, p_ranking uuid[])
returns void
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_group public.match_groups;
  v_players uuid[];
  v_sorted uuid[];
  v_active integer;
begin
  v_group := public.check_group_rights(p_group_id);
  select array_agg(player_id order by player_id), count(*) filter (where not forfeit)
  into v_players, v_active
  from public.match_group_players where group_id = p_group_id;
  select array_agg(x order by x) into v_sorted from unnest(p_ranking) x;
  if v_sorted is distinct from v_players or cardinality(p_ranking) <> cardinality(v_players) then
    raise exception 'INVALID_RANKING' using errcode = 'P0001';
  end if;
  if exists (
    select 1 from unnest(p_ranking) with ordinality r (player_id, ordinality)
    join public.match_group_players gp on gp.group_id = p_group_id and gp.player_id = r.player_id
    where gp.forfeit and r.ordinality <= v_active
  ) then
    raise exception 'FORFEIT_NOT_LAST' using errcode = 'P0001';
  end if;

  -- Ancien classement retiré du tableau (refusé si un match suivant est joué), puis le nouveau placé.
  if v_group.status = 'played' then
    perform public.group_apply_links(p_group_id, false);
  end if;
  update public.match_group_players gp
  set rank = r.ordinality
  from unnest(p_ranking) with ordinality r (player_id, ordinality)
  where gp.group_id = p_group_id and gp.player_id = r.player_id;
  update public.match_groups
  set status = 'played',
      result_by = auth.uid(),
      result_by_admin = public.is_admin(),
      result_first_at = coalesce(result_first_at, now()),
      result_at = now()
  where id = p_group_id;
  perform public.group_apply_links(p_group_id, true);
end;
$$;

-- ---------------------------------------------------------------------
-- Partie au compteur : jouée sans les joueurs forfait (2 joueurs au moins), classés ensuite d'office.
create or replace function public.record_dart_group(p_group_id uuid, p_game_id uuid, p_started_at timestamptz, p_players jsonb)
returns void
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_round public.tournament_rounds;
  v_ranking uuid[];
  v_ranks integer[];
  v_forfeits uuid[];
begin
  if exists (select 1 from public.dart_games where id = p_game_id) then
    if exists (select 1 from public.dart_games where id = p_game_id and group_id = p_group_id and created_by = auth.uid()) then
      return;
    end if;
    raise exception 'GROUP_ALREADY_PLAYED' using errcode = 'P0001';
  end if;
  if jsonb_typeof(p_players) is distinct from 'array' or jsonb_array_length(p_players) < 2 then
    raise exception 'INVALID_DART_GAME' using errcode = 'P0001';
  end if;
  select array_agg((x ->> 'player_id')::uuid order by (x ->> 'rank')::integer),
         array_agg((x ->> 'rank')::integer order by (x ->> 'rank')::integer)
  into v_ranking, v_ranks
  from jsonb_array_elements(p_players) x;
  if v_ranks is distinct from (select array_agg(i order by i) from generate_series(1, cardinality(v_ranking)) i) then
    raise exception 'INVALID_DART_GAME' using errcode = 'P0001';
  end if;
  -- Un autre appareil a déjà enregistré le résultat : il est conservé.
  if exists (select 1 from public.match_groups where id = p_group_id and status = 'played') then
    raise exception 'GROUP_ALREADY_PLAYED' using errcode = 'P0001';
  end if;
  -- Joueurs forfait absents de la partie jouée : classés derrière, dans l'ordre de la liste.
  select coalesce(array_agg(player_id order by player_id), '{}') into v_forfeits
  from public.match_group_players
  where group_id = p_group_id and forfeit and not (player_id = any (v_ranking));

  perform public.submit_group_result(p_group_id, v_ranking || v_forfeits);

  select r.* into v_round
  from public.match_groups g join public.tournament_rounds r on r.id = g.round_id
  where g.id = p_group_id;
  perform public.record_dart_game(p_game_id, v_round.dart_start, v_round.dart_double_out, 'finished', p_started_at,
    public.dart_leg_participants(p_players));
  update public.dart_games set group_id = p_group_id where id = p_game_id;
end;
$$;

-- ---------------------------------------------------------------------
-- Comptes désactivés ou supprimés : matchs et parties encore à jouer (parties où il n'est pas déjà forfait).
create or replace function public.admin_disabled_players_with_pending_matches()
returns table (tournament_id uuid, tournament_name text, player_id uuid, profile_id uuid, full_name text, pending_matches integer)
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  if not public.is_admin() then
    raise exception 'FORBIDDEN' using errcode = '42501';
  end if;
  return query
    select x.tournament_id, x.tournament_name, x.player_id, x.profile_id, x.full_name, sum(x.n)::integer
    from (
      select t.id as tournament_id, t.name as tournament_name, p.id as player_id, p.profile_id, p.full_name, count(m.id) as n
      from public.tournaments t
      join public.tournament_entries e on e.tournament_id = t.id
      join public.players p on p.id = e.player_id
      join public.profiles pr on pr.id = p.profile_id
      join public.matches m on m.tournament_id = t.id and m.status = 'pending'
        and p.id in (m.home_player_id, m.away_player_id)
      where t.status = 'in_progress' and pr.status in ('disabled', 'deleted')
      group by t.id, t.name, p.id, p.profile_id, p.full_name
      union all
      select t.id, t.name, p.id, p.profile_id, p.full_name, count(g.id)
      from public.tournaments t
      join public.tournament_entries e on e.tournament_id = t.id
      join public.players p on p.id = e.player_id
      join public.profiles pr on pr.id = p.profile_id
      join public.match_groups g on g.tournament_id = t.id and g.status = 'pending'
      join public.match_group_players gp on gp.group_id = g.id and gp.player_id = p.id and not gp.forfeit
      where t.status = 'in_progress' and pr.status in ('disabled', 'deleted')
      group by t.id, t.name, p.id, p.profile_id, p.full_name
    ) x
    group by x.tournament_id, x.tournament_name, x.player_id, x.profile_id, x.full_name
    order by x.tournament_name, x.full_name;
end;
$$;

-- ---------------------------------------------------------------------
-- Remplacement : le remplaçant arrive dans la partie sans le forfait de celui qu'il remplace.
create or replace function public.admin_replace_player(p_tournament_id uuid, p_old_player_id uuid, p_new_player_id uuid)
returns void
language plpgsql
volatile
security definer
set search_path = ''
as $$
begin
  if not public.is_admin() then
    raise exception 'FORBIDDEN' using errcode = '42501';
  end if;
  perform 1 from public.tournaments where id = p_tournament_id and status in ('draft', 'in_progress') for update;
  if not found then
    raise exception 'TOURNAMENT_CLOSED' using errcode = 'P0001';
  end if;
  if not exists (select 1 from public.players where id = p_new_player_id) then
    raise exception 'NOT_FOUND' using errcode = 'P0001';
  end if;
  if exists (select 1 from public.tournament_entries where tournament_id = p_tournament_id and player_id = p_new_player_id) then
    raise exception 'ALREADY_ENTERED' using errcode = 'P0001';
  end if;
  if not public.has_final_phase(p_tournament_id) and exists (
    select 1 from public.matches m join public.tournament_rounds r on r.id = m.round_id
    where m.tournament_id = p_tournament_id and r.bracket::text = 'qualification'
      and m.status in ('played', 'walkover', 'bye')
      and p_old_player_id in (m.home_player_id, m.away_player_id)
  ) then
    raise exception 'QUALIFICATION_REPLACE_LOCKED' using errcode = 'P0001';
  end if;

  update public.tournament_entries set player_id = p_new_player_id
  where tournament_id = p_tournament_id and player_id = p_old_player_id;
  if not found then
    raise exception 'NOT_ENTERED' using errcode = 'P0001';
  end if;

  update public.matches
  set home_player_id = case when home_player_id = p_old_player_id then p_new_player_id else home_player_id end,
      away_player_id = case when away_player_id = p_old_player_id then p_new_player_id else away_player_id end,
      winner_player_id = case when winner_player_id = p_old_player_id then p_new_player_id else winner_player_id end
  where tournament_id = p_tournament_id
    and p_old_player_id in (home_player_id, away_player_id)
    and (status = 'pending' or (status = 'bye' and not exists (
      select 1 from public.tournament_rounds r where r.id = round_id and r.bracket::text = 'qualification'
    )));
  -- Parties à plusieurs pas encore jouées.
  update public.match_group_players gp set player_id = p_new_player_id, forfeit = false
  from public.match_groups g
  where g.id = gp.group_id and g.tournament_id = p_tournament_id and g.status = 'pending'
    and gp.player_id = p_old_player_id;
end;
$$;
