-- Campagne de tests du 30/11/2026 : forfait dans les parties à plusieurs, compte désactivé,
-- remplacement, compteur sans le forfait, droits de correction.

\set ON_ERROR_STOP on
begin;

\set admin_id '''00000000-0000-0000-0000-00000000000a'''
\set alice_id '''00000000-0000-0000-0000-0000000000a1'''
\set t '''10000000-0000-0000-0000-0000000000f1'''
\set q1 '''30000000-0000-0000-0000-0000000000f1'''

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
  from public.matches where tournament_id = '10000000-0000-0000-0000-0000000000f1' and plan_key = k;
$$;
grant select on plan to authenticated;

set local role authenticated;
select set_config('request.jwt.claim.sub', :admin_id, true);

-- ---------------------------------------------------------------- Parties générées
select public.admin_generate_qualification_final(:t, (select plan from plan));
reset role;
select id as g1 from public.match_groups where tournament_id = :t and label = 'A' \gset
select id as g2 from public.match_groups where tournament_id = :t and label = 'B' \gset
insert into public.players (id, full_name) values ('20000000-0000-0000-0000-0000000000f9', 'Remplaçant');

-- ---------------------------------------------------------------- Compte désactivé : carte de l'admin
-- Alice (p1) n'a plus qu'une partie à jouer : elle doit apparaître dans la carte « comptes désactivés ».
update public.profiles set status = 'disabled' where id = :alice_id;
set local role authenticated;
select set_config('request.jwt.claim.sub', :admin_id, true);
select tests.assert((select pending_matches from public.admin_disabled_players_with_pending_matches()
  where tournament_id = :t and player_id = pg_temp.p(1)) = 1, 'compte désactivé : sa partie à jouer est comptée');

-- ---------------------------------------------------------------- Forfait global
select tests.assert(public.admin_forfeit_player(:t, pg_temp.p(1)) = 1, 'forfait : la partie est comptée');
reset role;
select tests.assert((select forfeit from public.match_group_players where group_id = :'g1' and player_id = pg_temp.p(1)),
  'forfait marqué dans la partie');
set local role authenticated;
select set_config('request.jwt.claim.sub', :admin_id, true);
select tests.assert(not exists (select 1 from public.admin_disabled_players_with_pending_matches()
  where tournament_id = :t and player_id = pg_temp.p(1)), 'forfait déclaré : plus dans la carte');
select tests.assert(public.admin_forfeit_player(:t, pg_temp.p(1)) = 0, 'forfait déjà déclaré : rien de plus');

-- ---------------------------------------------------------------- Classement avec un forfait
select tests.expect_error(format($$select public.submit_group_result(%L, %L)$$, :'g1',
  array[pg_temp.p(1), pg_temp.p(2), pg_temp.p(3)]), 'FORFEIT_NOT_LAST', 'forfait classé 1er refusé');
select tests.expect_error(format($$select public.submit_group_result(%L, %L)$$, :'g1',
  array[pg_temp.p(2), pg_temp.p(1), pg_temp.p(3)]), 'FORFEIT_NOT_LAST', 'forfait classé 2e (qualifié) refusé');
select public.submit_group_result(:'g1', array[pg_temp.p(3), pg_temp.p(2), pg_temp.p(1)]);
select tests.assert(pg_temp.slot('main-1-1', 'home') = pg_temp.p(3) and pg_temp.slot('main-1-2', 'away') = pg_temp.p(2),
  'forfait dernier : les deux autres qualifiés');

-- ---------------------------------------------------------------- Remplacement d'un forfait, compteur
select public.admin_forfeit_player(:t, pg_temp.p(4));
select public.admin_replace_player(:t, pg_temp.p(4), '20000000-0000-0000-0000-0000000000f9');
reset role;
select tests.assert(not (select forfeit from public.match_group_players where group_id = :'g2'
  and player_id = '20000000-0000-0000-0000-0000000000f9'), 'remplaçant : pas forfait');
set local role authenticated;
select set_config('request.jwt.claim.sub', :admin_id, true);
select public.admin_forfeit_player(:t, '20000000-0000-0000-0000-0000000000f9');
-- Partie au compteur à 2 (le forfait n'y joue pas) : il est classé 3e d'office.
select public.record_dart_group(:'g2', '50000000-0000-0000-0000-0000000000f1', now(),
  format('[{"player_id": %s, "rank": 1, "remaining": 0, "darts": 27, "points": 301},
           {"player_id": %s, "rank": 2, "remaining": 40, "darts": 27, "points": 261}]',
         to_json(pg_temp.p(6)::text), to_json(pg_temp.p(5)::text))::jsonb);
reset role;
select tests.assert((select array_agg(player_id order by rank) from public.match_group_players where group_id = :'g2')
  = array[pg_temp.p(6), pg_temp.p(5), '20000000-0000-0000-0000-0000000000f9'::uuid],
  'compteur sans le forfait : classé dernier d''office');
select tests.assert(pg_temp.slot('main-1-2', 'home') = pg_temp.p(6) and pg_temp.slot('main-1-1', 'away') = pg_temp.p(5),
  'compteur sans le forfait : qualifiés placés');
select tests.expect_error(format($$select public.record_dart_group(%L, %L, now(), %L)$$, :'g2',
  '50000000-0000-0000-0000-0000000000f2',
  format('[{"player_id": %s, "rank": 1, "remaining": 0, "darts": 27, "points": 301}]', to_json(pg_temp.p(6)::text))),
  'INVALID_DART_GAME', 'compteur : une partie se joue à 2 au moins');

-- ---------------------------------------------------------------- Droits de correction (5 minutes, auteur)
update public.profiles set status = 'active' where id = :alice_id;
insert into auth.users (id, email, raw_user_meta_data, email_confirmed_at) values
  ('00000000-0000-0000-0000-0000000000b2', 'bob@fft.fr', '{"full_name":"Bob Durand"}', now());
update public.players set profile_id = '00000000-0000-0000-0000-0000000000b2' where id = pg_temp.p(5);
update public.match_groups set status = 'pending', result_by = null, result_by_admin = false, result_first_at = null, result_at = null
where id = :'g2';
update public.match_group_players set rank = null where group_id = :'g2';
update public.matches set home_player_id = null where tournament_id = :t and plan_key = 'main-1-2';
update public.matches set away_player_id = null where tournament_id = :t and plan_key = 'main-1-1';
set local role authenticated;
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-0000000000b2', true);
select public.submit_group_result(:'g2', array[pg_temp.p(5), pg_temp.p(6), '20000000-0000-0000-0000-0000000000f9'::uuid]);
select set_config('request.jwt.claim.sub', :alice_id, true);
select tests.expect_error(format($$select public.submit_group_result(%L, %L)$$, :'g2',
  array[pg_temp.p(6), pg_temp.p(5), '20000000-0000-0000-0000-0000000000f9'::uuid]), 'NOT_MY_MATCH',
  'joueur d''une autre partie : correction refusée');
reset role;
update public.match_groups set result_first_at = now() - interval '6 minutes' where id = :'g2';
set local role authenticated;
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-0000000000b2', true);
select tests.expect_error(format($$select public.clear_group_result(%L)$$, :'g2'), 'RESULT_LOCKED',
  'auteur après 5 minutes : effacement refusé');
select set_config('request.jwt.claim.sub', :admin_id, true);
select public.clear_group_result(:'g2');
reset role;
select tests.assert((select status from public.match_groups where id = :'g2') = 'pending'
  and pg_temp.slot('main-1-2', 'home') is null and pg_temp.slot('main-1-1', 'away') is null,
  'admin : effacement, places du tableau vidées');

rollback;
\echo '✅ Tous les tests SQL du forfait dans les parties sont passés'
