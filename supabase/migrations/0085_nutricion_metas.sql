-- ============================================================================
-- Matix · Nutrición · Metas (13-dic-2026). Solo ADITIVA.
-- ----------------------------------------------------------------------------
-- - peso_meta_kg / fecha_meta: la meta principal (bajar, subir o mantener).
--   La app calcula un ritmo sano y de ahí las kcal y la proteína del día.
-- - meta_verduras: porciones de verduras al día (null = no la sigues).
-- ============================================================================
alter table public.nutri_perfil
  add column if not exists peso_meta_kg numeric(5,1)
    check (peso_meta_kg is null or peso_meta_kg between 25 and 300),
  add column if not exists fecha_meta date,
  add column if not exists meta_verduras smallint
    check (meta_verduras is null or meta_verduras between 1 and 10);
