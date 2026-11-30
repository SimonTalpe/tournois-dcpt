-- =====================================================================
-- Nettoyage avant le lancement (30/11/2026) : suppression de toutes les données de test.
--
-- Conservé : le compte administrateur stalpe@fft.fr (et sa fiche joueur), les lieux,
-- les réglages (code spectateur), le domaine autorisé fft.fr.
-- Supprimé : tournois (poules, tours, matchs, scores, départages), matchs classés,
-- parties du compteur, historique Elo, annonces, notifications, joueurs « nom seul »,
-- tous les autres comptes (joueurs, spectateurs anonymes, comptes supprimés)
-- et les adresses de test autorisées hors fft.fr (allowed_emails).
--
-- Garde-fous :
--   - base vierge (vérifications GitHub, nouvel environnement) : aucun compte → rien à faire ;
--   - comptes présents mais stalpe@fft.fr introuvable ou non admin → erreur, rien n'est supprimé
--     (la migration est transactionnelle).
-- =====================================================================

do $$
declare
  v_admin uuid;
begin
  if not exists (select 1 from auth.users) then
    raise notice 'Base vierge : aucun nettoyage nécessaire.';
    return;
  end if;

  select u.id into v_admin
  from auth.users u
  join public.profiles p on p.id = u.id
  where lower(u.email) = 'stalpe@fft.fr' and p.role = 'admin';

  if v_admin is null then
    raise exception 'Nettoyage annulé : compte administrateur stalpe@fft.fr introuvable.';
  end if;

  -- Annonces et notifications
  delete from public.notifications;
  delete from public.announcements;

  -- Matchs classés, puis parties du compteur (joueurs des parties supprimés en cascade)
  delete from public.ranked_matches;
  delete from public.dart_games;

  -- Tournois : poules, tours, inscriptions, matchs, sets et départages supprimés en cascade
  delete from public.tournaments;

  -- Joueurs : tous sauf la fiche liée au compte administrateur
  delete from public.players where profile_id is distinct from v_admin;

  -- Elo : historique vidé, recalcul (à vide) demandé
  delete from public.elo_history;
  insert into public.elo_dirty (discipline) values ('mini_pong'), ('darts');

  -- Comptes : tous sauf l'administrateur (profils, accès spectateur et tentatives en cascade)
  delete from auth.users where id <> v_admin;

  -- Adresses de test autorisées hors domaine fft.fr
  delete from public.allowed_emails;

  raise notice 'Nettoyage terminé : seul le compte stalpe@fft.fr est conservé.';
end
$$;
