-- Tests de l'échange de deux joueurs au round 1 de la qualification (demande de Sim du 14/12/2026) :
-- deux matchs à jouer, exempté du round 1, refus (premier match joué, même match, phase finale,
-- autre format, droits), notifications.

\set ON_ERROR_STOP on
begin;

\set admin_id '''00000000-0000-0000-0000-00000000000a'''
\set alice_id '''00000000-0000-0000-0000-0000000000a1'''
\set bob_id '''00000000-0000-0000-0000-0000000000b1'''
\set carol_id '''00000000-0000-0000-0000-0000000000c1'''
\set dan_id '''00000000-0000-0000-0000-0000000000d1'''
\set t1 '''10000000-0000-0000-0000-0000000002f1'''
\set t2 '''10000000-0000-0000-0000-0000000002f2'''
\set t3 '''10000000-0000-0000-0000-0000000002f3'''
\set t1r1 '''30000000-0000-0000-0000-0000000002f1'''
\set t1r2 '''30000000-0000-0000-0000-0000000002f2'''
\set t2r1 '''30000000-0000-0000-0000-0000000002f3'''
\set t2r2 '''30000000-0000-0000-0000-0000000002f4'''
\set p1 '''20000000-0000-0000-0000-0000000002f1'''
\set p2 '''20000000-0000-0000-0000-0000000002f2'''
\set p3 '''20000000-0000-0000-0000-0000000002f3'''
\set p4 '''20000000-0000-0000-0000-0000000002f4'''
\set p5 '''20000000-0000-0000-0000-0000000002f5'''
\set p6 '''20000000-0000-0000-0000-0000000002f6'''
\set p7 '''20000000-0000-0000-0000-0000000002f7'''

-- ---------------------------------------------------------------- Mise en place (superutilisateur)
insert into auth.users (id, email, raw_user_meta_data, email_confirmed_at) values
  (:admin_id, 'sim@fft.fr', '{"full_name":"Sim Admin"}', now()),
  (:alice_id, 'alice@fft.fr', '{"full_name":"Alice Martin"}', now()),
  (:bob_id, 'bob@fft.fr', '{"full_name":"Bob Durand"}', now()),
  (:carol_id, 'carol@fft.fr', '{"full_name":"Carol Petit"}', now()),
  (:dan_id, 'dan@fft.fr', '{"full_name":"Dan Roux"}', now());
update public.profiles set role = 'admin' where id = :admin_id;
update public.profiles set status = 'disabled' where id = :dan_id;
-- p1 Alice, p3 Bob, p4 Carol, p5 Dan (désactivé) ; les autres en nom seul.
insert into public.players (id, profile_id, full_name) values
  (:p1, :alice_id, '--'), (:p3, :bob_id, '--'), (:p4, :carol_id, '--'), (:p5, :dan_id, '--');
insert into public.players (id, full_name) values (:p2, 'Échange 2'), (:p6, 'Échange 6'), (:p7, 'Échange 7');

-- t1 : 7 joueurs, au fil de l'eau, 1 victoire / 2 défaites. Round 1 : 3 matchs + exempt (p7).
insert into public.tournaments (id, name, discipline, format, status, default_sets_to_win,
  qualification_wins, qualification_losses, qualification_pairing, qualification_next_stage)
values (:t1, 'Échange', 'mini_pong', 'qualification_knockout', 'in_progress', 1, 1, 2, 'continuous', 'preliminary');
insert into public.tournament_entries (tournament_id, player_id)
select :t1, x from unnest(array[:p1, :p2, :p3, :p4, :p5, :p6, :p7]::uuid[]) x;
insert into public.tournament_rounds (id, tournament_id, bracket, round_number, name, sets_to_win, dart_start, plan_key) values
  (:t1r1, :t1, 'qualification', 1, 'Round 1', 1, 301, 'qualification-1'),
  (:t1r2, :t1, 'qualification', 2, 'Repêchage', 1, 301, 'qualification-2');
insert into public.matches (tournament_id, round_id, position, plan_key, home_player_id, away_player_id, status, winner_player_id) values
  (:t1, :t1r1, 1, 'qualification-1-1', :p1, :p2, 'pending', null),
  (:t1, :t1r1, 2, 'qualification-1-2', :p3, :p4, 'pending', null),
  (:t1, :t1r1, 3, 'qualification-1-3', :p5, :p6, 'pending', null),
  (:t1, :t1r1, 4, 'qualification-1-4', :p7, null, 'bye', :p7);

create function pg_temp.at(p_key text) returns public.matches language sql as $$
  select * from public.matches where plan_key = p_key and tournament_id = '10000000-0000-0000-0000-0000000002f1';
$$;

set local role authenticated;

-- ---------------------------------------------------------------- Droits et refus
select set_config('request.jwt.claim.sub', :alice_id, true);
select tests.expect_error(format($$select public.admin_swap_qualification_players(%L, %L, %L)$$, :t1, :p1, :p3),
  'FORBIDDEN', 'échange réservé à l''admin');
select set_config('request.jwt.claim.sub', :admin_id, true);
select tests.expect_error(format($$select public.admin_swap_qualification_players(%L, %L, %L)$$, :t1, :p1, :p1),
  'PLAYER_SWAP_NOT_ALLOWED', 'même joueur refusé');
select tests.expect_error(format($$select public.admin_swap_qualification_players(%L, %L, %L)$$, :t1, :p1, :p2),
  'PLAYER_SWAP_NOT_ALLOWED', 'adversaires du même match refusés');

-- ---------------------------------------------------------------- Deux matchs à jouer
-- p1 (contre p2, horaire fixé) ↔ p3 (contre p4) : p3 contre p2, p1 contre p4.
reset role;
update public.matches set scheduled_at = '2026-12-17 12:30+01' where plan_key = 'qualification-1-1' and tournament_id = :t1;
set local role authenticated;
select set_config('request.jwt.claim.sub', :admin_id, true);
select public.admin_swap_qualification_players(:t1, :p1, :p3);
reset role;
select tests.assert((pg_temp.at('qualification-1-1')).home_player_id = :p3
  and (pg_temp.at('qualification-1-1')).away_player_id = :p2, 'p3 prend la place de p1 (domicile)');
select tests.assert((pg_temp.at('qualification-1-2')).home_player_id = :p1
  and (pg_temp.at('qualification-1-2')).away_player_id = :p4, 'p1 prend la place de p3 (domicile)');
select tests.assert((pg_temp.at('qualification-1-1')).scheduled_at = '2026-12-17 12:30+01'
  and (pg_temp.at('qualification-1-1')).status = 'pending', 'horaire et statut gardés par le match');
select tests.assert((select count(*) from public.matches where tournament_id = :t1) = 4, 'aucun match créé ni supprimé');
-- Notifications : Alice (p1) → match 2, Bob (p3) → match 1, Carol (p4, adversaire changé) → match 2 ;
-- p2 en nom seul : rien ; l'admin auteur : rien.
select tests.assert((select count(*) from public.notifications where kind = 'opponent_changed') = 3,
  '3 notifications (comptes actifs)');
select tests.assert(exists (select 1 from public.notifications where recipient_id = :alice_id and kind = 'opponent_changed'
  and match_id = (pg_temp.at('qualification-1-2')).id and actor_id = :admin_id), 'Alice notifiée sur son nouveau match');
select tests.assert(exists (select 1 from public.notifications where recipient_id = :bob_id and kind = 'opponent_changed'
  and match_id = (pg_temp.at('qualification-1-1')).id), 'Bob notifié sur son nouveau match');
select tests.assert(exists (select 1 from public.notifications where recipient_id = :carol_id and kind = 'opponent_changed'
  and match_id = (pg_temp.at('qualification-1-2')).id), 'Carol (adversaire changé) notifiée');

-- RLS : Alice ne lit que la sienne.
set local role authenticated;
select set_config('request.jwt.claim.sub', :alice_id, true);
select tests.assert((select count(*) from public.notifications where kind = 'opponent_changed') = 1, 'Alice lit la sienne');

-- ---------------------------------------------------------------- Exempté du round 1
-- p7 (exempt) ↔ p6 (contre p5, compte désactivé) : p7 affronte p5, p6 exempté.
select set_config('request.jwt.claim.sub', :admin_id, true);
select public.admin_swap_qualification_players(:t1, :p7, :p6);
reset role;
select tests.assert((pg_temp.at('qualification-1-4')).status = 'bye' and (pg_temp.at('qualification-1-4')).home_player_id = :p6
  and (pg_temp.at('qualification-1-4')).winner_player_id = :p6, 'p6 devient l''exempté');
select tests.assert((pg_temp.at('qualification-1-3')).home_player_id = :p5 and (pg_temp.at('qualification-1-3')).away_player_id = :p7
  and (pg_temp.at('qualification-1-3')).status = 'pending', 'p7 joue le match de p6');
select tests.assert((select count(*) from public.notifications) = 3, 'noms seuls et compte désactivé : pas de notification');

-- Dans l'autre sens (joueur, puis exempté) : Bob (p3, contre p2) ↔ p6 (exempt).
set local role authenticated;
select set_config('request.jwt.claim.sub', :admin_id, true);
select public.admin_swap_qualification_players(:t1, :p3, :p6);
reset role;
select tests.assert((pg_temp.at('qualification-1-4')).home_player_id = :p3 and (pg_temp.at('qualification-1-1')).home_player_id = :p6,
  'Bob devient l''exempté, p6 joue contre p2');
select tests.assert(exists (select 1 from public.notifications where recipient_id = :bob_id and kind = 'opponent_changed'
  and match_id = (pg_temp.at('qualification-1-4')).id), 'Bob notifié de son exemption');

-- ---------------------------------------------------------------- Premier match joué : refus
set local role authenticated;
select set_config('request.jwt.claim.sub', :admin_id, true);
select public.submit_match_result((pg_temp.at('qualification-1-2')).id, null, '[{"home": 11, "away": 6}]');
select tests.expect_error(format($$select public.admin_swap_qualification_players(%L, %L, %L)$$, :t1, :p1, :p6),
  'PLAYER_SWAP_NOT_ALLOWED', 'premier match déjà joué : refus');
select tests.expect_error(format($$select public.admin_swap_qualification_players(%L, %L, %L)$$, :t1, :p2, :p4),
  'PLAYER_SWAP_NOT_ALLOWED', 'perdant du round 1 (repêchage) : refus');
-- Le repêchage n'est pas touché par un échange au round 1 (p4 attend un adversaire).
select public.admin_swap_qualification_players(:t1, :p2, :p5);
reset role;
select tests.assert((pg_temp.at('qualification-1-1')).away_player_id = :p5 and (pg_temp.at('qualification-1-3')).home_player_id = :p2,
  'échange encore possible entre joueurs qui n''ont pas joué');
select tests.assert((select busy from public.qualification_records(:t1) where player_id = :p4) = false
  and (select wins from public.qualification_records(:t1) where player_id = :p1) = 1, 'bilans inchangés');

-- ---------------------------------------------------------------- Exempté engagé plus loin (2 victoires) : refus
-- t2 : 5 joueurs, 2 V / 2 D, au fil de l'eau ; p5 exempté ; p1 gagne → p1 et p5 au round 2.
insert into public.tournaments (id, name, discipline, format, status, default_sets_to_win,
  qualification_wins, qualification_losses, qualification_pairing, qualification_next_stage)
values (:t2, 'Échange 2V', 'darts', 'qualification_knockout', 'in_progress', 1, 2, 2, 'continuous', 'none');
insert into public.tournament_entries (tournament_id, player_id)
select :t2, x from unnest(array[:p1, :p2, :p3, :p4, :p5]::uuid[]) x;
insert into public.tournament_rounds (id, tournament_id, bracket, round_number, name, sets_to_win, dart_start, plan_key) values
  (:t2r1, :t2, 'qualification', 1, 'Round 1', 1, 301, 'qualification-1'),
  (:t2r2, :t2, 'qualification', 2, 'Round 2', 1, 301, 'qualification-2');
insert into public.matches (tournament_id, round_id, position, plan_key, home_player_id, away_player_id, status, winner_player_id) values
  (:t2, :t2r1, 1, 'qualification-1-1', :p1, :p2, 'pending', null),
  (:t2, :t2r1, 2, 'qualification-1-2', :p3, :p4, 'pending', null),
  (:t2, :t2r1, 3, 'qualification-1-3', :p5, null, 'bye', :p5);
set local role authenticated;
select set_config('request.jwt.claim.sub', :admin_id, true);
select public.submit_match_result((select id from public.matches where plan_key = 'qualification-1-1' and tournament_id = :t2), :p1, null);
select tests.expect_error(format($$select public.admin_swap_qualification_players(%L, %L, %L)$$, :t2, :p5, :p3),
  'BYE_SWAP_NOT_ALLOWED', 'exempté déjà engagé au round 2 : refus');

-- ---------------------------------------------------------------- Phase finale, autre format
reset role;
insert into public.tournament_rounds (tournament_id, bracket, round_number, name, sets_to_win, dart_start, plan_key)
values (:t1, 'main', 1, 'Finale', 1, 301, 'main-1');
set local role authenticated;
select set_config('request.jwt.claim.sub', :admin_id, true);
select tests.expect_error(format($$select public.admin_swap_qualification_players(%L, %L, %L)$$, :t1, :p2, :p6),
  'FINAL_PHASE_EXISTS', 'phase finale générée : refus');
reset role;
insert into public.tournaments (id, name, discipline, format, status, default_sets_to_win)
values (:t3, 'Sans qualification', 'mini_pong', 'knockout', 'in_progress', 1);
set local role authenticated;
select set_config('request.jwt.claim.sub', :admin_id, true);
select tests.expect_error(format($$select public.admin_swap_qualification_players(%L, %L, %L)$$, :t3, :p1, :p2),
  'PLAYER_SWAP_NOT_ALLOWED', 'tournoi sans qualification : refus');

rollback;
\echo '✅ Tous les tests SQL de l''échange de joueurs pendant la qualification sont passés'
