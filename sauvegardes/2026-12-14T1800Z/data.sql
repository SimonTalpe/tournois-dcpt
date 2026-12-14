SET session_replication_role = replica;

--
-- PostgreSQL database dump
--

-- \restrict Y6Q1pY6wnrWbbhSqYLVP0HdVZv62phabUpEtOlmN5fK1GBY1tDy6WHMPgAhpwex

-- Dumped from database version 17.12
-- Dumped by pg_dump version 17.12

SET statement_timeout = 0;
SET lock_timeout = 0;
SET idle_in_transaction_session_timeout = 0;
SET transaction_timeout = 0;
SET client_encoding = 'UTF8';
SET standard_conforming_strings = on;
SELECT pg_catalog.set_config('search_path', '', false);
SET check_function_bodies = false;
SET xmloption = content;
SET client_min_messages = warning;
SET row_security = off;

--
-- Data for Name: allowed_email_domains; Type: TABLE DATA; Schema: public; Owner: postgres
--

INSERT INTO "public"."allowed_email_domains" ("domain", "created_at") VALUES
	('fft.fr', '2026-11-18 19:20:23.271446+00');


--
-- Data for Name: allowed_emails; Type: TABLE DATA; Schema: public; Owner: postgres
--



--
-- Data for Name: profiles; Type: TABLE DATA; Schema: public; Owner: postgres
--

INSERT INTO "public"."profiles" ("id", "full_name", "role", "status", "must_change_password", "created_at", "updated_at") VALUES
	('26c76eac-b2de-4730-a34e-80a89ed20337', 'Simon Talpe', 'admin', 'active', false, '2026-11-18 19:34:32.351171+00', '2026-11-18 19:40:57.240137+00'),
	('ca6aec01-1789-48cd-b42c-54c2709fa6fc', 'Joueur supprimé', 'player', 'deleted', false, '2026-11-30 09:54:37.020502+00', '2026-11-30 21:03:46.424176+00'),
	('7288afae-c30d-43e3-a3dc-c6380bfe50ec', 'Antoine MARCHAL', 'player', 'active', false, '2026-12-01 11:30:23.054512+00', '2026-12-01 11:30:23.054512+00'),
	('411537ca-33a1-4135-ab77-e0fd099a20eb', 'Maëlle Fontanges', 'player', 'active', false, '2026-12-01 11:30:29.097139+00', '2026-12-01 11:30:29.097139+00'),
	('57a16896-93fd-46d5-945e-48333269f1c9', 'Philippe Sadeghian', 'player', 'active', false, '2026-12-01 11:30:51.868262+00', '2026-12-01 11:30:51.868262+00'),
	('5259301e-41d8-43e2-969f-d0a105dad7bc', 'Baptiste Garnier', 'player', 'active', false, '2026-12-01 11:32:01.62897+00', '2026-12-01 11:32:01.62897+00'),
	('d78f5608-28a1-4c8c-b44f-c050c6409812', 'Anne Nosengo', 'player', 'active', false, '2026-12-01 11:33:42.057362+00', '2026-12-01 11:33:42.057362+00'),
	('2be0980b-9981-4299-995d-e9915c4ee08c', 'Léo Merlin', 'player', 'active', false, '2026-12-01 11:35:22.078372+00', '2026-12-01 11:35:22.078372+00'),
	('8e7e1cfb-e74a-4032-91fa-4d14da549b5b', 'Mathis Brusseaux', 'player', 'active', false, '2026-12-01 11:41:42.594139+00', '2026-12-01 11:41:42.594139+00'),
	('0e58d0ed-89b0-434f-a69d-f13e6e0765a6', 'Alexis Heck', 'player', 'active', false, '2026-12-01 11:41:42.588301+00', '2026-12-01 11:41:42.588301+00'),
	('9192aeb7-ed95-423b-9b9c-f1e2eea40ba4', 'Baptiste DUTRUEL', 'player', 'active', false, '2026-12-01 11:42:23.319445+00', '2026-12-01 11:42:23.319445+00'),
	('de9d03ae-73af-4b66-87f4-92a256f0cfcc', 'Alexandre Carre', 'player', 'active', false, '2026-12-01 11:46:29.101692+00', '2026-12-01 11:46:29.101692+00'),
	('fe7448a8-ae31-4347-841c-1421511390d2', 'Guillaume BASTIDE', 'player', 'active', false, '2026-12-01 11:55:27.394145+00', '2026-12-01 11:55:27.394145+00'),
	('34184cb7-9c77-480e-82d7-29286ddb1915', 'Manon BAGUET', 'player', 'active', false, '2026-12-01 11:57:03.879352+00', '2026-12-01 11:57:03.879352+00'),
	('70d0b55c-3c45-4658-bdfc-8ca401f014ab', 'Vanessa AUBERT', 'player', 'active', false, '2026-12-01 11:58:51.104758+00', '2026-12-01 11:58:51.104758+00'),
	('6cb5d8bd-9798-4c0b-90c1-e162c2c3f24b', 'Romain Destaillats', 'player', 'active', false, '2026-12-01 12:12:29.743123+00', '2026-12-01 12:12:29.743123+00'),
	('504fe2e1-9860-48a8-a535-c93a20f935c1', 'Thomas Delpech-Pradelles', 'player', 'active', false, '2026-12-01 12:30:21.791521+00', '2026-12-01 12:30:21.791521+00'),
	('834efd42-c297-4b98-8675-c5472e14f272', 'Claire Soulabaille', 'player', 'active', false, '2026-12-01 12:30:46.060124+00', '2026-12-01 12:30:46.060124+00'),
	('6b29eed0-0917-4e09-be40-6c6b1d349c80', 'Paul Christin', 'player', 'active', false, '2026-12-01 14:56:24.866492+00', '2026-12-01 14:56:24.866492+00'),
	('e6f72591-7bf9-4724-8f9d-3a539e1d84d7', 'Adrien Trabelsi', 'player', 'active', false, '2026-12-01 15:58:55.370522+00', '2026-12-01 15:58:55.370522+00'),
	('2a6c820b-97c9-40ed-a20e-e4e34af7c36c', 'SOPHIE LECANET', 'player', 'active', false, '2026-12-01 16:25:09.190915+00', '2026-12-01 16:25:09.190915+00'),
	('44ce29a5-16ed-457d-990a-c329720680cc', 'Julie Akkaoui', 'player', 'active', false, '2026-12-02 09:58:46.543733+00', '2026-12-02 09:58:46.543733+00'),
	('ebb98f47-aea6-4029-8cc9-2078ff098d38', 'Maël Guengant', 'player', 'active', false, '2026-12-02 11:32:17.118605+00', '2026-12-02 11:32:17.118605+00'),
	('97b60607-6744-4c26-a99b-d2eb560231c1', 'Florent lamour', 'player', 'active', false, '2026-12-02 12:44:24.152491+00', '2026-12-02 12:44:24.152491+00'),
	('79a5244c-1868-4763-911e-b4ff8e78adcc', 'Simon VAN OVERBEKE', 'player', 'active', false, '2026-12-02 16:42:56.226046+00', '2026-12-02 16:42:56.226046+00'),
	('29349895-7332-4f7e-b53d-56282d81908e', 'Mathilde ballet', 'player', 'active', false, '2026-12-01 11:44:16.783571+00', '2026-12-07 11:21:37.721398+00'),
	('bc847be0-546e-4d60-8de7-8238fff5f060', 'GORRE Vincent', 'player', 'active', false, '2026-12-07 13:06:44.941178+00', '2026-12-07 13:06:44.941178+00'),
	('05656188-8101-4eea-9a6b-c9cde2aecb62', 'BUFFARD Catherine', 'player', 'active', false, '2026-12-07 15:42:47.824211+00', '2026-12-07 15:42:47.824211+00'),
	('6011b30a-c774-43ae-9ed1-588d84bd7973', 'Raphaëlle Touchard', 'player', 'active', false, '2026-12-08 09:41:51.734127+00', '2026-12-08 09:41:51.734127+00'),
	('cc071dbd-33bd-4ae9-8f4e-c01e6d1b1b6f', 'Hugo fourmond', 'player', 'active', false, '2026-12-08 20:12:03.368941+00', '2026-12-08 20:12:03.368941+00'),
	('44bcedee-c94e-4ab4-b60f-badd00fa52ba', 'Manon Pouilly', 'player', 'active', false, '2026-12-14 11:17:17.034799+00', '2026-12-14 11:17:17.034799+00');


--
-- Data for Name: announcements; Type: TABLE DATA; Schema: public; Owner: postgres
--



--
-- Data for Name: app_settings; Type: TABLE DATA; Schema: public; Owner: postgres
--

INSERT INTO "public"."app_settings" ("id", "spectator_code_hash", "spectator_code_version", "updated_at") VALUES
	(true, '$2a$06$KBdLX8UelRkC1h4q0zABC.lFABvr5tsg7KuXK45n0a/D8esDamsOi', 3, '2026-11-18 19:38:34.720436+00');


--
-- Data for Name: locations; Type: TABLE DATA; Schema: public; Owner: postgres
--

INSERT INTO "public"."locations" ("id", "name", "created_at") VALUES
	('eec6a691-2d66-4f6e-8c0c-f85b5b318f1e', '2e étage', '2026-11-18 22:40:02.864384+00'),
	('ce32d7dd-3630-4d27-b77b-5cfe26f7bfa8', '3e étage', '2026-11-18 22:40:02.864384+00');


--
-- Data for Name: tournaments; Type: TABLE DATA; Schema: public; Owner: postgres
--

INSERT INTO "public"."tournaments" ("id", "name", "description", "discipline", "format", "status", "pool_count", "qualifiers_per_pool", "qualifier_placement", "third_place", "consolation", "default_sets_to_win", "default_dart_start", "launched_at", "created_at", "updated_at", "default_dart_double_out", "qualification_wins", "qualification_losses", "qualification_pairing", "qualification_next_stage", "group_size", "group_qualifiers") VALUES
	('5c63c3b5-1138-4a87-9f56-2cf08d30b4a1', 'Tournoi d''hiver DCPT fléchettes', '', 'darts', 'qualification_knockout', 'in_progress', NULL, NULL, 'classic', true, false, 1, 301, '2026-12-01 11:19:53.352574+00', '2026-12-01 11:15:25.815358+00', '2026-12-01 11:20:58.29871+00', false, 1, 2, 'end_of_round', 'groups', 3, 2),
	('69e91975-cb49-4e59-80ec-be73b3ceec5a', 'Tournoi d''hiver DCPT mini-pong', '', 'mini_pong', 'qualification_knockout', 'in_progress', NULL, NULL, 'classic', true, false, 1, 301, '2026-12-01 11:27:08.71685+00', '2026-12-01 11:21:47.858059+00', '2026-12-01 11:27:08.71685+00', false, 1, 2, 'end_of_round', 'preliminary', NULL, NULL);


--
-- Data for Name: tournament_rounds; Type: TABLE DATA; Schema: public; Owner: postgres
--

INSERT INTO "public"."tournament_rounds" ("id", "tournament_id", "bracket", "round_number", "name", "sets_to_win", "dart_start", "plan_key", "dart_double_out") VALUES
	('e20b4560-041b-4664-acee-7ee6bc6463be', '5c63c3b5-1138-4a87-9f56-2cf08d30b4a1', 'qualification', 1, 'Round 1', 1, 301, 'qualification-1', false),
	('0cb7e981-bc5c-4d38-af90-34e86a9442da', '5c63c3b5-1138-4a87-9f56-2cf08d30b4a1', 'qualification', 2, 'Repêchage', 1, 301, 'qualification-2', false),
	('1876b60b-dbfe-411d-a0ef-c7d86c9546ca', '69e91975-cb49-4e59-80ec-be73b3ceec5a', 'qualification', 1, 'Round 1', 1, 301, 'qualification-1', false),
	('a4e8cdf6-3a44-413b-b98d-218ca5c510f0', '69e91975-cb49-4e59-80ec-be73b3ceec5a', 'qualification', 2, 'Repêchage', 1, 301, 'qualification-2', false);


--
-- Data for Name: match_groups; Type: TABLE DATA; Schema: public; Owner: postgres
--



--
-- Data for Name: players; Type: TABLE DATA; Schema: public; Owner: postgres
--

INSERT INTO "public"."players" ("id", "profile_id", "full_name", "created_at") VALUES
	('832314ec-c007-4137-b272-6afcb0df3cf3', 'd78f5608-28a1-4c8c-b44f-c050c6409812', 'Anne Nosengo', '2026-12-01 11:26:32.054747+00'),
	('55832cb4-991b-4233-9ff1-bd7b34141338', '2be0980b-9981-4299-995d-e9915c4ee08c', 'Léo Merlin', '2026-12-01 11:17:16.935721+00'),
	('398de761-78d8-4a37-b286-63c8d8048d03', '26c76eac-b2de-4730-a34e-80a89ed20337', 'Simon Talpe', '2026-11-18 21:02:28.050876+00'),
	('6ffca418-071b-4192-9779-66980004f399', '0e58d0ed-89b0-434f-a69d-f13e6e0765a6', 'Alexis Heck', '2026-12-01 11:17:33.883028+00'),
	('16ca2551-5f31-4466-9a7b-be444c449622', '29349895-7332-4f7e-b53d-56282d81908e', 'Mathilde ballet', '2026-12-01 11:19:32.56531+00'),
	('970c8674-cfab-4fb2-83b1-1e864189faaf', '8e7e1cfb-e74a-4032-91fa-4d14da549b5b', 'Mathis Brusseaux', '2026-12-01 11:18:21.066179+00'),
	('a6613387-c567-4f4b-9155-4bb0dc66537e', '9192aeb7-ed95-423b-9b9c-f1e2eea40ba4', 'Baptiste DUTRUEL', '2026-12-01 11:18:15.356138+00'),
	('a0fef746-bc03-4539-bb50-f6e02a88b51b', 'de9d03ae-73af-4b66-87f4-92a256f0cfcc', 'Alexandre Carre', '2026-12-01 11:19:37.260267+00'),
	('a6a697d3-628f-4cff-adb7-0f785f94eed3', '34184cb7-9c77-480e-82d7-29286ddb1915', 'Manon BAGUET', '2026-12-01 11:19:18.336073+00'),
	('bc0797ff-59be-40bc-bc1d-9b548f00a25f', 'fe7448a8-ae31-4347-841c-1421511390d2', 'Guillaume BASTIDE', '2026-12-01 11:16:37.150751+00'),
	('fe9990a4-c892-4c7c-9689-58fc869b5177', '70d0b55c-3c45-4658-bdfc-8ca401f014ab', 'Vanessa AUBERT', '2026-12-01 11:19:00.801153+00'),
	('c92e7b27-5d9c-42dd-8df0-38cbceccb4cf', '6cb5d8bd-9798-4c0b-90c1-e162c2c3f24b', 'Romain Destaillats', '2026-12-01 11:26:43.540629+00'),
	('5882c750-5e97-4e7c-a054-1ef81d997c77', '834efd42-c297-4b98-8675-c5472e14f272', 'Claire Soulabaille', '2026-12-01 11:26:38.176706+00'),
	('c065dafb-3e70-4afe-859c-a5c8e4797a58', '504fe2e1-9860-48a8-a535-c93a20f935c1', 'Thomas Delpech-Pradelles', '2026-12-01 11:18:10.614207+00'),
	('25722645-f9d1-4b28-8384-129a929dc9dd', '6b29eed0-0917-4e09-be40-6c6b1d349c80', 'Paul Christin', '2026-12-01 11:18:41.551999+00'),
	('f470a3c3-83be-40b7-9db1-3b66a021907d', 'e6f72591-7bf9-4724-8f9d-3a539e1d84d7', 'Adrien Trabelsi', '2026-12-01 11:26:47.572875+00'),
	('ff020e87-deca-45a3-94d7-e7023350c8a4', '2a6c820b-97c9-40ed-a20e-e4e34af7c36c', 'SOPHIE LECANET', '2026-12-01 11:18:56.110553+00'),
	('2e23cd9c-9467-49e1-84e6-0b7cf44add02', '44ce29a5-16ed-457d-990a-c329720680cc', 'Julie Akkaoui', '2026-12-01 11:19:08.89867+00'),
	('2c93feb7-8346-4bc1-ab12-86758f516904', '97b60607-6744-4c26-a99b-d2eb560231c1', 'Florent lamour', '2026-12-01 11:16:06.707714+00'),
	('a84a5628-7b89-40d1-a15b-0012c5039c0d', 'ebb98f47-aea6-4029-8cc9-2078ff098d38', 'Maël Guengant', '2026-12-01 11:17:22.348183+00'),
	('c690e662-3310-4537-a4cb-2d7fd99de4af', '79a5244c-1868-4763-911e-b4ff8e78adcc', 'Simon VAN OVERBEKE', '2026-12-01 11:17:01.941943+00'),
	('42b69116-41b2-4d7a-9469-23dca75061c1', NULL, 'May-Ly Coursan', '2026-12-07 12:55:28.177678+00'),
	('637558e5-9dd7-4699-94dc-39a050e6db23', 'bc847be0-546e-4d60-8de7-8238fff5f060', 'GORRE Vincent', '2026-12-01 11:17:26.786412+00'),
	('62926204-1c92-4fd5-8a8f-5125f1ae2386', '05656188-8101-4eea-9a6b-c9cde2aecb62', 'BUFFARD Catherine', '2026-12-01 11:15:44.329988+00'),
	('59758a00-3164-4e50-8fde-79001e0276bb', 'cc071dbd-33bd-4ae9-8f4e-c01e6d1b1b6f', 'Hugo fourmond', '2026-12-07 12:54:07.606113+00'),
	('d3a57db7-4408-4e20-bc5e-4ea7f067d8f4', '6011b30a-c774-43ae-9ed1-588d84bd7973', 'Raphaëlle Touchard', '2026-12-01 11:18:46.365936+00'),
	('48575b42-08fd-4c45-a87f-3fb0e53cd143', '44bcedee-c94e-4ab4-b60f-badd00fa52ba', 'Manon Pouilly', '2026-12-01 11:17:12.030591+00'),
	('4e067a29-f3c5-47ee-9598-44de95ad7281', 'ca6aec01-1789-48cd-b42c-54c2709fa6fc', 'Joueur supprimé', '2026-11-30 20:45:44.945485+00'),
	('8064933f-0adb-4e59-b58f-58e15aeefd37', NULL, 'Célia Lapierre', '2026-12-01 11:15:53.669608+00'),
	('18f10ef4-c569-481c-abc9-183b7e91e67f', NULL, 'Gustave Yonneau', '2026-12-01 11:16:00.012335+00'),
	('6daf56f5-2e2d-4751-aa7e-380098bf2207', NULL, 'Thais Argillier', '2026-12-01 11:16:23.180507+00'),
	('dede2207-9547-45dd-8095-6ccec83f570f', NULL, 'Julien Bouillon', '2026-12-01 11:16:56.821187+00'),
	('bbed40c2-3fb6-486f-b1b0-ebff4dc90c29', NULL, 'Marion Hebert', '2026-12-01 11:17:06.60379+00'),
	('62e5f808-98ee-4e9f-bb7c-61216118e1ff', NULL, 'Franck Sabatier', '2026-12-01 11:18:06.04608+00'),
	('c7b61aed-fbd6-4718-93ac-6f86b20b3dc2', NULL, 'Rémy Azémar', '2026-12-01 11:18:26.897796+00'),
	('4eb0b7de-b98a-42b2-a8b3-d0dd967965c2', NULL, 'Nicolas Maignan', '2026-12-01 11:18:30.967028+00'),
	('8d9327fc-493a-4a5f-971c-02c45d3c8d60', NULL, 'Rémy Barbosa', '2026-12-01 11:18:35.23321+00'),
	('ae9f9844-a2d1-4726-90c9-2acb2a4fdc5b', NULL, 'Antony Le Clezio', '2026-12-01 11:19:13.513218+00'),
	('2a76a020-afc5-4a99-a9bc-1e8238b52dc3', NULL, 'François Pareau', '2026-12-01 11:19:22.205701+00'),
	('b7e2424c-ecd8-4bef-bab6-8f21053059be', NULL, 'Stéphane Bonnet', '2026-12-01 11:19:27.909699+00'),
	('f641697a-433a-48b1-a45f-4b2cc2813b38', '7288afae-c30d-43e3-a3dc-c6380bfe50ec', 'Antoine MARCHAL', '2026-12-01 11:17:41.740314+00'),
	('e29fb47c-fda7-414e-a9c7-4208e55db170', '411537ca-33a1-4135-ab77-e0fd099a20eb', 'Maëlle Fontanges', '2026-12-01 11:18:00.502966+00'),
	('8eae6b7d-bed4-4d19-b2fe-e83a1b82a895', '5259301e-41d8-43e2-969f-d0a105dad7bc', 'Baptiste Garnier', '2026-12-01 11:16:45.0715+00'),
	('a0ae4ec4-862d-4517-bc6f-70f86e6e5454', '57a16896-93fd-46d5-945e-48333269f1c9', 'Philippe Sadeghian', '2026-12-01 11:18:51.886143+00');


--
-- Data for Name: pools; Type: TABLE DATA; Schema: public; Owner: postgres
--



--
-- Data for Name: matches; Type: TABLE DATA; Schema: public; Owner: postgres
--

INSERT INTO "public"."matches" ("id", "tournament_id", "round_id", "pool_id", "position", "plan_key", "home_player_id", "away_player_id", "winner_player_id", "status", "next_match_id", "next_slot", "loser_next_match_id", "loser_next_slot", "created_at", "updated_at", "result_by", "result_by_admin", "result_first_at", "result_at", "scheduled_at", "location_id", "schedule_by", "schedule_updated_at", "forfeit_player_id", "home_legs", "away_legs") VALUES
	('aa5d13d5-f0e6-4991-9e8b-a2fecc9b57ad', '5c63c3b5-1138-4a87-9f56-2cf08d30b4a1', 'e20b4560-041b-4664-acee-7ee6bc6463be', NULL, 3, 'qualification-1-3', 'c690e662-3310-4537-a4cb-2d7fd99de4af', '8d9327fc-493a-4a5f-971c-02c45d3c8d60', NULL, 'pending', NULL, NULL, NULL, NULL, '2026-12-01 11:19:53.352574+00', '2026-12-01 11:19:53.352574+00', NULL, false, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL),
	('d18221ad-f66f-49bf-bae6-4f92bc472912', '5c63c3b5-1138-4a87-9f56-2cf08d30b4a1', 'e20b4560-041b-4664-acee-7ee6bc6463be', NULL, 6, 'qualification-1-6', '62e5f808-98ee-4e9f-bb7c-61216118e1ff', '55832cb4-991b-4233-9ff1-bd7b34141338', NULL, 'pending', NULL, NULL, NULL, NULL, '2026-12-01 11:19:53.352574+00', '2026-12-01 11:19:53.352574+00', NULL, false, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL),
	('93353d3b-9a0f-4c02-9cb7-f8bca5182f3b', '5c63c3b5-1138-4a87-9f56-2cf08d30b4a1', 'e20b4560-041b-4664-acee-7ee6bc6463be', NULL, 14, 'qualification-1-14', 'd3a57db7-4408-4e20-bc5e-4ea7f067d8f4', '6ffca418-071b-4192-9779-66980004f399', NULL, 'pending', NULL, NULL, NULL, NULL, '2026-12-01 11:19:53.352574+00', '2026-12-01 11:19:53.352574+00', NULL, false, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL),
	('2a1cfda1-d723-4e93-9984-defc79228543', '5c63c3b5-1138-4a87-9f56-2cf08d30b4a1', 'e20b4560-041b-4664-acee-7ee6bc6463be', NULL, 19, 'qualification-1-19', 'a0fef746-bc03-4539-bb50-f6e02a88b51b', NULL, 'a0fef746-bc03-4539-bb50-f6e02a88b51b', 'bye', NULL, NULL, NULL, NULL, '2026-12-01 11:19:53.352574+00', '2026-12-01 11:20:47.272067+00', NULL, false, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL),
	('ebbd0051-6c10-454d-83a2-01a409a13874', '69e91975-cb49-4e59-80ec-be73b3ceec5a', '1876b60b-dbfe-411d-a0ef-c7d86c9546ca', NULL, 1, 'qualification-1-1', '55832cb4-991b-4233-9ff1-bd7b34141338', 'a84a5628-7b89-40d1-a15b-0012c5039c0d', NULL, 'pending', NULL, NULL, NULL, NULL, '2026-12-01 11:27:08.71685+00', '2026-12-01 11:27:08.71685+00', NULL, false, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL),
	('fc162663-98b4-4c7c-b5dd-7c2d61c4cc73', '69e91975-cb49-4e59-80ec-be73b3ceec5a', '1876b60b-dbfe-411d-a0ef-c7d86c9546ca', NULL, 2, 'qualification-1-2', '8064933f-0adb-4e59-b58f-58e15aeefd37', 'd3a57db7-4408-4e20-bc5e-4ea7f067d8f4', NULL, 'pending', NULL, NULL, NULL, NULL, '2026-12-01 11:27:08.71685+00', '2026-12-01 11:27:08.71685+00', NULL, false, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL),
	('794e8584-f716-4869-95a3-2be2893b1126', '69e91975-cb49-4e59-80ec-be73b3ceec5a', '1876b60b-dbfe-411d-a0ef-c7d86c9546ca', NULL, 3, 'qualification-1-3', '62e5f808-98ee-4e9f-bb7c-61216118e1ff', 'a6613387-c567-4f4b-9155-4bb0dc66537e', NULL, 'pending', NULL, NULL, NULL, NULL, '2026-12-01 11:27:08.71685+00', '2026-12-01 11:27:08.71685+00', NULL, false, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL),
	('3c64b5d4-bf4d-499d-9b55-f9b41f484be0', '69e91975-cb49-4e59-80ec-be73b3ceec5a', '1876b60b-dbfe-411d-a0ef-c7d86c9546ca', NULL, 6, 'qualification-1-6', '2e23cd9c-9467-49e1-84e6-0b7cf44add02', 'c92e7b27-5d9c-42dd-8df0-38cbceccb4cf', NULL, 'pending', NULL, NULL, NULL, NULL, '2026-12-01 11:27:08.71685+00', '2026-12-01 11:27:08.71685+00', NULL, false, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL),
	('1757b64f-f95a-46fd-ac48-02343daa7cc6', '69e91975-cb49-4e59-80ec-be73b3ceec5a', '1876b60b-dbfe-411d-a0ef-c7d86c9546ca', NULL, 8, 'qualification-1-8', '6ffca418-071b-4192-9779-66980004f399', '2c93feb7-8346-4bc1-ab12-86758f516904', NULL, 'pending', NULL, NULL, NULL, NULL, '2026-12-01 11:27:08.71685+00', '2026-12-01 11:27:08.71685+00', NULL, false, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL),
	('6060c11b-4a92-4047-bcb7-a55b552b1848', '69e91975-cb49-4e59-80ec-be73b3ceec5a', '1876b60b-dbfe-411d-a0ef-c7d86c9546ca', NULL, 9, 'qualification-1-9', 'c690e662-3310-4537-a4cb-2d7fd99de4af', 'c7b61aed-fbd6-4718-93ac-6f86b20b3dc2', NULL, 'pending', NULL, NULL, NULL, NULL, '2026-12-01 11:27:08.71685+00', '2026-12-01 11:27:08.71685+00', NULL, false, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL),
	('4276c597-5600-44ac-ab58-78234ff412a5', '69e91975-cb49-4e59-80ec-be73b3ceec5a', '1876b60b-dbfe-411d-a0ef-c7d86c9546ca', NULL, 12, 'qualification-1-12', '4eb0b7de-b98a-42b2-a8b3-d0dd967965c2', '637558e5-9dd7-4699-94dc-39a050e6db23', NULL, 'pending', NULL, NULL, NULL, NULL, '2026-12-01 11:27:08.71685+00', '2026-12-01 11:27:08.71685+00', NULL, false, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL),
	('181ec1cd-eb93-481a-802b-62c70bc85cc2', '69e91975-cb49-4e59-80ec-be73b3ceec5a', '1876b60b-dbfe-411d-a0ef-c7d86c9546ca', NULL, 14, 'qualification-1-14', '18f10ef4-c569-481c-abc9-183b7e91e67f', 'bbed40c2-3fb6-486f-b1b0-ebff4dc90c29', NULL, 'pending', NULL, NULL, NULL, NULL, '2026-12-01 11:27:08.71685+00', '2026-12-01 11:27:08.71685+00', NULL, false, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL),
	('837866c7-7c71-4896-b373-4c0f185589b4', '69e91975-cb49-4e59-80ec-be73b3ceec5a', '1876b60b-dbfe-411d-a0ef-c7d86c9546ca', NULL, 17, 'qualification-1-17', 'dede2207-9547-45dd-8095-6ccec83f570f', '48575b42-08fd-4c45-a87f-3fb0e53cd143', NULL, 'pending', NULL, NULL, NULL, NULL, '2026-12-01 11:27:08.71685+00', '2026-12-01 11:27:08.71685+00', NULL, false, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL),
	('8042cde1-e4f3-48d9-aada-cc936a4fe0ab', '69e91975-cb49-4e59-80ec-be73b3ceec5a', '1876b60b-dbfe-411d-a0ef-c7d86c9546ca', NULL, 11, 'qualification-1-11', '25722645-f9d1-4b28-8384-129a929dc9dd', 'bc0797ff-59be-40bc-bc1d-9b548f00a25f', NULL, 'pending', NULL, NULL, NULL, NULL, '2026-12-01 11:27:08.71685+00', '2026-12-14 10:46:07.864835+00', NULL, false, NULL, NULL, '2026-12-15 12:30:00+00', 'ce32d7dd-3630-4d27-b77b-5cfe26f7bfa8', '6b29eed0-0917-4e09-be40-6c6b1d349c80', '2026-12-14 10:46:07.864835+00', NULL, NULL, NULL),
	('f0965c6c-7548-4e87-b4fa-6547cd3ba7f3', '69e91975-cb49-4e59-80ec-be73b3ceec5a', '1876b60b-dbfe-411d-a0ef-c7d86c9546ca', NULL, 10, 'qualification-1-10', 'f470a3c3-83be-40b7-9db1-3b66a021907d', '5882c750-5e97-4e7c-a054-1ef81d997c77', 'f470a3c3-83be-40b7-9db1-3b66a021907d', 'played', NULL, NULL, NULL, NULL, '2026-12-01 11:27:08.71685+00', '2026-12-01 16:48:45.086319+00', 'e6f72591-7bf9-4724-8f9d-3a539e1d84d7', false, '2026-12-01 16:48:45.086319+00', '2026-12-01 16:48:45.086319+00', NULL, NULL, NULL, NULL, NULL, NULL, NULL),
	('8eb90001-0d4b-4275-9f7e-b0f24464462c', '69e91975-cb49-4e59-80ec-be73b3ceec5a', '1876b60b-dbfe-411d-a0ef-c7d86c9546ca', NULL, 5, 'qualification-1-5', 'c065dafb-3e70-4afe-859c-a5c8e4797a58', '832314ec-c007-4137-b272-6afcb0df3cf3', 'c065dafb-3e70-4afe-859c-a5c8e4797a58', 'played', NULL, NULL, NULL, NULL, '2026-12-01 11:27:08.71685+00', '2026-12-04 12:13:00.674317+00', '504fe2e1-9860-48a8-a535-c93a20f935c1', false, '2026-12-04 12:13:00.674317+00', '2026-12-04 12:13:00.674317+00', '2026-12-04 12:00:00+00', 'ce32d7dd-3630-4d27-b77b-5cfe26f7bfa8', 'd78f5608-28a1-4c8c-b44f-c050c6409812', '2026-12-01 11:39:26.216583+00', NULL, NULL, NULL),
	('b9397790-cd39-4085-bc1e-77b58af3c93c', '5c63c3b5-1138-4a87-9f56-2cf08d30b4a1', 'e20b4560-041b-4664-acee-7ee6bc6463be', NULL, 13, 'qualification-1-13', '62926204-1c92-4fd5-8a8f-5125f1ae2386', '398de761-78d8-4a37-b286-63c8d8048d03', '398de761-78d8-4a37-b286-63c8d8048d03', 'played', NULL, NULL, NULL, NULL, '2026-12-01 11:19:53.352574+00', '2026-12-07 12:37:09.050808+00', '26c76eac-b2de-4730-a34e-80a89ed20337', true, '2026-12-07 12:37:09.050808+00', '2026-12-07 12:37:09.050808+00', '2026-12-07 12:15:00+00', 'eec6a691-2d66-4f6e-8c0c-f85b5b318f1e', '26c76eac-b2de-4730-a34e-80a89ed20337', '2026-12-01 15:09:30.383088+00', NULL, 0, 1),
	('36f62790-a6ec-4e1f-a4cb-e48e9251b585', '5c63c3b5-1138-4a87-9f56-2cf08d30b4a1', 'e20b4560-041b-4664-acee-7ee6bc6463be', NULL, 10, 'qualification-1-10', 'b7e2424c-ecd8-4bef-bab6-8f21053059be', '16ca2551-5f31-4466-9a7b-be444c449622', '16ca2551-5f31-4466-9a7b-be444c449622', 'played', NULL, NULL, NULL, NULL, '2026-12-01 11:19:53.352574+00', '2026-12-02 16:51:12.268174+00', '26c76eac-b2de-4730-a34e-80a89ed20337', true, '2026-12-02 16:51:12.268174+00', '2026-12-02 16:51:12.268174+00', NULL, NULL, NULL, NULL, NULL, 0, 1),
	('56d4325f-95bc-4f1e-8a8c-9ce005929c8a', '5c63c3b5-1138-4a87-9f56-2cf08d30b4a1', 'e20b4560-041b-4664-acee-7ee6bc6463be', NULL, 8, 'qualification-1-8', 'c065dafb-3e70-4afe-859c-a5c8e4797a58', '8eae6b7d-bed4-4d19-b2fe-e83a1b82a895', 'c065dafb-3e70-4afe-859c-a5c8e4797a58', 'played', NULL, NULL, NULL, NULL, '2026-12-01 11:19:53.352574+00', '2026-12-03 16:59:07.014649+00', '5259301e-41d8-43e2-969f-d0a105dad7bc', false, '2026-12-03 16:59:07.014649+00', '2026-12-03 16:59:07.014649+00', NULL, NULL, NULL, NULL, NULL, 1, 0),
	('e43f64cd-0ebd-49a1-9843-8eee99727b6d', '69e91975-cb49-4e59-80ec-be73b3ceec5a', '1876b60b-dbfe-411d-a0ef-c7d86c9546ca', NULL, 13, 'qualification-1-13', '8eae6b7d-bed4-4d19-b2fe-e83a1b82a895', '8d9327fc-493a-4a5f-971c-02c45d3c8d60', '8eae6b7d-bed4-4d19-b2fe-e83a1b82a895', 'played', NULL, NULL, NULL, NULL, '2026-12-01 11:27:08.71685+00', '2026-12-14 13:10:29.5297+00', '5259301e-41d8-43e2-969f-d0a105dad7bc', false, '2026-12-14 13:10:29.5297+00', '2026-12-14 13:10:29.5297+00', NULL, NULL, NULL, NULL, NULL, NULL, NULL),
	('53a538a7-9c2b-416b-b48c-3fb6eb9f697a', '5c63c3b5-1138-4a87-9f56-2cf08d30b4a1', 'e20b4560-041b-4664-acee-7ee6bc6463be', NULL, 5, 'qualification-1-5', 'fe9990a4-c892-4c7c-9689-58fc869b5177', 'e29fb47c-fda7-414e-a9c7-4208e55db170', 'fe9990a4-c892-4c7c-9689-58fc869b5177', 'played', NULL, NULL, NULL, NULL, '2026-12-01 11:19:53.352574+00', '2026-12-02 12:44:49.512741+00', '70d0b55c-3c45-4658-bdfc-8ca401f014ab', false, '2026-12-02 12:44:49.512741+00', '2026-12-02 12:44:49.512741+00', '2026-12-02 12:30:00+00', 'eec6a691-2d66-4f6e-8c0c-f85b5b318f1e', '70d0b55c-3c45-4658-bdfc-8ca401f014ab', '2026-12-01 12:26:32.094774+00', NULL, 1, 0),
	('60cbd0fb-5930-4b27-9295-89a7163321a6', '5c63c3b5-1138-4a87-9f56-2cf08d30b4a1', 'e20b4560-041b-4664-acee-7ee6bc6463be', NULL, 2, 'qualification-1-2', '8064933f-0adb-4e59-b58f-58e15aeefd37', 'bc0797ff-59be-40bc-bc1d-9b548f00a25f', NULL, 'pending', NULL, NULL, NULL, NULL, '2026-12-01 11:19:53.352574+00', '2026-12-02 10:04:22.48177+00', NULL, false, NULL, NULL, '2026-12-15 12:30:00+00', 'eec6a691-2d66-4f6e-8c0c-f85b5b318f1e', 'fe7448a8-ae31-4347-841c-1421511390d2', '2026-12-02 10:04:22.48177+00', NULL, NULL, NULL),
	('01c19b1d-6e6f-4e9f-a9e6-d5b67ea7bb3a', '5c63c3b5-1138-4a87-9f56-2cf08d30b4a1', 'e20b4560-041b-4664-acee-7ee6bc6463be', NULL, 15, 'qualification-1-15', 'c7b61aed-fbd6-4718-93ac-6f86b20b3dc2', 'ff020e87-deca-45a3-94d7-e7023350c8a4', 'c7b61aed-fbd6-4718-93ac-6f86b20b3dc2', 'played', NULL, NULL, NULL, NULL, '2026-12-01 11:19:53.352574+00', '2026-12-07 12:50:22.051763+00', '26c76eac-b2de-4730-a34e-80a89ed20337', true, '2026-12-07 12:50:22.051763+00', '2026-12-07 12:50:22.051763+00', NULL, NULL, NULL, NULL, NULL, 1, 0),
	('33373819-697b-4d8c-a8f0-aabb28786cf8', '5c63c3b5-1138-4a87-9f56-2cf08d30b4a1', 'e20b4560-041b-4664-acee-7ee6bc6463be', NULL, 16, 'qualification-1-16', '25722645-f9d1-4b28-8384-129a929dc9dd', '2a76a020-afc5-4a99-a9bc-1e8238b52dc3', '2a76a020-afc5-4a99-a9bc-1e8238b52dc3', 'played', NULL, NULL, NULL, NULL, '2026-12-01 11:19:53.352574+00', '2026-12-07 12:52:38.99999+00', '6b29eed0-0917-4e09-be40-6c6b1d349c80', false, '2026-12-07 12:52:38.99999+00', '2026-12-07 12:52:38.99999+00', NULL, NULL, NULL, NULL, NULL, 0, 1),
	('0d2d4dbb-9b09-4eb1-aa8f-c6139d2f4bb2', '69e91975-cb49-4e59-80ec-be73b3ceec5a', '1876b60b-dbfe-411d-a0ef-c7d86c9546ca', NULL, 16, 'qualification-1-16', 'a0fef746-bc03-4539-bb50-f6e02a88b51b', 'a0ae4ec4-862d-4517-bc6f-70f86e6e5454', 'a0fef746-bc03-4539-bb50-f6e02a88b51b', 'played', NULL, NULL, NULL, NULL, '2026-12-01 11:27:08.71685+00', '2026-12-10 11:01:14.058817+00', 'de9d03ae-73af-4b66-87f4-92a256f0cfcc', false, '2026-12-10 11:01:14.058817+00', '2026-12-10 11:01:14.058817+00', '2026-12-09 11:15:00+00', 'ce32d7dd-3630-4d27-b77b-5cfe26f7bfa8', '57a16896-93fd-46d5-945e-48333269f1c9', '2026-12-01 11:44:21.346111+00', NULL, NULL, NULL),
	('195d1a86-7a9d-467e-b85f-b67b64a76d30', '5c63c3b5-1138-4a87-9f56-2cf08d30b4a1', 'e20b4560-041b-4664-acee-7ee6bc6463be', NULL, 1, 'qualification-1-1', 'bbed40c2-3fb6-486f-b1b0-ebff4dc90c29', 'a0ae4ec4-862d-4517-bc6f-70f86e6e5454', 'a0ae4ec4-862d-4517-bc6f-70f86e6e5454', 'played', NULL, NULL, NULL, NULL, '2026-12-01 11:19:53.352574+00', '2026-12-01 17:39:19.096817+00', '57a16896-93fd-46d5-945e-48333269f1c9', false, '2026-12-01 17:39:19.096817+00', '2026-12-01 17:39:19.096817+00', '2026-12-01 16:30:00+00', 'ce32d7dd-3630-4d27-b77b-5cfe26f7bfa8', '57a16896-93fd-46d5-945e-48333269f1c9', '2026-12-01 17:38:54.675351+00', NULL, 0, 1),
	('1ec847a6-e6d5-4376-96f2-43d34b926c49', '5c63c3b5-1138-4a87-9f56-2cf08d30b4a1', 'e20b4560-041b-4664-acee-7ee6bc6463be', NULL, 17, 'qualification-1-17', 'a84a5628-7b89-40d1-a15b-0012c5039c0d', 'a6a697d3-628f-4cff-adb7-0f785f94eed3', NULL, 'pending', NULL, NULL, NULL, NULL, '2026-12-01 11:19:53.352574+00', '2026-12-02 16:00:53.862396+00', NULL, false, NULL, NULL, '2026-12-10 12:30:00+00', 'eec6a691-2d66-4f6e-8c0c-f85b5b318f1e', '34184cb7-9c77-480e-82d7-29286ddb1915', '2026-12-02 16:00:53.862396+00', NULL, NULL, NULL),
	('8097e85e-5915-41cc-8906-e7c7495de3b6', '69e91975-cb49-4e59-80ec-be73b3ceec5a', '1876b60b-dbfe-411d-a0ef-c7d86c9546ca', NULL, 4, 'qualification-1-4', '398de761-78d8-4a37-b286-63c8d8048d03', 'f641697a-433a-48b1-a45f-4b2cc2813b38', '398de761-78d8-4a37-b286-63c8d8048d03', 'played', NULL, NULL, NULL, NULL, '2026-12-01 11:27:08.71685+00', '2026-12-02 12:44:13.460903+00', '26c76eac-b2de-4730-a34e-80a89ed20337', true, '2026-12-02 12:44:13.460903+00', '2026-12-02 12:44:13.460903+00', '2026-12-02 12:30:00+00', 'eec6a691-2d66-4f6e-8c0c-f85b5b318f1e', '26c76eac-b2de-4730-a34e-80a89ed20337', '2026-12-01 12:29:21.27556+00', NULL, NULL, NULL),
	('94729d01-f253-4dc2-ac0b-a42112915e3f', '5c63c3b5-1138-4a87-9f56-2cf08d30b4a1', 'e20b4560-041b-4664-acee-7ee6bc6463be', NULL, 7, 'qualification-1-7', '42b69116-41b2-4d7a-9469-23dca75061c1', 'dede2207-9547-45dd-8095-6ccec83f570f', NULL, 'pending', NULL, NULL, NULL, NULL, '2026-12-01 11:19:53.352574+00', '2026-12-07 12:55:28.331173+00', NULL, false, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL),
	('d5a1def2-8a5b-4fbb-acb7-54adf648692e', '5c63c3b5-1138-4a87-9f56-2cf08d30b4a1', 'e20b4560-041b-4664-acee-7ee6bc6463be', NULL, 18, 'qualification-1-18', '2c93feb7-8346-4bc1-ab12-86758f516904', '637558e5-9dd7-4699-94dc-39a050e6db23', '2c93feb7-8346-4bc1-ab12-86758f516904', 'played', NULL, NULL, NULL, NULL, '2026-12-01 11:19:53.352574+00', '2026-12-08 23:09:00.678779+00', '26c76eac-b2de-4730-a34e-80a89ed20337', true, '2026-12-08 23:09:00.678779+00', '2026-12-08 23:09:00.678779+00', NULL, NULL, NULL, NULL, NULL, 1, 0),
	('cac1ca95-9b22-44fb-9efa-6c34272e5508', '5c63c3b5-1138-4a87-9f56-2cf08d30b4a1', 'e20b4560-041b-4664-acee-7ee6bc6463be', NULL, 12, 'qualification-1-12', '4eb0b7de-b98a-42b2-a8b3-d0dd967965c2', '2e23cd9c-9467-49e1-84e6-0b7cf44add02', '2e23cd9c-9467-49e1-84e6-0b7cf44add02', 'played', NULL, NULL, NULL, NULL, '2026-12-01 11:19:53.352574+00', '2026-12-07 16:21:48.172323+00', '26c76eac-b2de-4730-a34e-80a89ed20337', true, '2026-12-07 16:21:48.172323+00', '2026-12-07 16:21:48.172323+00', NULL, NULL, NULL, NULL, NULL, 0, 1),
	('529045b6-f4d7-4265-b324-6ab7377eef09', '69e91975-cb49-4e59-80ec-be73b3ceec5a', '1876b60b-dbfe-411d-a0ef-c7d86c9546ca', NULL, 15, 'qualification-1-15', '970c8674-cfab-4fb2-83b1-1e864189faaf', '62926204-1c92-4fd5-8a8f-5125f1ae2386', '970c8674-cfab-4fb2-83b1-1e864189faaf', 'played', NULL, NULL, NULL, NULL, '2026-12-01 11:27:08.71685+00', '2026-12-08 12:22:00.146401+00', '8e7e1cfb-e74a-4032-91fa-4d14da549b5b', false, '2026-12-08 12:22:00.146401+00', '2026-12-08 12:22:00.146401+00', '2026-12-08 12:00:00+00', 'ce32d7dd-3630-4d27-b77b-5cfe26f7bfa8', '8e7e1cfb-e74a-4032-91fa-4d14da549b5b', '2026-12-07 09:06:31.974758+00', NULL, NULL, NULL),
	('18cf7545-6d5f-49e5-8d9f-6f2eea9b665a', '5c63c3b5-1138-4a87-9f56-2cf08d30b4a1', 'e20b4560-041b-4664-acee-7ee6bc6463be', NULL, 4, 'qualification-1-4', '18f10ef4-c569-481c-abc9-183b7e91e67f', 'a6613387-c567-4f4b-9155-4bb0dc66537e', NULL, 'pending', NULL, NULL, NULL, NULL, '2026-12-01 11:19:53.352574+00', '2026-12-09 10:33:25.541576+00', NULL, false, NULL, NULL, '2026-12-21 12:15:00+00', NULL, '9192aeb7-ed95-423b-9b9c-f1e2eea40ba4', '2026-12-09 10:33:25.541576+00', NULL, NULL, NULL),
	('88d0c809-5c1a-4e83-aa83-35f04cd303a7', '69e91975-cb49-4e59-80ec-be73b3ceec5a', '1876b60b-dbfe-411d-a0ef-c7d86c9546ca', NULL, 7, 'qualification-1-7', '59758a00-3164-4e50-8fde-79001e0276bb', 'e29fb47c-fda7-414e-a9c7-4208e55db170', NULL, 'pending', NULL, NULL, NULL, NULL, '2026-12-01 11:27:08.71685+00', '2026-12-09 15:42:20.716672+00', NULL, false, NULL, NULL, '2026-12-16 12:00:00+00', 'ce32d7dd-3630-4d27-b77b-5cfe26f7bfa8', '411537ca-33a1-4135-ab77-e0fd099a20eb', '2026-12-09 15:42:20.716672+00', NULL, NULL, NULL),
	('3b2f7f63-a942-479b-857e-8cf311be52d8', '5c63c3b5-1138-4a87-9f56-2cf08d30b4a1', 'e20b4560-041b-4664-acee-7ee6bc6463be', NULL, 9, 'qualification-1-9', '970c8674-cfab-4fb2-83b1-1e864189faaf', 'ae9f9844-a2d1-4726-90c9-2acb2a4fdc5b', '970c8674-cfab-4fb2-83b1-1e864189faaf', 'played', NULL, NULL, NULL, NULL, '2026-12-01 11:19:53.352574+00', '2026-12-10 08:59:56.02378+00', '8e7e1cfb-e74a-4032-91fa-4d14da549b5b', false, '2026-12-10 08:59:56.02378+00', '2026-12-10 08:59:56.02378+00', '2026-12-03 12:30:00+00', 'ce32d7dd-3630-4d27-b77b-5cfe26f7bfa8', '8e7e1cfb-e74a-4032-91fa-4d14da549b5b', '2026-12-01 15:18:34.708533+00', NULL, 1, 0),
	('573087d8-5d80-4038-82f9-b8d286f54a7f', '5c63c3b5-1138-4a87-9f56-2cf08d30b4a1', 'e20b4560-041b-4664-acee-7ee6bc6463be', NULL, 11, 'qualification-1-11', 'f641697a-433a-48b1-a45f-4b2cc2813b38', '48575b42-08fd-4c45-a87f-3fb0e53cd143', NULL, 'pending', NULL, NULL, NULL, NULL, '2026-12-01 11:19:53.352574+00', '2026-12-14 13:21:48.21836+00', NULL, false, NULL, NULL, '2026-12-15 12:30:00+00', 'ce32d7dd-3630-4d27-b77b-5cfe26f7bfa8', '7288afae-c30d-43e3-a3dc-c6380bfe50ec', '2026-12-14 13:21:48.21836+00', NULL, NULL, NULL);


--
-- Data for Name: pool_tiebreaks; Type: TABLE DATA; Schema: public; Owner: postgres
--



--
-- Data for Name: dart_games; Type: TABLE DATA; Schema: public; Owner: postgres
--

INSERT INTO "public"."dart_games" ("id", "created_by", "start_score", "double_out", "status", "player_count", "started_at", "ended_at", "match_id", "leg_number", "tiebreak_id", "group_id") VALUES
	('5100d7d5-1657-43a0-a9a0-26e98685cab7', '26c76eac-b2de-4730-a34e-80a89ed20337', 301, false, 'finished', 2, '2026-12-07 12:27:02.603+00', '2026-12-07 12:37:09.050808+00', 'b9397790-cd39-4085-bc1e-77b58af3c93c', 1, NULL, NULL),
	('4deadcc7-c35a-405f-a8b9-27542613aa40', '26c76eac-b2de-4730-a34e-80a89ed20337', 301, false, 'finished', 2, '2026-12-07 12:37:44.638+00', '2026-12-07 12:50:22.051763+00', '01c19b1d-6e6f-4e9f-a9e6-d5b67ea7bb3a', 1, NULL, NULL),
	('16616971-ce6e-4f98-902a-95c7f9d76d8a', '26c76eac-b2de-4730-a34e-80a89ed20337', 301, false, 'finished', 2, '2026-12-08 23:00:25.198+00', '2026-12-08 23:09:00.678779+00', 'd5a1def2-8a5b-4fbb-acb7-54adf648692e', 1, NULL, NULL);


--
-- Data for Name: dart_game_players; Type: TABLE DATA; Schema: public; Owner: postgres
--

INSERT INTO "public"."dart_game_players" ("game_id", "player_id", "turn_order", "rank", "finished", "remaining", "darts", "points") VALUES
	('5100d7d5-1657-43a0-a9a0-26e98685cab7', '62926204-1c92-4fd5-8a8f-5125f1ae2386', 1, 2, false, 7, 25, 294),
	('5100d7d5-1657-43a0-a9a0-26e98685cab7', '398de761-78d8-4a37-b286-63c8d8048d03', 2, 1, true, 0, 25, 301),
	('4deadcc7-c35a-405f-a8b9-27542613aa40', 'c7b61aed-fbd6-4718-93ac-6f86b20b3dc2', 1, 1, true, 0, 39, 301),
	('4deadcc7-c35a-405f-a8b9-27542613aa40', 'ff020e87-deca-45a3-94d7-e7023350c8a4', 2, 2, false, 13, 42, 288),
	('16616971-ce6e-4f98-902a-95c7f9d76d8a', '2c93feb7-8346-4bc1-ab12-86758f516904', 1, 1, true, 0, 16, 301),
	('16616971-ce6e-4f98-902a-95c7f9d76d8a', '637558e5-9dd7-4699-94dc-39a050e6db23', 2, 2, false, 24, 18, 277);


--
-- Data for Name: elo_dirty; Type: TABLE DATA; Schema: public; Owner: postgres
--

INSERT INTO "public"."elo_dirty" ("id", "discipline", "created_at") OVERRIDING SYSTEM VALUE VALUES
	(486, 'darts', '2026-12-14 13:16:44.113084+00');


--
-- Data for Name: elo_history; Type: TABLE DATA; Schema: public; Owner: postgres
--

INSERT INTO "public"."elo_history" ("discipline", "player_id", "seq", "source", "match_id", "played_at", "opponent_player_id", "won", "rating_before", "rating_after", "delta") VALUES
	('darts', 'a0ae4ec4-862d-4517-bc6f-70f86e6e5454', 1, 'tournament', '195d1a86-7a9d-467e-b85f-b67b64a76d30', '2026-12-01 17:39:19.096817+00', 'bbed40c2-3fb6-486f-b1b0-ebff4dc90c29', true, 1200, 1220, 20),
	('darts', 'fe9990a4-c892-4c7c-9689-58fc869b5177', 1, 'tournament', '53a538a7-9c2b-416b-b48c-3fb6eb9f697a', '2026-12-02 12:44:49.512741+00', 'e29fb47c-fda7-414e-a9c7-4208e55db170', true, 1200, 1220, 20),
	('darts', 'e29fb47c-fda7-414e-a9c7-4208e55db170', 1, 'tournament', '53a538a7-9c2b-416b-b48c-3fb6eb9f697a', '2026-12-02 12:44:49.512741+00', 'fe9990a4-c892-4c7c-9689-58fc869b5177', false, 1200, 1180, -20),
	('darts', '16ca2551-5f31-4466-9a7b-be444c449622', 1, 'tournament', '36f62790-a6ec-4e1f-a4cb-e48e9251b585', '2026-12-02 16:51:12.268174+00', 'b7e2424c-ecd8-4bef-bab6-8f21053059be', true, 1200, 1220, 20),
	('darts', 'c065dafb-3e70-4afe-859c-a5c8e4797a58', 1, 'tournament', '56d4325f-95bc-4f1e-8a8c-9ce005929c8a', '2026-12-03 16:59:07.014649+00', '8eae6b7d-bed4-4d19-b2fe-e83a1b82a895', true, 1200, 1220, 20),
	('darts', '8eae6b7d-bed4-4d19-b2fe-e83a1b82a895', 1, 'tournament', '56d4325f-95bc-4f1e-8a8c-9ce005929c8a', '2026-12-03 16:59:07.014649+00', 'c065dafb-3e70-4afe-859c-a5c8e4797a58', false, 1200, 1180, -20),
	('darts', '62926204-1c92-4fd5-8a8f-5125f1ae2386', 1, 'tournament', 'b9397790-cd39-4085-bc1e-77b58af3c93c', '2026-12-07 12:37:09.050808+00', '398de761-78d8-4a37-b286-63c8d8048d03', false, 1200, 1180, -20),
	('darts', '398de761-78d8-4a37-b286-63c8d8048d03', 1, 'tournament', 'b9397790-cd39-4085-bc1e-77b58af3c93c', '2026-12-07 12:37:09.050808+00', '62926204-1c92-4fd5-8a8f-5125f1ae2386', true, 1200, 1220, 20),
	('darts', 'ff020e87-deca-45a3-94d7-e7023350c8a4', 1, 'tournament', '01c19b1d-6e6f-4e9f-a9e6-d5b67ea7bb3a', '2026-12-07 12:50:22.051763+00', 'c7b61aed-fbd6-4718-93ac-6f86b20b3dc2', false, 1200, 1180, -20),
	('darts', '25722645-f9d1-4b28-8384-129a929dc9dd', 1, 'tournament', '33373819-697b-4d8c-a8f0-aabb28786cf8', '2026-12-07 12:52:38.99999+00', '2a76a020-afc5-4a99-a9bc-1e8238b52dc3', false, 1200, 1180, -20),
	('darts', '2e23cd9c-9467-49e1-84e6-0b7cf44add02', 1, 'tournament', 'cac1ca95-9b22-44fb-9efa-6c34272e5508', '2026-12-07 16:21:48.172323+00', '4eb0b7de-b98a-42b2-a8b3-d0dd967965c2', true, 1200, 1220, 20),
	('darts', '2c93feb7-8346-4bc1-ab12-86758f516904', 1, 'tournament', 'd5a1def2-8a5b-4fbb-acb7-54adf648692e', '2026-12-08 23:09:00.678779+00', '637558e5-9dd7-4699-94dc-39a050e6db23', true, 1200, 1220, 20),
	('darts', '637558e5-9dd7-4699-94dc-39a050e6db23', 1, 'tournament', 'd5a1def2-8a5b-4fbb-acb7-54adf648692e', '2026-12-08 23:09:00.678779+00', '2c93feb7-8346-4bc1-ab12-86758f516904', false, 1200, 1180, -20),
	('darts', '970c8674-cfab-4fb2-83b1-1e864189faaf', 1, 'tournament', '3b2f7f63-a942-479b-857e-8cf311be52d8', '2026-12-10 08:59:56.02378+00', 'ae9f9844-a2d1-4726-90c9-2acb2a4fdc5b', true, 1200, 1220, 20),
	('mini_pong', 'f470a3c3-83be-40b7-9db1-3b66a021907d', 1, 'tournament', 'f0965c6c-7548-4e87-b4fa-6547cd3ba7f3', '2026-12-01 16:48:45.086319+00', '5882c750-5e97-4e7c-a054-1ef81d997c77', true, 1200, 1220, 20),
	('mini_pong', '5882c750-5e97-4e7c-a054-1ef81d997c77', 1, 'tournament', 'f0965c6c-7548-4e87-b4fa-6547cd3ba7f3', '2026-12-01 16:48:45.086319+00', 'f470a3c3-83be-40b7-9db1-3b66a021907d', false, 1200, 1180, -20),
	('mini_pong', '398de761-78d8-4a37-b286-63c8d8048d03', 1, 'tournament', '8097e85e-5915-41cc-8906-e7c7495de3b6', '2026-12-02 12:44:13.460903+00', 'f641697a-433a-48b1-a45f-4b2cc2813b38', true, 1200, 1220, 20),
	('mini_pong', 'f641697a-433a-48b1-a45f-4b2cc2813b38', 1, 'tournament', '8097e85e-5915-41cc-8906-e7c7495de3b6', '2026-12-02 12:44:13.460903+00', '398de761-78d8-4a37-b286-63c8d8048d03', false, 1200, 1180, -20),
	('mini_pong', 'c065dafb-3e70-4afe-859c-a5c8e4797a58', 1, 'tournament', '8eb90001-0d4b-4275-9f7e-b0f24464462c', '2026-12-04 12:13:00.674317+00', '832314ec-c007-4137-b272-6afcb0df3cf3', true, 1200, 1220, 20),
	('mini_pong', '832314ec-c007-4137-b272-6afcb0df3cf3', 1, 'tournament', '8eb90001-0d4b-4275-9f7e-b0f24464462c', '2026-12-04 12:13:00.674317+00', 'c065dafb-3e70-4afe-859c-a5c8e4797a58', false, 1200, 1180, -20),
	('mini_pong', '970c8674-cfab-4fb2-83b1-1e864189faaf', 1, 'tournament', '529045b6-f4d7-4265-b324-6ab7377eef09', '2026-12-08 12:22:00.146401+00', '62926204-1c92-4fd5-8a8f-5125f1ae2386', true, 1200, 1220, 20),
	('mini_pong', '62926204-1c92-4fd5-8a8f-5125f1ae2386', 1, 'tournament', '529045b6-f4d7-4265-b324-6ab7377eef09', '2026-12-08 12:22:00.146401+00', '970c8674-cfab-4fb2-83b1-1e864189faaf', false, 1200, 1180, -20),
	('mini_pong', 'a0fef746-bc03-4539-bb50-f6e02a88b51b', 1, 'tournament', '0d2d4dbb-9b09-4eb1-aa8f-c6139d2f4bb2', '2026-12-10 11:01:14.058817+00', 'a0ae4ec4-862d-4517-bc6f-70f86e6e5454', true, 1200, 1220, 20),
	('mini_pong', 'a0ae4ec4-862d-4517-bc6f-70f86e6e5454', 1, 'tournament', '0d2d4dbb-9b09-4eb1-aa8f-c6139d2f4bb2', '2026-12-10 11:01:14.058817+00', 'a0fef746-bc03-4539-bb50-f6e02a88b51b', false, 1200, 1180, -20),
	('mini_pong', '8eae6b7d-bed4-4d19-b2fe-e83a1b82a895', 1, 'tournament', 'e43f64cd-0ebd-49a1-9843-8eee99727b6d', '2026-12-14 13:10:29.5297+00', '8d9327fc-493a-4a5f-971c-02c45d3c8d60', true, 1200, 1220, 20);


--
-- Data for Name: elo_state; Type: TABLE DATA; Schema: public; Owner: postgres
--

INSERT INTO "public"."elo_state" ("discipline", "refreshed_at") VALUES
	('darts', '2026-12-14 13:11:03.561041+00'),
	('mini_pong', '2026-12-14 13:16:51.780095+00');


--
-- Data for Name: match_group_links; Type: TABLE DATA; Schema: public; Owner: postgres
--



--
-- Data for Name: match_group_players; Type: TABLE DATA; Schema: public; Owner: postgres
--



--
-- Data for Name: match_sets; Type: TABLE DATA; Schema: public; Owner: postgres
--

INSERT INTO "public"."match_sets" ("match_id", "set_number", "home_points", "away_points") VALUES
	('f0965c6c-7548-4e87-b4fa-6547cd3ba7f3', 1, 11, 1),
	('8097e85e-5915-41cc-8906-e7c7495de3b6', 1, 13, 11),
	('8eb90001-0d4b-4275-9f7e-b0f24464462c', 1, 11, 7),
	('529045b6-f4d7-4265-b324-6ab7377eef09', 1, 11, 3),
	('0d2d4dbb-9b09-4eb1-aa8f-c6139d2f4bb2', 1, 11, 6),
	('e43f64cd-0ebd-49a1-9843-8eee99727b6d', 1, 12, 10);


--
-- Data for Name: ranked_matches; Type: TABLE DATA; Schema: public; Owner: postgres
--



--
-- Data for Name: notifications; Type: TABLE DATA; Schema: public; Owner: postgres
--



--
-- Data for Name: spectator_access; Type: TABLE DATA; Schema: public; Owner: postgres
--

INSERT INTO "public"."spectator_access" ("user_id", "code_version", "granted_at") VALUES
	('50dda690-7cff-4364-85c8-9ce9e183e0c5', 3, '2026-11-30 20:52:13.268409+00'),
	('290fc2f1-206f-4606-869d-7f9c6824344d', 3, '2026-12-01 11:27:43.336051+00'),
	('35e87ee8-0927-4efc-95a8-56eda6667989', 3, '2026-12-01 11:40:53.763522+00'),
	('817e0eed-5c8d-42cf-af49-2f93c949bf24', 3, '2026-12-01 11:51:49.529438+00'),
	('95f75565-d2d8-47ea-89c7-da6127a32eaa', 3, '2026-12-01 12:07:39.998131+00'),
	('94818219-b3eb-4e42-8e33-c470e9970893', 3, '2026-12-01 12:27:40.49891+00'),
	('270202bd-e124-4174-88b6-72e1d461cdeb', 3, '2026-12-01 16:18:59.39701+00'),
	('b3abe361-8e33-409a-912b-0321ca16423f', 3, '2026-12-02 05:53:37.51751+00'),
	('79bb944d-c7ab-4c31-bc2a-0e0be9d9a76d', 3, '2026-12-07 12:55:37.888262+00'),
	('d3883305-6077-41c7-ad12-1b3dbdc0e12d', 3, '2026-12-07 13:01:58.771313+00'),
	('adb73ef2-2a34-42bd-9401-b00f604de608', 3, '2026-12-07 13:11:57.836697+00'),
	('a4260d4a-6fc1-4602-abce-eafc18166dbc', 3, '2026-12-07 14:04:10.358215+00');


--
-- Data for Name: spectator_code_attempts; Type: TABLE DATA; Schema: public; Owner: postgres
--

INSERT INTO "public"."spectator_code_attempts" ("id", "user_id", "succeeded", "attempted_at") OVERRIDING SYSTEM VALUE VALUES
	(15, '50dda690-7cff-4364-85c8-9ce9e183e0c5', true, '2026-11-30 20:52:13.268409+00'),
	(16, '290fc2f1-206f-4606-869d-7f9c6824344d', true, '2026-12-01 11:27:43.336051+00'),
	(17, '53484b90-f96e-4b1f-a544-a1e4b0327eb4', false, '2026-12-01 11:29:50.614126+00'),
	(18, '35e87ee8-0927-4efc-95a8-56eda6667989', true, '2026-12-01 11:40:53.763522+00'),
	(19, '817e0eed-5c8d-42cf-af49-2f93c949bf24', true, '2026-12-01 11:51:49.529438+00'),
	(20, '95f75565-d2d8-47ea-89c7-da6127a32eaa', true, '2026-12-01 12:07:39.998131+00'),
	(21, '94818219-b3eb-4e42-8e33-c470e9970893', true, '2026-12-01 12:27:40.49891+00'),
	(22, '270202bd-e124-4174-88b6-72e1d461cdeb', true, '2026-12-01 16:18:59.39701+00'),
	(23, 'b3abe361-8e33-409a-912b-0321ca16423f', true, '2026-12-02 05:53:37.51751+00'),
	(24, '79bb944d-c7ab-4c31-bc2a-0e0be9d9a76d', true, '2026-12-07 12:55:37.888262+00'),
	(25, 'd3883305-6077-41c7-ad12-1b3dbdc0e12d', true, '2026-12-07 13:01:58.771313+00'),
	(26, 'adb73ef2-2a34-42bd-9401-b00f604de608', true, '2026-12-07 13:11:57.836697+00'),
	(27, 'a4260d4a-6fc1-4602-abce-eafc18166dbc', true, '2026-12-07 14:04:10.358215+00');


--
-- Data for Name: tournament_entries; Type: TABLE DATA; Schema: public; Owner: postgres
--

INSERT INTO "public"."tournament_entries" ("tournament_id", "player_id", "pool_id", "created_at") VALUES
	('5c63c3b5-1138-4a87-9f56-2cf08d30b4a1', '62926204-1c92-4fd5-8a8f-5125f1ae2386', NULL, '2026-12-01 11:15:44.411366+00'),
	('5c63c3b5-1138-4a87-9f56-2cf08d30b4a1', '8064933f-0adb-4e59-b58f-58e15aeefd37', NULL, '2026-12-01 11:15:53.795049+00'),
	('5c63c3b5-1138-4a87-9f56-2cf08d30b4a1', '18f10ef4-c569-481c-abc9-183b7e91e67f', NULL, '2026-12-01 11:16:00.097182+00'),
	('5c63c3b5-1138-4a87-9f56-2cf08d30b4a1', '2c93feb7-8346-4bc1-ab12-86758f516904', NULL, '2026-12-01 11:16:06.817874+00'),
	('5c63c3b5-1138-4a87-9f56-2cf08d30b4a1', 'bc0797ff-59be-40bc-bc1d-9b548f00a25f', NULL, '2026-12-01 11:16:37.232036+00'),
	('5c63c3b5-1138-4a87-9f56-2cf08d30b4a1', '8eae6b7d-bed4-4d19-b2fe-e83a1b82a895', NULL, '2026-12-01 11:16:45.161529+00'),
	('5c63c3b5-1138-4a87-9f56-2cf08d30b4a1', '398de761-78d8-4a37-b286-63c8d8048d03', NULL, '2026-12-01 11:16:51.970535+00'),
	('5c63c3b5-1138-4a87-9f56-2cf08d30b4a1', 'dede2207-9547-45dd-8095-6ccec83f570f', NULL, '2026-12-01 11:16:56.894168+00'),
	('5c63c3b5-1138-4a87-9f56-2cf08d30b4a1', 'c690e662-3310-4537-a4cb-2d7fd99de4af', NULL, '2026-12-01 11:17:02.040415+00'),
	('5c63c3b5-1138-4a87-9f56-2cf08d30b4a1', 'bbed40c2-3fb6-486f-b1b0-ebff4dc90c29', NULL, '2026-12-01 11:17:06.679778+00'),
	('5c63c3b5-1138-4a87-9f56-2cf08d30b4a1', '48575b42-08fd-4c45-a87f-3fb0e53cd143', NULL, '2026-12-01 11:17:12.109128+00'),
	('5c63c3b5-1138-4a87-9f56-2cf08d30b4a1', '55832cb4-991b-4233-9ff1-bd7b34141338', NULL, '2026-12-01 11:17:17.071344+00'),
	('5c63c3b5-1138-4a87-9f56-2cf08d30b4a1', 'a84a5628-7b89-40d1-a15b-0012c5039c0d', NULL, '2026-12-01 11:17:22.415402+00'),
	('5c63c3b5-1138-4a87-9f56-2cf08d30b4a1', '637558e5-9dd7-4699-94dc-39a050e6db23', NULL, '2026-12-01 11:17:26.859088+00'),
	('5c63c3b5-1138-4a87-9f56-2cf08d30b4a1', '6ffca418-071b-4192-9779-66980004f399', NULL, '2026-12-01 11:17:33.95356+00'),
	('5c63c3b5-1138-4a87-9f56-2cf08d30b4a1', 'f641697a-433a-48b1-a45f-4b2cc2813b38', NULL, '2026-12-01 11:17:41.843052+00'),
	('5c63c3b5-1138-4a87-9f56-2cf08d30b4a1', 'e29fb47c-fda7-414e-a9c7-4208e55db170', NULL, '2026-12-01 11:18:00.574921+00'),
	('5c63c3b5-1138-4a87-9f56-2cf08d30b4a1', '62e5f808-98ee-4e9f-bb7c-61216118e1ff', NULL, '2026-12-01 11:18:06.111138+00'),
	('5c63c3b5-1138-4a87-9f56-2cf08d30b4a1', 'c065dafb-3e70-4afe-859c-a5c8e4797a58', NULL, '2026-12-01 11:18:10.761362+00'),
	('5c63c3b5-1138-4a87-9f56-2cf08d30b4a1', 'a6613387-c567-4f4b-9155-4bb0dc66537e', NULL, '2026-12-01 11:18:15.50663+00'),
	('5c63c3b5-1138-4a87-9f56-2cf08d30b4a1', '970c8674-cfab-4fb2-83b1-1e864189faaf', NULL, '2026-12-01 11:18:21.190513+00'),
	('5c63c3b5-1138-4a87-9f56-2cf08d30b4a1', 'c7b61aed-fbd6-4718-93ac-6f86b20b3dc2', NULL, '2026-12-01 11:18:26.957802+00'),
	('5c63c3b5-1138-4a87-9f56-2cf08d30b4a1', '4eb0b7de-b98a-42b2-a8b3-d0dd967965c2', NULL, '2026-12-01 11:18:31.025321+00'),
	('5c63c3b5-1138-4a87-9f56-2cf08d30b4a1', '8d9327fc-493a-4a5f-971c-02c45d3c8d60', NULL, '2026-12-01 11:18:35.299038+00'),
	('5c63c3b5-1138-4a87-9f56-2cf08d30b4a1', '25722645-f9d1-4b28-8384-129a929dc9dd', NULL, '2026-12-01 11:18:41.613827+00'),
	('5c63c3b5-1138-4a87-9f56-2cf08d30b4a1', 'd3a57db7-4408-4e20-bc5e-4ea7f067d8f4', NULL, '2026-12-01 11:18:46.419206+00'),
	('5c63c3b5-1138-4a87-9f56-2cf08d30b4a1', 'a0ae4ec4-862d-4517-bc6f-70f86e6e5454', NULL, '2026-12-01 11:18:51.937898+00'),
	('5c63c3b5-1138-4a87-9f56-2cf08d30b4a1', 'ff020e87-deca-45a3-94d7-e7023350c8a4', NULL, '2026-12-01 11:18:56.174682+00'),
	('5c63c3b5-1138-4a87-9f56-2cf08d30b4a1', 'fe9990a4-c892-4c7c-9689-58fc869b5177', NULL, '2026-12-01 11:19:00.868029+00'),
	('5c63c3b5-1138-4a87-9f56-2cf08d30b4a1', '2e23cd9c-9467-49e1-84e6-0b7cf44add02', NULL, '2026-12-01 11:19:08.957677+00'),
	('5c63c3b5-1138-4a87-9f56-2cf08d30b4a1', 'ae9f9844-a2d1-4726-90c9-2acb2a4fdc5b', NULL, '2026-12-01 11:19:13.570997+00'),
	('5c63c3b5-1138-4a87-9f56-2cf08d30b4a1', 'a6a697d3-628f-4cff-adb7-0f785f94eed3', NULL, '2026-12-01 11:19:18.409977+00'),
	('5c63c3b5-1138-4a87-9f56-2cf08d30b4a1', '2a76a020-afc5-4a99-a9bc-1e8238b52dc3', NULL, '2026-12-01 11:19:22.253311+00'),
	('5c63c3b5-1138-4a87-9f56-2cf08d30b4a1', 'b7e2424c-ecd8-4bef-bab6-8f21053059be', NULL, '2026-12-01 11:19:28.010154+00'),
	('5c63c3b5-1138-4a87-9f56-2cf08d30b4a1', '16ca2551-5f31-4466-9a7b-be444c449622', NULL, '2026-12-01 11:19:32.630107+00'),
	('5c63c3b5-1138-4a87-9f56-2cf08d30b4a1', 'a0fef746-bc03-4539-bb50-f6e02a88b51b', NULL, '2026-12-01 11:19:37.329741+00'),
	('69e91975-cb49-4e59-80ec-be73b3ceec5a', '62926204-1c92-4fd5-8a8f-5125f1ae2386', NULL, '2026-12-01 11:22:06.892195+00'),
	('69e91975-cb49-4e59-80ec-be73b3ceec5a', '8064933f-0adb-4e59-b58f-58e15aeefd37', NULL, '2026-12-01 11:22:13.061414+00'),
	('69e91975-cb49-4e59-80ec-be73b3ceec5a', '18f10ef4-c569-481c-abc9-183b7e91e67f', NULL, '2026-12-01 11:22:18.863927+00'),
	('69e91975-cb49-4e59-80ec-be73b3ceec5a', '2c93feb7-8346-4bc1-ab12-86758f516904', NULL, '2026-12-01 11:22:23.839252+00'),
	('69e91975-cb49-4e59-80ec-be73b3ceec5a', 'bc0797ff-59be-40bc-bc1d-9b548f00a25f', NULL, '2026-12-01 11:22:34.683183+00'),
	('69e91975-cb49-4e59-80ec-be73b3ceec5a', '8eae6b7d-bed4-4d19-b2fe-e83a1b82a895', NULL, '2026-12-01 11:22:41.071715+00'),
	('69e91975-cb49-4e59-80ec-be73b3ceec5a', '398de761-78d8-4a37-b286-63c8d8048d03', NULL, '2026-12-01 11:22:46.235334+00'),
	('69e91975-cb49-4e59-80ec-be73b3ceec5a', 'dede2207-9547-45dd-8095-6ccec83f570f', NULL, '2026-12-01 11:22:51.547645+00'),
	('69e91975-cb49-4e59-80ec-be73b3ceec5a', 'c690e662-3310-4537-a4cb-2d7fd99de4af', NULL, '2026-12-01 11:22:56.083832+00'),
	('69e91975-cb49-4e59-80ec-be73b3ceec5a', 'bbed40c2-3fb6-486f-b1b0-ebff4dc90c29', NULL, '2026-12-01 11:23:01.144741+00'),
	('69e91975-cb49-4e59-80ec-be73b3ceec5a', '48575b42-08fd-4c45-a87f-3fb0e53cd143', NULL, '2026-12-01 11:23:06.964995+00'),
	('69e91975-cb49-4e59-80ec-be73b3ceec5a', '59758a00-3164-4e50-8fde-79001e0276bb', NULL, '2026-12-01 11:22:29.495209+00'),
	('5c63c3b5-1138-4a87-9f56-2cf08d30b4a1', '42b69116-41b2-4d7a-9469-23dca75061c1', NULL, '2026-12-01 11:16:23.328856+00'),
	('69e91975-cb49-4e59-80ec-be73b3ceec5a', '55832cb4-991b-4233-9ff1-bd7b34141338', NULL, '2026-12-01 11:23:11.28088+00'),
	('69e91975-cb49-4e59-80ec-be73b3ceec5a', 'a84a5628-7b89-40d1-a15b-0012c5039c0d', NULL, '2026-12-01 11:23:20.447676+00'),
	('69e91975-cb49-4e59-80ec-be73b3ceec5a', '637558e5-9dd7-4699-94dc-39a050e6db23', NULL, '2026-12-01 11:23:26.115407+00'),
	('69e91975-cb49-4e59-80ec-be73b3ceec5a', '6ffca418-071b-4192-9779-66980004f399', NULL, '2026-12-01 11:23:30.375027+00'),
	('69e91975-cb49-4e59-80ec-be73b3ceec5a', 'f641697a-433a-48b1-a45f-4b2cc2813b38', NULL, '2026-12-01 11:23:35.350653+00'),
	('69e91975-cb49-4e59-80ec-be73b3ceec5a', 'e29fb47c-fda7-414e-a9c7-4208e55db170', NULL, '2026-12-01 11:23:40.017222+00'),
	('69e91975-cb49-4e59-80ec-be73b3ceec5a', '62e5f808-98ee-4e9f-bb7c-61216118e1ff', NULL, '2026-12-01 11:23:47.90685+00'),
	('69e91975-cb49-4e59-80ec-be73b3ceec5a', 'c065dafb-3e70-4afe-859c-a5c8e4797a58', NULL, '2026-12-01 11:23:54.728015+00'),
	('69e91975-cb49-4e59-80ec-be73b3ceec5a', 'a6613387-c567-4f4b-9155-4bb0dc66537e', NULL, '2026-12-01 11:24:00.334496+00'),
	('69e91975-cb49-4e59-80ec-be73b3ceec5a', '970c8674-cfab-4fb2-83b1-1e864189faaf', NULL, '2026-12-01 11:24:07.10223+00'),
	('69e91975-cb49-4e59-80ec-be73b3ceec5a', 'c7b61aed-fbd6-4718-93ac-6f86b20b3dc2', NULL, '2026-12-01 11:24:12.850327+00'),
	('69e91975-cb49-4e59-80ec-be73b3ceec5a', '4eb0b7de-b98a-42b2-a8b3-d0dd967965c2', NULL, '2026-12-01 11:24:17.470231+00'),
	('69e91975-cb49-4e59-80ec-be73b3ceec5a', '8d9327fc-493a-4a5f-971c-02c45d3c8d60', NULL, '2026-12-01 11:24:23.237005+00'),
	('69e91975-cb49-4e59-80ec-be73b3ceec5a', '25722645-f9d1-4b28-8384-129a929dc9dd', NULL, '2026-12-01 11:24:29.534085+00'),
	('69e91975-cb49-4e59-80ec-be73b3ceec5a', 'd3a57db7-4408-4e20-bc5e-4ea7f067d8f4', NULL, '2026-12-01 11:26:06.220179+00'),
	('69e91975-cb49-4e59-80ec-be73b3ceec5a', 'a0ae4ec4-862d-4517-bc6f-70f86e6e5454', NULL, '2026-12-01 11:26:12.168757+00'),
	('69e91975-cb49-4e59-80ec-be73b3ceec5a', '2e23cd9c-9467-49e1-84e6-0b7cf44add02', NULL, '2026-12-01 11:26:20.255145+00'),
	('69e91975-cb49-4e59-80ec-be73b3ceec5a', '832314ec-c007-4137-b272-6afcb0df3cf3', NULL, '2026-12-01 11:26:32.129156+00'),
	('69e91975-cb49-4e59-80ec-be73b3ceec5a', '5882c750-5e97-4e7c-a054-1ef81d997c77', NULL, '2026-12-01 11:26:38.240269+00'),
	('69e91975-cb49-4e59-80ec-be73b3ceec5a', 'c92e7b27-5d9c-42dd-8df0-38cbceccb4cf', NULL, '2026-12-01 11:26:43.592012+00'),
	('69e91975-cb49-4e59-80ec-be73b3ceec5a', 'f470a3c3-83be-40b7-9db1-3b66a021907d', NULL, '2026-12-01 11:26:47.627624+00'),
	('69e91975-cb49-4e59-80ec-be73b3ceec5a', 'a0fef746-bc03-4539-bb50-f6e02a88b51b', NULL, '2026-12-01 11:26:53.826914+00');


--
-- Name: elo_dirty_id_seq; Type: SEQUENCE SET; Schema: public; Owner: postgres
--

SELECT pg_catalog.setval('"public"."elo_dirty_id_seq"', 486, true);


--
-- Name: spectator_code_attempts_id_seq; Type: SEQUENCE SET; Schema: public; Owner: postgres
--

SELECT pg_catalog.setval('"public"."spectator_code_attempts_id_seq"', 27, true);


--
-- PostgreSQL database dump complete
--

-- \unrestrict Y6Q1pY6wnrWbbhSqYLVP0HdVZv62phabUpEtOlmN5fK1GBY1tDy6WHMPgAhpwex

RESET ALL;
