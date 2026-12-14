-- Tests de l'ajout de joueurs pendant la qualification (doc 09, arbitrages du 14/12/2026) :
-- exempt transformé en match, nouveaux joueurs entre eux, nombre de joueurs, fenêtre (round 1),
-- matchs suivants de l'exempté, notification, droits.

\set ON_ERROR_STOP on
begin;

\set admin_id '''00000000-0000-0000-0000-00000000000a'''
\set alice_id '''00000000-0000-0000-0000-0000000000a1'''
\set bob_id '''00000000-0000-0000-0000-0000000000b1'''
\set carol_id '''00000000-0000-0000-0000-0000000000c1'''
\set t1 '''10000000-0000-0000-0000-0000000001f1'''
\set t2 '''10000000-0000-0000-0000-0000000001f2'''
\set t3 '''10000000-0000-0000-0000-0000000001f3'''
\set t4 '''10000000-0000-0000-0000-0000000001f4'''
\set t1r1 '''30000000-0000-0000-0000-0000000001f1'''
\set t1r2 '''30000000-0000-0000-0000-0000000001f2'''
\set t2r1 '''30000000-0000-0000-0000-0000000001f3'''
\set t2r2 '''30000000-0000-0000-0000-0000000001f4'''
\set t2r3 '''30000000-0000-0000-0000-0000000001f5'''
\set t3r1 '''30000000-0000-0000-0000-0000000001f6'''
\set t3r2 '''30000000-0000-0000-0000-0000000001f7'''
\set t3r3 '''30000000-0000-0000-0000-0000000001f8'''
\set p1 '''20000000-0000-0000-0000-0000000001f1'''
\set p2 '''20000000-0000-0000-0000-0000000001f2'''
\set p3 '''20000000-0000-0000-0000-0000000001f3'''
\set p4 '''20000000-0000-0000-0000-0000000001f4'''
\set p5 '''20000000-0000-0000-0000-0000000001f5'''
\set p6 '''20000000-0000-0000-0000-0000000001f6'''
\set p7 '''20000000-0000-0000-0000-0000000001f7'''
\set n1 '''20000000-0000-0000-0000-0000000001e1'''
\set n2 '''20000000-0000-0000-0000-0000000001e2'''
\set n3 '''20000000-0000-0000-0000-0000000001e3'''
\set n4 '''20000000-0000-0000-0000-0000000001e4'''
\set nx '''20000000-0000-0000-0000-0000000001e9'''

-- ---------------------------------------------------------------- Mise en place (superutilisateur)
insert into auth.users (id, email, raw_user_meta_data, email_confirmed_at) values
  (:admin_id, 'sim@fft.fr', '{"full_name":"Sim Admin"}', now()),
  (:alice_id, 'alice@fft.fr', '{"full_name":"Alice Martin"}', now()),
  (:bob_id, 'bob@fft.fr', '{"full_name":"Bob Durand"}', now()),
  (:carol_id, 'carol@fft.fr', '{"full_name":"Carol Petit"}', now());
update public.profiles set role = 'admin' where id = :admin_id;
update public.profiles set status = 'disabled' where id = :carol_id;
insert into public.players (id, profile_id, full_name) values
  (:p1, :alice_id, '--'), (:p7, :bob_id, '--'), (:nx, :carol_id, '--');
insert into public.players (id, full_name) values
  (:p2, 'Ajout 2'), (:p3, 'Ajout 3'), (:p4, 'Ajout 4'), (:p5, 'Ajout 5'), (:p6, 'Ajout 6'),
  (:n1, 'Nouveau 1'), (:n2, 'Nouveau 2'), (:n3, 'Nouveau 3'), (:n4, 'Nouveau 4');

-- t1 : 7 joueurs, au fil de l'eau, 1 victoire / 2 défaites. Round 1 : 3 matchs + exempt (p7, compte de Bob).
insert into public.tournaments (id, name, discipline, format, status, default_sets_to_win,
  qualification_wins, qualification_losses, qualification_pairing, qualification_next_stage)
values (:t1, 'Ajout continu', 'mini_pong', 'qualification_knockout', 'in_progress', 1, 1, 2, 'continuous', 'preliminary');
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

create function pg_temp.met(p_t uuid, a uuid, b uuid, p_round integer) returns boolean language sql as $$
  select exists (select 1 from public.matches m join public.tournament_rounds r on r.id = m.round_id
    where m.tournament_id = p_t and r.bracket::text = 'qualification' and r.round_number = p_round and m.status = 'pending'
      and ((m.home_player_id = a and m.away_player_id = b) or (m.home_player_id = b and m.away_player_id = a)));
$$;
create function pg_temp.byes(p_t uuid) returns bigint language sql as $$
  select count(*) from public.matches m where m.tournament_id = p_t and m.status = 'bye';
$$;

set local role authenticated;

-- ---------------------------------------------------------------- Droits et contrôles
select set_config('request.jwt.claim.sub', :alice_id, true);
select tests.expect_error(format($$select public.admin_add_qualification_players(%L, array[%L]::uuid[])$$, :t1, :n1),
  'FORBIDDEN', 'ajout réservé à l''admin');
select set_config('request.jwt.claim.sub', :admin_id, true);
select tests.expect_error(format($$select public.admin_add_qualification_players(%L, array[%L, %L]::uuid[])$$, :t1, :n1, :n2),
  'LATE_ENTRY_ODD', 'exempt présent : un nombre pair laisserait un nouveau exempté');
select tests.expect_error(format($$select public.admin_add_qualification_players(%L, '{}'::uuid[])$$, :t1),
  'LATE_ENTRY_COUNT', 'liste vide refusée');
select tests.expect_error(format($$select public.admin_add_qualification_players(%L, array[%L, %L, %L]::uuid[])$$, :t1, :n1, :n1, :n2),
  'LATE_ENTRY_COUNT', 'doublon refusé');
select tests.expect_error(format($$select public.admin_add_qualification_players(%L, array[%L]::uuid[])$$, :t1, :p2),
  'ALREADY_ENTERED', 'joueur déjà inscrit refusé');
select tests.expect_error(format($$select public.admin_add_qualification_players(%L, array[%L]::uuid[])$$, :t1, :nx),
  'LATE_ENTRY_PLAYER_INACTIVE', 'compte désactivé refusé');
reset role;
select tests.assert((select count(*) from public.tournament_entries where tournament_id = :t1) = 7,
  'refus : aucun joueur inscrit');

-- ---------------------------------------------------------------- 1 joueur : il affronte l'exempté
set local role authenticated;
select set_config('request.jwt.claim.sub', :admin_id, true);
select public.submit_match_result((select id from public.matches where plan_key = 'qualification-1-1' and tournament_id = :t1),
  null, '[{"home": 5, "away": 11}]');
select tests.assert(public.admin_add_qualification_players(:t1, array[:n1]::uuid[]) = 1, '1 joueur ajouté : 1 match');
reset role;
select tests.assert((select count(*) from public.tournament_entries where tournament_id = :t1) = 8, 'nouveau joueur inscrit');
select tests.assert(pg_temp.met(:t1, :p7, :n1, 1) and pg_temp.byes(:t1) = 0,
  'l''exempt devient un match exempté contre nouveau joueur');
select tests.assert(
  (select wins + losses from public.qualification_records(:t1) where player_id = :p7) = 0,
  'l''ex-exempté n''a plus de victoire');
select tests.assert(
  (select position from public.matches m where m.tournament_id = :t1 and :n1 in (m.home_player_id, m.away_player_id)) = 4,
  'même match (place de l''exempt reprise)');
select tests.assert(exists (
  select 1 from public.notifications n join public.matches m on m.id = n.match_id
  where n.recipient_id = :bob_id and n.kind = 'bye_cancelled' and n.actor_id = :admin_id
    and :n1 in (m.home_player_id, m.away_player_id)), 'l''ex-exempté (Bob) est notifié');
select tests.assert(not exists (select 1 from public.matches m where m.tournament_id = :t1 and m.round_id = :t1r2),
  'repêchage pas encore créé (un seul perdant)');

-- Bob voit sa notification (RLS).
set local role authenticated;
select set_config('request.jwt.claim.sub', :bob_id, true);
select tests.assert((select count(*) from public.notifications where kind = 'bye_cancelled') = 1,
  'Bob lit sa notification');
select set_config('request.jwt.claim.sub', :alice_id, true);
select tests.assert((select count(*) from public.notifications where kind = 'bye_cancelled') = 0,
  'Alice ne voit pas celle de Bob');

-- ---------------------------------------------------------------- Pas d'exempt : nombre pair
select set_config('request.jwt.claim.sub', :admin_id, true);
select tests.expect_error(format($$select public.admin_add_qualification_players(%L, array[%L]::uuid[])$$, :t1, :n2),
  'LATE_ENTRY_ODD', 'pas d''exempt : un joueur seul serait exempté');
select tests.assert(public.admin_add_qualification_players(:t1, array[:n2, :n3]::uuid[]) = 1, '2 joueurs : 1 match');
reset role;
select tests.assert(pg_temp.met(:t1, :n2, :n3, 1) and pg_temp.byes(:t1) = 0, 'les deux nouveaux s''affrontent');

-- Fin du round 1 : le repêchage suit normalement (10 joueurs → 5 perdants → 2 matchs + 1 exempt).
set local role authenticated;
select set_config('request.jwt.claim.sub', :admin_id, true);
select public.submit_match_result(m.id, null, '[{"home": 11, "away": 4}]')
from public.matches m where m.round_id = :t1r1 and m.status = 'pending';
reset role;
select tests.assert(
  (select count(*) from public.matches m where m.round_id = :t1r2 and m.status = 'pending') = 2
  and (select count(*) from public.matches m where m.round_id = :t1r2 and m.status = 'bye') = 1,
  'repêchage : 2 matchs + 1 exempt');
set local role authenticated;
select set_config('request.jwt.claim.sub', :admin_id, true);
select tests.expect_error(format($$select public.admin_add_qualification_players(%L, array[%L, %L]::uuid[])$$, :t1, :n4, :p1),
  'LATE_ENTRY_CLOSED', 'round 1 terminé : ajout fermé');

-- ---------------------------------------------------------------- Exempté déjà engagé plus loin (2 victoires)
-- t2 : 5 joueurs, 2 victoires / 2 défaites, au fil de l'eau. Exempt p5 (1-0) ; p1 gagne → p5 et p1 au round 2.
reset role;
insert into public.tournaments (id, name, discipline, format, status, default_sets_to_win,
  qualification_wins, qualification_losses, qualification_pairing, qualification_next_stage)
values (:t2, 'Ajout 2V', 'darts', 'qualification_knockout', 'in_progress', 1, 2, 2, 'continuous', 'none');
insert into public.tournament_entries (tournament_id, player_id)
select :t2, x from unnest(array[:p1, :p2, :p3, :p4, :p5]::uuid[]) x;
insert into public.tournament_rounds (id, tournament_id, bracket, round_number, name, sets_to_win, dart_start, plan_key) values
  (:t2r1, :t2, 'qualification', 1, 'Round 1', 1, 301, 'qualification-1'),
  (:t2r2, :t2, 'qualification', 2, 'Round 2', 1, 301, 'qualification-2'),
  (:t2r3, :t2, 'qualification', 3, 'Round 3', 1, 301, 'qualification-3');
insert into public.matches (tournament_id, round_id, position, plan_key, home_player_id, away_player_id, status, winner_player_id) values
  (:t2, :t2r1, 1, 'qualification-1-1', :p1, :p2, 'pending', null),
  (:t2, :t2r1, 2, 'qualification-1-2', :p3, :p4, 'pending', null),
  (:t2, :t2r1, 3, 'qualification-1-3', :p5, null, 'bye', :p5);
set local role authenticated;
select set_config('request.jwt.claim.sub', :admin_id, true);
select public.submit_match_result((select id from public.matches where plan_key = 'qualification-1-1' and tournament_id = :t2), :p1, null);
reset role;
select tests.assert(pg_temp.met(:t2, :p1, :p5, 2), 'mise en place : l''exempté a un match au round 2');
set local role authenticated;
select set_config('request.jwt.claim.sub', :admin_id, true);
select public.admin_add_qualification_players(:t2, array[:n1]::uuid[]);
reset role;
select tests.assert(not pg_temp.met(:t2, :p1, :p5, 2) and pg_temp.met(:t2, :p5, :n1, 1),
  'match suivant non joué de l''exempté supprimé ; il joue le nouveau');
select tests.assert((select busy from public.qualification_records(:t2) where player_id = :p1) = false,
  'son adversaire du round 2 attend un nouvel adversaire');

-- t3 : même départ, mais le match du round 2 de l'exempté est joué → refus.
insert into public.tournaments (id, name, discipline, format, status, default_sets_to_win,
  qualification_wins, qualification_losses, qualification_pairing, qualification_next_stage)
values (:t3, 'Ajout refusé', 'darts', 'qualification_knockout', 'in_progress', 1, 2, 2, 'continuous', 'none');
insert into public.tournament_entries (tournament_id, player_id)
select :t3, x from unnest(array[:p1, :p2, :p3, :p4, :p5]::uuid[]) x;
insert into public.tournament_rounds (id, tournament_id, bracket, round_number, name, sets_to_win, dart_start, plan_key) values
  (:t3r1, :t3, 'qualification', 1, 'Round 1', 1, 301, 'qualification-1'),
  (:t3r2, :t3, 'qualification', 2, 'Round 2', 1, 301, 'qualification-2'),
  (:t3r3, :t3, 'qualification', 3, 'Round 3', 1, 301, 'qualification-3');
insert into public.matches (tournament_id, round_id, position, plan_key, home_player_id, away_player_id, status, winner_player_id) values
  (:t3, :t3r1, 1, 'qualification-1-1', :p1, :p2, 'pending', null),
  (:t3, :t3r1, 2, 'qualification-1-2', :p3, :p4, 'pending', null),
  (:t3, :t3r1, 3, 'qualification-1-3', :p5, null, 'bye', :p5);
set local role authenticated;
select set_config('request.jwt.claim.sub', :admin_id, true);
select public.submit_match_result((select id from public.matches where plan_key = 'qualification-1-1' and tournament_id = :t3), :p1, null);
select public.submit_match_result((select m.id from public.matches m where m.round_id = :t3r2), :p5, null);
select tests.expect_error(format($$select public.admin_add_qualification_players(%L, array[%L]::uuid[])$$, :t3, :n1),
  'LATE_ENTRY_BYE_PLAYED', 'exempté ayant déjà joué depuis : ajout refusé');

-- ---------------------------------------------------------------- Autres formats
reset role;
insert into public.tournaments (id, name, discipline, format, status) values (:t4, 'Élim directe', 'mini_pong', 'knockout', 'in_progress');
set local role authenticated;
select set_config('request.jwt.claim.sub', :admin_id, true);
select tests.expect_error(format($$select public.admin_add_qualification_players(%L, array[%L, %L]::uuid[])$$, :t4, :n1, :n2),
  'LATE_ENTRY_CLOSED', 'format sans qualification refusé');

rollback;
\echo '✅ Tous les tests SQL de l''ajout de joueurs pendant la qualification sont passés'
