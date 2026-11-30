-- =====================================================================
-- Parties à plusieurs (format à qualification, fléchettes) — type
-- (fichier séparé : une nouvelle valeur d'énumération n'est utilisable qu'une fois validée)
-- =====================================================================

alter type public.bracket_kind add value if not exists 'group_stage';
