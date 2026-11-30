-- Tests des parties à plusieurs (format à qualification) : génération, saisie et correction du
-- classement, placement au tableau, compteur, horaire, droits.

\set ON_ERROR_STOP on
begin;

\set admin_id '''00000000-0000-0000-0000-00000000000a'''
\set alice_id '''00000000-0000-0000-0000-0000000000a1'''
\set t '''10000000-0000-0000-0000-0000000000e1'''
\set q1 '''30000000-0000-0000-0000-0000000000e1'''

-- ---------------------------------------------------------------- Mise en place (superutilisateur)
insert into auth.users (id, email, raw_user_meta_data, email_confirmed_at) values
  (:admin_id, 'sim@fft.fr', '{"full_name":"Sim Admin"}', now()),
  (:alice_id, 'alice@fft.fr', '{"full_name":"Alice Martin"}', now());
update public.profiles set role = 'admin' where id = :admin_id;
insert into public.players (id, profile_id, full_name) values ('20000000-0000-0000-0000-0000000000e1', :alice_id, '--');
insert into public.players (id, full_name)
select ('20000000-0000-0000-0000-0000000000' || lpad(to_hex(i), 2, '0'))::uuid, 'Joueur ' || i
from generate_series(2, 12) i where i <> 225;

create function pg_temp.p(i integer) returns uuid language sql as $$
  select case when i = 1 then '20000000-0000-0000-0000-0000000000e1'::uuid
              else ('20000000-0000-0000-0000-0000000000' || lpad(to_hex(i), 2, '0'))::uuid end;
$$;

-- 12 joueurs, 1 victoire / 1 défaite : un seul round, p1 à p6 qualifiés.
insert into public.tournaments (id, name, discipline, format, status, default_sets_to_win,
  qualification_wins, qualification_losses, qualification_pairing, qualification_next_stage, group_size, group_qualifiers)
values (:t, 'Fléchettes', 'darts', 'qualification_knockout', 'in_progress', 1, 1, 1, 'continuous', 'groups', 3, 2);
insert into public.tournament_entries (tournament_id, player_id) select :t, pg_temp.p(i) from generate_series(1, 12) i;
insert into public.tournament_rounds (id, tournament_id, bracket, round_number, name, sets_to_win, dart_start, plan_key)
values (:q1, :t, 'qualification', 1, 'Round 1', 1, 301, 'qualification-1');
insert into public.matches (tournament_id, round_id, position, plan_key, home_player_id, away_player_id, winner_player_id, status, home_legs, away_legs)
select :t, :q1, i, 'qualification-1-' || i, pg_temp.p(i), pg_temp.p(i + 6), pg_temp.p(i), 'played', 1, 0
from generate_series(1, 6) i;

-- Plan : parties A (p1, p2, p3) et B (p4, p5, p6) ; 1A et 2B en demi 1, 1B et 2A en demi 2.
create temp table plan as select format('{
  "pools": [],
  "rounds": [
    {"key": "main-1", "bracket": "main", "roundNumber": 1, "name": "Demi-finales"},
    {"key": "main-2", "bracket": "main", "roundNumber": 2, "name": "Finale"}],
  "matches": [
    {"key": "main-1-1", "roundKey": "main-1", "poolLabel": null, "position": 1, "home": null, "away": null,
     "status": "pending", "winner": null, "next": {"matchKey": "main-2-1", "slot": "home"}, "loserNext": null},
    {"key": "main-1-2", "roundKey": "main-1", "poolLabel": null, "position": 2, "home": null, "away": null,
     "status": "pending", "winner": null, "next": {"matchKey": "main-2-1", "slot": "away"}, "loserNext": null},
    {"key": "main-2-1", "roundKey": "main-2", "poolLabel": null, "position": 1, "home": null, "away": null,
     "status": "pending", "winner": null, "next": null, "loserNext": null}],
  "groups": [
    {"key": "group-1", "label": "A", "position": 1, "qualifiers": 2, "playerIds": [%s, %s, %s],
     "links": [{"rank": 1, "matchKey": "main-1-1", "slot": "home"}, {"rank": 2, "matchKey": "main-1-2", "slot": "away"}]},
    {"key": "group-2", "label": "B", "position": 2, "qualifiers": 2, "playerIds": [%s, %s, %s],
     "links": [{"rank": 1, "matchKey": "main-1-2", "slot": "home"}, {"rank": 2, "matchKey": "main-1-1", "slot": "away"}]}]
}', to_json(pg_temp.p(1)::text), to_json(pg_temp.p(2)::text), to_json(pg_temp.p(3)::text),
   to_json(pg_temp.p(4)::text), to_json(pg_temp.p(5)::text), to_json(pg_temp.p(6)::text))::jsonb as plan;
create function pg_temp.slot(k text, s text) returns uuid language sql as $$
  select case when s = 'home' then home_player_id else away_player_id end
  from public.matches where tournament_id = '10000000-0000-0000-0000-0000000000e1' and plan_key = k;
$$;
grant select on plan to authenticated;

set local role authenticated;
select set_config('request.jwt.claim.sub', :admin_id, true);

-- ---------------------------------------------------------------- Génération
select tests.expect_error(format($$select public.admin_generate_qualification_final(%L, %L)$$, :t,
  (select jsonb_set(plan, '{groups,0,playerIds}', format('[%s, %s, %s]', to_json(pg_temp.p(1)::text),
    to_json(pg_temp.p(2)::text), to_json(pg_temp.p(7)::text))::jsonb) from plan)),
  'INVALID_PLAN', 'joueur éliminé dans une partie refusé');
select tests.expect_error(format($$select public.admin_generate_qualification_final(%L, %L)$$, :t,
  (select plan - 'groups' from plan)), 'INVALID_PLAN', 'étape « parties » : parties obligatoires');
select public.admin_generate_qualification_final(:t, (select plan from plan));
reset role;
select tests.assert((select count(*) from public.match_groups where tournament_id = :t) = 2
  and (select count(*) from public.match_group_links l join public.match_groups g on g.id = l.group_id where g.tournament_id = :t) = 4
  and exists (select 1 from public.tournament_rounds where tournament_id = :t and bracket::text = 'group_stage'),
  'parties, liens et tour « Parties » créés');
select id as g1 from public.match_groups where tournament_id = :t and label = 'A' \gset
select id as g2 from public.match_groups where tournament_id = :t and label = 'B' \gset

-- ---------------------------------------------------------------- Saisie par un joueur, correction
set local role authenticated;
select set_config('request.jwt.claim.sub', :alice_id, true);
select tests.expect_error(format($$select public.submit_group_result(%L, %L)$$, :'g1',
  array[pg_temp.p(1), pg_temp.p(2)]), 'INVALID_RANKING', 'classement incomplet refusé');
select tests.expect_error(format($$select public.submit_group_result(%L, %L)$$, :'g2',
  array[pg_temp.p(4), pg_temp.p(5), pg_temp.p(6)]), 'NOT_MY_MATCH', 'joueur d''une autre partie refusé');
select public.submit_group_result(:'g1', array[pg_temp.p(1), pg_temp.p(2), pg_temp.p(3)]);
select tests.assert(pg_temp.slot('main-1-1', 'home') = pg_temp.p(1) and pg_temp.slot('main-1-2', 'away') = pg_temp.p(2),
  '1er et 2e placés au tableau');
select public.submit_group_result(:'g1', array[pg_temp.p(2), pg_temp.p(3), pg_temp.p(1)]);
select tests.assert(pg_temp.slot('main-1-1', 'home') = pg_temp.p(2) and pg_temp.slot('main-1-2', 'away') = pg_temp.p(3),
  'correction : places du tableau mises à jour');
select tests.assert((select rank from public.match_group_players where group_id = :'g1' and player_id = pg_temp.p(1)) = 3,
  'classement complet enregistré');

-- ---------------------------------------------------------------- Admin, compteur, match suivant joué
select set_config('request.jwt.claim.sub', :admin_id, true);
select public.record_dart_group(:'g2', '50000000-0000-0000-0000-0000000000e1', now() - interval '5 minutes',
  format('[{"player_id": %s, "rank": 2, "remaining": 0, "darts": 30, "points": 301},
           {"player_id": %s, "rank": 1, "remaining": 0, "darts": 27, "points": 301},
           {"player_id": %s, "rank": 3, "remaining": 40, "darts": 30, "points": 261}]',
         to_json(pg_temp.p(4)::text), to_json(pg_temp.p(5)::text), to_json(pg_temp.p(6)::text))::jsonb);
select tests.assert(pg_temp.slot('main-1-2', 'home') = pg_temp.p(5) and pg_temp.slot('main-1-1', 'away') = pg_temp.p(4)
  and (select group_id from public.dart_games where id = '50000000-0000-0000-0000-0000000000e1') = :'g2',
  'compteur : classement reporté et partie liée');
select public.record_dart_group(:'g2', '50000000-0000-0000-0000-0000000000e1', now(), '[]'::jsonb);
select tests.expect_error(format($$select public.record_dart_group(%L, %L, now(), %L)$$, :'g2',
  '50000000-0000-0000-0000-0000000000e2',
  format('[{"player_id": %s, "rank": 1, "remaining": 0, "darts": 30, "points": 301},
           {"player_id": %s, "rank": 2, "remaining": 0, "darts": 27, "points": 301},
           {"player_id": %s, "rank": 3, "remaining": 40, "darts": 30, "points": 261}]',
         to_json(pg_temp.p(4)::text), to_json(pg_temp.p(5)::text), to_json(pg_temp.p(6)::text))),
  'GROUP_ALREADY_PLAYED', 'compteur : partie déjà jouée sur un autre appareil');

select public.submit_match_result((select id from public.matches where tournament_id = :t and plan_key = 'main-1-1'),
  null, '{"home": 1, "away": 0}');
select tests.expect_error(format($$select public.submit_group_result(%L, %L)$$, :'g1',
  array[pg_temp.p(1), pg_temp.p(2), pg_temp.p(3)]), 'NEXT_MATCH_PLAYED', 'correction refusée si le match suivant est joué');
select tests.expect_error(format($$select public.clear_group_result(%L)$$, :'g1'),
  'NEXT_MATCH_PLAYED', 'effacement refusé si le match suivant est joué');
select tests.expect_error(format($$select public.admin_reset_final_phase(%L)$$, :t),
  'TOURNAMENT_HAS_RESULTS', 'phase finale non annulable avec des parties jouées');
select tests.expect_error(format($$select public.submit_match_result(%L, null, '{"home": 0, "away": 1}')$$,
  (select id from public.matches where tournament_id = :t and plan_key = 'qualification-1-1')),
  'FINAL_PHASE_EXISTS', 'qualification figée');

-- Correction du classement de B (match suivant de son 1er pas encore joué) : 2e changé refusé
-- (il joue déjà main-1-1, joué) ; effacement de B refusé aussi.
select tests.expect_error(format($$select public.clear_group_result(%L)$$, :'g2'),
  'NEXT_MATCH_PLAYED', 'effacement refusé : un qualifié a déjà joué');

-- ---------------------------------------------------------------- Horaire
select tests.expect_error(format($$select public.set_group_schedule(%L, %L, null)$$, :'g1', '2026-12-01 05:00:00+00'),
  'SCHEDULE_OUTSIDE_HOURS', 'horaire hors créneaux refusé');
select public.set_group_schedule(:'g1', '2026-12-01 11:30:00+00', null);
select set_config('request.jwt.claim.sub', :alice_id, true);
select tests.expect_error(format($$select public.set_group_schedule(%L, null, null)$$, :'g1'),
  'SCHEDULE_LOCKED', 'joueur : horaire figé une fois la partie jouée');
reset role;
select tests.assert((select scheduled_at from public.match_groups where id = :'g1') = '2026-12-01 11:30:00+00',
  'horaire enregistré par l''admin');

rollback;
\echo '✅ Tous les tests SQL des parties à plusieurs sont passés'
