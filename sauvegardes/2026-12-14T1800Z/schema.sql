


SET statement_timeout = 0;
SET lock_timeout = 0;
SET idle_in_transaction_session_timeout = 0;
SET client_encoding = 'UTF8';
SET standard_conforming_strings = on;
SELECT pg_catalog.set_config('search_path', '', false);
SET check_function_bodies = false;
SET xmloption = content;
SET client_min_messages = warning;
SET row_security = off;


CREATE SCHEMA IF NOT EXISTS "public";


ALTER SCHEMA "public" OWNER TO "pg_database_owner";


COMMENT ON SCHEMA "public" IS 'standard public schema';



CREATE TYPE "public"."account_status" AS ENUM (
    'active',
    'disabled',
    'deleted'
);


ALTER TYPE "public"."account_status" OWNER TO "postgres";


CREATE TYPE "public"."bracket_kind" AS ENUM (
    'pool',
    'main',
    'third_place',
    'consolation',
    'qualification',
    'group_stage'
);


ALTER TYPE "public"."bracket_kind" OWNER TO "postgres";


CREATE TYPE "public"."discipline" AS ENUM (
    'mini_pong',
    'darts'
);


ALTER TYPE "public"."discipline" OWNER TO "postgres";


CREATE TYPE "public"."match_status" AS ENUM (
    'pending',
    'bye',
    'played',
    'walkover',
    'cancelled'
);


ALTER TYPE "public"."match_status" OWNER TO "postgres";


CREATE TYPE "public"."qualification_next_stage" AS ENUM (
    'preliminary',
    'groups',
    'none'
);


ALTER TYPE "public"."qualification_next_stage" OWNER TO "postgres";


CREATE TYPE "public"."qualification_pairing" AS ENUM (
    'continuous',
    'end_of_round',
    'manual'
);


ALTER TYPE "public"."qualification_pairing" OWNER TO "postgres";


CREATE TYPE "public"."qualifier_placement" AS ENUM (
    'classic',
    'random'
);


ALTER TYPE "public"."qualifier_placement" OWNER TO "postgres";


CREATE TYPE "public"."tournament_format" AS ENUM (
    'knockout',
    'pools_knockout',
    'qualification_knockout'
);


ALTER TYPE "public"."tournament_format" OWNER TO "postgres";


CREATE TYPE "public"."tournament_status" AS ENUM (
    'draft',
    'in_progress',
    'finished',
    'archived'
);


ALTER TYPE "public"."tournament_status" OWNER TO "postgres";


CREATE TYPE "public"."user_role" AS ENUM (
    'player',
    'admin'
);


ALTER TYPE "public"."user_role" OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."account_name_key"("p_name" "text") RETURNS "text"
    LANGUAGE "sql" IMMUTABLE
    SET "search_path" TO ''
    AS $$
  select translate(
    lower(regexp_replace(btrim(coalesce(p_name, '')), '\s+', ' ', 'g')),
    'àáâãäåāçćčèéêëēėęìíîïīñńòóôõöøōœùúûüūýÿžźż',
    'aaaaaaaccceeeeeeeiiiiinnoooooooouuuuuyyzzz'
  );
$$;


ALTER FUNCTION "public"."account_name_key"("p_name" "text") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."admin_cancel_match"("p_match_id" "uuid") RETURNS "void"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO ''
    AS $$
declare
  v_match public.matches;
begin
  v_match := public.check_admin_match_action(p_match_id);
  if v_match.pool_id is null then
    raise exception 'CANCEL_POOL_ONLY' using errcode = 'P0001';
  end if;
  if v_match.status <> 'pending' then
    raise exception 'MATCH_NOT_PENDING' using errcode = 'P0001';
  end if;
  update public.matches
  set status = 'cancelled', winner_player_id = null,
      result_by = auth.uid(), result_by_admin = true, result_first_at = now(), result_at = now()
  where id = p_match_id;
end;
$$;


ALTER FUNCTION "public"."admin_cancel_match"("p_match_id" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."admin_delete_account"("p_user_id" "uuid") RETURNS "void"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO ''
    AS $$
begin
  if not public.is_admin() then
    raise exception 'FORBIDDEN' using errcode = '42501';
  end if;
  if p_user_id = auth.uid() then
    raise exception 'CANNOT_DELETE_OWN_ACCOUNT' using errcode = 'P0001';
  end if;
  perform public.anonymize_account(p_user_id);
end;
$$;


ALTER FUNCTION "public"."admin_delete_account"("p_user_id" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."admin_disabled_players_with_pending_matches"() RETURNS TABLE("tournament_id" "uuid", "tournament_name" "text", "player_id" "uuid", "profile_id" "uuid", "full_name" "text", "pending_matches" integer)
    LANGUAGE "plpgsql" STABLE SECURITY DEFINER
    SET "search_path" TO ''
    AS $$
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


ALTER FUNCTION "public"."admin_disabled_players_with_pending_matches"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."admin_forfeit_player"("p_tournament_id" "uuid", "p_player_id" "uuid") RETURNS integer
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO ''
    AS $$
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


ALTER FUNCTION "public"."admin_forfeit_player"("p_tournament_id" "uuid", "p_player_id" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."admin_generate_final_phase"("p_tournament_id" "uuid", "p_plan" "jsonb") RETURNS "void"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO ''
    AS $$
declare
  v_t public.tournaments;
  v_expected integer;
  v_main_players uuid[];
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
  if v_t.format <> 'pools_knockout' then
    raise exception 'INVALID_PLAN' using errcode = 'P0001', detail = 'tournoi sans poules';
  end if;
  if public.has_final_phase(p_tournament_id) then
    raise exception 'FINAL_PHASE_EXISTS' using errcode = 'P0001';
  end if;
  if exists (select 1 from public.pools p where p.tournament_id = p_tournament_id and not public.pool_is_finished(p.id)) then
    raise exception 'POOL_NOT_FINISHED' using errcode = 'P0001';
  end if;

  -- Contrôles du plan : aucune poule ni tour de poule ; joueurs tous inscrits ;
  -- 1er tour du tableau principal = nombre de qualifiés attendu, sans doublon.
  if jsonb_array_length(coalesce(p_plan -> 'pools', '[]')) > 0
     or exists (select 1 from jsonb_array_elements(p_plan -> 'rounds') r where r ->> 'bracket' not in ('main', 'third_place', 'consolation')) then
    raise exception 'INVALID_PLAN' using errcode = 'P0001', detail = 'tours';
  end if;
  if exists (
    select 1
    from jsonb_array_elements(p_plan -> 'matches') m,
         lateral (values (m ->> 'home'), (m ->> 'away'), (m ->> 'winner')) s (x)
    where s.x is not null
      and not exists (select 1 from public.tournament_entries e where e.tournament_id = p_tournament_id and e.player_id = s.x::uuid)
  ) then
    raise exception 'INVALID_PLAN' using errcode = 'P0001', detail = 'joueurs';
  end if;
  select coalesce(array_agg(distinct s.x::uuid), '{}') into v_main_players
  from jsonb_array_elements(p_plan -> 'matches') m,
       jsonb_array_elements(p_plan -> 'rounds') r,
       lateral (values (m ->> 'home'), (m ->> 'away')) s (x)
  where r ->> 'key' = m ->> 'roundKey' and r ->> 'bracket' = 'main' and (r ->> 'roundNumber')::int = 1 and s.x is not null;
  select count(*) * v_t.qualifiers_per_pool into v_expected from public.pools where tournament_id = p_tournament_id;
  if cardinality(v_main_players) <> v_expected then
    raise exception 'INVALID_PLAN' using errcode = 'P0001', detail = 'qualifiés';
  end if;

  insert into public.tournament_rounds (tournament_id, bracket, round_number, name, sets_to_win, dart_start, plan_key)
  select p_tournament_id, (r ->> 'bracket')::public.bracket_kind, (r ->> 'roundNumber')::smallint, r ->> 'name',
         v_t.default_sets_to_win, v_t.default_dart_start, r ->> 'key'
  from jsonb_array_elements(p_plan -> 'rounds') r;

  insert into public.matches (tournament_id, round_id, pool_id, position, plan_key,
    home_player_id, away_player_id, winner_player_id, status)
  select p_tournament_id, r.id, null, (m ->> 'position')::smallint, m ->> 'key',
         (m ->> 'home')::uuid, (m ->> 'away')::uuid, (m ->> 'winner')::uuid,
         coalesce(m ->> 'status', 'pending')::public.match_status
  from jsonb_array_elements(p_plan -> 'matches') m
  join public.tournament_rounds r on r.tournament_id = p_tournament_id and r.plan_key = m ->> 'roundKey'
  where r.bracket <> 'pool';

  if (select count(*) from public.matches mm join public.tournament_rounds r on r.id = mm.round_id
      where mm.tournament_id = p_tournament_id and r.bracket <> 'pool') <> jsonb_array_length(p_plan -> 'matches') then
    raise exception 'INVALID_PLAN' using errcode = 'P0001', detail = 'tour inconnu';
  end if;

  update public.matches mm
  set next_match_id = nx.id, next_slot = m -> 'next' ->> 'slot'
  from jsonb_array_elements(p_plan -> 'matches') m
  join public.matches nx on nx.tournament_id = p_tournament_id and nx.plan_key = m -> 'next' ->> 'matchKey'
  where mm.tournament_id = p_tournament_id and mm.plan_key = m ->> 'key';

  update public.matches mm
  set loser_next_match_id = nx.id, loser_next_slot = m -> 'loserNext' ->> 'slot'
  from jsonb_array_elements(p_plan -> 'matches') m
  join public.matches nx on nx.tournament_id = p_tournament_id and nx.plan_key = m -> 'loserNext' ->> 'matchKey'
  where mm.tournament_id = p_tournament_id and mm.plan_key = m ->> 'key';
end;
$$;


ALTER FUNCTION "public"."admin_generate_final_phase"("p_tournament_id" "uuid", "p_plan" "jsonb") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."admin_generate_qualification_final"("p_tournament_id" "uuid", "p_plan" "jsonb") RETURNS "void"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO ''
    AS $$
declare
  v_t public.tournaments;
  v_qualified uuid[];
  v_planned uuid[];
  v_group jsonb;
  v_group_id uuid;
  v_round_id uuid;
  v_groups jsonb := coalesce(p_plan -> 'groups', '[]');
  v_group_players integer;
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
    raise exception 'INVALID_PLAN' using errcode = 'P0001', detail = 'tournoi sans qualification';
  end if;
  if public.has_final_phase(p_tournament_id) then
    raise exception 'FINAL_PHASE_EXISTS' using errcode = 'P0001';
  end if;
  if exists (
    select 1 from public.qualification_records(p_tournament_id) q
    where q.wins < v_t.qualification_wins and q.losses < v_t.qualification_losses
  ) then
    raise exception 'QUALIFICATION_NOT_FINISHED' using errcode = 'P0001';
  end if;

  if jsonb_array_length(coalesce(p_plan -> 'pools', '[]')) > 0
     or exists (select 1 from jsonb_array_elements(p_plan -> 'rounds') r where r ->> 'bracket' not in ('main', 'third_place')) then
    raise exception 'INVALID_PLAN' using errcode = 'P0001', detail = 'tours';
  end if;
  if (v_t.qualification_next_stage::text = 'groups') <> (jsonb_array_length(v_groups) > 0) then
    raise exception 'INVALID_PLAN' using errcode = 'P0001', detail = 'parties';
  end if;
  -- Parties de 3 ou 4 joueurs, moins de qualifiés que de joueurs, un lien par qualifié.
  if exists (
    select 1 from jsonb_array_elements(v_groups) g
    where jsonb_array_length(g -> 'playerIds') not between 3 and 4
       or (g ->> 'qualifiers')::int < 1
       or (g ->> 'qualifiers')::int >= jsonb_array_length(g -> 'playerIds')
       or jsonb_array_length(coalesce(g -> 'links', '[]')) <> (g ->> 'qualifiers')::int
  ) then
    raise exception 'INVALID_PLAN' using errcode = 'P0001', detail = 'composition des parties';
  end if;

  -- Joueurs prévus : parties + 1er tour du tableau, chacun une seule fois, exactement les qualifiés.
  select coalesce(array_agg(q.player_id order by q.player_id), '{}') into v_qualified
  from public.qualification_records(p_tournament_id) q where q.wins >= v_t.qualification_wins;
  select coalesce(array_agg(x order by x), '{}') into v_planned
  from (
    select x::uuid as x
    from jsonb_array_elements(v_groups) g, jsonb_array_elements_text(g -> 'playerIds') x
    union all
    select s.x::uuid
    from jsonb_array_elements(p_plan -> 'matches') m,
         jsonb_array_elements(p_plan -> 'rounds') r,
         lateral (values (m ->> 'home'), (m ->> 'away')) s (x)
    where r ->> 'key' = m ->> 'roundKey' and r ->> 'bracket' = 'main' and (r ->> 'roundNumber')::int = 1
      and s.x is not null
  ) d;
  if v_planned is distinct from v_qualified then
    raise exception 'INVALID_PLAN' using errcode = 'P0001', detail = 'qualifiés';
  end if;

  insert into public.tournament_rounds (tournament_id, bracket, round_number, name, sets_to_win, dart_start, plan_key)
  select p_tournament_id, (r ->> 'bracket')::public.bracket_kind, (r ->> 'roundNumber')::smallint, r ->> 'name',
         v_t.default_sets_to_win, v_t.default_dart_start, r ->> 'key'
  from jsonb_array_elements(p_plan -> 'rounds') r;

  insert into public.matches (tournament_id, round_id, pool_id, position, plan_key,
    home_player_id, away_player_id, winner_player_id, status)
  select p_tournament_id, r.id, null, (m ->> 'position')::smallint, m ->> 'key',
         (m ->> 'home')::uuid, (m ->> 'away')::uuid, (m ->> 'winner')::uuid,
         coalesce(m ->> 'status', 'pending')::public.match_status
  from jsonb_array_elements(p_plan -> 'matches') m
  join public.tournament_rounds r on r.tournament_id = p_tournament_id and r.plan_key = m ->> 'roundKey'
  where r.bracket in ('main', 'third_place');

  if (select count(*) from public.matches mm join public.tournament_rounds r on r.id = mm.round_id
      where mm.tournament_id = p_tournament_id and r.bracket in ('main', 'third_place'))
     <> jsonb_array_length(p_plan -> 'matches') then
    raise exception 'INVALID_PLAN' using errcode = 'P0001', detail = 'tour inconnu';
  end if;

  update public.matches mm
  set next_match_id = nx.id, next_slot = m -> 'next' ->> 'slot'
  from jsonb_array_elements(p_plan -> 'matches') m
  join public.matches nx on nx.tournament_id = p_tournament_id and nx.plan_key = m -> 'next' ->> 'matchKey'
  where mm.tournament_id = p_tournament_id and mm.plan_key = m ->> 'key';

  update public.matches mm
  set loser_next_match_id = nx.id, loser_next_slot = m -> 'loserNext' ->> 'slot'
  from jsonb_array_elements(p_plan -> 'matches') m
  join public.matches nx on nx.tournament_id = p_tournament_id and nx.plan_key = m -> 'loserNext' ->> 'matchKey'
  where mm.tournament_id = p_tournament_id and mm.plan_key = m ->> 'key';

  -- Parties à plusieurs (une manche ; format du tournoi par défaut, modifiable comme un tour).
  if jsonb_array_length(v_groups) > 0 then
    insert into public.tournament_rounds (tournament_id, bracket, round_number, name, sets_to_win, dart_start, plan_key)
    values (p_tournament_id, 'group_stage', 1, 'Parties', 1, v_t.default_dart_start, 'group_stage-1')
    returning id into v_round_id;
    for v_group in select * from jsonb_array_elements(v_groups) loop
      insert into public.match_groups (tournament_id, round_id, label, position, qualifiers)
      values (p_tournament_id, v_round_id, v_group ->> 'label', (v_group ->> 'position')::smallint,
              (v_group ->> 'qualifiers')::smallint)
      returning id into v_group_id;
      insert into public.match_group_players (group_id, player_id)
      select v_group_id, x::uuid from jsonb_array_elements_text(v_group -> 'playerIds') x;
      insert into public.match_group_links (group_id, rank, next_match_id, next_slot)
      select v_group_id, (l ->> 'rank')::smallint, nx.id, l ->> 'slot'
      from jsonb_array_elements(v_group -> 'links') l
      join public.matches nx on nx.tournament_id = p_tournament_id and nx.plan_key = l ->> 'matchKey';
      get diagnostics v_group_players = row_count;
      if v_group_players <> jsonb_array_length(v_group -> 'links') then
        raise exception 'INVALID_PLAN' using errcode = 'P0001', detail = 'liens des parties';
      end if;
    end loop;
  end if;
end;
$$;


ALTER FUNCTION "public"."admin_generate_qualification_final"("p_tournament_id" "uuid", "p_plan" "jsonb") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."admin_launch_tournament"("p_tournament_id" "uuid", "p_plan" "jsonb") RETURNS "void"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO ''
    AS $$
declare
  v_t public.tournaments;
  v_entries uuid[];
  v_planned uuid[];
  v_first_bracket text;
begin
  if not public.is_admin() then
    raise exception 'FORBIDDEN' using errcode = '42501';
  end if;

  select * into v_t from public.tournaments where id = p_tournament_id for update;
  if not found then
    raise exception 'NOT_FOUND' using errcode = 'P0001';
  end if;
  if v_t.status not in ('draft', 'in_progress') then
    raise exception 'TOURNAMENT_CLOSED' using errcode = 'P0001';
  end if;
  if public.tournament_has_results(p_tournament_id) then
    raise exception 'TOURNAMENT_HAS_RESULTS' using errcode = 'P0001';
  end if;

  select coalesce(array_agg(player_id order by player_id), '{}') into v_entries
  from public.tournament_entries where tournament_id = p_tournament_id;
  if cardinality(v_entries) < 2 then
    raise exception 'NOT_ENOUGH_PLAYERS' using errcode = 'P0001';
  end if;
  if v_t.format::text = 'qualification_knockout' then
    if cardinality(v_entries) < 6 then
      raise exception 'QUALIFICATION_MIN_PLAYERS' using errcode = 'P0001';
    end if;
    if (select count(*) from jsonb_array_elements(p_plan -> 'rounds') r where r ->> 'bracket' = 'qualification')
       <> v_t.qualification_wins + v_t.qualification_losses - 1
       or exists (select 1 from jsonb_array_elements(p_plan -> 'rounds') r where r ->> 'bracket' <> 'qualification') then
      raise exception 'INVALID_PLAN' using errcode = 'P0001', detail = 'rounds de qualification';
    end if;
  end if;

  -- Chaque inscrit doit apparaître exactement une fois au départ du tirage :
  -- dans une poule, au 1er round de qualification, ou au 1er tour du tableau principal.
  if v_t.format = 'pools_knockout' then
    if jsonb_array_length(coalesce(p_plan -> 'pools', '[]')) <> v_t.pool_count then
      raise exception 'INVALID_PLAN' using errcode = 'P0001', detail = 'nombre de poules';
    end if;
    select coalesce(array_agg(x::uuid order by x::uuid), '{}') into v_planned
    from jsonb_array_elements(p_plan -> 'pools') p, jsonb_array_elements_text(p -> 'playerIds') x;
  else
    v_first_bracket := case when v_t.format::text = 'qualification_knockout' then 'qualification' else 'main' end;
    select coalesce(array_agg(x::uuid order by x::uuid), '{}') into v_planned
    from jsonb_array_elements(p_plan -> 'matches') m,
         jsonb_array_elements(p_plan -> 'rounds') r,
         lateral (values (m ->> 'home'), (m ->> 'away')) s (x)
    where r ->> 'key' = m ->> 'roundKey'
      and r ->> 'bracket' = v_first_bracket
      and (r ->> 'roundNumber')::int = 1
      and s.x is not null;
  end if;
  if v_planned is distinct from v_entries then
    raise exception 'INVALID_PLAN' using errcode = 'P0001', detail = 'joueurs';
  end if;

  -- Remise à zéro de l'ancien tirage
  update public.tournament_entries set pool_id = null where tournament_id = p_tournament_id;
  delete from public.matches where tournament_id = p_tournament_id;
  delete from public.tournament_rounds where tournament_id = p_tournament_id;
  delete from public.pools where tournament_id = p_tournament_id;

  -- Poules
  insert into public.pools (tournament_id, label)
  select p_tournament_id, p ->> 'label' from jsonb_array_elements(coalesce(p_plan -> 'pools', '[]')) p;

  update public.tournament_entries e
  set pool_id = po.id
  from jsonb_array_elements(coalesce(p_plan -> 'pools', '[]')) p
  cross join jsonb_array_elements_text(p -> 'playerIds') x
  join public.pools po on po.tournament_id = p_tournament_id and po.label = p ->> 'label'
  where e.tournament_id = p_tournament_id and e.player_id = x::uuid;

  -- Tours (format de jeu par défaut du tournoi)
  insert into public.tournament_rounds (tournament_id, bracket, round_number, name, sets_to_win, dart_start, plan_key)
  select p_tournament_id,
         (r ->> 'bracket')::public.bracket_kind,
         (r ->> 'roundNumber')::smallint,
         r ->> 'name',
         v_t.default_sets_to_win,
         v_t.default_dart_start,
         r ->> 'key'
  from jsonb_array_elements(p_plan -> 'rounds') r;

  -- Matchs, puis liens d'avancement
  insert into public.matches (
    tournament_id, round_id, pool_id, position, plan_key,
    home_player_id, away_player_id, winner_player_id, status
  )
  select p_tournament_id, r.id, po.id, (m ->> 'position')::smallint, m ->> 'key',
         (m ->> 'home')::uuid, (m ->> 'away')::uuid, (m ->> 'winner')::uuid,
         coalesce(m ->> 'status', 'pending')::public.match_status
  from jsonb_array_elements(p_plan -> 'matches') m
  join public.tournament_rounds r on r.tournament_id = p_tournament_id and r.plan_key = m ->> 'roundKey'
  left join public.pools po on po.tournament_id = p_tournament_id and po.label = m ->> 'poolLabel';

  if (select count(*) from public.matches where tournament_id = p_tournament_id)
     <> jsonb_array_length(p_plan -> 'matches') then
    raise exception 'INVALID_PLAN' using errcode = 'P0001', detail = 'tour inconnu';
  end if;

  update public.matches mm
  set next_match_id = nx.id,
      next_slot = m -> 'next' ->> 'slot'
  from jsonb_array_elements(p_plan -> 'matches') m
  join public.matches nx on nx.tournament_id = p_tournament_id and nx.plan_key = m -> 'next' ->> 'matchKey'
  where mm.tournament_id = p_tournament_id and mm.plan_key = m ->> 'key';

  update public.matches mm
  set loser_next_match_id = nx.id,
      loser_next_slot = m -> 'loserNext' ->> 'slot'
  from jsonb_array_elements(p_plan -> 'matches') m
  join public.matches nx on nx.tournament_id = p_tournament_id and nx.plan_key = m -> 'loserNext' ->> 'matchKey'
  where mm.tournament_id = p_tournament_id and mm.plan_key = m ->> 'key';

  update public.tournaments
  set status = 'in_progress', launched_at = coalesce(launched_at, now())
  where id = p_tournament_id;

  -- Exempt du round 1 déjà connu : les rounds suivants peuvent commencer (selon le réglage).
  perform public.qualification_progress(p_tournament_id, false);
end;
$$;


ALTER FUNCTION "public"."admin_launch_tournament"("p_tournament_id" "uuid", "p_plan" "jsonb") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."admin_link_player_to_account"("p_player_id" "uuid", "p_profile_id" "uuid") RETURNS "uuid"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO ''
    AS $$
declare
  v_player public.players;
  v_target uuid;
  v_conflict text;
begin
  if not public.is_admin() then
    raise exception 'FORBIDDEN' using errcode = '42501';
  end if;

  select * into v_player from public.players where id = p_player_id for update;
  if not found then
    raise exception 'NOT_FOUND' using errcode = 'P0001';
  end if;
  if v_player.profile_id is not null then
    raise exception 'NOT_NAME_ONLY' using errcode = 'P0001';
  end if;
  if not exists (select 1 from public.profiles where id = p_profile_id and status <> 'deleted') then
    raise exception 'NOT_FOUND' using errcode = 'P0001';
  end if;

  select id into v_target from public.players where profile_id = p_profile_id for update;

  -- Le compte n'a pas encore de fiche : le nom seul devient sa fiche (nom recopié du profil).
  if v_target is null then
    update public.players set profile_id = p_profile_id where id = p_player_id;
    return p_player_id;
  end if;

  -- Fusion : impossible si les deux fiches jouent dans un même tournoi.
  select t.name into v_conflict
  from public.tournaments t
  where (
      exists (select 1 from public.tournament_entries e where e.tournament_id = t.id and e.player_id = p_player_id)
      or exists (select 1 from public.matches m where m.tournament_id = t.id
                 and p_player_id in (m.home_player_id, m.away_player_id, m.winner_player_id))
      or exists (select 1 from public.match_group_players gp join public.match_groups g on g.id = gp.group_id
                 where g.tournament_id = t.id and gp.player_id = p_player_id)
    ) and (
      exists (select 1 from public.tournament_entries e where e.tournament_id = t.id and e.player_id = v_target)
      or exists (select 1 from public.matches m where m.tournament_id = t.id
                 and v_target in (m.home_player_id, m.away_player_id, m.winner_player_id))
      or exists (select 1 from public.match_group_players gp join public.match_groups g on g.id = gp.group_id
                 where g.tournament_id = t.id and gp.player_id = v_target)
    )
  limit 1;
  if v_conflict is not null then
    raise exception 'MERGE_CONFLICT' using errcode = 'P0001', detail = v_conflict;
  end if;
  -- Ni dans une même partie du compteur de fléchettes (un joueur ne peut y figurer qu'une fois).
  if exists (
    select 1 from public.dart_game_players a
    join public.dart_game_players b on b.game_id = a.game_id
    where a.player_id = p_player_id and b.player_id = v_target
  ) then
    raise exception 'MERGE_CONFLICT_DART_GAME' using errcode = 'P0001';
  end if;

  update public.tournament_entries set player_id = v_target where player_id = p_player_id;
  update public.matches
  set home_player_id = case when home_player_id = p_player_id then v_target else home_player_id end,
      away_player_id = case when away_player_id = p_player_id then v_target else away_player_id end,
      winner_player_id = case when winner_player_id = p_player_id then v_target else winner_player_id end,
      forfeit_player_id = case when forfeit_player_id = p_player_id then v_target else forfeit_player_id end
  where p_player_id in (home_player_id, away_player_id, winner_player_id, forfeit_player_id);
  -- Départages de poule déjà saisis : la fiche du compte remplace le nom seul (groupe trié + classement).
  update public.pool_tiebreaks
  set player_ids = (select array_agg(x order by x) from unnest(array_replace(player_ids, p_player_id, v_target)) x),
      ranking = array_replace(ranking, p_player_id, v_target)
  where p_player_id = any (player_ids);
  -- Parties à plusieurs (format à qualification).
  update public.match_group_players set player_id = v_target where player_id = p_player_id;
  update public.dart_game_players set player_id = v_target where player_id = p_player_id;
  update public.ranked_matches
  set home_player_id = case when home_player_id = p_player_id then v_target else home_player_id end,
      away_player_id = case when away_player_id = p_player_id then v_target else away_player_id end,
      winner_player_id = case when winner_player_id = p_player_id then v_target else winner_player_id end
  where p_player_id in (home_player_id, away_player_id);
  delete from public.players where id = p_player_id;
  return v_target;
end;
$$;


ALTER FUNCTION "public"."admin_link_player_to_account"("p_player_id" "uuid", "p_profile_id" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."admin_list_accounts"() RETURNS TABLE("id" "uuid", "email" "text", "full_name" "text", "role" "public"."user_role", "status" "public"."account_status", "email_confirmed" boolean, "must_change_password" boolean, "created_at" timestamp with time zone, "last_sign_in_at" timestamp with time zone)
    LANGUAGE "plpgsql" STABLE SECURITY DEFINER
    SET "search_path" TO ''
    AS $$
begin
  if not public.is_admin() then
    raise exception 'FORBIDDEN' using errcode = '42501';
  end if;
  return query
    select p.id, u.email::text, p.full_name, p.role, p.status,
           u.email_confirmed_at is not null, p.must_change_password,
           p.created_at, u.last_sign_in_at
    from public.profiles p
    join auth.users u on u.id = p.id
    where p.status <> 'deleted'
    order by p.full_name;
end;
$$;


ALTER FUNCTION "public"."admin_list_accounts"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."admin_list_name_only_players"() RETURNS TABLE("id" "uuid", "full_name" "text", "tournaments" "text"[], "match_count" integer)
    LANGUAGE "plpgsql" STABLE SECURITY DEFINER
    SET "search_path" TO ''
    AS $$
begin
  if not public.is_admin() then
    raise exception 'FORBIDDEN' using errcode = '42501';
  end if;
  return query
    select p.id, p.full_name,
           coalesce((
             select array_agg(distinct t.name order by t.name)
             from public.tournaments t
             where exists (select 1 from public.tournament_entries e where e.tournament_id = t.id and e.player_id = p.id)
                or exists (select 1 from public.matches m where m.tournament_id = t.id
                           and p.id in (m.home_player_id, m.away_player_id))
           ), '{}'),
           (select count(*)::integer from public.matches m
            where p.id in (m.home_player_id, m.away_player_id) and m.status <> 'bye')
    from public.players p
    where p.profile_id is null
    order by p.full_name;
end;
$$;


ALTER FUNCTION "public"."admin_list_name_only_players"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."admin_qualification_next_round"("p_tournament_id" "uuid") RETURNS integer
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO ''
    AS $$
begin
  if not public.is_admin() then
    raise exception 'FORBIDDEN' using errcode = '42501';
  end if;
  return public.qualification_progress(p_tournament_id, true);
end;
$$;


ALTER FUNCTION "public"."admin_qualification_next_round"("p_tournament_id" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."admin_rename_account"("p_user_id" "uuid", "p_full_name" "text") RETURNS "void"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO ''
    AS $$
begin
  if not public.is_admin() then
    raise exception 'FORBIDDEN' using errcode = '42501';
  end if;
  update public.profiles set full_name = btrim(p_full_name) where id = p_user_id;
  if not found then
    raise exception 'NOT_FOUND' using errcode = 'P0001';
  end if;
end;
$$;


ALTER FUNCTION "public"."admin_rename_account"("p_user_id" "uuid", "p_full_name" "text") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."admin_reopen_match"("p_match_id" "uuid") RETURNS "void"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO ''
    AS $$
declare
  v_match public.matches;
begin
  v_match := public.check_admin_match_action(p_match_id);
  if v_match.status not in ('walkover', 'cancelled') then
    raise exception 'MATCH_NOT_REOPENABLE' using errcode = 'P0001';
  end if;
  if v_match.status = 'walkover' and v_match.winner_player_id is not null then
    perform public.place_in_match(v_match.next_match_id, v_match.next_slot, null);
    perform public.place_in_match(v_match.loser_next_match_id, v_match.loser_next_slot, null);
  end if;
  update public.matches
  set status = 'pending', winner_player_id = null, forfeit_player_id = null,
      result_by = null, result_by_admin = false, result_first_at = null, result_at = null
  where id = p_match_id;
end;
$$;


ALTER FUNCTION "public"."admin_reopen_match"("p_match_id" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."admin_replace_player"("p_tournament_id" "uuid", "p_old_player_id" "uuid", "p_new_player_id" "uuid") RETURNS "void"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO ''
    AS $$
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


ALTER FUNCTION "public"."admin_replace_player"("p_tournament_id" "uuid", "p_old_player_id" "uuid", "p_new_player_id" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."admin_reset_final_phase"("p_tournament_id" "uuid") RETURNS "void"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO ''
    AS $$
begin
  if not public.is_admin() then
    raise exception 'FORBIDDEN' using errcode = '42501';
  end if;
  perform 1 from public.tournaments where id = p_tournament_id and status = 'in_progress' for update;
  if not found then
    raise exception 'NOT_IN_PROGRESS' using errcode = 'P0001';
  end if;
  if exists (
    select 1 from public.matches m join public.tournament_rounds r on r.id = m.round_id
    where m.tournament_id = p_tournament_id and r.bracket::text in ('main', 'third_place', 'consolation')
      and m.status in ('played', 'walkover', 'cancelled')
  ) or exists (
    select 1 from public.match_groups g where g.tournament_id = p_tournament_id and g.status = 'played'
  ) then
    raise exception 'TOURNAMENT_HAS_RESULTS' using errcode = 'P0001';
  end if;
  delete from public.match_groups where tournament_id = p_tournament_id;
  delete from public.matches m using public.tournament_rounds r
  where r.id = m.round_id and m.tournament_id = p_tournament_id
    and r.bracket::text in ('main', 'third_place', 'consolation');
  delete from public.tournament_rounds
  where tournament_id = p_tournament_id and bracket::text in ('main', 'third_place', 'consolation', 'group_stage');
end;
$$;


ALTER FUNCTION "public"."admin_reset_final_phase"("p_tournament_id" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."admin_reset_tournament"("p_tournament_id" "uuid") RETURNS "void"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO ''
    AS $$
begin
  if not public.is_admin() then
    raise exception 'FORBIDDEN' using errcode = '42501';
  end if;
  perform 1 from public.tournaments where id = p_tournament_id and status = 'in_progress' for update;
  if not found then
    raise exception 'NOT_IN_PROGRESS' using errcode = 'P0001';
  end if;
  if public.tournament_has_results(p_tournament_id) then
    raise exception 'TOURNAMENT_HAS_RESULTS' using errcode = 'P0001';
  end if;

  update public.tournament_entries set pool_id = null where tournament_id = p_tournament_id;
  delete from public.matches where tournament_id = p_tournament_id;
  delete from public.tournament_rounds where tournament_id = p_tournament_id;
  delete from public.pools where tournament_id = p_tournament_id;
  update public.tournaments set status = 'draft', launched_at = null where id = p_tournament_id;
end;
$$;


ALTER FUNCTION "public"."admin_reset_tournament"("p_tournament_id" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."admin_set_account_status"("p_user_id" "uuid", "p_status" "public"."account_status") RETURNS "void"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO ''
    AS $$
begin
  if not public.is_admin() then
    raise exception 'FORBIDDEN' using errcode = '42501';
  end if;
  if p_status not in ('active', 'disabled') then
    raise exception 'INVALID_STATUS' using errcode = 'P0001';
  end if;
  if p_user_id = auth.uid() then
    raise exception 'CANNOT_CHANGE_OWN_STATUS' using errcode = 'P0001';
  end if;
  update public.profiles set status = p_status where id = p_user_id and status <> 'deleted';
  if not found then
    raise exception 'NOT_FOUND' using errcode = 'P0001';
  end if;
end;
$$;


ALTER FUNCTION "public"."admin_set_account_status"("p_user_id" "uuid", "p_status" "public"."account_status") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."admin_set_spectator_code"("p_code" "text") RETURNS "void"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO ''
    AS $$
begin
  if not public.is_admin() then
    raise exception 'FORBIDDEN' using errcode = '42501';
  end if;
  if p_code is null or char_length(btrim(p_code)) < 4 or char_length(btrim(p_code)) > 40 then
    raise exception 'INVALID_CODE' using errcode = 'P0001';
  end if;

  update public.app_settings
  set spectator_code_hash = extensions.crypt(btrim(p_code), extensions.gen_salt('bf')),
      spectator_code_version = spectator_code_version + 1,
      updated_at = now()
  where id;
end;
$$;


ALTER FUNCTION "public"."admin_set_spectator_code"("p_code" "text") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."admin_set_tournament_status"("p_tournament_id" "uuid", "p_status" "public"."tournament_status") RETURNS "void"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO ''
    AS $$
declare
  v_current public.tournament_status;
begin
  if not public.is_admin() then
    raise exception 'FORBIDDEN' using errcode = '42501';
  end if;
  select status into v_current from public.tournaments where id = p_tournament_id for update;
  if not found then
    raise exception 'NOT_FOUND' using errcode = 'P0001';
  end if;
  if not (
    (v_current = 'in_progress' and p_status = 'finished')
    or (v_current = 'finished' and p_status in ('in_progress', 'archived'))
    or (v_current = 'archived' and p_status = 'finished')
  ) then
    raise exception 'INVALID_STATUS' using errcode = 'P0001';
  end if;
  update public.tournaments set status = p_status where id = p_tournament_id;
end;
$$;


ALTER FUNCTION "public"."admin_set_tournament_status"("p_tournament_id" "uuid", "p_status" "public"."tournament_status") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."admin_set_walkover"("p_match_id" "uuid", "p_forfeit_player_id" "uuid") RETURNS "void"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO ''
    AS $$
declare
  v_match public.matches;
  v_winner uuid;
begin
  v_match := public.check_admin_match_action(p_match_id);
  if v_match.status <> 'pending' then
    raise exception 'MATCH_NOT_PENDING' using errcode = 'P0001';
  end if;
  if p_forfeit_player_id is null or p_forfeit_player_id not in (v_match.home_player_id, v_match.away_player_id) then
    raise exception 'NOT_IN_MATCH' using errcode = 'P0001';
  end if;
  v_winner := case when p_forfeit_player_id = v_match.home_player_id then v_match.away_player_id else v_match.home_player_id end;

  update public.matches
  set status = 'walkover',
      forfeit_player_id = p_forfeit_player_id,
      winner_player_id = v_winner,
      result_by = auth.uid(),
      result_by_admin = true,
      result_first_at = now(),
      result_at = now()
  where id = p_match_id;
  delete from public.match_sets where match_id = p_match_id;

  -- Adversaire connu : avancement immédiat ; sinon, à son arrivée (place_in_match).
  if v_winner is not null then
    perform public.place_in_match(v_match.next_match_id, v_match.next_slot, v_winner);
    perform public.place_in_match(v_match.loser_next_match_id, v_match.loser_next_slot, p_forfeit_player_id);
  end if;
end;
$$;


ALTER FUNCTION "public"."admin_set_walkover"("p_match_id" "uuid", "p_forfeit_player_id" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."admin_spectator_code_status"() RETURNS TABLE("is_set" boolean, "updated_at" timestamp with time zone)
    LANGUAGE "plpgsql" STABLE SECURITY DEFINER
    SET "search_path" TO ''
    AS $$
begin
  if not public.is_admin() then
    raise exception 'FORBIDDEN' using errcode = '42501';
  end if;
  return query
    select s.spectator_code_hash is not null, s.updated_at from public.app_settings s where s.id;
end;
$$;


ALTER FUNCTION "public"."admin_spectator_code_status"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."admin_swap_home_away"("p_match_id" "uuid") RETURNS "void"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO ''
    AS $$
declare
  v_match public.matches;
begin
  if not public.is_admin() then
    raise exception 'FORBIDDEN' using errcode = '42501';
  end if;
  select * into v_match from public.matches where id = p_match_id for update;
  if not found then
    raise exception 'NOT_FOUND' using errcode = 'P0001';
  end if;
  if v_match.status <> 'pending' then
    raise exception 'SWAP_NOT_POSSIBLE' using errcode = 'P0001';
  end if;
  update public.matches
  set home_player_id = v_match.away_player_id, away_player_id = v_match.home_player_id
  where id = p_match_id;
  update public.matches
  set next_slot = case next_slot when 'home' then 'away' else 'home' end
  where next_match_id = p_match_id;
  update public.matches
  set loser_next_slot = case loser_next_slot when 'home' then 'away' else 'home' end
  where loser_next_match_id = p_match_id;
end;
$$;


ALTER FUNCTION "public"."admin_swap_home_away"("p_match_id" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."admin_swap_qualification_bye"("p_match_id" "uuid", "p_player_id" "uuid") RETURNS "void"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO ''
    AS $$
declare
  v_bye public.matches;
  v_other public.matches;
  v_round integer;
  v_bye_player uuid;
  v_wins_a integer;
  v_losses_a integer;
  v_wins_b integer;
  v_losses_b integer;
begin
  v_bye := public.check_admin_match_action(p_match_id);
  select r.round_number into v_round from public.tournament_rounds r
  where r.id = v_bye.round_id and r.bracket::text = 'qualification';
  if v_round is null or v_bye.status <> 'bye' then
    raise exception 'NOT_A_BYE' using errcode = 'P0001';
  end if;
  v_bye_player := v_bye.home_player_id;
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

  update public.matches
  set home_player_id = case when home_player_id = p_player_id then v_bye_player else home_player_id end,
      away_player_id = case when away_player_id = p_player_id then v_bye_player else away_player_id end
  where id = v_other.id;
  update public.matches set home_player_id = p_player_id, winner_player_id = p_player_id where id = v_bye.id;
end;
$$;


ALTER FUNCTION "public"."admin_swap_qualification_bye"("p_match_id" "uuid", "p_player_id" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."announcement_is_live"("p_announcement_id" "uuid") RETURNS boolean
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO ''
    AS $$
  select exists (
    select 1 from public.announcements a
    where a.id = p_announcement_id
      and a.published_at <= now()
      and (a.expires_at is null or a.expires_at > now())
  );
$$;


ALTER FUNCTION "public"."announcement_is_live"("p_announcement_id" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."announcements_notify"() RETURNS "trigger"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO ''
    AS $$
begin
  if new.notify and (tg_op = 'INSERT' or not old.notify) then
    insert into public.notifications (recipient_id, kind, announcement_id)
    select p.id, 'announcement', new.id
    from public.profiles p
    where p.status = 'active'
    on conflict (recipient_id, announcement_id) do nothing;
  elsif tg_op = 'UPDATE' and old.notify and not new.notify then
    delete from public.notifications where announcement_id = new.id and read_at is null;
  end if;
  return null;
end;
$$;


ALTER FUNCTION "public"."announcements_notify"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."announcements_set_author"() RETURNS "trigger"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO ''
    AS $$
begin
  new.created_by := auth.uid();
  return new;
end;
$$;


ALTER FUNCTION "public"."announcements_set_author"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."anonymize_account"("p_user_id" "uuid") RETURNS "void"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO ''
    AS $$
begin
  update public.profiles
  set full_name = public.deleted_player_name(),
      status = 'deleted',
      role = 'player',
      must_change_password = false
  where id = p_user_id and status <> 'deleted';
  if not found then
    raise exception 'NOT_FOUND' using errcode = 'P0001';
  end if;
  -- Le nom des participants suit le profil (déclencheur profiles_propagate_name).
  delete from public.notifications where recipient_id = p_user_id;
  delete from public.spectator_access where user_id = p_user_id;
end;
$$;


ALTER FUNCTION "public"."anonymize_account"("p_user_id" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."can_view_player"("p_player_id" "uuid") RETURNS boolean
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO ''
    AS $$
  select public.is_admin()
    or exists (select 1 from public.players p where p.id = p_player_id and p.profile_id = auth.uid())
    or (
      public.can_view_site()
      and (
        exists (
          select 1 from public.tournament_entries e
          join public.tournaments t on t.id = e.tournament_id
          where e.player_id = p_player_id and t.status <> 'draft'
        )
        or exists (
          select 1 from public.matches m
          join public.tournaments t on t.id = m.tournament_id
          where t.status <> 'draft'
            and p_player_id in (m.home_player_id, m.away_player_id, m.winner_player_id)
        )
      )
    )
    or (
      public.is_active_player()
      and exists (select 1 from public.ranked_matches r where p_player_id in (r.home_player_id, r.away_player_id))
    );
$$;


ALTER FUNCTION "public"."can_view_player"("p_player_id" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."can_view_site"() RETURNS boolean
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO ''
    AS $$
  select public.is_active_player() or public.is_spectator();
$$;


ALTER FUNCTION "public"."can_view_site"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."can_view_tournament"("p_tournament_id" "uuid") RETURNS boolean
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO ''
    AS $$
  select public.is_admin()
    or (
      public.can_view_site()
      and exists (select 1 from public.tournaments t where t.id = p_tournament_id and t.status <> 'draft')
    );
$$;


ALTER FUNCTION "public"."can_view_tournament"("p_tournament_id" "uuid") OWNER TO "postgres";

SET default_tablespace = '';

SET default_table_access_method = "heap";


CREATE TABLE IF NOT EXISTS "public"."matches" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "tournament_id" "uuid" NOT NULL,
    "round_id" "uuid" NOT NULL,
    "pool_id" "uuid",
    "position" smallint NOT NULL,
    "plan_key" "text" NOT NULL,
    "home_player_id" "uuid",
    "away_player_id" "uuid",
    "winner_player_id" "uuid",
    "status" "public"."match_status" DEFAULT 'pending'::"public"."match_status" NOT NULL,
    "next_match_id" "uuid",
    "next_slot" "text",
    "loser_next_match_id" "uuid",
    "loser_next_slot" "text",
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "updated_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "result_by" "uuid",
    "result_by_admin" boolean DEFAULT false NOT NULL,
    "result_first_at" timestamp with time zone,
    "result_at" timestamp with time zone,
    "scheduled_at" timestamp with time zone,
    "location_id" "uuid",
    "schedule_by" "uuid",
    "schedule_updated_at" timestamp with time zone,
    "forfeit_player_id" "uuid",
    "home_legs" smallint,
    "away_legs" smallint,
    CONSTRAINT "matches_away_legs_check" CHECK ((("away_legs" >= 0) AND ("away_legs" <= 3))),
    CONSTRAINT "matches_check" CHECK ((("home_player_id" IS NULL) OR ("home_player_id" IS DISTINCT FROM "away_player_id"))),
    CONSTRAINT "matches_check1" CHECK ((("next_match_id" IS NULL) = ("next_slot" IS NULL))),
    CONSTRAINT "matches_check2" CHECK ((("loser_next_match_id" IS NULL) = ("loser_next_slot" IS NULL))),
    CONSTRAINT "matches_forfeit_consistency" CHECK ((("status" = 'walkover'::"public"."match_status") = ("forfeit_player_id" IS NOT NULL))),
    CONSTRAINT "matches_home_legs_check" CHECK ((("home_legs" >= 0) AND ("home_legs" <= 3))),
    CONSTRAINT "matches_legs_pair" CHECK ((("home_legs" IS NULL) = ("away_legs" IS NULL))),
    CONSTRAINT "matches_loser_next_slot_check" CHECK (("loser_next_slot" = ANY (ARRAY['home'::"text", 'away'::"text"]))),
    CONSTRAINT "matches_next_slot_check" CHECK (("next_slot" = ANY (ARRAY['home'::"text", 'away'::"text"]))),
    CONSTRAINT "matches_position_check" CHECK (("position" >= 1)),
    CONSTRAINT "matches_schedule_slot" CHECK ((("scheduled_at" IS NULL) OR (((EXTRACT("isodow" FROM ("scheduled_at" AT TIME ZONE 'Europe/Paris'::"text")) >= (1)::numeric) AND (EXTRACT("isodow" FROM ("scheduled_at" AT TIME ZONE 'Europe/Paris'::"text")) <= (5)::numeric)) AND (((EXTRACT("minute" FROM ("scheduled_at" AT TIME ZONE 'Europe/Paris'::"text")))::integer % 15) = 0) AND (EXTRACT("second" FROM "scheduled_at") = (0)::numeric))))
);


ALTER TABLE "public"."matches" OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."check_admin_match_action"("p_match_id" "uuid") RETURNS "public"."matches"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO ''
    AS $$
declare
  v_match public.matches;
  v_status public.tournament_status;
begin
  if not public.is_admin() then
    raise exception 'FORBIDDEN' using errcode = '42501';
  end if;
  select * into v_match from public.matches where id = p_match_id for update;
  if not found then
    raise exception 'NOT_FOUND' using errcode = 'P0001';
  end if;
  select status into v_status from public.tournaments where id = v_match.tournament_id;
  if v_status not in ('in_progress', 'finished') then
    raise exception 'TOURNAMENT_CLOSED' using errcode = 'P0001';
  end if;
  if public.match_is_frozen(v_match) then
    raise exception 'FINAL_PHASE_EXISTS' using errcode = 'P0001';
  end if;
  return v_match;
end;
$$;


ALTER FUNCTION "public"."check_admin_match_action"("p_match_id" "uuid") OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."match_groups" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "tournament_id" "uuid" NOT NULL,
    "round_id" "uuid" NOT NULL,
    "label" "text" NOT NULL,
    "position" smallint NOT NULL,
    "qualifiers" smallint NOT NULL,
    "status" "text" DEFAULT 'pending'::"text" NOT NULL,
    "result_by" "uuid",
    "result_by_admin" boolean DEFAULT false NOT NULL,
    "result_first_at" timestamp with time zone,
    "result_at" timestamp with time zone,
    "scheduled_at" timestamp with time zone,
    "location_id" "uuid",
    "schedule_by" "uuid",
    "schedule_updated_at" timestamp with time zone,
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    CONSTRAINT "match_groups_qualifiers_check" CHECK ((("qualifiers" >= 1) AND ("qualifiers" <= 3))),
    CONSTRAINT "match_groups_status_check" CHECK (("status" = ANY (ARRAY['pending'::"text", 'played'::"text"])))
);


ALTER TABLE "public"."match_groups" OWNER TO "postgres";


COMMENT ON TABLE "public"."match_groups" IS 'Parties à plusieurs (3 ou 4 joueurs) entre la qualification et le tableau final.';



CREATE OR REPLACE FUNCTION "public"."check_group_rights"("p_group_id" "uuid") RETURNS "public"."match_groups"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO ''
    AS $$
declare
  v_group public.match_groups;
  v_status public.tournament_status;
  v_admin boolean := public.is_admin();
begin
  select * into v_group from public.match_groups where id = p_group_id for update;
  if not found then
    raise exception 'NOT_FOUND' using errcode = 'P0001';
  end if;
  select status into v_status from public.tournaments where id = v_group.tournament_id;
  if not v_admin then
    if not public.is_active_player() then
      raise exception 'FORBIDDEN' using errcode = '42501';
    end if;
    if not exists (
      select 1 from public.match_group_players gp join public.players p on p.id = gp.player_id
      where gp.group_id = p_group_id and p.profile_id = auth.uid()
    ) then
      raise exception 'NOT_MY_MATCH' using errcode = 'P0001';
    end if;
  end if;
  if not (v_status = 'in_progress' or (v_admin and v_status = 'finished')) then
    raise exception 'TOURNAMENT_CLOSED' using errcode = 'P0001';
  end if;
  if v_group.status = 'played' and not v_admin and (
    v_group.result_by_admin
    or v_group.result_by is distinct from auth.uid()
    or now() > v_group.result_first_at + interval '5 minutes'
  ) then
    raise exception 'RESULT_LOCKED' using errcode = 'P0001';
  end if;
  return v_group;
end;
$$;


ALTER FUNCTION "public"."check_group_rights"("p_group_id" "uuid") OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."ranked_matches" (
    "id" "uuid" NOT NULL,
    "discipline" "public"."discipline" NOT NULL,
    "home_player_id" "uuid" NOT NULL,
    "away_player_id" "uuid" NOT NULL,
    "winner_player_id" "uuid" NOT NULL,
    "home_points" smallint,
    "away_points" smallint,
    "loser_remaining" smallint,
    "dart_game_id" "uuid",
    "created_by" "uuid" NOT NULL,
    "created_by_admin" boolean DEFAULT false NOT NULL,
    "played_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "updated_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    CONSTRAINT "ranked_matches_away_points_check" CHECK ((("away_points" >= 0) AND ("away_points" <= 99))),
    CONSTRAINT "ranked_matches_distinct_players" CHECK (("home_player_id" <> "away_player_id")),
    CONSTRAINT "ranked_matches_home_points_check" CHECK ((("home_points" >= 0) AND ("home_points" <= 99))),
    CONSTRAINT "ranked_matches_loser_remaining_check" CHECK ((("loser_remaining" >= 1) AND ("loser_remaining" <= 301))),
    CONSTRAINT "ranked_matches_score" CHECK (((("discipline" = 'mini_pong'::"public"."discipline") AND ("home_points" IS NOT NULL) AND ("away_points" IS NOT NULL) AND ("loser_remaining" IS NULL)) OR (("discipline" = 'darts'::"public"."discipline") AND ("home_points" IS NULL) AND ("away_points" IS NULL)))),
    CONSTRAINT "ranked_matches_winner" CHECK ((("winner_player_id" = "home_player_id") OR ("winner_player_id" = "away_player_id")))
);


ALTER TABLE "public"."ranked_matches" OWNER TO "postgres";


COMMENT ON TABLE "public"."ranked_matches" IS 'Matchs classés (hors tournoi), comptés pour l''Elo.';



CREATE OR REPLACE FUNCTION "public"."check_ranked_rights"("p_id" "uuid") RETURNS "public"."ranked_matches"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO ''
    AS $$
declare
  v_match public.ranked_matches;
begin
  if not public.is_active_player() then
    raise exception 'FORBIDDEN' using errcode = '42501';
  end if;
  select * into v_match from public.ranked_matches where id = p_id for update;
  if not found then
    raise exception 'NOT_FOUND' using errcode = 'P0001';
  end if;
  if not public.is_admin() and (
    v_match.created_by is distinct from auth.uid()
    or v_match.created_by_admin
    or now() > v_match.played_at + interval '24 hours'
  ) then
    raise exception 'RANKED_LOCKED' using errcode = 'P0001';
  end if;
  return v_match;
end;
$$;


ALTER FUNCTION "public"."check_ranked_rights"("p_id" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."check_result_rights"("p_match_id" "uuid") RETURNS "public"."matches"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO ''
    AS $$
declare
  v_match public.matches;
  v_status public.tournament_status;
  v_admin boolean := public.is_admin();
begin
  select * into v_match from public.matches where id = p_match_id for update;
  if not found then
    raise exception 'NOT_FOUND' using errcode = 'P0001';
  end if;
  select status into v_status from public.tournaments where id = v_match.tournament_id;

  if not v_admin then
    if not public.is_active_player() then
      raise exception 'FORBIDDEN' using errcode = '42501';
    end if;
    if not exists (
      select 1 from public.players p
      where p.profile_id = auth.uid() and p.id in (v_match.home_player_id, v_match.away_player_id)
    ) then
      raise exception 'NOT_MY_MATCH' using errcode = 'P0001';
    end if;
  end if;

  if not (v_status = 'in_progress' or (v_admin and v_status = 'finished')) then
    raise exception 'TOURNAMENT_CLOSED' using errcode = 'P0001';
  end if;
  if public.match_is_frozen(v_match) then
    raise exception 'FINAL_PHASE_EXISTS' using errcode = 'P0001';
  end if;
  if v_match.status not in ('pending', 'played')
     or v_match.home_player_id is null or v_match.away_player_id is null then
    raise exception 'MATCH_NOT_READY' using errcode = 'P0001';
  end if;

  if v_match.status = 'played' and not v_admin and (
    v_match.result_by_admin
    or v_match.result_by is distinct from auth.uid()
    or now() > v_match.result_first_at + interval '5 minutes'
  ) then
    raise exception 'RESULT_LOCKED' using errcode = 'P0001';
  end if;
  return v_match;
end;
$$;


ALTER FUNCTION "public"."check_result_rights"("p_match_id" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."check_user_email_change"() RETURNS "trigger"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO ''
    AS $$
begin
  if new.email is distinct from old.email
     and new.email is not null
     and not coalesce(new.is_anonymous, false)
     and not exists (select 1 from public.profiles where id = new.id and status = 'deleted')
     and not public.is_email_allowed(new.email) then
    raise exception 'EMAIL_NOT_ALLOWED' using errcode = 'P0001';
  end if;
  return new;
end;
$$;


ALTER FUNCTION "public"."check_user_email_change"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."clear_group_result"("p_group_id" "uuid") RETURNS "void"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO ''
    AS $$
declare
  v_group public.match_groups;
begin
  v_group := public.check_group_rights(p_group_id);
  if v_group.status <> 'played' then
    return;
  end if;
  perform public.group_apply_links(p_group_id, false);
  update public.match_group_players set rank = null where group_id = p_group_id;
  update public.match_groups
  set status = 'pending', result_by = null, result_by_admin = false, result_first_at = null, result_at = null
  where id = p_group_id;
end;
$$;


ALTER FUNCTION "public"."clear_group_result"("p_group_id" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."clear_match_result"("p_match_id" "uuid") RETURNS "void"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO ''
    AS $$
declare
  v_match public.matches;
begin
  v_match := public.check_result_rights(p_match_id);
  if v_match.status <> 'played' then
    return;
  end if;
  perform public.place_in_match(v_match.next_match_id, v_match.next_slot, null);
  perform public.place_in_match(v_match.loser_next_match_id, v_match.loser_next_slot, null);
  delete from public.match_sets where match_id = p_match_id;
  update public.matches
  set status = 'pending', winner_player_id = null,
      result_by = null, result_by_admin = false, result_first_at = null, result_at = null
  where id = p_match_id;
end;
$$;


ALTER FUNCTION "public"."clear_match_result"("p_match_id" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."clear_must_change_password"() RETURNS "void"
    LANGUAGE "sql" SECURITY DEFINER
    SET "search_path" TO ''
    AS $$
  update public.profiles set must_change_password = false where id = auth.uid();
$$;


ALTER FUNCTION "public"."clear_must_change_password"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."correct_ranked_match"("p_id" "uuid", "p_score" "jsonb") RETURNS "jsonb"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO ''
    AS $$
declare
  v_match public.ranked_matches;
  v_score jsonb;
  v_winner uuid;
begin
  v_match := public.check_ranked_rights(p_id);
  v_score := public.ranked_score(v_match.discipline, p_score);
  v_winner := case when v_score ->> 'winner' = 'home' then v_match.home_player_id else v_match.away_player_id end;
  update public.ranked_matches
  set winner_player_id = v_winner,
      home_points = (v_score ->> 'home_points')::smallint,
      away_points = (v_score ->> 'away_points')::smallint,
      loser_remaining = (v_score ->> 'loser_remaining')::smallint,
      -- Résultat corrigé à la main : la partie du compteur ne le reflète plus (elle reste dans l'historique).
      dart_game_id = case
        when v_winner = v_match.winner_player_id
             and (v_score ->> 'loser_remaining')::smallint is not distinct from v_match.loser_remaining
        then dart_game_id end
  where id = p_id;
  perform public.ranked_notify(p_id);
  return public.ranked_deltas(p_id);
end;
$$;


ALTER FUNCTION "public"."correct_ranked_match"("p_id" "uuid", "p_score" "jsonb") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."dart_leg_participants"("p_players" "jsonb") RETURNS "jsonb"
    LANGUAGE "sql" IMMUTABLE
    SET "search_path" TO ''
    AS $$
  select coalesce(jsonb_agg(jsonb_build_object(
    'player_id', x -> 'player_id', 'rank', x -> 'rank', 'remaining', x -> 'remaining',
    'darts', x -> 'darts', 'points', x -> 'points') order by o), '[]'::jsonb)
  from jsonb_array_elements(p_players) with ordinality t(x, o);
$$;


ALTER FUNCTION "public"."dart_leg_participants"("p_players" "jsonb") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."dart_list_people"() RETURNS TABLE("kind" "text", "id" "uuid", "full_name" "text")
    LANGUAGE "plpgsql" STABLE SECURITY DEFINER
    SET "search_path" TO ''
    AS $$
begin
  if not public.is_active_player() then
    raise exception 'FORBIDDEN' using errcode = '42501';
  end if;
  return query
    select 'account'::text, p.id, p.full_name
    from public.profiles p
    join auth.users u on u.id = p.id
    where p.status = 'active' and u.email_confirmed_at is not null
    union all
    select 'name_only'::text, pl.id, pl.full_name
    from public.players pl
    where pl.profile_id is null
    order by 3;
end;
$$;


ALTER FUNCTION "public"."dart_list_people"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."delete_my_account"() RETURNS "void"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO ''
    AS $$
declare
  v_uid uuid := auth.uid();
begin
  if v_uid is null or not exists (select 1 from public.profiles where id = v_uid and status <> 'deleted') then
    raise exception 'NOT_FOUND' using errcode = 'P0001';
  end if;
  if exists (select 1 from public.profiles where id = v_uid and role = 'admin')
     and not exists (
       select 1 from public.profiles where role = 'admin' and status = 'active' and id <> v_uid
     ) then
    raise exception 'LAST_ADMIN' using errcode = 'P0001';
  end if;
  perform public.anonymize_account(v_uid);
end;
$$;


ALTER FUNCTION "public"."delete_my_account"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."delete_ranked_match"("p_id" "uuid") RETURNS "void"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO ''
    AS $$
begin
  perform public.check_ranked_rights(p_id);
  -- Notifications supprimées en cascade ; la partie du compteur reste dans l'historique.
  delete from public.ranked_matches where id = p_id;
end;
$$;


ALTER FUNCTION "public"."delete_ranked_match"("p_id" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."deleted_player_name"() RETURNS "text"
    LANGUAGE "sql" IMMUTABLE
    SET "search_path" TO ''
    AS $$
  select 'Joueur supprimé'::text;
$$;


ALTER FUNCTION "public"."deleted_player_name"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."elo_k"("p_games" integer) RETURNS integer
    LANGUAGE "sql" IMMUTABLE
    SET "search_path" TO ''
    AS $$
  select case when p_games < 10 then 40 else 20 end;
$$;


ALTER FUNCTION "public"."elo_k"("p_games" integer) OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."elo_mark_dirty"() RETURNS "trigger"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO ''
    AS $$
begin
  insert into public.elo_dirty (discipline) values ('mini_pong'), ('darts');
  return null;
end;
$$;


ALTER FUNCTION "public"."elo_mark_dirty"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."elo_refresh"("p_discipline" "public"."discipline") RETURNS "void"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO ''
    AS $$
declare
  v_pending integer;
  v_ratings jsonb := '{}'::jsonb;
  v_event record;
  v_entry jsonb;
  v_home_rating integer;
  v_home_games integer;
  v_away_rating integer;
  v_away_games integer;
  v_expected double precision;
  v_home_score integer;
  v_delta integer;
begin
  -- Un seul recalcul à la fois par discipline (les modifications, elles, ne verrouillent rien ici).
  perform 1 from public.elo_state where discipline = p_discipline for update;
  -- Journal vidé AVANT la lecture des matchs : rien de ce qui est validé ensuite n'est perdu.
  with done as (delete from public.elo_dirty where discipline = p_discipline returning 1)
  select count(*) into v_pending from done;
  if v_pending = 0 then
    return;
  end if;
  delete from public.elo_history where discipline = p_discipline;

  for v_event in
    select * from (
      select 'tournament'::text as source, m.id, coalesce(m.result_first_at, m.updated_at) as played_at,
             m.home_player_id as home_id, hp.profile_id is not null as home_account,
             m.away_player_id as away_id, ap.profile_id is not null as away_account,
             m.winner_player_id as winner_id
      from public.matches m
      join public.tournaments t on t.id = m.tournament_id
      join public.players hp on hp.id = m.home_player_id
      join public.players ap on ap.id = m.away_player_id
      where t.discipline = p_discipline
        and m.status = 'played'
        and m.winner_player_id is not null
        and (hp.profile_id is not null or ap.profile_id is not null)
      union all
      select 'ranked'::text, r.id, r.played_at,
             r.home_player_id, hp.profile_id is not null,
             r.away_player_id, ap.profile_id is not null,
             r.winner_player_id
      from public.ranked_matches r
      join public.players hp on hp.id = r.home_player_id
      join public.players ap on ap.id = r.away_player_id
      where r.discipline = p_discipline
    ) e
    order by e.played_at, e.id
  loop
    v_home_rating := 1200; v_home_games := 0;
    v_away_rating := 1200; v_away_games := 0;
    if v_event.home_account then
      v_entry := v_ratings -> v_event.home_id::text;
      if v_entry is not null then
        v_home_rating := (v_entry ->> 'r')::integer;
        v_home_games := (v_entry ->> 'g')::integer;
      end if;
    end if;
    if v_event.away_account then
      v_entry := v_ratings -> v_event.away_id::text;
      if v_entry is not null then
        v_away_rating := (v_entry ->> 'r')::integer;
        v_away_games := (v_entry ->> 'g')::integer;
      end if;
    end if;

    v_expected := 1 / (1 + power(10::double precision, (v_away_rating - v_home_rating) / 400.0));
    v_home_score := case when v_event.winner_id = v_event.home_id then 1 else 0 end;

    if v_event.home_account then
      v_delta := round((public.elo_k(v_home_games) * (v_home_score - v_expected))::numeric)::integer;
      insert into public.elo_history (discipline, player_id, seq, source, match_id, played_at, opponent_player_id,
                                      won, rating_before, rating_after, delta)
      values (p_discipline, v_event.home_id, v_home_games + 1, v_event.source, v_event.id, v_event.played_at,
              v_event.away_id, v_home_score = 1, v_home_rating, v_home_rating + v_delta, v_delta);
      v_ratings := v_ratings || jsonb_build_object(v_event.home_id::text,
        jsonb_build_object('r', v_home_rating + v_delta, 'g', v_home_games + 1));
    end if;
    if v_event.away_account then
      v_delta := round((public.elo_k(v_away_games) * ((1 - v_home_score) - (1 - v_expected)))::numeric)::integer;
      insert into public.elo_history (discipline, player_id, seq, source, match_id, played_at, opponent_player_id,
                                      won, rating_before, rating_after, delta)
      values (p_discipline, v_event.away_id, v_away_games + 1, v_event.source, v_event.id, v_event.played_at,
              v_event.home_id, v_home_score = 0, v_away_rating, v_away_rating + v_delta, v_delta);
      v_ratings := v_ratings || jsonb_build_object(v_event.away_id::text,
        jsonb_build_object('r', v_away_rating + v_delta, 'g', v_away_games + 1));
    end if;
  end loop;

  update public.elo_state set refreshed_at = now() where discipline = p_discipline;
end;
$$;


ALTER FUNCTION "public"."elo_refresh"("p_discipline" "public"."discipline") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."get_elo_history"("p_discipline" "public"."discipline", "p_player_id" "uuid" DEFAULT NULL::"uuid") RETURNS TABLE("player_id" "uuid", "profile_id" "uuid", "full_name" "text", "account_status" "public"."account_status", "seq" integer, "source" "text", "match_id" "uuid", "played_at" timestamp with time zone, "opponent_player_id" "uuid", "opponent_name" "text", "won" boolean, "rating_before" integer, "rating_after" integer, "delta" integer)
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO ''
    AS $$
begin
  if not public.can_view_site() then
    raise exception 'FORBIDDEN' using errcode = '42501';
  end if;
  perform public.elo_refresh(p_discipline);
  return query
    select h.player_id, p.profile_id, p.full_name, pr.status, h.seq, h.source, h.match_id, h.played_at,
           h.opponent_player_id, o.full_name, h.won, h.rating_before, h.rating_after, h.delta
    from public.elo_history h
    join public.players p on p.id = h.player_id
    left join public.profiles pr on pr.id = p.profile_id
    join public.players o on o.id = h.opponent_player_id
    where h.discipline = p_discipline
      and (p_player_id is null or h.player_id = p_player_id)
    order by h.player_id, h.seq;
end;
$$;


ALTER FUNCTION "public"."get_elo_history"("p_discipline" "public"."discipline", "p_player_id" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."group_apply_links"("p_group_id" "uuid", "p_place" boolean) RETURNS "void"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO ''
    AS $$
declare
  v_link record;
begin
  for v_link in
    select l.next_match_id, l.next_slot, gp.player_id
    from public.match_group_links l
    left join public.match_group_players gp on gp.group_id = l.group_id and gp.rank = l.rank
    where l.group_id = p_group_id
    order by l.rank
  loop
    perform public.place_in_match(v_link.next_match_id, v_link.next_slot,
      case when p_place then v_link.player_id end);
  end loop;
end;
$$;


ALTER FUNCTION "public"."group_apply_links"("p_group_id" "uuid", "p_place" boolean) OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."handle_new_user"() RETURNS "trigger"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO ''
    AS $$
declare
  v_full_name text;
begin
  -- Spectateurs : utilisateurs anonymes, pas de profil.
  if coalesce(new.is_anonymous, false) then
    return new;
  end if;

  if not public.is_email_allowed(new.email) then
    raise exception 'EMAIL_NOT_ALLOWED' using errcode = 'P0001';
  end if;

  v_full_name := nullif(btrim(new.raw_user_meta_data ->> 'full_name'), '');
  if v_full_name is null then
    v_full_name := split_part(new.email, '@', 1);
  end if;

  insert into public.profiles (id, full_name) values (new.id, left(v_full_name, 80));
  return new;
end;
$$;


ALTER FUNCTION "public"."handle_new_user"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."has_final_phase"("p_tournament_id" "uuid") RETURNS boolean
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO ''
    AS $$
  select exists (
    select 1 from public.tournament_rounds r
    where r.tournament_id = p_tournament_id
      and r.bracket::text in ('main', 'third_place', 'consolation', 'group_stage')
  );
$$;


ALTER FUNCTION "public"."has_final_phase"("p_tournament_id" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."is_active_player"() RETURNS boolean
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO ''
    AS $$
  select exists (
    select 1
    from public.profiles p
    join auth.users u on u.id = p.id
    where p.id = auth.uid()
      and p.status = 'active'
      and u.email_confirmed_at is not null
  );
$$;


ALTER FUNCTION "public"."is_active_player"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."is_admin"() RETURNS boolean
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO ''
    AS $$
  select exists (
    select 1
    from public.profiles p
    join auth.users u on u.id = p.id
    where p.id = auth.uid()
      and p.status = 'active'
      and p.role = 'admin'
      and u.email_confirmed_at is not null
  );
$$;


ALTER FUNCTION "public"."is_admin"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."is_allowed_match_time"("p_at" timestamp with time zone) RETURNS boolean
    LANGUAGE "sql" IMMUTABLE
    SET "search_path" TO ''
    AS $$
  select (p_at at time zone 'Europe/Paris')::time between time '12:00' and time '13:30'
      or (p_at at time zone 'Europe/Paris')::time between time '17:30' and time '19:00';
$$;


ALTER FUNCTION "public"."is_allowed_match_time"("p_at" timestamp with time zone) OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."is_draft_tournament"("p_tournament_id" "uuid") RETURNS boolean
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO ''
    AS $$
  select exists (select 1 from public.tournaments t where t.id = p_tournament_id and t.status = 'draft');
$$;


ALTER FUNCTION "public"."is_draft_tournament"("p_tournament_id" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."is_email_allowed"("p_email" "text") RETURNS boolean
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO ''
    AS $$
  select p_email is not null
    and position('@' in p_email) > 1
    and (
      exists (select 1 from public.allowed_emails where email = lower(btrim(p_email)))
      or exists (
        select 1 from public.allowed_email_domains
        where domain = lower(split_part(btrim(p_email), '@', 2))
      )
    );
$$;


ALTER FUNCTION "public"."is_email_allowed"("p_email" "text") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."is_spectator"() RETURNS boolean
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO ''
    AS $$
  select exists (
    select 1
    from public.spectator_access sa
    join public.app_settings s on s.id
    where sa.user_id = auth.uid()
      and sa.code_version = s.spectator_code_version
      and s.spectator_code_hash is not null
  );
$$;


ALTER FUNCTION "public"."is_spectator"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."mark_notifications_read"("p_announcement_id" "uuid" DEFAULT NULL::"uuid", "p_kind" "text" DEFAULT NULL::"text", "p_notification_id" "uuid" DEFAULT NULL::"uuid") RETURNS "void"
    LANGUAGE "sql" SECURITY DEFINER
    SET "search_path" TO ''
    AS $$
  update public.notifications
  set read_at = now()
  where recipient_id = auth.uid()
    and read_at is null
    and (p_announcement_id is null or announcement_id = p_announcement_id)
    and (p_kind is null or kind = p_kind)
    and (p_notification_id is null or id = p_notification_id)
    and (announcement_id is null or public.announcement_is_live(announcement_id));
$$;


ALTER FUNCTION "public"."mark_notifications_read"("p_announcement_id" "uuid", "p_kind" "text", "p_notification_id" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."match_group_players_detach_dart_games"() RETURNS "trigger"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO ''
    AS $$
begin
  if new.rank is distinct from old.rank then
    update public.dart_games set group_id = null where group_id = new.group_id;
  end if;
  return null;
end;
$$;


ALTER FUNCTION "public"."match_group_players_detach_dart_games"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."match_is_frozen"("p_match" "public"."matches") RETURNS boolean
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO ''
    AS $$
  select public.has_final_phase(p_match.tournament_id) and (
    p_match.pool_id is not null
    or exists (
      select 1 from public.tournament_rounds r
      where r.id = p_match.round_id and r.bracket::text = 'qualification'
    )
  );
$$;


ALTER FUNCTION "public"."match_is_frozen"("p_match" "public"."matches") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."matches_clear_legs"() RETURNS "trigger"
    LANGUAGE "plpgsql"
    SET "search_path" TO ''
    AS $$
begin
  if new.status <> 'played' then
    new.home_legs := null;
    new.away_legs := null;
  end if;
  return new;
end;
$$;


ALTER FUNCTION "public"."matches_clear_legs"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."matches_detach_dart_games"() RETURNS "trigger"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO ''
    AS $$
begin
  if old.status = 'played' and (
    new.status <> 'played'
    or new.winner_player_id is distinct from old.winner_player_id
    or new.home_legs is distinct from old.home_legs
    or new.away_legs is distinct from old.away_legs
  ) then
    update public.dart_games set match_id = null, leg_number = null where match_id = new.id;
  end if;
  return null;
end;
$$;


ALTER FUNCTION "public"."matches_detach_dart_games"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."mini_pong_winner"("p_sets" "jsonb", "p_sets_to_win" integer) RETURNS "text"
    LANGUAGE "plpgsql" IMMUTABLE
    SET "search_path" TO ''
    AS $$
declare
  v_set jsonb;
  v_home integer;
  v_away integer;
  v_home_sets integer := 0;
  v_away_sets integer := 0;
begin
  if p_sets is null or jsonb_typeof(p_sets) <> 'array' or jsonb_array_length(p_sets) = 0 then
    raise exception 'INVALID_SCORE' using errcode = 'P0001', detail = 'aucun set';
  end if;
  for v_set in select value from jsonb_array_elements(p_sets) loop
    if v_home_sets = p_sets_to_win or v_away_sets = p_sets_to_win then
      raise exception 'INVALID_SCORE' using errcode = 'P0001', detail = 'set de trop';
    end if;
    if jsonb_typeof(v_set -> 'home') <> 'number' or jsonb_typeof(v_set -> 'away') <> 'number' then
      raise exception 'INVALID_SCORE' using errcode = 'P0001', detail = 'score manquant';
    end if;
    v_home := (v_set ->> 'home')::integer;
    v_away := (v_set ->> 'away')::integer;
    if v_home < 0 or v_away < 0 or v_home > 99 or v_away > 99
       or greatest(v_home, v_away) < 11
       or abs(v_home - v_away) < 2
       or (greatest(v_home, v_away) > 11 and abs(v_home - v_away) <> 2) then
      raise exception 'INVALID_SCORE' using errcode = 'P0001', detail = format('set %s-%s', v_home, v_away);
    end if;
    if v_home > v_away then v_home_sets := v_home_sets + 1; else v_away_sets := v_away_sets + 1; end if;
  end loop;
  if v_home_sets = p_sets_to_win then return 'home'; end if;
  if v_away_sets = p_sets_to_win then return 'away'; end if;
  raise exception 'INVALID_SCORE' using errcode = 'P0001', detail = 'match inachevé';
end;
$$;


ALTER FUNCTION "public"."mini_pong_winner"("p_sets" "jsonb", "p_sets_to_win" integer) OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."my_access"() RETURNS "text"
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO ''
    AS $$
  select case
    when public.is_admin() then 'admin'
    when public.is_active_player() then 'player'
    when exists (select 1 from public.profiles where id = auth.uid() and status <> 'active') then 'disabled'
    when public.is_spectator() then 'spectator'
    else 'none'
  end;
$$;


ALTER FUNCTION "public"."my_access"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."place_in_match"("p_match_id" "uuid", "p_slot" "text", "p_player_id" "uuid") RETURNS "void"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO ''
    AS $$
declare
  v_match public.matches;
  v_current uuid;
begin
  if p_match_id is null then
    return;
  end if;
  select * into v_match from public.matches where id = p_match_id for update;
  v_current := case when p_slot = 'home' then v_match.home_player_id else v_match.away_player_id end;
  if v_match.status = 'played'
     or (v_match.status = 'walkover' and v_current is not distinct from v_match.forfeit_player_id) then
    raise exception 'NEXT_MATCH_PLAYED' using errcode = 'P0001';
  end if;

  -- Forfait : on retire d'abord la qualification automatique précédente.
  if v_match.status = 'walkover' and v_match.winner_player_id is not null then
    perform public.place_in_match(v_match.next_match_id, v_match.next_slot, null);
    perform public.place_in_match(v_match.loser_next_match_id, v_match.loser_next_slot, null);
    update public.matches set winner_player_id = null where id = p_match_id;
  end if;

  if p_slot = 'home' then
    update public.matches set home_player_id = p_player_id where id = p_match_id;
  else
    update public.matches set away_player_id = p_player_id where id = p_match_id;
  end if;

  if v_match.status = 'bye' then
    update public.matches set winner_player_id = p_player_id where id = p_match_id;
    perform public.place_in_match(v_match.next_match_id, v_match.next_slot, p_player_id);
  elsif v_match.status = 'walkover' and p_player_id is not null then
    update public.matches set winner_player_id = p_player_id where id = p_match_id;
    perform public.place_in_match(v_match.next_match_id, v_match.next_slot, p_player_id);
    perform public.place_in_match(v_match.loser_next_match_id, v_match.loser_next_slot, v_match.forfeit_player_id);
  end if;
end;
$$;


ALTER FUNCTION "public"."place_in_match"("p_match_id" "uuid", "p_slot" "text", "p_player_id" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."players_sync_name"() RETURNS "trigger"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO ''
    AS $$
begin
  if new.profile_id is not null then
    select p.full_name into new.full_name from public.profiles p where p.id = new.profile_id;
    if new.full_name is null then
      raise exception 'PROFILE_NOT_FOUND' using errcode = 'P0001';
    end if;
  end if;
  return new;
end;
$$;


ALTER FUNCTION "public"."players_sync_name"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."pool_is_finished"("p_pool_id" "uuid") RETURNS boolean
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO ''
    AS $$
  select not exists (
    select 1 from public.matches m where m.pool_id = p_pool_id and m.status not in ('played', 'walkover', 'cancelled')
  );
$$;


ALTER FUNCTION "public"."pool_is_finished"("p_pool_id" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."pool_tiebreaks_detach_dart_games"() RETURNS "trigger"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO ''
    AS $$
begin
  if new.ranking is distinct from old.ranking then
    update public.dart_games set tiebreak_id = null where tiebreak_id = new.id;
  end if;
  return null;
end;
$$;


ALTER FUNCTION "public"."pool_tiebreaks_detach_dart_games"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."profiles_propagate_name"() RETURNS "trigger"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO ''
    AS $$
begin
  if new.full_name is distinct from old.full_name then
    update public.players set full_name = new.full_name where profile_id = new.id;
  end if;
  return new;
end;
$$;


ALTER FUNCTION "public"."profiles_propagate_name"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."profiles_unique_name"() RETURNS "trigger"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO ''
    AS $$
declare
  v_base text;
  v_candidate text;
  v_suffix integer := 1;
begin
  if new.status = 'deleted' then
    return new;
  end if;
  if tg_op = 'UPDATE' and new.full_name is not distinct from old.full_name then
    return new;
  end if;

  if tg_op = 'UPDATE' then
    if exists (
      select 1 from public.profiles p
      where p.id <> new.id and p.status <> 'deleted'
        and public.account_name_key(p.full_name) = public.account_name_key(new.full_name)
    ) then
      raise exception 'NAME_TAKEN' using errcode = 'P0001';
    end if;
    return new;
  end if;

  -- Inscription : nom libre, sinon premier suffixe libre.
  v_base := left(btrim(new.full_name), 76);
  v_candidate := btrim(new.full_name);
  while exists (
    select 1 from public.profiles p
    where p.id <> new.id and p.status <> 'deleted'
      and public.account_name_key(p.full_name) = public.account_name_key(v_candidate)
  ) loop
    v_suffix := v_suffix + 1;
    v_candidate := v_base || ' ' || v_suffix;
  end loop;
  new.full_name := v_candidate;
  return new;
end;
$$;


ALTER FUNCTION "public"."profiles_unique_name"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."qualification_after_match_update"() RETURNS "trigger"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO ''
    AS $$
declare
  v_bracket text;
  v_round integer;
begin
  select r.bracket::text, r.round_number into v_bracket, v_round
  from public.tournament_rounds r where r.id = new.round_id;
  if v_bracket is distinct from 'qualification' or public.has_final_phase(new.tournament_id) then
    return null;
  end if;
  if old.home_player_id is distinct from new.home_player_id or old.away_player_id is distinct from new.away_player_id then
    return null;
  end if;
  if old.status in ('played', 'walkover', 'bye') and (
    new.status not in ('played', 'walkover', 'bye') or new.winner_player_id is distinct from old.winner_player_id
  ) then
    perform public.qualification_invalidate_after(new.tournament_id, v_round,
      array_remove(array[old.home_player_id, old.away_player_id], null),
      new.status not in ('played', 'walkover', 'bye'));
  end if;
  perform public.qualification_progress(new.tournament_id, false);
  return null;
end;
$$;


ALTER FUNCTION "public"."qualification_after_match_update"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."qualification_create_match"("p_tournament_id" "uuid", "p_round_number" integer, "p_home" "uuid", "p_away" "uuid") RETURNS "void"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO ''
    AS $$
declare
  v_round_id uuid;
  v_position integer;
begin
  select r.id into v_round_id
  from public.tournament_rounds r
  where r.tournament_id = p_tournament_id and r.bracket::text = 'qualification' and r.round_number = p_round_number;
  if v_round_id is null then
    raise exception 'INVALID_PLAN' using errcode = 'P0001', detail = format('round de qualification %s', p_round_number);
  end if;
  select coalesce(max(m.position), 0) + 1 into v_position from public.matches m where m.round_id = v_round_id;
  insert into public.matches (tournament_id, round_id, position, plan_key,
    home_player_id, away_player_id, winner_player_id, status)
  values (p_tournament_id, v_round_id, v_position, format('qualification-%s-%s', p_round_number, v_position),
    p_home, p_away,
    case when p_away is null then p_home end,
    (case when p_away is null then 'bye' else 'pending' end)::public.match_status);
end;
$$;


ALTER FUNCTION "public"."qualification_create_match"("p_tournament_id" "uuid", "p_round_number" integer, "p_home" "uuid", "p_away" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."qualification_invalidate_after"("p_tournament_id" "uuid", "p_round_number" integer, "p_players" "uuid"[], "p_result_removed" boolean) RETURNS "void"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO ''
    AS $$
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
    and r.round_number > (t ->> 'after')::integer;
end;
$$;


ALTER FUNCTION "public"."qualification_invalidate_after"("p_tournament_id" "uuid", "p_round_number" integer, "p_players" "uuid"[], "p_result_removed" boolean) OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."qualification_pair_bucket"("p_tournament_id" "uuid", "p_wins" integer, "p_losses" integer, "p_waiting" "uuid"[], "p_allow_bye" boolean) RETURNS integer
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO ''
    AS $$
declare
  v_remaining uuid[] := p_waiting;
  v_first uuid;
  v_other uuid;
  v_candidate uuid;
  v_created integer := 0;
begin
  while cardinality(v_remaining) >= 2 loop
    v_first := v_remaining[1];
    v_other := null;
    foreach v_candidate in array v_remaining[2:] loop
      if not exists (
        select 1 from public.matches m
        join public.tournament_rounds r on r.id = m.round_id
        where m.tournament_id = p_tournament_id and r.bracket::text = 'qualification'
          and ((m.home_player_id = v_first and m.away_player_id = v_candidate)
            or (m.home_player_id = v_candidate and m.away_player_id = v_first))
      ) then
        v_other := v_candidate;
        exit;
      end if;
    end loop;
    v_other := coalesce(v_other, v_remaining[2]);
    perform public.qualification_create_match(p_tournament_id, p_wins + p_losses + 1, v_first, v_other);
    v_remaining := array_remove(array_remove(v_remaining, v_first), v_other);
    v_created := v_created + 1;
  end loop;
  if cardinality(v_remaining) = 1 and p_allow_bye then
    perform public.qualification_create_match(p_tournament_id, p_wins + p_losses + 1, v_remaining[1], null);
    v_created := v_created + 1;
  end if;
  return v_created;
end;
$$;


ALTER FUNCTION "public"."qualification_pair_bucket"("p_tournament_id" "uuid", "p_wins" integer, "p_losses" integer, "p_waiting" "uuid"[], "p_allow_bye" boolean) OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."qualification_progress"("p_tournament_id" "uuid", "p_force" boolean) RETURNS integer
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO ''
    AS $$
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


ALTER FUNCTION "public"."qualification_progress"("p_tournament_id" "uuid", "p_force" boolean) OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."qualification_record_before"("p_tournament_id" "uuid", "p_player_id" "uuid", "p_round_number" integer) RETURNS TABLE("wins" integer, "losses" integer)
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO ''
    AS $$
  select
    count(*) filter (where m.winner_player_id = p_player_id and m.status in ('played', 'walkover', 'bye'))::integer,
    count(*) filter (where m.status in ('played', 'walkover') and m.winner_player_id is distinct from p_player_id)::integer
  from public.matches m
  join public.tournament_rounds r on r.id = m.round_id
  where m.tournament_id = p_tournament_id and r.bracket::text = 'qualification' and r.round_number < p_round_number
    and p_player_id in (m.home_player_id, m.away_player_id);
$$;


ALTER FUNCTION "public"."qualification_record_before"("p_tournament_id" "uuid", "p_player_id" "uuid", "p_round_number" integer) OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."qualification_records"("p_tournament_id" "uuid") RETURNS TABLE("player_id" "uuid", "wins" integer, "losses" integer, "busy" boolean)
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO ''
    AS $$
  with q as (
    select m.home_player_id, m.away_player_id, m.winner_player_id, m.status
    from public.matches m
    join public.tournament_rounds r on r.id = m.round_id
    where m.tournament_id = p_tournament_id and r.bracket::text = 'qualification'
  )
  select e.player_id,
    (select count(*) from q where q.winner_player_id = e.player_id and q.status in ('played', 'walkover', 'bye'))::integer,
    (select count(*) from q
     where q.status in ('played', 'walkover') and e.player_id in (q.home_player_id, q.away_player_id)
       and q.winner_player_id is distinct from e.player_id)::integer,
    exists (select 1 from q where q.status = 'pending' and e.player_id in (q.home_player_id, q.away_player_id))
  from public.tournament_entries e
  where e.tournament_id = p_tournament_id;
$$;


ALTER FUNCTION "public"."qualification_records"("p_tournament_id" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."ranked_deltas"("p_ranked_match_id" "uuid") RETURNS "jsonb"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO ''
    AS $$
declare
  v_match public.ranked_matches;
begin
  select * into v_match from public.ranked_matches where id = p_ranked_match_id;
  perform public.elo_refresh(v_match.discipline);
  return jsonb_build_object(
    'id', v_match.id,
    'home_delta', (select delta from public.elo_history where discipline = v_match.discipline and source = 'ranked'
                   and match_id = v_match.id and player_id = v_match.home_player_id),
    'away_delta', (select delta from public.elo_history where discipline = v_match.discipline and source = 'ranked'
                   and match_id = v_match.id and player_id = v_match.away_player_id));
end;
$$;


ALTER FUNCTION "public"."ranked_deltas"("p_ranked_match_id" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."ranked_notify"("p_ranked_match_id" "uuid") RETURNS "void"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO ''
    AS $$
declare
  v_discipline public.discipline;
begin
  select discipline into v_discipline from public.ranked_matches where id = p_ranked_match_id;
  delete from public.notifications where ranked_match_id = p_ranked_match_id;
  perform public.elo_refresh(v_discipline);
  insert into public.notifications (recipient_id, kind, ranked_match_id, actor_id, elo_delta, recipient_won)
  select pl.profile_id, 'ranked_match', r.id, auth.uid(), h.delta, r.winner_player_id = pl.id
  from public.ranked_matches r
  join public.players pl on pl.id in (r.home_player_id, r.away_player_id)
  join public.profiles pr on pr.id = pl.profile_id and pr.status = 'active'
  left join public.elo_history h
    on h.discipline = r.discipline and h.source = 'ranked' and h.match_id = r.id and h.player_id = pl.id
  where r.id = p_ranked_match_id
    and pl.profile_id is distinct from auth.uid();
end;
$$;


ALTER FUNCTION "public"."ranked_notify"("p_ranked_match_id" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."ranked_player_for_profile"("p_profile_id" "uuid") RETURNS "uuid"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO ''
    AS $$
declare
  v_player uuid;
begin
  if not exists (
    select 1 from public.profiles p join auth.users u on u.id = p.id
    where p.id = p_profile_id and p.status = 'active' and u.email_confirmed_at is not null
  ) then
    raise exception 'RANKED_PLAYER_INACTIVE' using errcode = 'P0001';
  end if;
  select id into v_player from public.players where profile_id = p_profile_id;
  if v_player is null then
    -- Le nom est recopié du profil par la base.
    insert into public.players (profile_id, full_name) values (p_profile_id, '--') returning id into v_player;
  end if;
  return v_player;
end;
$$;


ALTER FUNCTION "public"."ranked_player_for_profile"("p_profile_id" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."ranked_score"("p_discipline" "public"."discipline", "p_score" "jsonb") RETURNS "jsonb"
    LANGUAGE "plpgsql" IMMUTABLE
    SET "search_path" TO ''
    AS $$
declare
  v_remaining jsonb;
begin
  if p_score is null or jsonb_typeof(p_score) <> 'object' then
    raise exception 'INVALID_RANKED_SCORE' using errcode = 'P0001';
  end if;
  if p_discipline = 'mini_pong' then
    return jsonb_build_object(
      'winner', public.mini_pong_winner(jsonb_build_array(p_score), 1),
      'home_points', (p_score ->> 'home')::integer,
      'away_points', (p_score ->> 'away')::integer,
      'loser_remaining', null);
  end if;
  v_remaining := p_score -> 'loser_remaining';
  if p_score ->> 'winner' is null or p_score ->> 'winner' not in ('home', 'away')
     or (v_remaining is not null and jsonb_typeof(v_remaining) <> 'null'
         and (jsonb_typeof(v_remaining) <> 'number' or (v_remaining #>> '{}')::numeric not between 1 and 301
              or (v_remaining #>> '{}')::numeric <> trunc((v_remaining #>> '{}')::numeric))) then
    raise exception 'INVALID_RANKED_SCORE' using errcode = 'P0001';
  end if;
  return jsonb_build_object(
    'winner', p_score ->> 'winner',
    'home_points', null,
    'away_points', null,
    'loser_remaining', case when jsonb_typeof(v_remaining) = 'number' then (v_remaining #>> '{}')::integer end);
end;
$$;


ALTER FUNCTION "public"."ranked_score"("p_discipline" "public"."discipline", "p_score" "jsonb") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."record_dart_game"("p_game_id" "uuid", "p_start_score" smallint, "p_double_out" boolean, "p_status" "text", "p_started_at" timestamp with time zone, "p_participants" "jsonb") RETURNS "uuid"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO ''
    AS $$
declare
  v_count integer;
  v_item jsonb;
  v_order integer := 0;
  v_player uuid;
  v_name text;
  v_ids uuid[] := '{}';
  v_ranks integer[] := '{}';
  v_finished integer := 0;
  v_remaining integer;
begin
  if not public.is_active_player() then
    raise exception 'FORBIDDEN' using errcode = '42501';
  end if;
  if exists (select 1 from public.dart_games where id = p_game_id) then
    if exists (select 1 from public.dart_games where id = p_game_id and created_by = auth.uid()) then
      return p_game_id;
    end if;
    raise exception 'FORBIDDEN' using errcode = '42501';
  end if;
  if jsonb_typeof(p_participants) is distinct from 'array' then
    raise exception 'INVALID_DART_GAME' using errcode = 'P0001';
  end if;
  v_count := jsonb_array_length(p_participants);
  if v_count < 1 or v_count > 10 or p_status not in ('finished', 'stopped') or p_started_at > now() + interval '5 minutes' then
    raise exception 'INVALID_DART_GAME' using errcode = 'P0001';
  end if;

  insert into public.dart_games (id, created_by, start_score, double_out, status, player_count, started_at)
  values (p_game_id, auth.uid(), p_start_score, p_double_out, p_status, v_count, least(p_started_at, now()));

  for v_item in select value from jsonb_array_elements(p_participants) loop
    v_order := v_order + 1;
    v_player := null;
    if v_item ? 'profile_id' then
      if not exists (select 1 from public.profiles where id = (v_item ->> 'profile_id')::uuid and status <> 'deleted') then
        raise exception 'NOT_FOUND' using errcode = 'P0001';
      end if;
      select id into v_player from public.players where profile_id = (v_item ->> 'profile_id')::uuid;
      if v_player is null then
        -- Le nom est recopié du profil par la base.
        insert into public.players (profile_id, full_name) values ((v_item ->> 'profile_id')::uuid, '--')
        returning id into v_player;
      end if;
    elsif v_item ? 'player_id' then
      select id into v_player from public.players where id = (v_item ->> 'player_id')::uuid;
      if v_player is null then
        raise exception 'NOT_FOUND' using errcode = 'P0001';
      end if;
    elsif v_item ? 'new_name' then
      v_name := btrim(v_item ->> 'new_name');
      -- Pas deux « noms seuls » identiques : un nom seul de même nom est réutilisé.
      select id into v_player from public.players
      where profile_id is null and lower(full_name) = lower(v_name)
      limit 1;
      if v_player is null then
        insert into public.players (full_name) values (v_name) returning id into v_player;
      end if;
    else
      raise exception 'INVALID_DART_GAME' using errcode = 'P0001';
    end if;

    if v_player = any (v_ids) then
      raise exception 'DUPLICATE_DART_PLAYER' using errcode = 'P0001';
    end if;
    v_ids := v_ids || v_player;
    v_remaining := (v_item ->> 'remaining')::integer;
    if v_remaining > p_start_score then
      raise exception 'INVALID_DART_GAME' using errcode = 'P0001';
    end if;
    if v_remaining = 0 then
      v_finished := v_finished + 1;
    end if;
    v_ranks := v_ranks || (v_item ->> 'rank')::integer;

    insert into public.dart_game_players (game_id, player_id, turn_order, rank, finished, remaining, darts, points)
    values (p_game_id, v_player, v_order, (v_item ->> 'rank')::smallint, v_remaining = 0, v_remaining,
            (v_item ->> 'darts')::integer, (v_item ->> 'points')::integer);
  end loop;

  -- Au moins un joueur a fini ; partie « finished » : tous ont fini sauf le dernier (classé d'office).
  if v_finished = 0
     or (p_status = 'finished' and v_finished < v_count - 1)
     or (p_status = 'stopped' and v_finished >= v_count - 1 and v_count > 1) then
    raise exception 'INVALID_DART_GAME' using errcode = 'P0001';
  end if;
  -- Ceux qui ont fini occupent les premières places, sans doublon.
  if exists (
    select 1 from public.dart_game_players
    where game_id = p_game_id and finished
    group by rank having count(*) > 1
  ) or exists (
    select 1 from public.dart_game_players
    where game_id = p_game_id and (finished and rank > v_finished or not finished and rank <= v_finished)
  ) then
    raise exception 'INVALID_DART_GAME' using errcode = 'P0001';
  end if;
  return p_game_id;
end;
$$;


ALTER FUNCTION "public"."record_dart_game"("p_game_id" "uuid", "p_start_score" smallint, "p_double_out" boolean, "p_status" "text", "p_started_at" timestamp with time zone, "p_participants" "jsonb") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."record_dart_group"("p_group_id" "uuid", "p_game_id" "uuid", "p_started_at" timestamp with time zone, "p_players" "jsonb") RETURNS "void"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO ''
    AS $$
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


ALTER FUNCTION "public"."record_dart_group"("p_group_id" "uuid", "p_game_id" "uuid", "p_started_at" timestamp with time zone, "p_players" "jsonb") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."record_dart_match"("p_match_id" "uuid", "p_legs" "jsonb") RETURNS "void"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO ''
    AS $$
declare
  v_match public.matches;
  v_round public.tournament_rounds;
  v_discipline public.discipline;
  v_leg jsonb;
  v_number integer := 0;
  v_home_legs integer := 0;
  v_away_legs integer := 0;
  v_ids uuid[];
  v_winners uuid[];
  v_first uuid;
begin
  if jsonb_typeof(p_legs) is distinct from 'array' or jsonb_array_length(p_legs) not between 1 and 5 then
    raise exception 'INVALID_DART_MATCH' using errcode = 'P0001';
  end if;
  v_first := (p_legs -> 0 ->> 'game_id')::uuid;

  -- Nouvel essai après une coupure réseau : déjà enregistré par cet appareil.
  if exists (select 1 from public.dart_games where id = v_first) then
    if exists (select 1 from public.dart_games where id = v_first and match_id = p_match_id and created_by = auth.uid()) then
      return;
    end if;
    raise exception 'MATCH_ALREADY_PLAYED' using errcode = 'P0001';
  end if;

  select * into v_match from public.matches where id = p_match_id for update;
  if not found then
    raise exception 'NOT_FOUND' using errcode = 'P0001';
  end if;
  select discipline into v_discipline from public.tournaments where id = v_match.tournament_id;
  if v_discipline <> 'darts' then
    raise exception 'INVALID_DART_MATCH' using errcode = 'P0001';
  end if;
  -- Un autre appareil a validé avant : son résultat est conservé.
  if v_match.status = 'played' then
    raise exception 'MATCH_ALREADY_PLAYED' using errcode = 'P0001';
  end if;
  if v_match.status <> 'pending' or v_match.home_player_id is null or v_match.away_player_id is null then
    raise exception 'MATCH_NOT_READY' using errcode = 'P0001';
  end if;
  select * into v_round from public.tournament_rounds where id = v_match.round_id;

  for v_leg in select value from jsonb_array_elements(p_legs) loop
    if v_home_legs = v_round.sets_to_win or v_away_legs = v_round.sets_to_win
       or jsonb_typeof(v_leg -> 'players') is distinct from 'array' or jsonb_array_length(v_leg -> 'players') <> 2 then
      raise exception 'INVALID_DART_MATCH' using errcode = 'P0001';
    end if;
    select array_agg((x ->> 'player_id')::uuid order by (x ->> 'player_id')::uuid) into v_ids
    from jsonb_array_elements(v_leg -> 'players') x;
    if v_ids is distinct from (select array_agg(p order by p)
                               from unnest(array[v_match.home_player_id, v_match.away_player_id]) p) then
      raise exception 'INVALID_DART_MATCH' using errcode = 'P0001';
    end if;
    select array_agg((x ->> 'player_id')::uuid) into v_winners
    from jsonb_array_elements(v_leg -> 'players') x
    where (x ->> 'rank')::integer = 1 and (x ->> 'remaining')::integer = 0;
    if cardinality(v_winners) is distinct from 1 then
      raise exception 'INVALID_DART_MATCH' using errcode = 'P0001';
    end if;
    if v_winners[1] = v_match.home_player_id then
      v_home_legs := v_home_legs + 1;
    else
      v_away_legs := v_away_legs + 1;
    end if;
  end loop;
  if greatest(v_home_legs, v_away_legs) <> v_round.sets_to_win then
    raise exception 'INVALID_DART_MATCH' using errcode = 'P0001';
  end if;

  -- Résultat du match : mêmes droits et même avancement qu'une saisie manuelle.
  perform public.submit_match_result(p_match_id, null, jsonb_build_object('home', v_home_legs, 'away', v_away_legs));

  -- Chaque manche rejoint l'historique du compteur, liée au match.
  for v_leg in select value from jsonb_array_elements(p_legs) loop
    v_number := v_number + 1;
    perform public.record_dart_game((v_leg ->> 'game_id')::uuid, v_round.dart_start, v_round.dart_double_out, 'finished',
      (v_leg ->> 'started_at')::timestamptz, public.dart_leg_participants(v_leg -> 'players'));
    update public.dart_games set match_id = p_match_id, leg_number = v_number where id = (v_leg ->> 'game_id')::uuid;
  end loop;
end;
$$;


ALTER FUNCTION "public"."record_dart_match"("p_match_id" "uuid", "p_legs" "jsonb") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."record_dart_tiebreak"("p_pool_id" "uuid", "p_game_id" "uuid", "p_started_at" timestamp with time zone, "p_players" "jsonb") RETURNS "void"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO ''
    AS $$
declare
  v_round public.tournament_rounds;
  v_ranking uuid[];
  v_sorted uuid[];
  v_ranks integer[];
begin
  if exists (select 1 from public.dart_games where id = p_game_id) then
    if exists (select 1 from public.dart_games where id = p_game_id and tiebreak_id is not null and created_by = auth.uid()) then
      return;
    end if;
    raise exception 'TIEBREAK_ALREADY_SET' using errcode = 'P0001';
  end if;
  if jsonb_typeof(p_players) is distinct from 'array' or jsonb_array_length(p_players) < 2 then
    raise exception 'INVALID_DART_GAME' using errcode = 'P0001';
  end if;

  select array_agg((x ->> 'player_id')::uuid order by (x ->> 'rank')::integer),
         array_agg((x ->> 'rank')::integer order by (x ->> 'rank')::integer)
  into v_ranking, v_ranks
  from jsonb_array_elements(p_players) x;
  -- Partie jouée jusqu'au bout : places 1 à n, sans ex aequo.
  if v_ranks is distinct from (select array_agg(i order by i) from generate_series(1, cardinality(v_ranking)) i) then
    raise exception 'INVALID_DART_GAME' using errcode = 'P0001';
  end if;
  select array_agg(x order by x) into v_sorted from unnest(v_ranking) x;

  perform 1 from public.pools where id = p_pool_id for update;
  -- Un autre appareil a validé avant : son classement est conservé.
  if exists (select 1 from public.pool_tiebreaks where pool_id = p_pool_id and player_ids = v_sorted) then
    raise exception 'TIEBREAK_ALREADY_SET' using errcode = 'P0001';
  end if;

  -- Classement du départage : mêmes droits et mêmes règles qu'une saisie manuelle.
  perform public.submit_pool_tiebreak(p_pool_id, v_ranking);

  select r.* into v_round
  from public.matches m join public.tournament_rounds r on r.id = m.round_id
  where m.pool_id = p_pool_id
  limit 1;
  perform public.record_dart_game(p_game_id, v_round.dart_start, v_round.dart_double_out, 'finished', p_started_at,
    public.dart_leg_participants(p_players));
  update public.dart_games
  set tiebreak_id = (select id from public.pool_tiebreaks where pool_id = p_pool_id and player_ids = v_sorted)
  where id = p_game_id;
end;
$$;


ALTER FUNCTION "public"."record_dart_tiebreak"("p_pool_id" "uuid", "p_game_id" "uuid", "p_started_at" timestamp with time zone, "p_players" "jsonb") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."record_ranked_dart_game"("p_game_id" "uuid", "p_started_at" timestamp with time zone, "p_players" "jsonb") RETURNS "jsonb"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO ''
    AS $$
declare
  v_first jsonb;
  v_second jsonb;
  v_winner jsonb;
  v_loser jsonb;
  v_result jsonb;
begin
  if not public.is_active_player() then
    raise exception 'FORBIDDEN' using errcode = '42501';
  end if;
  if exists (select 1 from public.ranked_matches where id = p_game_id) then
    if exists (select 1 from public.ranked_matches where id = p_game_id and created_by = auth.uid()) then
      return public.ranked_deltas(p_game_id);
    end if;
    raise exception 'FORBIDDEN' using errcode = '42501';
  end if;
  if jsonb_typeof(p_players) is distinct from 'array' or jsonb_array_length(p_players) <> 2 then
    raise exception 'INVALID_RANKED_GAME' using errcode = 'P0001';
  end if;
  v_first := p_players -> 0;
  v_second := p_players -> 1;
  if not (v_first ? 'profile_id' and v_second ? 'profile_id') then
    raise exception 'INVALID_RANKED_GAME' using errcode = 'P0001';
  end if;
  if (v_first ->> 'rank')::integer = 1 and (v_first ->> 'remaining')::integer = 0 then
    v_winner := v_first; v_loser := v_second;
  elsif (v_second ->> 'rank')::integer = 1 and (v_second ->> 'remaining')::integer = 0 then
    v_winner := v_second; v_loser := v_first;
  else
    raise exception 'INVALID_RANKED_GAME' using errcode = 'P0001';
  end if;
  if (v_loser ->> 'remaining')::integer not between 1 and 301 or (v_loser ->> 'rank')::integer <> 2 then
    raise exception 'INVALID_RANKED_GAME' using errcode = 'P0001';
  end if;

  -- Le joueur qui tient le compteur est « domicile » (l'admin : le 1er dans l'ordre de jeu).
  if (v_second ->> 'profile_id')::uuid = auth.uid() then
    v_first := p_players -> 1;
    v_second := p_players -> 0;
  end if;
  v_result := public.record_ranked_match(
    p_game_id, 'darts', (v_first ->> 'profile_id')::uuid, (v_second ->> 'profile_id')::uuid,
    jsonb_build_object(
      'winner', case when v_winner ->> 'profile_id' = v_first ->> 'profile_id' then 'home' else 'away' end,
      'loser_remaining', (v_loser ->> 'remaining')::integer));
  -- La partie rejoint l'historique du compteur, liée au match classé.
  perform public.record_dart_game(p_game_id, 301::smallint, false, 'finished', p_started_at, p_players);
  update public.ranked_matches set dart_game_id = p_game_id where id = p_game_id;
  return v_result;
end;
$$;


ALTER FUNCTION "public"."record_ranked_dart_game"("p_game_id" "uuid", "p_started_at" timestamp with time zone, "p_players" "jsonb") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."record_ranked_match"("p_id" "uuid", "p_discipline" "public"."discipline", "p_home_profile_id" "uuid", "p_away_profile_id" "uuid", "p_score" "jsonb") RETURNS "jsonb"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO ''
    AS $$
declare
  v_admin boolean := public.is_admin();
  v_home uuid;
  v_away uuid;
  v_score jsonb;
  v_today_count integer;
begin
  if not public.is_active_player() then
    raise exception 'FORBIDDEN' using errcode = '42501';
  end if;
  if exists (select 1 from public.ranked_matches where id = p_id) then
    if exists (select 1 from public.ranked_matches where id = p_id and created_by = auth.uid()) then
      return public.ranked_deltas(p_id);
    end if;
    raise exception 'FORBIDDEN' using errcode = '42501';
  end if;
  if p_home_profile_id is null or p_away_profile_id is null or p_home_profile_id = p_away_profile_id then
    raise exception 'RANKED_SELF' using errcode = 'P0001';
  end if;
  if not v_admin and auth.uid() not in (p_home_profile_id, p_away_profile_id) then
    raise exception 'NOT_MY_MATCH' using errcode = 'P0001';
  end if;
  v_score := public.ranked_score(p_discipline, p_score);
  v_home := public.ranked_player_for_profile(p_home_profile_id);
  v_away := public.ranked_player_for_profile(p_away_profile_id);

  -- 3 matchs classés par jour (heure de Paris) au plus contre le même adversaire, par discipline.
  perform pg_advisory_xact_lock(hashtext('ranked:' || least(v_home, v_away)::text || greatest(v_home, v_away)::text));
  select count(*) into v_today_count
  from public.ranked_matches
  where discipline = p_discipline
    and least(home_player_id, away_player_id) = least(v_home, v_away)
    and greatest(home_player_id, away_player_id) = greatest(v_home, v_away)
    and (played_at at time zone 'Europe/Paris')::date = (now() at time zone 'Europe/Paris')::date;
  if v_today_count >= 3 and not v_admin then
    raise exception 'RANKED_DAILY_LIMIT' using errcode = 'P0001';
  end if;

  insert into public.ranked_matches (id, discipline, home_player_id, away_player_id, winner_player_id,
                                     home_points, away_points, loser_remaining, created_by, created_by_admin)
  values (p_id, p_discipline, v_home, v_away,
          case when v_score ->> 'winner' = 'home' then v_home else v_away end,
          (v_score ->> 'home_points')::smallint, (v_score ->> 'away_points')::smallint,
          (v_score ->> 'loser_remaining')::smallint, auth.uid(),
          v_admin and auth.uid() not in (p_home_profile_id, p_away_profile_id));
  perform public.ranked_notify(p_id);
  return public.ranked_deltas(p_id);
end;
$$;


ALTER FUNCTION "public"."record_ranked_match"("p_id" "uuid", "p_discipline" "public"."discipline", "p_home_profile_id" "uuid", "p_away_profile_id" "uuid", "p_score" "jsonb") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."redeem_spectator_code"("p_code" "text") RETURNS boolean
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO ''
    AS $$
declare
  v_uid uuid := auth.uid();
  v_settings public.app_settings;
  v_failures integer;
  v_ok boolean;
begin
  if v_uid is null then
    raise exception 'NOT_AUTHENTICATED' using errcode = 'P0001';
  end if;

  select count(*) into v_failures
  from public.spectator_code_attempts
  where user_id = v_uid and not succeeded and attempted_at > now() - interval '10 minutes';
  if v_failures >= 5 then
    raise exception 'TOO_MANY_ATTEMPTS' using errcode = 'P0001';
  end if;

  select * into v_settings from public.app_settings where id;
  v_ok := v_settings.spectator_code_hash is not null
    and p_code is not null
    and extensions.crypt(btrim(p_code), v_settings.spectator_code_hash) = v_settings.spectator_code_hash;

  insert into public.spectator_code_attempts (user_id, succeeded) values (v_uid, v_ok);

  if v_ok then
    insert into public.spectator_access (user_id, code_version)
    values (v_uid, v_settings.spectator_code_version)
    on conflict (user_id) do update
      set code_version = excluded.code_version, granted_at = now();
  end if;

  return v_ok;
end;
$$;


ALTER FUNCTION "public"."redeem_spectator_code"("p_code" "text") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."set_group_schedule"("p_group_id" "uuid", "p_scheduled_at" timestamp with time zone, "p_location_id" "uuid") RETURNS "void"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO ''
    AS $$
declare
  v_group public.match_groups;
  v_status public.tournament_status;
  v_admin boolean := public.is_admin();
begin
  select * into v_group from public.match_groups where id = p_group_id for update;
  if not found then
    raise exception 'NOT_FOUND' using errcode = 'P0001';
  end if;
  select status into v_status from public.tournaments where id = v_group.tournament_id;
  if not v_admin then
    if not public.is_active_player() then
      raise exception 'FORBIDDEN' using errcode = '42501';
    end if;
    if not exists (
      select 1 from public.match_group_players gp join public.players p on p.id = gp.player_id
      where gp.group_id = p_group_id and p.profile_id = auth.uid()
    ) then
      raise exception 'NOT_MY_MATCH' using errcode = 'P0001';
    end if;
    if v_status <> 'in_progress' then
      raise exception 'TOURNAMENT_CLOSED' using errcode = 'P0001';
    end if;
    if v_group.status <> 'pending' then
      raise exception 'SCHEDULE_LOCKED' using errcode = 'P0001';
    end if;
  elsif v_status not in ('in_progress', 'finished') then
    raise exception 'TOURNAMENT_CLOSED' using errcode = 'P0001';
  end if;
  if p_location_id is not null and not exists (select 1 from public.locations where id = p_location_id) then
    raise exception 'NOT_FOUND' using errcode = 'P0001';
  end if;
  if p_scheduled_at is not null
     and p_scheduled_at is distinct from v_group.scheduled_at
     and not public.is_allowed_match_time(p_scheduled_at) then
    raise exception 'SCHEDULE_OUTSIDE_HOURS' using errcode = 'P0001';
  end if;
  update public.match_groups
  set scheduled_at = p_scheduled_at, location_id = p_location_id, schedule_by = auth.uid(), schedule_updated_at = now()
  where id = p_group_id;
end;
$$;


ALTER FUNCTION "public"."set_group_schedule"("p_group_id" "uuid", "p_scheduled_at" timestamp with time zone, "p_location_id" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."set_match_schedule"("p_match_id" "uuid", "p_scheduled_at" timestamp with time zone, "p_location_id" "uuid") RETURNS "void"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO ''
    AS $$
declare
  v_match public.matches;
  v_status public.tournament_status;
  v_admin boolean := public.is_admin();
begin
  select * into v_match from public.matches where id = p_match_id for update;
  if not found then
    raise exception 'NOT_FOUND' using errcode = 'P0001';
  end if;
  select status into v_status from public.tournaments where id = v_match.tournament_id;

  if not v_admin then
    if not public.is_active_player() then
      raise exception 'FORBIDDEN' using errcode = '42501';
    end if;
    if not exists (
      select 1 from public.players p
      where p.profile_id = auth.uid() and p.id in (v_match.home_player_id, v_match.away_player_id)
    ) then
      raise exception 'NOT_MY_MATCH' using errcode = 'P0001';
    end if;
    if v_status <> 'in_progress' then
      raise exception 'TOURNAMENT_CLOSED' using errcode = 'P0001';
    end if;
    if v_match.status <> 'pending' then
      raise exception 'SCHEDULE_LOCKED' using errcode = 'P0001';
    end if;
  elsif v_status not in ('in_progress', 'finished') then
    raise exception 'TOURNAMENT_CLOSED' using errcode = 'P0001';
  end if;
  if v_match.status = 'bye' then
    raise exception 'MATCH_NOT_READY' using errcode = 'P0001';
  end if;

  if p_location_id is not null and not exists (select 1 from public.locations where id = p_location_id) then
    raise exception 'NOT_FOUND' using errcode = 'P0001';
  end if;

  if p_scheduled_at is not null
     and p_scheduled_at is distinct from v_match.scheduled_at
     and not public.is_allowed_match_time(p_scheduled_at) then
    raise exception 'SCHEDULE_OUTSIDE_HOURS' using errcode = 'P0001';
  end if;

  update public.matches
  set scheduled_at = p_scheduled_at,
      location_id = p_location_id,
      schedule_by = auth.uid(),
      schedule_updated_at = now()
  where id = p_match_id;
end;
$$;


ALTER FUNCTION "public"."set_match_schedule"("p_match_id" "uuid", "p_scheduled_at" timestamp with time zone, "p_location_id" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."submit_group_result"("p_group_id" "uuid", "p_ranking" "uuid"[]) RETURNS "void"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO ''
    AS $$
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


ALTER FUNCTION "public"."submit_group_result"("p_group_id" "uuid", "p_ranking" "uuid"[]) OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."submit_match_result"("p_match_id" "uuid", "p_winner_player_id" "uuid", "p_sets" "jsonb") RETURNS "void"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO ''
    AS $$
declare
  v_match public.matches;
  v_discipline public.discipline;
  v_sets_to_win smallint;
  v_winner uuid;
  v_loser uuid;
  v_changed boolean;
  v_home_legs integer;
  v_away_legs integer;
begin
  v_match := public.check_result_rights(p_match_id);
  select t.discipline, r.sets_to_win into v_discipline, v_sets_to_win
  from public.tournaments t join public.tournament_rounds r on r.id = v_match.round_id
  where t.id = v_match.tournament_id;

  if v_discipline = 'darts' then
    if p_sets is null and v_sets_to_win = 1 then
      if p_winner_player_id is null or p_winner_player_id not in (v_match.home_player_id, v_match.away_player_id) then
        raise exception 'INVALID_SCORE' using errcode = 'P0001', detail = 'vainqueur';
      end if;
      v_home_legs := case when p_winner_player_id = v_match.home_player_id then 1 else 0 end;
      v_away_legs := 1 - v_home_legs;
    else
      if p_sets is null or jsonb_typeof(p_sets) <> 'object'
         or jsonb_typeof(p_sets -> 'home') <> 'number' or jsonb_typeof(p_sets -> 'away') <> 'number' then
        raise exception 'INVALID_LEGS' using errcode = 'P0001';
      end if;
      v_home_legs := (p_sets ->> 'home')::integer;
      v_away_legs := (p_sets ->> 'away')::integer;
      if least(v_home_legs, v_away_legs) < 0
         or greatest(v_home_legs, v_away_legs) <> v_sets_to_win
         or least(v_home_legs, v_away_legs) >= v_sets_to_win then
        raise exception 'INVALID_LEGS' using errcode = 'P0001';
      end if;
    end if;
    v_winner := case when v_home_legs = v_sets_to_win then v_match.home_player_id else v_match.away_player_id end;
  else
    v_winner := case public.mini_pong_winner(p_sets, v_sets_to_win)
      when 'home' then v_match.home_player_id else v_match.away_player_id end;
  end if;
  v_loser := case when v_winner = v_match.home_player_id then v_match.away_player_id else v_match.home_player_id end;
  v_changed := v_match.status = 'pending' or v_match.winner_player_id is distinct from v_winner;

  -- Correction qui change le vainqueur : on retire d'abord l'ancien avancement.
  if v_match.status = 'played' and v_changed then
    perform public.place_in_match(v_match.next_match_id, v_match.next_slot, null);
    perform public.place_in_match(v_match.loser_next_match_id, v_match.loser_next_slot, null);
  end if;

  update public.matches
  set status = 'played',
      winner_player_id = v_winner,
      home_legs = v_home_legs,
      away_legs = v_away_legs,
      result_by = auth.uid(),
      result_by_admin = public.is_admin(),
      result_first_at = coalesce(result_first_at, now()),
      result_at = now()
  where id = p_match_id;

  delete from public.match_sets where match_id = p_match_id;
  if v_discipline = 'mini_pong' then
    insert into public.match_sets (match_id, set_number, home_points, away_points)
    select p_match_id, s.ordinality, (s.value ->> 'home')::smallint, (s.value ->> 'away')::smallint
    from jsonb_array_elements(p_sets) with ordinality s;
  end if;

  if v_changed then
    perform public.place_in_match(v_match.next_match_id, v_match.next_slot, v_winner);
    perform public.place_in_match(v_match.loser_next_match_id, v_match.loser_next_slot, v_loser);
  end if;
end;
$$;


ALTER FUNCTION "public"."submit_match_result"("p_match_id" "uuid", "p_winner_player_id" "uuid", "p_sets" "jsonb") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."submit_pool_tiebreak"("p_pool_id" "uuid", "p_ranking" "uuid"[]) RETURNS "void"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO ''
    AS $$
declare
  v_tournament public.tournaments;
  v_admin boolean := public.is_admin();
  v_sorted uuid[];
  v_existing public.pool_tiebreaks;
begin
  select t.* into v_tournament
  from public.pools p join public.tournaments t on t.id = p.tournament_id
  where p.id = p_pool_id;
  if not found then
    raise exception 'NOT_FOUND' using errcode = 'P0001';
  end if;

  select coalesce(array_agg(x order by x), '{}') into v_sorted from (select distinct unnest(p_ranking) x) d;
  if cardinality(v_sorted) < 2 or cardinality(v_sorted) <> cardinality(p_ranking)
     or exists (
       select 1 from unnest(v_sorted) x
       where not exists (select 1 from public.tournament_entries e where e.pool_id = p_pool_id and e.player_id = x)
     ) then
    raise exception 'INVALID_TIEBREAK' using errcode = 'P0001';
  end if;

  if not v_admin then
    if not public.is_active_player() then
      raise exception 'FORBIDDEN' using errcode = '42501';
    end if;
    if v_tournament.discipline <> 'darts' then
      raise exception 'FORBIDDEN' using errcode = '42501';
    end if;
    if not exists (select 1 from public.players p where p.profile_id = auth.uid() and p.id = any (v_sorted)) then
      raise exception 'NOT_MY_MATCH' using errcode = 'P0001';
    end if;
  end if;

  if not (v_tournament.status = 'in_progress' or (v_admin and v_tournament.status = 'finished')) then
    raise exception 'TOURNAMENT_CLOSED' using errcode = 'P0001';
  end if;
  if public.has_final_phase(v_tournament.id) then
    raise exception 'FINAL_PHASE_EXISTS' using errcode = 'P0001';
  end if;
  if not public.pool_is_finished(p_pool_id) then
    raise exception 'POOL_NOT_FINISHED' using errcode = 'P0001';
  end if;

  select * into v_existing from public.pool_tiebreaks where pool_id = p_pool_id and player_ids = v_sorted for update;
  if found and not v_admin and (
    v_existing.result_by_admin
    or v_existing.result_by is distinct from auth.uid()
    or now() > v_existing.result_first_at + interval '5 minutes'
  ) then
    raise exception 'RESULT_LOCKED' using errcode = 'P0001';
  end if;

  insert into public.pool_tiebreaks (pool_id, player_ids, ranking, result_by, result_by_admin)
  values (p_pool_id, v_sorted, p_ranking, auth.uid(), v_admin)
  on conflict (pool_id, player_ids) do update
  set ranking = excluded.ranking,
      result_by = excluded.result_by,
      result_by_admin = excluded.result_by_admin,
      result_at = now();
end;
$$;


ALTER FUNCTION "public"."submit_pool_tiebreak"("p_pool_id" "uuid", "p_ranking" "uuid"[]) OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."touch_updated_at"() RETURNS "trigger"
    LANGUAGE "plpgsql"
    SET "search_path" TO ''
    AS $$
begin
  new.updated_at := now();
  return new;
end;
$$;


ALTER FUNCTION "public"."touch_updated_at"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."tournament_has_results"("p_tournament_id" "uuid") RETURNS boolean
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO ''
    AS $$
  select exists (
    select 1 from public.matches m
    where m.tournament_id = p_tournament_id and m.status in ('played', 'walkover', 'cancelled')
  );
$$;


ALTER FUNCTION "public"."tournament_has_results"("p_tournament_id" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."tournament_rounds_default_double_out"() RETURNS "trigger"
    LANGUAGE "plpgsql"
    SET "search_path" TO ''
    AS $$
begin
  select t.default_dart_double_out into new.dart_double_out from public.tournaments t where t.id = new.tournament_id;
  return new;
end;
$$;


ALTER FUNCTION "public"."tournament_rounds_default_double_out"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."tournament_rounds_guard_format"() RETURNS "trigger"
    LANGUAGE "plpgsql"
    SET "search_path" TO ''
    AS $$
begin
  if (new.sets_to_win is distinct from old.sets_to_win
      or new.dart_start is distinct from old.dart_start
      or new.dart_double_out is distinct from old.dart_double_out)
     and exists (select 1 from public.matches m where m.round_id = old.id and m.status in ('played', 'walkover')) then
    raise exception 'ROUND_LOCKED' using errcode = 'P0001';
  end if;
  return new;
end;
$$;


ALTER FUNCTION "public"."tournament_rounds_guard_format"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."tournaments_guard_config"() RETURNS "trigger"
    LANGUAGE "plpgsql"
    SET "search_path" TO ''
    AS $$
begin
  if old.status <> 'draft' and (
    new.discipline is distinct from old.discipline
    or new.format is distinct from old.format
    or new.pool_count is distinct from old.pool_count
    or new.qualifiers_per_pool is distinct from old.qualifiers_per_pool
    or new.third_place is distinct from old.third_place
    or new.consolation is distinct from old.consolation
    or new.qualification_wins is distinct from old.qualification_wins
    or new.qualification_losses is distinct from old.qualification_losses
    or new.qualification_pairing is distinct from old.qualification_pairing
    or new.qualification_next_stage is distinct from old.qualification_next_stage
    or new.group_size is distinct from old.group_size
    or new.group_qualifiers is distinct from old.group_qualifiers
  ) then
    raise exception 'CONFIG_LOCKED' using errcode = 'P0001';
  end if;
  new.updated_at := now();
  return new;
end;
$$;


ALTER FUNCTION "public"."tournaments_guard_config"() OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."allowed_email_domains" (
    "domain" "text" NOT NULL,
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    CONSTRAINT "allowed_email_domains_domain_check" CHECK ((("domain" = "lower"("domain")) AND ("domain" ~ '^[a-z0-9.-]+\.[a-z]{2,}$'::"text")))
);


ALTER TABLE "public"."allowed_email_domains" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."allowed_emails" (
    "email" "text" NOT NULL,
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    CONSTRAINT "allowed_emails_email_check" CHECK ((("email" = "lower"("email")) AND ("email" ~ '^[^@\s]+@[^@\s]+\.[^@\s]+$'::"text")))
);


ALTER TABLE "public"."allowed_emails" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."announcements" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "title" "text" NOT NULL,
    "body" "text" DEFAULT ''::"text" NOT NULL,
    "published_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "expires_at" timestamp with time zone,
    "notify" boolean DEFAULT false NOT NULL,
    "created_by" "uuid",
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "updated_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    CONSTRAINT "announcements_body_check" CHECK (("char_length"("body") <= 20000)),
    CONSTRAINT "announcements_expiry_check" CHECK ((("expires_at" IS NULL) OR ("expires_at" > "published_at"))),
    CONSTRAINT "announcements_title_check" CHECK ((("char_length"("btrim"("title")) >= 2) AND ("char_length"("btrim"("title")) <= 120)))
);


ALTER TABLE "public"."announcements" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."app_settings" (
    "id" boolean DEFAULT true NOT NULL,
    "spectator_code_hash" "text",
    "spectator_code_version" integer DEFAULT 1 NOT NULL,
    "updated_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    CONSTRAINT "app_settings_id_check" CHECK ("id")
);


ALTER TABLE "public"."app_settings" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."dart_game_players" (
    "game_id" "uuid" NOT NULL,
    "player_id" "uuid" NOT NULL,
    "turn_order" smallint NOT NULL,
    "rank" smallint NOT NULL,
    "finished" boolean NOT NULL,
    "remaining" smallint NOT NULL,
    "darts" integer NOT NULL,
    "points" integer NOT NULL,
    CONSTRAINT "dart_game_players_check" CHECK (("finished" = ("remaining" = 0))),
    CONSTRAINT "dart_game_players_darts_check" CHECK (("darts" >= 0)),
    CONSTRAINT "dart_game_players_points_check" CHECK (("points" >= 0)),
    CONSTRAINT "dart_game_players_rank_check" CHECK ((("rank" >= 1) AND ("rank" <= 10))),
    CONSTRAINT "dart_game_players_remaining_check" CHECK ((("remaining" >= 0) AND ("remaining" <= 501))),
    CONSTRAINT "dart_game_players_turn_order_check" CHECK ((("turn_order" >= 1) AND ("turn_order" <= 10)))
);


ALTER TABLE "public"."dart_game_players" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."dart_games" (
    "id" "uuid" NOT NULL,
    "created_by" "uuid" NOT NULL,
    "start_score" smallint NOT NULL,
    "double_out" boolean NOT NULL,
    "status" "text" NOT NULL,
    "player_count" smallint NOT NULL,
    "started_at" timestamp with time zone NOT NULL,
    "ended_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "match_id" "uuid",
    "leg_number" smallint,
    "tiebreak_id" "uuid",
    "group_id" "uuid",
    CONSTRAINT "dart_games_check" CHECK (("ended_at" >= "started_at")),
    CONSTRAINT "dart_games_leg_number_check" CHECK ((("leg_number" >= 1) AND ("leg_number" <= 5))),
    CONSTRAINT "dart_games_leg_pair" CHECK ((("match_id" IS NULL) = ("leg_number" IS NULL))),
    CONSTRAINT "dart_games_player_count_check" CHECK ((("player_count" >= 1) AND ("player_count" <= 10))),
    CONSTRAINT "dart_games_single_link" CHECK (("num_nonnulls"("match_id", "tiebreak_id", "group_id") <= 1)),
    CONSTRAINT "dart_games_start_score_check" CHECK (("start_score" = ANY (ARRAY[301, 501]))),
    CONSTRAINT "dart_games_status_check" CHECK (("status" = ANY (ARRAY['finished'::"text", 'stopped'::"text"])))
);


ALTER TABLE "public"."dart_games" OWNER TO "postgres";


COMMENT ON TABLE "public"."dart_games" IS 'Parties du compteur de fléchettes (résultat final uniquement).';



CREATE TABLE IF NOT EXISTS "public"."elo_dirty" (
    "id" bigint NOT NULL,
    "discipline" "public"."discipline" NOT NULL,
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL
);


ALTER TABLE "public"."elo_dirty" OWNER TO "postgres";


ALTER TABLE "public"."elo_dirty" ALTER COLUMN "id" ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME "public"."elo_dirty_id_seq"
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);



CREATE TABLE IF NOT EXISTS "public"."elo_history" (
    "discipline" "public"."discipline" NOT NULL,
    "player_id" "uuid" NOT NULL,
    "seq" integer NOT NULL,
    "source" "text" NOT NULL,
    "match_id" "uuid" NOT NULL,
    "played_at" timestamp with time zone NOT NULL,
    "opponent_player_id" "uuid" NOT NULL,
    "won" boolean NOT NULL,
    "rating_before" integer NOT NULL,
    "rating_after" integer NOT NULL,
    "delta" integer NOT NULL,
    CONSTRAINT "elo_history_check" CHECK (("rating_after" = ("rating_before" + "delta"))),
    CONSTRAINT "elo_history_seq_check" CHECK (("seq" >= 1)),
    CONSTRAINT "elo_history_source_check" CHECK (("source" = ANY (ARRAY['tournament'::"text", 'ranked'::"text"])))
);


ALTER TABLE "public"."elo_history" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."elo_state" (
    "discipline" "public"."discipline" NOT NULL,
    "refreshed_at" timestamp with time zone
);


ALTER TABLE "public"."elo_state" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."locations" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "name" "text" NOT NULL,
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    CONSTRAINT "locations_name_check" CHECK ((("char_length"("btrim"("name")) >= 2) AND ("char_length"("btrim"("name")) <= 40)))
);


ALTER TABLE "public"."locations" OWNER TO "postgres";


COMMENT ON TABLE "public"."locations" IS 'Lieux des matchs (ajoutés par l''admin).';



CREATE TABLE IF NOT EXISTS "public"."match_group_links" (
    "group_id" "uuid" NOT NULL,
    "rank" smallint NOT NULL,
    "next_match_id" "uuid" NOT NULL,
    "next_slot" "text" NOT NULL,
    CONSTRAINT "match_group_links_next_slot_check" CHECK (("next_slot" = ANY (ARRAY['home'::"text", 'away'::"text"]))),
    CONSTRAINT "match_group_links_rank_check" CHECK ((("rank" >= 1) AND ("rank" <= 3)))
);


ALTER TABLE "public"."match_group_links" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."match_group_players" (
    "group_id" "uuid" NOT NULL,
    "player_id" "uuid" NOT NULL,
    "rank" smallint,
    "forfeit" boolean DEFAULT false NOT NULL,
    CONSTRAINT "match_group_players_rank_check" CHECK ((("rank" >= 1) AND ("rank" <= 4)))
);


ALTER TABLE "public"."match_group_players" OWNER TO "postgres";


COMMENT ON COLUMN "public"."match_group_players"."forfeit" IS 'Joueur déclaré forfait : classé d''office derrière les autres joueurs de la partie.';



CREATE TABLE IF NOT EXISTS "public"."match_sets" (
    "match_id" "uuid" NOT NULL,
    "set_number" smallint NOT NULL,
    "home_points" smallint NOT NULL,
    "away_points" smallint NOT NULL,
    CONSTRAINT "match_sets_away_points_check" CHECK ((("away_points" >= 0) AND ("away_points" <= 99))),
    CONSTRAINT "match_sets_home_points_check" CHECK ((("home_points" >= 0) AND ("home_points" <= 99))),
    CONSTRAINT "match_sets_set_number_check" CHECK ((("set_number" >= 1) AND ("set_number" <= 5)))
);


ALTER TABLE "public"."match_sets" OWNER TO "postgres";


COMMENT ON TABLE "public"."match_sets" IS 'Score de chaque set (mini-pong).';



CREATE TABLE IF NOT EXISTS "public"."notifications" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "recipient_id" "uuid" NOT NULL,
    "kind" "text" NOT NULL,
    "announcement_id" "uuid",
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "read_at" timestamp with time zone,
    "ranked_match_id" "uuid",
    "actor_id" "uuid",
    "elo_delta" integer,
    "recipient_won" boolean,
    CONSTRAINT "notifications_kind_check" CHECK (("kind" = ANY (ARRAY['announcement'::"text", 'ranked_match'::"text"]))),
    CONSTRAINT "notifications_ranked_check" CHECK ((("kind" <> 'ranked_match'::"text") OR ("ranked_match_id" IS NOT NULL))),
    CONSTRAINT "notifications_target_check" CHECK ((("kind" <> 'announcement'::"text") OR ("announcement_id" IS NOT NULL)))
);


ALTER TABLE "public"."notifications" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."players" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "profile_id" "uuid",
    "full_name" "text" NOT NULL,
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    CONSTRAINT "players_full_name_check" CHECK ((("char_length"("btrim"("full_name")) >= 2) AND ("char_length"("btrim"("full_name")) <= 80)))
);


ALTER TABLE "public"."players" OWNER TO "postgres";


COMMENT ON TABLE "public"."players" IS 'Participants aux tournois : comptes ou « noms seuls ».';



CREATE TABLE IF NOT EXISTS "public"."pool_tiebreaks" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "pool_id" "uuid" NOT NULL,
    "player_ids" "uuid"[] NOT NULL,
    "ranking" "uuid"[] NOT NULL,
    "result_by" "uuid",
    "result_by_admin" boolean DEFAULT false NOT NULL,
    "result_first_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "result_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    CONSTRAINT "pool_tiebreaks_check" CHECK ((("cardinality"("player_ids") >= 2) AND ("cardinality"("ranking") = "cardinality"("player_ids"))))
);


ALTER TABLE "public"."pool_tiebreaks" OWNER TO "postgres";


COMMENT ON TABLE "public"."pool_tiebreaks" IS 'Départages de poule : classement complet d''un groupe à égalité.';



CREATE TABLE IF NOT EXISTS "public"."pools" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "tournament_id" "uuid" NOT NULL,
    "label" "text" NOT NULL,
    CONSTRAINT "pools_label_check" CHECK (("label" ~ '^[A-Z]$'::"text"))
);


ALTER TABLE "public"."pools" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."profiles" (
    "id" "uuid" NOT NULL,
    "full_name" "text" NOT NULL,
    "role" "public"."user_role" DEFAULT 'player'::"public"."user_role" NOT NULL,
    "status" "public"."account_status" DEFAULT 'active'::"public"."account_status" NOT NULL,
    "must_change_password" boolean DEFAULT false NOT NULL,
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "updated_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    CONSTRAINT "profiles_full_name_check" CHECK ((("char_length"("btrim"("full_name")) >= 2) AND ("char_length"("btrim"("full_name")) <= 80)))
);


ALTER TABLE "public"."profiles" OWNER TO "postgres";


COMMENT ON TABLE "public"."profiles" IS 'Comptes joueurs (nom complet, rôle, statut).';



CREATE TABLE IF NOT EXISTS "public"."spectator_access" (
    "user_id" "uuid" NOT NULL,
    "code_version" integer NOT NULL,
    "granted_at" timestamp with time zone DEFAULT "now"() NOT NULL
);


ALTER TABLE "public"."spectator_access" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."spectator_code_attempts" (
    "id" bigint NOT NULL,
    "user_id" "uuid" NOT NULL,
    "succeeded" boolean NOT NULL,
    "attempted_at" timestamp with time zone DEFAULT "now"() NOT NULL
);


ALTER TABLE "public"."spectator_code_attempts" OWNER TO "postgres";


ALTER TABLE "public"."spectator_code_attempts" ALTER COLUMN "id" ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME "public"."spectator_code_attempts_id_seq"
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);



CREATE TABLE IF NOT EXISTS "public"."tournament_entries" (
    "tournament_id" "uuid" NOT NULL,
    "player_id" "uuid" NOT NULL,
    "pool_id" "uuid",
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL
);


ALTER TABLE "public"."tournament_entries" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."tournament_rounds" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "tournament_id" "uuid" NOT NULL,
    "bracket" "public"."bracket_kind" NOT NULL,
    "round_number" smallint NOT NULL,
    "name" "text" NOT NULL,
    "sets_to_win" smallint NOT NULL,
    "dart_start" smallint NOT NULL,
    "plan_key" "text" NOT NULL,
    "dart_double_out" boolean DEFAULT false NOT NULL,
    CONSTRAINT "tournament_rounds_dart_start_check" CHECK (("dart_start" = ANY (ARRAY[301, 501]))),
    CONSTRAINT "tournament_rounds_round_number_check" CHECK (("round_number" >= 1)),
    CONSTRAINT "tournament_rounds_sets_to_win_check" CHECK ((("sets_to_win" >= 1) AND ("sets_to_win" <= 3)))
);


ALTER TABLE "public"."tournament_rounds" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."tournaments" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "name" "text" NOT NULL,
    "description" "text" DEFAULT ''::"text" NOT NULL,
    "discipline" "public"."discipline" NOT NULL,
    "format" "public"."tournament_format" DEFAULT 'knockout'::"public"."tournament_format" NOT NULL,
    "status" "public"."tournament_status" DEFAULT 'draft'::"public"."tournament_status" NOT NULL,
    "pool_count" smallint,
    "qualifiers_per_pool" smallint,
    "qualifier_placement" "public"."qualifier_placement" DEFAULT 'classic'::"public"."qualifier_placement" NOT NULL,
    "third_place" boolean DEFAULT false NOT NULL,
    "consolation" boolean DEFAULT false NOT NULL,
    "default_sets_to_win" smallint DEFAULT 2 NOT NULL,
    "default_dart_start" smallint DEFAULT 301 NOT NULL,
    "launched_at" timestamp with time zone,
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "updated_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "default_dart_double_out" boolean DEFAULT false NOT NULL,
    "qualification_wins" smallint,
    "qualification_losses" smallint,
    "qualification_pairing" "public"."qualification_pairing",
    "qualification_next_stage" "public"."qualification_next_stage",
    "group_size" smallint,
    "group_qualifiers" smallint,
    CONSTRAINT "tournaments_default_dart_start_check" CHECK (("default_dart_start" = ANY (ARRAY[301, 501]))),
    CONSTRAINT "tournaments_default_sets_to_win_check" CHECK ((("default_sets_to_win" >= 1) AND ("default_sets_to_win" <= 3))),
    CONSTRAINT "tournaments_description_check" CHECK (("char_length"("description") <= 20000)),
    CONSTRAINT "tournaments_group_options" CHECK ((((("qualification_next_stage")::"text" IS DISTINCT FROM 'groups'::"text") AND ("group_size" IS NULL) AND ("group_qualifiers" IS NULL)) OR ((("qualification_next_stage")::"text" = 'groups'::"text") AND ("group_size" IS NOT NULL) AND ("group_qualifiers" IS NOT NULL) AND ("group_qualifiers" < "group_size")))),
    CONSTRAINT "tournaments_group_qualifiers_check" CHECK ((("group_qualifiers" >= 1) AND ("group_qualifiers" <= 3))),
    CONSTRAINT "tournaments_group_size_check" CHECK ((("group_size" >= 3) AND ("group_size" <= 4))),
    CONSTRAINT "tournaments_name_check" CHECK ((("char_length"("btrim"("name")) >= 2) AND ("char_length"("btrim"("name")) <= 80))),
    CONSTRAINT "tournaments_pool_count_check" CHECK ((("pool_count" >= 1) AND ("pool_count" <= 16))),
    CONSTRAINT "tournaments_pool_options" CHECK ((((("format")::"text" <> 'pools_knockout'::"text") AND ("pool_count" IS NULL) AND ("qualifiers_per_pool" IS NULL)) OR ((("format")::"text" = 'pools_knockout'::"text") AND ("pool_count" IS NOT NULL) AND ("qualifiers_per_pool" IS NOT NULL)))),
    CONSTRAINT "tournaments_qualification_losses_check" CHECK ((("qualification_losses" >= 1) AND ("qualification_losses" <= 3))),
    CONSTRAINT "tournaments_qualification_no_consolation" CHECK (((("format")::"text" <> 'qualification_knockout'::"text") OR (NOT "consolation"))),
    CONSTRAINT "tournaments_qualification_options" CHECK (((("format")::"text" = 'qualification_knockout'::"text") = (("qualification_wins" IS NOT NULL) AND ("qualification_losses" IS NOT NULL) AND ("qualification_pairing" IS NOT NULL) AND ("qualification_next_stage" IS NOT NULL)))),
    CONSTRAINT "tournaments_qualification_wins_check" CHECK ((("qualification_wins" >= 1) AND ("qualification_wins" <= 3))),
    CONSTRAINT "tournaments_qualifiers_per_pool_check" CHECK ((("qualifiers_per_pool" >= 1) AND ("qualifiers_per_pool" <= 8)))
);


ALTER TABLE "public"."tournaments" OWNER TO "postgres";


ALTER TABLE ONLY "public"."allowed_email_domains"
    ADD CONSTRAINT "allowed_email_domains_pkey" PRIMARY KEY ("domain");



ALTER TABLE ONLY "public"."allowed_emails"
    ADD CONSTRAINT "allowed_emails_pkey" PRIMARY KEY ("email");



ALTER TABLE ONLY "public"."announcements"
    ADD CONSTRAINT "announcements_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."app_settings"
    ADD CONSTRAINT "app_settings_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."dart_game_players"
    ADD CONSTRAINT "dart_game_players_game_id_turn_order_key" UNIQUE ("game_id", "turn_order");



ALTER TABLE ONLY "public"."dart_game_players"
    ADD CONSTRAINT "dart_game_players_pkey" PRIMARY KEY ("game_id", "player_id");



ALTER TABLE ONLY "public"."dart_games"
    ADD CONSTRAINT "dart_games_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."elo_dirty"
    ADD CONSTRAINT "elo_dirty_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."elo_history"
    ADD CONSTRAINT "elo_history_pkey" PRIMARY KEY ("discipline", "player_id", "seq");



ALTER TABLE ONLY "public"."elo_state"
    ADD CONSTRAINT "elo_state_pkey" PRIMARY KEY ("discipline");



ALTER TABLE ONLY "public"."locations"
    ADD CONSTRAINT "locations_name_key" UNIQUE ("name");



ALTER TABLE ONLY "public"."locations"
    ADD CONSTRAINT "locations_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."match_group_links"
    ADD CONSTRAINT "match_group_links_pkey" PRIMARY KEY ("group_id", "rank");



ALTER TABLE ONLY "public"."match_group_players"
    ADD CONSTRAINT "match_group_players_pkey" PRIMARY KEY ("group_id", "player_id");



ALTER TABLE ONLY "public"."match_groups"
    ADD CONSTRAINT "match_groups_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."match_groups"
    ADD CONSTRAINT "match_groups_tournament_id_label_key" UNIQUE ("tournament_id", "label");



ALTER TABLE ONLY "public"."match_sets"
    ADD CONSTRAINT "match_sets_pkey" PRIMARY KEY ("match_id", "set_number");



ALTER TABLE ONLY "public"."matches"
    ADD CONSTRAINT "matches_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."matches"
    ADD CONSTRAINT "matches_tournament_id_plan_key_key" UNIQUE ("tournament_id", "plan_key");



ALTER TABLE ONLY "public"."notifications"
    ADD CONSTRAINT "notifications_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."notifications"
    ADD CONSTRAINT "notifications_recipient_id_announcement_id_key" UNIQUE ("recipient_id", "announcement_id");



ALTER TABLE ONLY "public"."players"
    ADD CONSTRAINT "players_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."players"
    ADD CONSTRAINT "players_profile_id_key" UNIQUE ("profile_id");



ALTER TABLE ONLY "public"."pool_tiebreaks"
    ADD CONSTRAINT "pool_tiebreaks_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."pool_tiebreaks"
    ADD CONSTRAINT "pool_tiebreaks_pool_id_player_ids_key" UNIQUE ("pool_id", "player_ids");



ALTER TABLE ONLY "public"."pools"
    ADD CONSTRAINT "pools_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."pools"
    ADD CONSTRAINT "pools_tournament_id_label_key" UNIQUE ("tournament_id", "label");



ALTER TABLE ONLY "public"."profiles"
    ADD CONSTRAINT "profiles_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."ranked_matches"
    ADD CONSTRAINT "ranked_matches_dart_game_id_key" UNIQUE ("dart_game_id");



ALTER TABLE ONLY "public"."ranked_matches"
    ADD CONSTRAINT "ranked_matches_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."spectator_access"
    ADD CONSTRAINT "spectator_access_pkey" PRIMARY KEY ("user_id");



ALTER TABLE ONLY "public"."spectator_code_attempts"
    ADD CONSTRAINT "spectator_code_attempts_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."tournament_entries"
    ADD CONSTRAINT "tournament_entries_pkey" PRIMARY KEY ("tournament_id", "player_id");



ALTER TABLE ONLY "public"."tournament_rounds"
    ADD CONSTRAINT "tournament_rounds_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."tournament_rounds"
    ADD CONSTRAINT "tournament_rounds_tournament_id_bracket_round_number_key" UNIQUE ("tournament_id", "bracket", "round_number");



ALTER TABLE ONLY "public"."tournament_rounds"
    ADD CONSTRAINT "tournament_rounds_tournament_id_plan_key_key" UNIQUE ("tournament_id", "plan_key");



ALTER TABLE ONLY "public"."tournaments"
    ADD CONSTRAINT "tournaments_pkey" PRIMARY KEY ("id");



CREATE INDEX "announcements_published_idx" ON "public"."announcements" USING "btree" ("published_at" DESC);



CREATE INDEX "dart_game_players_player_idx" ON "public"."dart_game_players" USING "btree" ("player_id");



CREATE INDEX "dart_games_group_idx" ON "public"."dart_games" USING "btree" ("group_id") WHERE ("group_id" IS NOT NULL);



CREATE UNIQUE INDEX "dart_games_match_leg_key" ON "public"."dart_games" USING "btree" ("match_id", "leg_number") WHERE ("match_id" IS NOT NULL);



CREATE INDEX "dart_games_tiebreak_idx" ON "public"."dart_games" USING "btree" ("tiebreak_id") WHERE ("tiebreak_id" IS NOT NULL);



CREATE INDEX "elo_history_match_idx" ON "public"."elo_history" USING "btree" ("match_id");



CREATE INDEX "match_group_players_player_idx" ON "public"."match_group_players" USING "btree" ("player_id");



CREATE INDEX "matches_away_idx" ON "public"."matches" USING "btree" ("away_player_id");



CREATE INDEX "matches_home_idx" ON "public"."matches" USING "btree" ("home_player_id");



CREATE INDEX "matches_round_idx" ON "public"."matches" USING "btree" ("round_id", "position");



CREATE INDEX "matches_tournament_idx" ON "public"."matches" USING "btree" ("tournament_id");



CREATE INDEX "notifications_ranked_idx" ON "public"."notifications" USING "btree" ("ranked_match_id") WHERE ("ranked_match_id" IS NOT NULL);



CREATE INDEX "notifications_recipient_idx" ON "public"."notifications" USING "btree" ("recipient_id", "read_at");



CREATE INDEX "ranked_matches_away_idx" ON "public"."ranked_matches" USING "btree" ("away_player_id");



CREATE INDEX "ranked_matches_home_idx" ON "public"."ranked_matches" USING "btree" ("home_player_id");



CREATE INDEX "ranked_matches_played_idx" ON "public"."ranked_matches" USING "btree" ("discipline", "played_at");



CREATE INDEX "spectator_code_attempts_user_idx" ON "public"."spectator_code_attempts" USING "btree" ("user_id", "attempted_at" DESC);



CREATE INDEX "tournament_entries_player_idx" ON "public"."tournament_entries" USING "btree" ("player_id");



CREATE OR REPLACE TRIGGER "announcements_notify" AFTER INSERT OR UPDATE OF "notify" ON "public"."announcements" FOR EACH ROW EXECUTE FUNCTION "public"."announcements_notify"();



CREATE OR REPLACE TRIGGER "announcements_set_author" BEFORE INSERT ON "public"."announcements" FOR EACH ROW EXECUTE FUNCTION "public"."announcements_set_author"();



CREATE OR REPLACE TRIGGER "announcements_touch_updated_at" BEFORE UPDATE ON "public"."announcements" FOR EACH ROW EXECUTE FUNCTION "public"."touch_updated_at"();



CREATE OR REPLACE TRIGGER "match_group_players_detach_dart_games" AFTER UPDATE OF "rank" ON "public"."match_group_players" FOR EACH ROW EXECUTE FUNCTION "public"."match_group_players_detach_dart_games"();



CREATE OR REPLACE TRIGGER "matches_clear_legs" BEFORE INSERT OR UPDATE ON "public"."matches" FOR EACH ROW EXECUTE FUNCTION "public"."matches_clear_legs"();



CREATE OR REPLACE TRIGGER "matches_detach_dart_games" AFTER UPDATE ON "public"."matches" FOR EACH ROW EXECUTE FUNCTION "public"."matches_detach_dart_games"();



CREATE OR REPLACE TRIGGER "matches_elo_dirty" AFTER DELETE OR UPDATE OF "status", "winner_player_id", "home_player_id", "away_player_id", "result_first_at" ON "public"."matches" FOR EACH STATEMENT EXECUTE FUNCTION "public"."elo_mark_dirty"();



CREATE OR REPLACE TRIGGER "matches_qualification_progress" AFTER UPDATE OF "status", "winner_player_id" ON "public"."matches" FOR EACH ROW WHEN ((("old"."status" IS DISTINCT FROM "new"."status") OR ("old"."winner_player_id" IS DISTINCT FROM "new"."winner_player_id"))) EXECUTE FUNCTION "public"."qualification_after_match_update"();



CREATE OR REPLACE TRIGGER "matches_touch_updated_at" BEFORE UPDATE ON "public"."matches" FOR EACH ROW EXECUTE FUNCTION "public"."touch_updated_at"();



CREATE OR REPLACE TRIGGER "players_elo_dirty" AFTER DELETE OR UPDATE OF "profile_id" ON "public"."players" FOR EACH STATEMENT EXECUTE FUNCTION "public"."elo_mark_dirty"();



CREATE OR REPLACE TRIGGER "players_sync_name" BEFORE INSERT OR UPDATE ON "public"."players" FOR EACH ROW EXECUTE FUNCTION "public"."players_sync_name"();



CREATE OR REPLACE TRIGGER "pool_tiebreaks_detach_dart_games" AFTER UPDATE ON "public"."pool_tiebreaks" FOR EACH ROW EXECUTE FUNCTION "public"."pool_tiebreaks_detach_dart_games"();



CREATE OR REPLACE TRIGGER "profiles_propagate_name" AFTER UPDATE OF "full_name" ON "public"."profiles" FOR EACH ROW EXECUTE FUNCTION "public"."profiles_propagate_name"();



CREATE OR REPLACE TRIGGER "profiles_touch_updated_at" BEFORE UPDATE ON "public"."profiles" FOR EACH ROW EXECUTE FUNCTION "public"."touch_updated_at"();



CREATE OR REPLACE TRIGGER "profiles_unique_name" BEFORE INSERT OR UPDATE OF "full_name", "status" ON "public"."profiles" FOR EACH ROW EXECUTE FUNCTION "public"."profiles_unique_name"();



CREATE OR REPLACE TRIGGER "ranked_matches_elo_dirty" AFTER INSERT OR DELETE OR UPDATE ON "public"."ranked_matches" FOR EACH STATEMENT EXECUTE FUNCTION "public"."elo_mark_dirty"();



CREATE OR REPLACE TRIGGER "ranked_matches_touch_updated_at" BEFORE UPDATE ON "public"."ranked_matches" FOR EACH ROW EXECUTE FUNCTION "public"."touch_updated_at"();



CREATE OR REPLACE TRIGGER "tournament_rounds_default_double_out" BEFORE INSERT ON "public"."tournament_rounds" FOR EACH ROW EXECUTE FUNCTION "public"."tournament_rounds_default_double_out"();



CREATE OR REPLACE TRIGGER "tournament_rounds_guard_format" BEFORE UPDATE ON "public"."tournament_rounds" FOR EACH ROW EXECUTE FUNCTION "public"."tournament_rounds_guard_format"();



CREATE OR REPLACE TRIGGER "tournaments_guard_config" BEFORE UPDATE ON "public"."tournaments" FOR EACH ROW EXECUTE FUNCTION "public"."tournaments_guard_config"();



ALTER TABLE ONLY "public"."announcements"
    ADD CONSTRAINT "announcements_created_by_fkey" FOREIGN KEY ("created_by") REFERENCES "public"."profiles"("id") ON DELETE SET NULL;



ALTER TABLE ONLY "public"."dart_game_players"
    ADD CONSTRAINT "dart_game_players_game_id_fkey" FOREIGN KEY ("game_id") REFERENCES "public"."dart_games"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."dart_game_players"
    ADD CONSTRAINT "dart_game_players_player_id_fkey" FOREIGN KEY ("player_id") REFERENCES "public"."players"("id") ON DELETE RESTRICT;



ALTER TABLE ONLY "public"."dart_games"
    ADD CONSTRAINT "dart_games_created_by_fkey" FOREIGN KEY ("created_by") REFERENCES "public"."profiles"("id");



ALTER TABLE ONLY "public"."dart_games"
    ADD CONSTRAINT "dart_games_group_id_fkey" FOREIGN KEY ("group_id") REFERENCES "public"."match_groups"("id") ON DELETE SET NULL;



ALTER TABLE ONLY "public"."dart_games"
    ADD CONSTRAINT "dart_games_match_id_fkey" FOREIGN KEY ("match_id") REFERENCES "public"."matches"("id") ON DELETE SET NULL;



ALTER TABLE ONLY "public"."dart_games"
    ADD CONSTRAINT "dart_games_tiebreak_id_fkey" FOREIGN KEY ("tiebreak_id") REFERENCES "public"."pool_tiebreaks"("id") ON DELETE SET NULL;



ALTER TABLE ONLY "public"."match_group_links"
    ADD CONSTRAINT "match_group_links_group_id_fkey" FOREIGN KEY ("group_id") REFERENCES "public"."match_groups"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."match_group_links"
    ADD CONSTRAINT "match_group_links_next_match_id_fkey" FOREIGN KEY ("next_match_id") REFERENCES "public"."matches"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."match_group_players"
    ADD CONSTRAINT "match_group_players_group_id_fkey" FOREIGN KEY ("group_id") REFERENCES "public"."match_groups"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."match_group_players"
    ADD CONSTRAINT "match_group_players_player_id_fkey" FOREIGN KEY ("player_id") REFERENCES "public"."players"("id");



ALTER TABLE ONLY "public"."match_groups"
    ADD CONSTRAINT "match_groups_location_id_fkey" FOREIGN KEY ("location_id") REFERENCES "public"."locations"("id") ON DELETE SET NULL;



ALTER TABLE ONLY "public"."match_groups"
    ADD CONSTRAINT "match_groups_result_by_fkey" FOREIGN KEY ("result_by") REFERENCES "public"."profiles"("id") ON DELETE SET NULL;



ALTER TABLE ONLY "public"."match_groups"
    ADD CONSTRAINT "match_groups_round_id_fkey" FOREIGN KEY ("round_id") REFERENCES "public"."tournament_rounds"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."match_groups"
    ADD CONSTRAINT "match_groups_schedule_by_fkey" FOREIGN KEY ("schedule_by") REFERENCES "public"."profiles"("id") ON DELETE SET NULL;



ALTER TABLE ONLY "public"."match_groups"
    ADD CONSTRAINT "match_groups_tournament_id_fkey" FOREIGN KEY ("tournament_id") REFERENCES "public"."tournaments"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."match_sets"
    ADD CONSTRAINT "match_sets_match_id_fkey" FOREIGN KEY ("match_id") REFERENCES "public"."matches"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."matches"
    ADD CONSTRAINT "matches_away_player_id_fkey" FOREIGN KEY ("away_player_id") REFERENCES "public"."players"("id");



ALTER TABLE ONLY "public"."matches"
    ADD CONSTRAINT "matches_forfeit_player_id_fkey" FOREIGN KEY ("forfeit_player_id") REFERENCES "public"."players"("id");



ALTER TABLE ONLY "public"."matches"
    ADD CONSTRAINT "matches_home_player_id_fkey" FOREIGN KEY ("home_player_id") REFERENCES "public"."players"("id");



ALTER TABLE ONLY "public"."matches"
    ADD CONSTRAINT "matches_location_id_fkey" FOREIGN KEY ("location_id") REFERENCES "public"."locations"("id") ON DELETE SET NULL;



ALTER TABLE ONLY "public"."matches"
    ADD CONSTRAINT "matches_loser_next_match_id_fkey" FOREIGN KEY ("loser_next_match_id") REFERENCES "public"."matches"("id") ON DELETE SET NULL;



ALTER TABLE ONLY "public"."matches"
    ADD CONSTRAINT "matches_next_match_id_fkey" FOREIGN KEY ("next_match_id") REFERENCES "public"."matches"("id") ON DELETE SET NULL;



ALTER TABLE ONLY "public"."matches"
    ADD CONSTRAINT "matches_pool_id_fkey" FOREIGN KEY ("pool_id") REFERENCES "public"."pools"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."matches"
    ADD CONSTRAINT "matches_result_by_fkey" FOREIGN KEY ("result_by") REFERENCES "public"."profiles"("id") ON DELETE SET NULL;



ALTER TABLE ONLY "public"."matches"
    ADD CONSTRAINT "matches_round_id_fkey" FOREIGN KEY ("round_id") REFERENCES "public"."tournament_rounds"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."matches"
    ADD CONSTRAINT "matches_schedule_by_fkey" FOREIGN KEY ("schedule_by") REFERENCES "public"."profiles"("id") ON DELETE SET NULL;



ALTER TABLE ONLY "public"."matches"
    ADD CONSTRAINT "matches_tournament_id_fkey" FOREIGN KEY ("tournament_id") REFERENCES "public"."tournaments"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."matches"
    ADD CONSTRAINT "matches_winner_player_id_fkey" FOREIGN KEY ("winner_player_id") REFERENCES "public"."players"("id");



ALTER TABLE ONLY "public"."notifications"
    ADD CONSTRAINT "notifications_actor_id_fkey" FOREIGN KEY ("actor_id") REFERENCES "public"."profiles"("id") ON DELETE SET NULL;



ALTER TABLE ONLY "public"."notifications"
    ADD CONSTRAINT "notifications_announcement_id_fkey" FOREIGN KEY ("announcement_id") REFERENCES "public"."announcements"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."notifications"
    ADD CONSTRAINT "notifications_ranked_match_id_fkey" FOREIGN KEY ("ranked_match_id") REFERENCES "public"."ranked_matches"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."notifications"
    ADD CONSTRAINT "notifications_recipient_id_fkey" FOREIGN KEY ("recipient_id") REFERENCES "public"."profiles"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."players"
    ADD CONSTRAINT "players_profile_id_fkey" FOREIGN KEY ("profile_id") REFERENCES "public"."profiles"("id") ON DELETE SET NULL;



ALTER TABLE ONLY "public"."pool_tiebreaks"
    ADD CONSTRAINT "pool_tiebreaks_pool_id_fkey" FOREIGN KEY ("pool_id") REFERENCES "public"."pools"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."pool_tiebreaks"
    ADD CONSTRAINT "pool_tiebreaks_result_by_fkey" FOREIGN KEY ("result_by") REFERENCES "public"."profiles"("id") ON DELETE SET NULL;



ALTER TABLE ONLY "public"."pools"
    ADD CONSTRAINT "pools_tournament_id_fkey" FOREIGN KEY ("tournament_id") REFERENCES "public"."tournaments"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."profiles"
    ADD CONSTRAINT "profiles_id_fkey" FOREIGN KEY ("id") REFERENCES "auth"."users"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."ranked_matches"
    ADD CONSTRAINT "ranked_matches_away_player_id_fkey" FOREIGN KEY ("away_player_id") REFERENCES "public"."players"("id");



ALTER TABLE ONLY "public"."ranked_matches"
    ADD CONSTRAINT "ranked_matches_created_by_fkey" FOREIGN KEY ("created_by") REFERENCES "public"."profiles"("id");



ALTER TABLE ONLY "public"."ranked_matches"
    ADD CONSTRAINT "ranked_matches_dart_game_id_fkey" FOREIGN KEY ("dart_game_id") REFERENCES "public"."dart_games"("id") ON DELETE SET NULL;



ALTER TABLE ONLY "public"."ranked_matches"
    ADD CONSTRAINT "ranked_matches_home_player_id_fkey" FOREIGN KEY ("home_player_id") REFERENCES "public"."players"("id");



ALTER TABLE ONLY "public"."ranked_matches"
    ADD CONSTRAINT "ranked_matches_winner_player_id_fkey" FOREIGN KEY ("winner_player_id") REFERENCES "public"."players"("id");



ALTER TABLE ONLY "public"."spectator_access"
    ADD CONSTRAINT "spectator_access_user_id_fkey" FOREIGN KEY ("user_id") REFERENCES "auth"."users"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."spectator_code_attempts"
    ADD CONSTRAINT "spectator_code_attempts_user_id_fkey" FOREIGN KEY ("user_id") REFERENCES "auth"."users"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."tournament_entries"
    ADD CONSTRAINT "tournament_entries_player_id_fkey" FOREIGN KEY ("player_id") REFERENCES "public"."players"("id") ON DELETE RESTRICT;



ALTER TABLE ONLY "public"."tournament_entries"
    ADD CONSTRAINT "tournament_entries_pool_fk" FOREIGN KEY ("pool_id") REFERENCES "public"."pools"("id") ON DELETE SET NULL;



ALTER TABLE ONLY "public"."tournament_entries"
    ADD CONSTRAINT "tournament_entries_tournament_id_fkey" FOREIGN KEY ("tournament_id") REFERENCES "public"."tournaments"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."tournament_rounds"
    ADD CONSTRAINT "tournament_rounds_tournament_id_fkey" FOREIGN KEY ("tournament_id") REFERENCES "public"."tournaments"("id") ON DELETE CASCADE;



ALTER TABLE "public"."allowed_email_domains" ENABLE ROW LEVEL SECURITY;


CREATE POLICY "allowed_email_domains_admin" ON "public"."allowed_email_domains" TO "authenticated" USING ("public"."is_admin"()) WITH CHECK ("public"."is_admin"());



ALTER TABLE "public"."allowed_emails" ENABLE ROW LEVEL SECURITY;


CREATE POLICY "allowed_emails_admin" ON "public"."allowed_emails" TO "authenticated" USING ("public"."is_admin"()) WITH CHECK ("public"."is_admin"());



ALTER TABLE "public"."announcements" ENABLE ROW LEVEL SECURITY;


CREATE POLICY "announcements_admin_delete" ON "public"."announcements" FOR DELETE TO "authenticated" USING ("public"."is_admin"());



CREATE POLICY "announcements_admin_insert" ON "public"."announcements" FOR INSERT TO "authenticated" WITH CHECK ("public"."is_admin"());



CREATE POLICY "announcements_admin_update" ON "public"."announcements" FOR UPDATE TO "authenticated" USING ("public"."is_admin"()) WITH CHECK ("public"."is_admin"());



CREATE POLICY "announcements_select" ON "public"."announcements" FOR SELECT TO "authenticated" USING (("public"."is_admin"() OR ("public"."can_view_site"() AND ("published_at" <= "now"()) AND (("expires_at" IS NULL) OR ("expires_at" > "now"())))));



ALTER TABLE "public"."app_settings" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."dart_game_players" ENABLE ROW LEVEL SECURITY;


CREATE POLICY "dart_game_players_select" ON "public"."dart_game_players" FOR SELECT TO "authenticated" USING ("public"."is_active_player"());



ALTER TABLE "public"."dart_games" ENABLE ROW LEVEL SECURITY;


CREATE POLICY "dart_games_admin_delete" ON "public"."dart_games" FOR DELETE TO "authenticated" USING ("public"."is_admin"());



CREATE POLICY "dart_games_select" ON "public"."dart_games" FOR SELECT TO "authenticated" USING ("public"."is_active_player"());



ALTER TABLE "public"."elo_dirty" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."elo_history" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."elo_state" ENABLE ROW LEVEL SECURITY;


CREATE POLICY "entries_admin_delete" ON "public"."tournament_entries" FOR DELETE TO "authenticated" USING (("public"."is_admin"() AND "public"."is_draft_tournament"("tournament_id")));



CREATE POLICY "entries_admin_insert" ON "public"."tournament_entries" FOR INSERT TO "authenticated" WITH CHECK (("public"."is_admin"() AND "public"."is_draft_tournament"("tournament_id")));



CREATE POLICY "entries_select" ON "public"."tournament_entries" FOR SELECT TO "authenticated" USING ("public"."can_view_tournament"("tournament_id"));



ALTER TABLE "public"."locations" ENABLE ROW LEVEL SECURITY;


CREATE POLICY "locations_admin_delete" ON "public"."locations" FOR DELETE TO "authenticated" USING ("public"."is_admin"());



CREATE POLICY "locations_admin_insert" ON "public"."locations" FOR INSERT TO "authenticated" WITH CHECK ("public"."is_admin"());



CREATE POLICY "locations_admin_update" ON "public"."locations" FOR UPDATE TO "authenticated" USING ("public"."is_admin"()) WITH CHECK ("public"."is_admin"());



CREATE POLICY "locations_select" ON "public"."locations" FOR SELECT TO "authenticated" USING ("public"."can_view_site"());



ALTER TABLE "public"."match_group_links" ENABLE ROW LEVEL SECURITY;


CREATE POLICY "match_group_links_select" ON "public"."match_group_links" FOR SELECT TO "authenticated" USING ((EXISTS ( SELECT 1
   FROM "public"."match_groups" "g"
  WHERE (("g"."id" = "match_group_links"."group_id") AND "public"."can_view_tournament"("g"."tournament_id")))));



ALTER TABLE "public"."match_group_players" ENABLE ROW LEVEL SECURITY;


CREATE POLICY "match_group_players_select" ON "public"."match_group_players" FOR SELECT TO "authenticated" USING ((EXISTS ( SELECT 1
   FROM "public"."match_groups" "g"
  WHERE (("g"."id" = "match_group_players"."group_id") AND "public"."can_view_tournament"("g"."tournament_id")))));



ALTER TABLE "public"."match_groups" ENABLE ROW LEVEL SECURITY;


CREATE POLICY "match_groups_select" ON "public"."match_groups" FOR SELECT TO "authenticated" USING ("public"."can_view_tournament"("tournament_id"));



ALTER TABLE "public"."match_sets" ENABLE ROW LEVEL SECURITY;


CREATE POLICY "match_sets_select" ON "public"."match_sets" FOR SELECT TO "authenticated" USING ((EXISTS ( SELECT 1
   FROM "public"."matches" "m"
  WHERE (("m"."id" = "match_sets"."match_id") AND "public"."can_view_tournament"("m"."tournament_id")))));



ALTER TABLE "public"."matches" ENABLE ROW LEVEL SECURITY;


CREATE POLICY "matches_select" ON "public"."matches" FOR SELECT TO "authenticated" USING ("public"."can_view_tournament"("tournament_id"));



ALTER TABLE "public"."notifications" ENABLE ROW LEVEL SECURITY;


CREATE POLICY "notifications_select_own" ON "public"."notifications" FOR SELECT TO "authenticated" USING ((("recipient_id" = "auth"."uid"()) AND "public"."is_active_player"() AND (("announcement_id" IS NULL) OR "public"."announcement_is_live"("announcement_id"))));



ALTER TABLE "public"."players" ENABLE ROW LEVEL SECURITY;


CREATE POLICY "players_admin_delete" ON "public"."players" FOR DELETE TO "authenticated" USING ("public"."is_admin"());



CREATE POLICY "players_admin_insert" ON "public"."players" FOR INSERT TO "authenticated" WITH CHECK ("public"."is_admin"());



CREATE POLICY "players_admin_update" ON "public"."players" FOR UPDATE TO "authenticated" USING ("public"."is_admin"()) WITH CHECK ("public"."is_admin"());



CREATE POLICY "players_select" ON "public"."players" FOR SELECT TO "authenticated" USING ("public"."can_view_player"("id"));



ALTER TABLE "public"."pool_tiebreaks" ENABLE ROW LEVEL SECURITY;


CREATE POLICY "pool_tiebreaks_select" ON "public"."pool_tiebreaks" FOR SELECT TO "authenticated" USING ((EXISTS ( SELECT 1
   FROM "public"."pools" "p"
  WHERE (("p"."id" = "pool_tiebreaks"."pool_id") AND "public"."can_view_tournament"("p"."tournament_id")))));



ALTER TABLE "public"."pools" ENABLE ROW LEVEL SECURITY;


CREATE POLICY "pools_select" ON "public"."pools" FOR SELECT TO "authenticated" USING ("public"."can_view_tournament"("tournament_id"));



ALTER TABLE "public"."profiles" ENABLE ROW LEVEL SECURITY;


CREATE POLICY "profiles_select" ON "public"."profiles" FOR SELECT TO "authenticated" USING ((("id" = "auth"."uid"()) OR "public"."is_active_player"()));



CREATE POLICY "profiles_update_self" ON "public"."profiles" FOR UPDATE TO "authenticated" USING ((("id" = "auth"."uid"()) AND "public"."is_active_player"())) WITH CHECK (("id" = "auth"."uid"()));



ALTER TABLE "public"."ranked_matches" ENABLE ROW LEVEL SECURITY;


CREATE POLICY "ranked_matches_select" ON "public"."ranked_matches" FOR SELECT TO "authenticated" USING ("public"."is_active_player"());



CREATE POLICY "rounds_admin_update" ON "public"."tournament_rounds" FOR UPDATE TO "authenticated" USING ("public"."is_admin"()) WITH CHECK ("public"."is_admin"());



CREATE POLICY "rounds_select" ON "public"."tournament_rounds" FOR SELECT TO "authenticated" USING ("public"."can_view_tournament"("tournament_id"));



ALTER TABLE "public"."spectator_access" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."spectator_code_attempts" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."tournament_entries" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."tournament_rounds" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."tournaments" ENABLE ROW LEVEL SECURITY;


CREATE POLICY "tournaments_admin_delete" ON "public"."tournaments" FOR DELETE TO "authenticated" USING ("public"."is_admin"());



CREATE POLICY "tournaments_admin_insert" ON "public"."tournaments" FOR INSERT TO "authenticated" WITH CHECK ("public"."is_admin"());



CREATE POLICY "tournaments_admin_update" ON "public"."tournaments" FOR UPDATE TO "authenticated" USING ("public"."is_admin"()) WITH CHECK ("public"."is_admin"());



CREATE POLICY "tournaments_select" ON "public"."tournaments" FOR SELECT TO "authenticated" USING ("public"."can_view_tournament"("id"));



GRANT USAGE ON SCHEMA "public" TO "postgres";
GRANT USAGE ON SCHEMA "public" TO "anon";
GRANT USAGE ON SCHEMA "public" TO "authenticated";
GRANT USAGE ON SCHEMA "public" TO "service_role";



REVOKE ALL ON FUNCTION "public"."account_name_key"("p_name" "text") FROM PUBLIC;



GRANT ALL ON FUNCTION "public"."admin_cancel_match"("p_match_id" "uuid") TO "authenticated";



GRANT ALL ON FUNCTION "public"."admin_delete_account"("p_user_id" "uuid") TO "authenticated";



GRANT ALL ON FUNCTION "public"."admin_disabled_players_with_pending_matches"() TO "authenticated";



GRANT ALL ON FUNCTION "public"."admin_forfeit_player"("p_tournament_id" "uuid", "p_player_id" "uuid") TO "authenticated";



GRANT ALL ON FUNCTION "public"."admin_generate_final_phase"("p_tournament_id" "uuid", "p_plan" "jsonb") TO "authenticated";



GRANT ALL ON FUNCTION "public"."admin_generate_qualification_final"("p_tournament_id" "uuid", "p_plan" "jsonb") TO "authenticated";



GRANT ALL ON FUNCTION "public"."admin_launch_tournament"("p_tournament_id" "uuid", "p_plan" "jsonb") TO "authenticated";



GRANT ALL ON FUNCTION "public"."admin_link_player_to_account"("p_player_id" "uuid", "p_profile_id" "uuid") TO "authenticated";



REVOKE ALL ON FUNCTION "public"."admin_list_accounts"() FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."admin_list_accounts"() TO "authenticated";



GRANT ALL ON FUNCTION "public"."admin_list_name_only_players"() TO "authenticated";



GRANT ALL ON FUNCTION "public"."admin_qualification_next_round"("p_tournament_id" "uuid") TO "authenticated";



REVOKE ALL ON FUNCTION "public"."admin_rename_account"("p_user_id" "uuid", "p_full_name" "text") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."admin_rename_account"("p_user_id" "uuid", "p_full_name" "text") TO "authenticated";



GRANT ALL ON FUNCTION "public"."admin_reopen_match"("p_match_id" "uuid") TO "authenticated";



GRANT ALL ON FUNCTION "public"."admin_replace_player"("p_tournament_id" "uuid", "p_old_player_id" "uuid", "p_new_player_id" "uuid") TO "authenticated";



GRANT ALL ON FUNCTION "public"."admin_reset_final_phase"("p_tournament_id" "uuid") TO "authenticated";



GRANT ALL ON FUNCTION "public"."admin_reset_tournament"("p_tournament_id" "uuid") TO "authenticated";



REVOKE ALL ON FUNCTION "public"."admin_set_account_status"("p_user_id" "uuid", "p_status" "public"."account_status") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."admin_set_account_status"("p_user_id" "uuid", "p_status" "public"."account_status") TO "authenticated";



REVOKE ALL ON FUNCTION "public"."admin_set_spectator_code"("p_code" "text") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."admin_set_spectator_code"("p_code" "text") TO "authenticated";



GRANT ALL ON FUNCTION "public"."admin_set_tournament_status"("p_tournament_id" "uuid", "p_status" "public"."tournament_status") TO "authenticated";



GRANT ALL ON FUNCTION "public"."admin_set_walkover"("p_match_id" "uuid", "p_forfeit_player_id" "uuid") TO "authenticated";



REVOKE ALL ON FUNCTION "public"."admin_spectator_code_status"() FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."admin_spectator_code_status"() TO "authenticated";



GRANT ALL ON FUNCTION "public"."admin_swap_home_away"("p_match_id" "uuid") TO "authenticated";



GRANT ALL ON FUNCTION "public"."admin_swap_qualification_bye"("p_match_id" "uuid", "p_player_id" "uuid") TO "authenticated";



GRANT ALL ON FUNCTION "public"."announcement_is_live"("p_announcement_id" "uuid") TO "authenticated";



GRANT ALL ON FUNCTION "public"."can_view_player"("p_player_id" "uuid") TO "authenticated";



REVOKE ALL ON FUNCTION "public"."can_view_site"() FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."can_view_site"() TO "authenticated";



GRANT ALL ON FUNCTION "public"."can_view_tournament"("p_tournament_id" "uuid") TO "authenticated";



GRANT REFERENCES,TRIGGER,TRUNCATE,MAINTAIN ON TABLE "public"."matches" TO "service_role";
GRANT SELECT ON TABLE "public"."matches" TO "authenticated";



GRANT REFERENCES,TRIGGER,TRUNCATE,MAINTAIN ON TABLE "public"."match_groups" TO "service_role";
GRANT SELECT ON TABLE "public"."match_groups" TO "authenticated";



REVOKE ALL ON FUNCTION "public"."check_group_rights"("p_group_id" "uuid") FROM PUBLIC;



GRANT REFERENCES,TRIGGER,TRUNCATE,MAINTAIN ON TABLE "public"."ranked_matches" TO "service_role";
GRANT SELECT ON TABLE "public"."ranked_matches" TO "authenticated";



REVOKE ALL ON FUNCTION "public"."check_ranked_rights"("p_id" "uuid") FROM PUBLIC;



REVOKE ALL ON FUNCTION "public"."check_user_email_change"() FROM PUBLIC;



REVOKE ALL ON FUNCTION "public"."clear_group_result"("p_group_id" "uuid") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."clear_group_result"("p_group_id" "uuid") TO "authenticated";



GRANT ALL ON FUNCTION "public"."clear_match_result"("p_match_id" "uuid") TO "authenticated";



REVOKE ALL ON FUNCTION "public"."clear_must_change_password"() FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."clear_must_change_password"() TO "authenticated";



REVOKE ALL ON FUNCTION "public"."correct_ranked_match"("p_id" "uuid", "p_score" "jsonb") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."correct_ranked_match"("p_id" "uuid", "p_score" "jsonb") TO "authenticated";



REVOKE ALL ON FUNCTION "public"."dart_leg_participants"("p_players" "jsonb") FROM PUBLIC;



REVOKE ALL ON FUNCTION "public"."dart_list_people"() FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."dart_list_people"() TO "authenticated";



GRANT ALL ON FUNCTION "public"."delete_my_account"() TO "authenticated";



REVOKE ALL ON FUNCTION "public"."delete_ranked_match"("p_id" "uuid") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."delete_ranked_match"("p_id" "uuid") TO "authenticated";



REVOKE ALL ON FUNCTION "public"."elo_k"("p_games" integer) FROM PUBLIC;



REVOKE ALL ON FUNCTION "public"."elo_mark_dirty"() FROM PUBLIC;



REVOKE ALL ON FUNCTION "public"."elo_refresh"("p_discipline" "public"."discipline") FROM PUBLIC;



REVOKE ALL ON FUNCTION "public"."get_elo_history"("p_discipline" "public"."discipline", "p_player_id" "uuid") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."get_elo_history"("p_discipline" "public"."discipline", "p_player_id" "uuid") TO "authenticated";



REVOKE ALL ON FUNCTION "public"."group_apply_links"("p_group_id" "uuid", "p_place" boolean) FROM PUBLIC;



REVOKE ALL ON FUNCTION "public"."handle_new_user"() FROM PUBLIC;



REVOKE ALL ON FUNCTION "public"."is_active_player"() FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."is_active_player"() TO "authenticated";



REVOKE ALL ON FUNCTION "public"."is_admin"() FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."is_admin"() TO "authenticated";



REVOKE ALL ON FUNCTION "public"."is_allowed_match_time"("p_at" timestamp with time zone) FROM PUBLIC;



GRANT ALL ON FUNCTION "public"."is_draft_tournament"("p_tournament_id" "uuid") TO "authenticated";



REVOKE ALL ON FUNCTION "public"."is_email_allowed"("p_email" "text") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."is_email_allowed"("p_email" "text") TO "anon";
GRANT ALL ON FUNCTION "public"."is_email_allowed"("p_email" "text") TO "authenticated";



REVOKE ALL ON FUNCTION "public"."is_spectator"() FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."is_spectator"() TO "authenticated";



REVOKE ALL ON FUNCTION "public"."mark_notifications_read"("p_announcement_id" "uuid", "p_kind" "text", "p_notification_id" "uuid") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."mark_notifications_read"("p_announcement_id" "uuid", "p_kind" "text", "p_notification_id" "uuid") TO "authenticated";



REVOKE ALL ON FUNCTION "public"."match_is_frozen"("p_match" "public"."matches") FROM PUBLIC;



REVOKE ALL ON FUNCTION "public"."my_access"() FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."my_access"() TO "authenticated";



REVOKE ALL ON FUNCTION "public"."profiles_unique_name"() FROM PUBLIC;



REVOKE ALL ON FUNCTION "public"."qualification_create_match"("p_tournament_id" "uuid", "p_round_number" integer, "p_home" "uuid", "p_away" "uuid") FROM PUBLIC;



REVOKE ALL ON FUNCTION "public"."qualification_invalidate_after"("p_tournament_id" "uuid", "p_round_number" integer, "p_players" "uuid"[], "p_result_removed" boolean) FROM PUBLIC;



REVOKE ALL ON FUNCTION "public"."qualification_pair_bucket"("p_tournament_id" "uuid", "p_wins" integer, "p_losses" integer, "p_waiting" "uuid"[], "p_allow_bye" boolean) FROM PUBLIC;



REVOKE ALL ON FUNCTION "public"."qualification_progress"("p_tournament_id" "uuid", "p_force" boolean) FROM PUBLIC;



REVOKE ALL ON FUNCTION "public"."qualification_record_before"("p_tournament_id" "uuid", "p_player_id" "uuid", "p_round_number" integer) FROM PUBLIC;



REVOKE ALL ON FUNCTION "public"."qualification_records"("p_tournament_id" "uuid") FROM PUBLIC;



REVOKE ALL ON FUNCTION "public"."ranked_deltas"("p_ranked_match_id" "uuid") FROM PUBLIC;



REVOKE ALL ON FUNCTION "public"."ranked_notify"("p_ranked_match_id" "uuid") FROM PUBLIC;



REVOKE ALL ON FUNCTION "public"."ranked_player_for_profile"("p_profile_id" "uuid") FROM PUBLIC;



REVOKE ALL ON FUNCTION "public"."ranked_score"("p_discipline" "public"."discipline", "p_score" "jsonb") FROM PUBLIC;



REVOKE ALL ON FUNCTION "public"."record_dart_game"("p_game_id" "uuid", "p_start_score" smallint, "p_double_out" boolean, "p_status" "text", "p_started_at" timestamp with time zone, "p_participants" "jsonb") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."record_dart_game"("p_game_id" "uuid", "p_start_score" smallint, "p_double_out" boolean, "p_status" "text", "p_started_at" timestamp with time zone, "p_participants" "jsonb") TO "authenticated";



REVOKE ALL ON FUNCTION "public"."record_dart_group"("p_group_id" "uuid", "p_game_id" "uuid", "p_started_at" timestamp with time zone, "p_players" "jsonb") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."record_dart_group"("p_group_id" "uuid", "p_game_id" "uuid", "p_started_at" timestamp with time zone, "p_players" "jsonb") TO "authenticated";



REVOKE ALL ON FUNCTION "public"."record_dart_match"("p_match_id" "uuid", "p_legs" "jsonb") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."record_dart_match"("p_match_id" "uuid", "p_legs" "jsonb") TO "authenticated";



REVOKE ALL ON FUNCTION "public"."record_dart_tiebreak"("p_pool_id" "uuid", "p_game_id" "uuid", "p_started_at" timestamp with time zone, "p_players" "jsonb") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."record_dart_tiebreak"("p_pool_id" "uuid", "p_game_id" "uuid", "p_started_at" timestamp with time zone, "p_players" "jsonb") TO "authenticated";



REVOKE ALL ON FUNCTION "public"."record_ranked_dart_game"("p_game_id" "uuid", "p_started_at" timestamp with time zone, "p_players" "jsonb") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."record_ranked_dart_game"("p_game_id" "uuid", "p_started_at" timestamp with time zone, "p_players" "jsonb") TO "authenticated";



REVOKE ALL ON FUNCTION "public"."record_ranked_match"("p_id" "uuid", "p_discipline" "public"."discipline", "p_home_profile_id" "uuid", "p_away_profile_id" "uuid", "p_score" "jsonb") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."record_ranked_match"("p_id" "uuid", "p_discipline" "public"."discipline", "p_home_profile_id" "uuid", "p_away_profile_id" "uuid", "p_score" "jsonb") TO "authenticated";



REVOKE ALL ON FUNCTION "public"."redeem_spectator_code"("p_code" "text") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."redeem_spectator_code"("p_code" "text") TO "authenticated";



REVOKE ALL ON FUNCTION "public"."set_group_schedule"("p_group_id" "uuid", "p_scheduled_at" timestamp with time zone, "p_location_id" "uuid") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."set_group_schedule"("p_group_id" "uuid", "p_scheduled_at" timestamp with time zone, "p_location_id" "uuid") TO "authenticated";



GRANT ALL ON FUNCTION "public"."set_match_schedule"("p_match_id" "uuid", "p_scheduled_at" timestamp with time zone, "p_location_id" "uuid") TO "authenticated";



REVOKE ALL ON FUNCTION "public"."submit_group_result"("p_group_id" "uuid", "p_ranking" "uuid"[]) FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."submit_group_result"("p_group_id" "uuid", "p_ranking" "uuid"[]) TO "authenticated";



GRANT ALL ON FUNCTION "public"."submit_match_result"("p_match_id" "uuid", "p_winner_player_id" "uuid", "p_sets" "jsonb") TO "authenticated";



GRANT ALL ON FUNCTION "public"."submit_pool_tiebreak"("p_pool_id" "uuid", "p_ranking" "uuid"[]) TO "authenticated";



REVOKE ALL ON FUNCTION "public"."touch_updated_at"() FROM PUBLIC;



GRANT REFERENCES,TRIGGER,TRUNCATE,MAINTAIN ON TABLE "public"."allowed_email_domains" TO "service_role";
GRANT SELECT,INSERT,DELETE ON TABLE "public"."allowed_email_domains" TO "authenticated";



GRANT REFERENCES,TRIGGER,TRUNCATE,MAINTAIN ON TABLE "public"."allowed_emails" TO "service_role";
GRANT SELECT,INSERT,DELETE ON TABLE "public"."allowed_emails" TO "authenticated";



GRANT REFERENCES,TRIGGER,TRUNCATE,MAINTAIN ON TABLE "public"."announcements" TO "service_role";
GRANT SELECT,DELETE ON TABLE "public"."announcements" TO "authenticated";



GRANT INSERT("id") ON TABLE "public"."announcements" TO "authenticated";



GRANT INSERT("title"),UPDATE("title") ON TABLE "public"."announcements" TO "authenticated";



GRANT INSERT("body"),UPDATE("body") ON TABLE "public"."announcements" TO "authenticated";



GRANT INSERT("published_at"),UPDATE("published_at") ON TABLE "public"."announcements" TO "authenticated";



GRANT INSERT("expires_at"),UPDATE("expires_at") ON TABLE "public"."announcements" TO "authenticated";



GRANT INSERT("notify"),UPDATE("notify") ON TABLE "public"."announcements" TO "authenticated";



GRANT REFERENCES,TRIGGER,TRUNCATE,MAINTAIN ON TABLE "public"."app_settings" TO "service_role";



GRANT REFERENCES,TRIGGER,TRUNCATE,MAINTAIN ON TABLE "public"."dart_game_players" TO "service_role";
GRANT SELECT ON TABLE "public"."dart_game_players" TO "authenticated";



GRANT REFERENCES,TRIGGER,TRUNCATE,MAINTAIN ON TABLE "public"."dart_games" TO "service_role";
GRANT SELECT,DELETE ON TABLE "public"."dart_games" TO "authenticated";



GRANT REFERENCES,TRIGGER,TRUNCATE,MAINTAIN ON TABLE "public"."elo_dirty" TO "service_role";



GRANT REFERENCES,TRIGGER,TRUNCATE,MAINTAIN ON TABLE "public"."elo_history" TO "service_role";



GRANT REFERENCES,TRIGGER,TRUNCATE,MAINTAIN ON TABLE "public"."elo_state" TO "service_role";



GRANT REFERENCES,TRIGGER,TRUNCATE,MAINTAIN ON TABLE "public"."locations" TO "service_role";
GRANT SELECT,DELETE ON TABLE "public"."locations" TO "authenticated";



GRANT INSERT("name"),UPDATE("name") ON TABLE "public"."locations" TO "authenticated";



GRANT REFERENCES,TRIGGER,TRUNCATE,MAINTAIN ON TABLE "public"."match_group_links" TO "service_role";
GRANT SELECT ON TABLE "public"."match_group_links" TO "authenticated";



GRANT REFERENCES,TRIGGER,TRUNCATE,MAINTAIN ON TABLE "public"."match_group_players" TO "service_role";
GRANT SELECT ON TABLE "public"."match_group_players" TO "authenticated";



GRANT REFERENCES,TRIGGER,TRUNCATE,MAINTAIN ON TABLE "public"."match_sets" TO "service_role";
GRANT SELECT ON TABLE "public"."match_sets" TO "authenticated";



GRANT REFERENCES,TRIGGER,TRUNCATE,MAINTAIN ON TABLE "public"."notifications" TO "service_role";
GRANT SELECT ON TABLE "public"."notifications" TO "authenticated";



GRANT REFERENCES,TRIGGER,TRUNCATE,MAINTAIN ON TABLE "public"."players" TO "service_role";
GRANT SELECT,DELETE ON TABLE "public"."players" TO "authenticated";



GRANT INSERT("id") ON TABLE "public"."players" TO "authenticated";



GRANT INSERT("profile_id") ON TABLE "public"."players" TO "authenticated";



GRANT INSERT("full_name"),UPDATE("full_name") ON TABLE "public"."players" TO "authenticated";



GRANT REFERENCES,TRIGGER,TRUNCATE,MAINTAIN ON TABLE "public"."pool_tiebreaks" TO "service_role";
GRANT SELECT ON TABLE "public"."pool_tiebreaks" TO "authenticated";



GRANT REFERENCES,TRIGGER,TRUNCATE,MAINTAIN ON TABLE "public"."pools" TO "service_role";
GRANT SELECT ON TABLE "public"."pools" TO "authenticated";



GRANT REFERENCES,TRIGGER,TRUNCATE,MAINTAIN ON TABLE "public"."profiles" TO "service_role";
GRANT SELECT ON TABLE "public"."profiles" TO "authenticated";



GRANT UPDATE("full_name") ON TABLE "public"."profiles" TO "authenticated";



GRANT REFERENCES,TRIGGER,TRUNCATE,MAINTAIN ON TABLE "public"."spectator_access" TO "service_role";



GRANT REFERENCES,TRIGGER,TRUNCATE,MAINTAIN ON TABLE "public"."spectator_code_attempts" TO "service_role";



GRANT REFERENCES,TRIGGER,TRUNCATE,MAINTAIN ON TABLE "public"."tournament_entries" TO "service_role";
GRANT SELECT,DELETE ON TABLE "public"."tournament_entries" TO "authenticated";



GRANT INSERT("tournament_id") ON TABLE "public"."tournament_entries" TO "authenticated";



GRANT INSERT("player_id") ON TABLE "public"."tournament_entries" TO "authenticated";



GRANT REFERENCES,TRIGGER,TRUNCATE,MAINTAIN ON TABLE "public"."tournament_rounds" TO "service_role";
GRANT SELECT ON TABLE "public"."tournament_rounds" TO "authenticated";



GRANT UPDATE("sets_to_win") ON TABLE "public"."tournament_rounds" TO "authenticated";



GRANT UPDATE("dart_start") ON TABLE "public"."tournament_rounds" TO "authenticated";



GRANT UPDATE("dart_double_out") ON TABLE "public"."tournament_rounds" TO "authenticated";



GRANT REFERENCES,TRIGGER,TRUNCATE,MAINTAIN ON TABLE "public"."tournaments" TO "service_role";
GRANT SELECT,DELETE ON TABLE "public"."tournaments" TO "authenticated";



GRANT INSERT("id") ON TABLE "public"."tournaments" TO "authenticated";



GRANT INSERT("name"),UPDATE("name") ON TABLE "public"."tournaments" TO "authenticated";



GRANT INSERT("description"),UPDATE("description") ON TABLE "public"."tournaments" TO "authenticated";



GRANT INSERT("discipline"),UPDATE("discipline") ON TABLE "public"."tournaments" TO "authenticated";



GRANT INSERT("format"),UPDATE("format") ON TABLE "public"."tournaments" TO "authenticated";



GRANT INSERT("pool_count"),UPDATE("pool_count") ON TABLE "public"."tournaments" TO "authenticated";



GRANT INSERT("qualifiers_per_pool"),UPDATE("qualifiers_per_pool") ON TABLE "public"."tournaments" TO "authenticated";



GRANT INSERT("qualifier_placement"),UPDATE("qualifier_placement") ON TABLE "public"."tournaments" TO "authenticated";



GRANT INSERT("third_place"),UPDATE("third_place") ON TABLE "public"."tournaments" TO "authenticated";



GRANT INSERT("consolation"),UPDATE("consolation") ON TABLE "public"."tournaments" TO "authenticated";



GRANT INSERT("default_sets_to_win"),UPDATE("default_sets_to_win") ON TABLE "public"."tournaments" TO "authenticated";



GRANT INSERT("default_dart_start"),UPDATE("default_dart_start") ON TABLE "public"."tournaments" TO "authenticated";



GRANT INSERT("default_dart_double_out"),UPDATE("default_dart_double_out") ON TABLE "public"."tournaments" TO "authenticated";



GRANT INSERT("qualification_wins"),UPDATE("qualification_wins") ON TABLE "public"."tournaments" TO "authenticated";



GRANT INSERT("qualification_losses"),UPDATE("qualification_losses") ON TABLE "public"."tournaments" TO "authenticated";



GRANT INSERT("qualification_pairing"),UPDATE("qualification_pairing") ON TABLE "public"."tournaments" TO "authenticated";



GRANT INSERT("qualification_next_stage"),UPDATE("qualification_next_stage") ON TABLE "public"."tournaments" TO "authenticated";



GRANT INSERT("group_size"),UPDATE("group_size") ON TABLE "public"."tournaments" TO "authenticated";



GRANT INSERT("group_qualifiers"),UPDATE("group_qualifiers") ON TABLE "public"."tournaments" TO "authenticated";



ALTER DEFAULT PRIVILEGES FOR ROLE "postgres" IN SCHEMA "public" GRANT ALL ON SEQUENCES TO "postgres";






ALTER DEFAULT PRIVILEGES FOR ROLE "postgres" IN SCHEMA "public" GRANT ALL ON FUNCTIONS TO "postgres";






ALTER DEFAULT PRIVILEGES FOR ROLE "postgres" IN SCHEMA "public" GRANT ALL ON TABLES TO "postgres";
ALTER DEFAULT PRIVILEGES FOR ROLE "postgres" IN SCHEMA "public" GRANT REFERENCES,TRIGGER,TRUNCATE,MAINTAIN ON TABLES TO "anon";
ALTER DEFAULT PRIVILEGES FOR ROLE "postgres" IN SCHEMA "public" GRANT REFERENCES,TRIGGER,TRUNCATE,MAINTAIN ON TABLES TO "authenticated";
ALTER DEFAULT PRIVILEGES FOR ROLE "postgres" IN SCHEMA "public" GRANT REFERENCES,TRIGGER,TRUNCATE,MAINTAIN ON TABLES TO "service_role";







