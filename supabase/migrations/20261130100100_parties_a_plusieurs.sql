-- =====================================================================
-- Parties à plusieurs (format à qualification, étape « groups » ; décisions de Sim des 24 et 30/11/2026)
--
-- - Après la qualification, les qualifiés jouent des parties à 3 ou 4 (une manche, jouée jusqu'au
--   bout) ; les premiers de chaque partie vont au tableau final, à une place fixée d'avance
--   (match_group_links). Quelques qualifiés peuvent aller directement au tableau.
-- - Répartition, composition et tableau calculés par le site, enregistrés par l'admin avec la
--   phase finale (admin_generate_qualification_final, étendue).
-- - Classement complet saisi par un joueur de la partie ou l'admin (mêmes règles de correction que
--   les matchs : 5 minutes pour l'auteur, admin ensuite ; refusée si un match suivant est joué),
--   ou par le compteur de fléchettes (record_dart_group).
-- - Horaire et lieu comme pour un match (mêmes créneaux).
-- =====================================================================

-- ---------------------------------------------------------------------
-- Tables
-- ---------------------------------------------------------------------
create table public.match_groups (
  id uuid primary key default gen_random_uuid(),
  tournament_id uuid not null references public.tournaments (id) on delete cascade,
  round_id uuid not null references public.tournament_rounds (id) on delete cascade,
  label text not null,
  position smallint not null,
  qualifiers smallint not null check (qualifiers between 1 and 3),
  status text not null default 'pending' check (status in ('pending', 'played')),
  result_by uuid references public.profiles (id) on delete set null,
  result_by_admin boolean not null default false,
  result_first_at timestamptz,
  result_at timestamptz,
  scheduled_at timestamptz,
  location_id uuid references public.locations (id) on delete set null,
  schedule_by uuid references public.profiles (id) on delete set null,
  schedule_updated_at timestamptz,
  created_at timestamptz not null default now(),
  unique (tournament_id, label)
);
comment on table public.match_groups is 'Parties à plusieurs (3 ou 4 joueurs) entre la qualification et le tableau final.';

create table public.match_group_players (
  group_id uuid not null references public.match_groups (id) on delete cascade,
  player_id uuid not null references public.players (id),
  -- Place à l'arrivée (1 = premier), connue une fois le résultat saisi.
  rank smallint check (rank between 1 and 4),
  primary key (group_id, player_id)
);
create index match_group_players_player_idx on public.match_group_players (player_id);

-- Place au tableau final de chaque qualifié de la partie (1er → match X côté domicile, etc.).
create table public.match_group_links (
  group_id uuid not null references public.match_groups (id) on delete cascade,
  rank smallint not null check (rank between 1 and 3),
  next_match_id uuid not null references public.matches (id) on delete cascade,
  next_slot text not null check (next_slot in ('home', 'away')),
  primary key (group_id, rank)
);

alter table public.match_groups enable row level security;
alter table public.match_group_players enable row level security;
alter table public.match_group_links enable row level security;
create policy match_groups_select on public.match_groups
  for select to authenticated using (public.can_view_tournament(tournament_id));
create policy match_group_players_select on public.match_group_players
  for select to authenticated using (
    exists (select 1 from public.match_groups g where g.id = group_id and public.can_view_tournament(g.tournament_id))
  );
create policy match_group_links_select on public.match_group_links
  for select to authenticated using (
    exists (select 1 from public.match_groups g where g.id = group_id and public.can_view_tournament(g.tournament_id))
  );
revoke all on public.match_groups, public.match_group_players, public.match_group_links from anon, authenticated;
grant select on public.match_groups, public.match_group_players, public.match_group_links to authenticated;

-- Parties du compteur liées à une partie à plusieurs.
alter table public.dart_games
  add column group_id uuid references public.match_groups (id) on delete set null,
  drop constraint dart_games_single_link,
  add constraint dart_games_single_link check (num_nonnulls(match_id, tiebreak_id, group_id) <= 1);
create index dart_games_group_idx on public.dart_games (group_id) where group_id is not null;

-- ---------------------------------------------------------------------
-- Phase finale : les parties à plusieurs en font partie (elles figent la qualification).
-- ---------------------------------------------------------------------
create or replace function public.has_final_phase(p_tournament_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1 from public.tournament_rounds r
    where r.tournament_id = p_tournament_id
      and r.bracket::text in ('main', 'third_place', 'consolation', 'group_stage')
  );
$$;

create or replace function public.admin_reset_final_phase(p_tournament_id uuid)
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

-- Qualification : un changement de joueur (fusion nom seul → compte, remplacement) n'est pas un
-- changement de résultat ; seuls les vrais changements refont les matchs suivants.
create or replace function public.qualification_after_match_update()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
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

-- ---------------------------------------------------------------------
-- Phase finale après qualification (reprise) : tableau, et parties à plusieurs si l'étape est « groups ».
-- p_plan.groups : [{ key, label, position, qualifiers, playerIds, links: [{ rank, matchKey, slot }] }]
-- Les qualifiés directs sont placés dans le tableau (1er tour) ; chaque qualifié est soit dans
-- une partie, soit au tableau, une seule fois.
-- ---------------------------------------------------------------------
create or replace function public.admin_generate_qualification_final(p_tournament_id uuid, p_plan jsonb)
returns void
language plpgsql
volatile
security definer
set search_path = ''
as $$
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

-- ---------------------------------------------------------------------
-- Résultat d'une partie à plusieurs
-- ---------------------------------------------------------------------
-- Droits : joueur de la partie (compte actif) ou admin ; correction 5 minutes par l'auteur, admin ensuite.
create function public.check_group_rights(p_group_id uuid)
returns public.match_groups
language plpgsql
volatile
security definer
set search_path = ''
as $$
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

-- Place (ou retire) les qualifiés de la partie dans le tableau selon le classement enregistré.
create function public.group_apply_links(p_group_id uuid, p_place boolean)
returns void
language plpgsql
volatile
security definer
set search_path = ''
as $$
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

-- Classement complet (p_ranking : joueurs du premier au dernier).
create function public.submit_group_result(p_group_id uuid, p_ranking uuid[])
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
begin
  v_group := public.check_group_rights(p_group_id);
  select array_agg(player_id order by player_id) into v_players from public.match_group_players where group_id = p_group_id;
  select array_agg(x order by x) into v_sorted from unnest(p_ranking) x;
  if v_sorted is distinct from v_players or cardinality(p_ranking) <> cardinality(v_players) then
    raise exception 'INVALID_RANKING' using errcode = 'P0001';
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

-- Effacement (retour « à jouer »).
create function public.clear_group_result(p_group_id uuid)
returns void
language plpgsql
volatile
security definer
set search_path = ''
as $$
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

-- Résultat corrigé ou effacé à la main : les parties du compteur ne le reflètent plus.
create function public.match_group_players_detach_dart_games()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if new.rank is distinct from old.rank then
    update public.dart_games set group_id = null where group_id = new.group_id;
  end if;
  return null;
end;
$$;

create trigger match_group_players_detach_dart_games
  after update of rank on public.match_group_players
  for each row execute function public.match_group_players_detach_dart_games();

-- Partie jouée au compteur (jusqu'au bout) : classement reporté, partie liée.
create function public.record_dart_group(p_group_id uuid, p_game_id uuid, p_started_at timestamptz, p_players jsonb)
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
begin
  if exists (select 1 from public.dart_games where id = p_game_id) then
    if exists (select 1 from public.dart_games where id = p_game_id and group_id = p_group_id and created_by = auth.uid()) then
      return;
    end if;
    raise exception 'GROUP_ALREADY_PLAYED' using errcode = 'P0001';
  end if;
  if jsonb_typeof(p_players) is distinct from 'array' or jsonb_array_length(p_players) < 3 then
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

  perform public.submit_group_result(p_group_id, v_ranking);

  select r.* into v_round
  from public.match_groups g join public.tournament_rounds r on r.id = g.round_id
  where g.id = p_group_id;
  perform public.record_dart_game(p_game_id, v_round.dart_start, v_round.dart_double_out, 'finished', p_started_at,
    public.dart_leg_participants(p_players));
  update public.dart_games set group_id = p_group_id where id = p_game_id;
end;
$$;

-- Horaire et lieu d'une partie (mêmes règles que set_match_schedule, créneaux compris).
create function public.set_group_schedule(p_group_id uuid, p_scheduled_at timestamptz, p_location_id uuid)
returns void
language plpgsql
volatile
security definer
set search_path = ''
as $$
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

-- ---------------------------------------------------------------------
-- Remplacement d'un joueur et fusion nom seul → compte : les parties suivent.
-- ---------------------------------------------------------------------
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
  update public.match_group_players gp set player_id = p_new_player_id
  from public.match_groups g
  where g.id = gp.group_id and g.tournament_id = p_tournament_id and g.status = 'pending'
    and gp.player_id = p_old_player_id;
end;
$$;

create or replace function public.admin_link_player_to_account(p_player_id uuid, p_profile_id uuid)
returns uuid
language plpgsql
volatile
security definer
set search_path = ''
as $$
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

-- ---------------------------------------------------------------------
-- Temps réel et droits
-- ---------------------------------------------------------------------
do $$
declare
  v_table text;
begin
  if not exists (select 1 from pg_publication where pubname = 'supabase_realtime') then
    raise notice 'Publication supabase_realtime absente : temps réel non activé.';
    return;
  end if;
  foreach v_table in array array['match_groups', 'match_group_players'] loop
    if not exists (
      select 1 from pg_publication_tables
      where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = v_table
    ) then
      execute format('alter publication supabase_realtime add table public.%I', v_table);
    end if;
  end loop;
end;
$$;

revoke all on function
  public.check_group_rights(uuid),
  public.group_apply_links(uuid, boolean),
  public.submit_group_result(uuid, uuid[]),
  public.clear_group_result(uuid),
  public.record_dart_group(uuid, uuid, timestamptz, jsonb),
  public.set_group_schedule(uuid, timestamptz, uuid)
from public, anon, authenticated;
grant execute on function
  public.submit_group_result(uuid, uuid[]),
  public.clear_group_result(uuid),
  public.record_dart_group(uuid, uuid, timestamptz, jsonb),
  public.set_group_schedule(uuid, timestamptz, uuid)
to authenticated;
