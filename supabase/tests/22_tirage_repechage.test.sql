-- Tests du repêchage tiré pendant le round 1 de la qualification (demande de Sim du 15/12/2026) :
-- conditions (réglages, mode de création, round 1 en cours), cases « perdant de », exempt du repêchage,
-- corrections et effacements, forfait, changement d'exempté, ajout de joueurs, droits.

\set ON_ERROR_STOP on
begin;

\set admin_id '''00000000-0000-0000-0000-00000000000a'''
\set alice_id '''00000000-0000-0000-0000-0000000000a1'''
\set t1 '''10000000-0000-0000-0000-000000000221'''
\set t2 '''10000000-0000-0000-0000-000000000222'''
\set t3 '''10000000-0000-0000-0000-000000000223'''
\set t4 '''10000000-0000-0000-0000-000000000224'''
\set t5 '''10000000-0000-0000-0000-000000000225'''
\set t6 '''10000000-0000-0000-0000-000000000226'''
\set p1 '''20000000-0000-0000-0000-000000000221'''
\set p2 '''20000000-0000-0000-0000-000000000222'''
\set p3 '''20000000-0000-0000-0000-000000000223'''
\set p4 '''20000000-0000-0000-0000-000000000224'''
\set p5 '''20000000-0000-0000-0000-000000000225'''
\set p6 '''20000000-0000-0000-0000-000000000226'''
\set p7 '''20000000-0000-0000-0000-000000000227'''
\set p8 '''20000000-0000-0000-0000-000000000228'''
\set p9 '''20000000-0000-0000-0000-000000000229'''
\set n1 '''20000000-0000-0000-0000-0000000002e1'''

-- ---------------------------------------------------------------- Mise en place (superutilisateur)
insert into auth.users (id, email, raw_user_meta_data, email_confirmed_at) values
  (:admin_id, 'sim@fft.fr', '{"full_name":"Sim Admin"}', now()),
  (:alice_id, 'alice@fft.fr', '{"full_name":"Alice Martin"}', now());
update public.profiles set role = 'admin' where id = :admin_id;
insert into public.players (id, profile_id, full_name) values (:p1, :alice_id, '--');
insert into public.players (id, full_name) values
  (:p2, 'Rep 2'), (:p3, 'Rep 3'), (:p4, 'Rep 4'), (:p5, 'Rep 5'), (:p6, 'Rep 6'), (:p7, 'Rep 7'),
  (:p8, 'Rep 8'), (:p9, 'Rep 9'), (:n1, 'Rep nouveau');

-- Tournoi de fléchettes à qualification (1 manche), round 1 tiré : n joueurs (p1…pn), exempt si impair.
create function pg_temp.setup(p_t uuid, p_n integer, p_pairing text, p_wins integer default 1, p_losses integer default 2)
returns void language plpgsql as $$
declare
  v_players uuid[] := (array[
    '20000000-0000-0000-0000-000000000221', '20000000-0000-0000-0000-000000000222',
    '20000000-0000-0000-0000-000000000223', '20000000-0000-0000-0000-000000000224',
    '20000000-0000-0000-0000-000000000225', '20000000-0000-0000-0000-000000000226',
    '20000000-0000-0000-0000-000000000227', '20000000-0000-0000-0000-000000000228',
    '20000000-0000-0000-0000-000000000229']::uuid[])[1:p_n];
  v_r1 uuid := gen_random_uuid();
  i integer;
begin
  insert into public.tournaments (id, name, discipline, format, status, default_sets_to_win,
    qualification_wins, qualification_losses, qualification_pairing, qualification_next_stage)
  values (p_t, 'Repêchage ' || p_t, 'darts', 'qualification_knockout', 'in_progress', 1,
    p_wins, p_losses, p_pairing::public.qualification_pairing, 'preliminary');
  insert into public.tournament_entries (tournament_id, player_id) select p_t, x from unnest(v_players) x;
  insert into public.tournament_rounds (id, tournament_id, bracket, round_number, name, sets_to_win, dart_start, plan_key)
  values (v_r1, p_t, 'qualification', 1, 'Round 1', 1, 301, 'qualification-1');
  for i in 2 .. p_wins + p_losses - 1 loop
    insert into public.tournament_rounds (tournament_id, bracket, round_number, name, sets_to_win, dart_start, plan_key)
    values (p_t, 'qualification', i, 'Round ' || i, 1, 301, 'qualification-' || i);
  end loop;
  i := 1;
  while i < p_n loop
    insert into public.matches (tournament_id, round_id, position, plan_key, home_player_id, away_player_id, status)
    values (p_t, v_r1, (i + 1) / 2, 'qualification-1-' || (i + 1) / 2, v_players[i], v_players[i + 1], 'pending');
    i := i + 2;
  end loop;
  if i = p_n then
    insert into public.matches (tournament_id, round_id, position, plan_key, home_player_id, status, winner_player_id)
    values (p_t, v_r1, (i + 1) / 2, 'qualification-1-' || (i + 1) / 2, v_players[i], 'bye', v_players[i]);
  end if;
end $$;

-- Match du round 1 (position k), matchs du repêchage, joueur arrivé dans la case d'un match du round 1.
create function pg_temp.r1(p_t uuid, p_k integer) returns uuid language sql as $$
  select m.id from public.matches m join public.tournament_rounds r on r.id = m.round_id
  where m.tournament_id = p_t and r.round_number = 1 and m.position = p_k;
$$;
create function pg_temp.rep_count(p_t uuid, p_status text) returns bigint language sql as $$
  select count(*) from public.matches m join public.tournament_rounds r on r.id = m.round_id
  where m.tournament_id = p_t and r.round_number = 2 and m.status::text = p_status;
$$;
create function pg_temp.in_slot(p_source uuid) returns uuid language sql as $$
  select case s.loser_next_slot when 'home' then t.home_player_id else t.away_player_id end
  from public.matches s join public.matches t on t.id = s.loser_next_match_id where s.id = p_source;
$$;
create function pg_temp.record(p_t uuid, p_player uuid) returns text language sql as $$
  select wins || '-' || losses from public.qualification_records(p_t) where player_id = p_player;
$$;
-- Tous les matchs du round 1 (hors exempt) ont une case au repêchage, chacune visée une seule fois.
create function pg_temp.links_ok(p_t uuid) returns boolean language sql as $$
  select not exists (
      select 1 from public.matches m join public.tournament_rounds r on r.id = m.round_id
      where m.tournament_id = p_t and r.round_number = 1 and m.status <> 'bye' and m.loser_next_match_id is null)
    and (select count(*) = count(distinct (loser_next_match_id, loser_next_slot))
         from public.matches where tournament_id = p_t and loser_next_match_id is not null);
$$;

select pg_temp.setup(:t1, 9, 'end_of_round');
select pg_temp.setup(:t2, 7, 'manual');
select pg_temp.setup(:t3, 7, 'manual');
select pg_temp.setup(:t4, 6, 'continuous');
select pg_temp.setup(:t5, 6, 'end_of_round', 2, 2);
select pg_temp.setup(:t6, 6, 'end_of_round');

-- ---------------------------------------------------------------- Conditions
set local role authenticated;
select set_config('request.jwt.claim.sub', :alice_id, true);
select tests.expect_error(format($$select public.admin_draw_qualification_repechage(%L)$$, :t1),
  'FORBIDDEN', 'tirage réservé à l''admin');
select set_config('request.jwt.claim.sub', :admin_id, true);
select tests.expect_error(format($$select public.admin_draw_qualification_repechage(%L)$$, :t4),
  'REPECHAGE_DRAW_NOT_ALLOWED', 'au fil de l''eau : refusé');
select tests.expect_error(format($$select public.admin_draw_qualification_repechage(%L)$$, :t5),
  'REPECHAGE_DRAW_NOT_ALLOWED', '2 victoires / 2 défaites : refusé');
-- t6 : round 1 terminé, repêchage créé à la fin du round → plus de tirage.
select public.submit_match_result(pg_temp.r1(:t6, k), (select home_player_id from public.matches where id = pg_temp.r1(:t6, k)), null)
from generate_series(1, 3) k;
select tests.expect_error(format($$select public.admin_draw_qualification_repechage(%L)$$, :t6),
  'REPECHAGE_ALREADY_STARTED', 'repêchage déjà commencé : refusé');

-- ---------------------------------------------------------------- t1 : 9 joueurs, fin de round
-- Round 1 : 4 matchs + exempt (p9). Un match déjà joué avant le tirage.
select public.submit_match_result(pg_temp.r1(:t1, 1), :p1, null);
select tests.assert(public.admin_draw_qualification_repechage(:t1) = 2, '4 perdants à venir : 2 matchs de repêchage');
reset role;
select tests.assert(pg_temp.rep_count(:t1, 'pending') = 2 and pg_temp.rep_count(:t1, 'bye') = 0, 'repêchage : 2 matchs, pas d''exempt');
select tests.assert(pg_temp.links_ok(:t1), 'chaque match du round 1 a sa case');
select tests.assert(pg_temp.in_slot(pg_temp.r1(:t1, 1)) = :p2, 'perdant déjà connu placé tout de suite');
select tests.assert(pg_temp.record(:t1, :p2) = '0-1', 'perdant au repêchage : bilan 0-1');

set local role authenticated;
select set_config('request.jwt.claim.sub', :admin_id, true);
select tests.expect_error(format($$select public.admin_draw_qualification_repechage(%L)$$, :t1),
  'REPECHAGE_ALREADY_DRAWN', 'deuxième tirage refusé');
select tests.expect_error(format($$select public.admin_qualification_next_round(%L)$$, :t1),
  'REPECHAGE_DRAWN', '« Créer le round suivant » : repêchage déjà tiré');

-- Saisie, correction, effacement : la case suit.
select public.submit_match_result(pg_temp.r1(:t1, 2), :p3, null);
select tests.assert(pg_temp.in_slot(pg_temp.r1(:t1, 2)) = :p4, 'saisie : le perdant arrive dans sa case');
select public.submit_match_result(pg_temp.r1(:t1, 1), :p2, null);
select public.clear_match_result(pg_temp.r1(:t1, 2));
reset role;
select tests.assert(pg_temp.in_slot(pg_temp.r1(:t1, 1)) = :p1 and pg_temp.record(:t1, :p2) = '1-0',
  'correction : le nouveau perdant prend la case');
select tests.assert(pg_temp.in_slot(pg_temp.r1(:t1, 2)) is null and pg_temp.record(:t1, :p4) = '0-0',
  'effacement : la case redevient vide');
select tests.assert(pg_temp.rep_count(:t1, 'pending') = 2 and pg_temp.links_ok(:t1),
  'corrections : les cases du repêchage sont gardées');

-- Forfait global d'un joueur au repêchage dont l'adversaire n'est pas encore connu.
set local role authenticated;
select set_config('request.jwt.claim.sub', :admin_id, true);
select public.admin_forfeit_player(:t1, :p1);
reset role;
select tests.assert((select status::text from public.matches where id = (select loser_next_match_id from public.matches where id = pg_temp.r1(:t1, 1))) = 'walkover',
  'forfait au repêchage : match forfait en attente de l''adversaire');
set local role authenticated;
select set_config('request.jwt.claim.sub', :admin_id, true);
select public.submit_match_result(pg_temp.r1(:t1, k), (select home_player_id from public.matches where id = pg_temp.r1(:t1, k)), null)
from generate_series(2, 4) k;
reset role;
select tests.assert(pg_temp.rep_count(:t1, 'pending') + pg_temp.rep_count(:t1, 'walkover') = 2,
  'round 1 terminé : aucun match créé en plus du tirage');
-- L'adversaire du forfait arrive : qualifié d'office.
select tests.assert(pg_temp.record(:t1, :p1) = '0-2', 'joueur forfait éliminé');
select tests.assert((
  select m.status = 'walkover' and m.winner_player_id is not null and m.winner_player_id <> :p1
  from public.matches m where m.id = (select loser_next_match_id from public.matches where id = pg_temp.r1(:t1, 1))),
  'adversaire arrivé face au forfait : qualifié d''office');

-- Match du repêchage joué : la correction du round 1 qui le nourrit est refusée.
set local role authenticated;
select set_config('request.jwt.claim.sub', :admin_id, true);
select public.submit_match_result(m.id, m.home_player_id, null)
from public.matches m join public.tournament_rounds r on r.id = m.round_id
where m.tournament_id = :t1 and r.round_number = 2 and m.status = 'pending';
select tests.expect_error(format($$select public.submit_match_result(%L, %L, null)$$, s.id, s.away_player_id),
  'NEXT_MATCH_PLAYED', 'correction refusée quand le match du repêchage est joué')
from public.matches s join public.matches t on t.id = s.loser_next_match_id
where s.tournament_id = :t1 and t.status = 'played' limit 1;
reset role;
select tests.assert((select count(*) from public.qualification_records(:t1) where wins = 1) = 7
  and (select count(*) from public.qualification_records(:t1) where losses = 2) = 2,
  '9 joueurs : 7 qualifiés, 2 éliminés (comme sans tirage)');

-- ---------------------------------------------------------------- t2 : 7 joueurs, exempt au repêchage, changement d'exempté
-- Round 1 : 3 matchs + exempt (p7) → repêchage : 1 match + 1 case exempte.
set local role authenticated;
select set_config('request.jwt.claim.sub', :admin_id, true);
select tests.assert(public.admin_draw_qualification_repechage(:t2) = 2, '3 perdants à venir : 1 match + 1 exempt');
reset role;
select tests.assert(pg_temp.rep_count(:t2, 'pending') = 1 and pg_temp.rep_count(:t2, 'bye') = 1 and pg_temp.links_ok(:t2),
  'repêchage impair : une case exempte');
-- Le perdant qui arrive dans la case exempte est qualifié d'office ; les deux autres matchs joués ensuite.
create temp table t2_src as
select s.id, t.status::text as target_status from public.matches s join public.matches t on t.id = s.loser_next_match_id
where s.tournament_id = :t2;
grant select on t2_src to authenticated;
set local role authenticated;
select set_config('request.jwt.claim.sub', :admin_id, true);
select public.submit_match_result(s.id, m.home_player_id, null)
from t2_src s join public.matches m on m.id = s.id order by s.target_status;
reset role;
select tests.assert((select pg_temp.record(:t2, m.away_player_id) from t2_src s join public.matches m on m.id = s.id
  where s.target_status = 'bye') = '1-1', 'perdant arrivé dans la case exempte : qualifié (1-1)');
-- Changer l'exempté du repêchage : les liens « perdant de » suivent les joueurs.
create temp table t2_swap as
select (select m.away_player_id from t2_src s join public.matches m on m.id = s.id where s.target_status = 'bye') as bye_player,
       (select m.away_player_id from t2_src s join public.matches m on m.id = s.id where s.target_status = 'pending' limit 1) as other_player,
       (select s.id from t2_src s where s.target_status = 'bye') as bye_source,
       (select s.id from t2_src s where s.target_status = 'pending' limit 1) as other_source;
grant select on t2_swap to authenticated;
set local role authenticated;
select set_config('request.jwt.claim.sub', :admin_id, true);
select public.admin_swap_qualification_bye(
  (select m.id from public.matches m join public.tournament_rounds r on r.id = m.round_id
   where m.tournament_id = :t2 and r.round_number = 2 and m.status = 'bye'),
  (select other_player from t2_swap));
reset role;
select tests.assert(pg_temp.in_slot((select bye_source from t2_swap)) = (select bye_player from t2_swap)
  and pg_temp.in_slot((select other_source from t2_swap)) = (select other_player from t2_swap)
  and pg_temp.links_ok(:t2), 'changement d''exempté : chaque lien vise toujours son joueur');
select tests.assert(pg_temp.record(:t2, (select other_player from t2_swap)) = '1-1'
  and pg_temp.record(:t2, (select bye_player from t2_swap)) = '0-1', 'changement d''exempté : bilans échangés');
-- Correction du round 1 de l'ancien exempté : il quitte le bon match.
set local role authenticated;
select set_config('request.jwt.claim.sub', :admin_id, true);
select public.submit_match_result((select bye_source from t2_swap), (select bye_player from t2_swap), null);
reset role;
select tests.assert(pg_temp.record(:t2, (select bye_player from t2_swap)) = '1-0'
  and pg_temp.record(:t2, (select other_player from t2_swap)) = '1-1'
  and pg_temp.in_slot((select bye_source from t2_swap)) is not distinct from
      (select m.home_player_id from public.matches m where m.id = (select bye_source from t2_swap)),
  'correction après changement d''exempté : la bonne case est mise à jour');

-- ---------------------------------------------------------------- t3 : ajout de joueurs après le tirage
-- Round 1 : 3 matchs + exempt (p7). Alice (p1) est placée dans le match qui nourrit la case exempte.
set local role authenticated;
select set_config('request.jwt.claim.sub', :admin_id, true);
select public.admin_draw_qualification_repechage(:t3);
reset role;
create temp table t3_bye_src as
select s.id from public.matches s join public.matches t on t.id = s.loser_next_match_id
where s.tournament_id = :t3 and t.status = 'bye';
grant select on t3_bye_src to authenticated;
set local role authenticated;
select set_config('request.jwt.claim.sub', :admin_id, true);
select public.admin_swap_qualification_players(:t3, :p1, (select home_player_id from public.matches where id = (select id from t3_bye_src)))
where :p1 not in (select home_player_id from public.matches where id = (select id from t3_bye_src)
                  union all select away_player_id from public.matches where id = (select id from t3_bye_src));
select public.submit_match_result(m.id,
  case when m.home_player_id = :p1 then m.away_player_id else m.home_player_id end, null)
from public.matches m where m.id = (select id from t3_bye_src);
reset role;
select tests.assert(pg_temp.record(:t3, :p1) = '1-1', 'Alice, perdante, qualifiée par la case exempte');
set local role authenticated;
select set_config('request.jwt.claim.sub', :admin_id, true);
select tests.assert(public.admin_add_qualification_players(:t3, array[:n1]::uuid[]) = 1, 'ajout d''un joueur contre l''exempté du round 1');
reset role;
select tests.assert(pg_temp.links_ok(:t3), 'ajout : le nouveau match du round 1 a sa case');
select tests.assert(pg_temp.rep_count(:t3, 'bye') = 0 and pg_temp.rep_count(:t3, 'pending') = 2,
  'ajout : la case exempte devient un vrai match');
select tests.assert(pg_temp.record(:t3, :p1) = '0-1', 'Alice n''est plus exemptée : bilan 0-1');
select tests.assert(exists (
  select 1 from public.notifications n where n.recipient_id = :alice_id and n.kind = 'bye_cancelled'),
  'Alice est notifiée');
select tests.assert(pg_temp.rep_count(:t3, 'pending') = 2
  and (select count(*) from public.matches where tournament_id = :t3) = 4 + 2,
  'aucun match créé en dehors du tirage');

rollback;
\echo '✅ Tous les tests SQL du tirage du repêchage pendant le round 1 sont passés'
