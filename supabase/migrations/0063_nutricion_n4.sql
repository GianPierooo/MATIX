-- 0063_nutricion_n4.sql — Nutrición, fase N4 (docs/Nutricion.md).
--
-- Columnas nuevas en nutri_perfil (una fila, sin datos personales):
-- - ritmo_kg_semana: cuánto quieres subir (o bajar) por semana; el ajuste
--   semanal lo compara con la tendencia del peso.
-- - ajuste_revisado_en: último día en que aceptaste o dejaste pasar la
--   propuesta de ajuste (para no repetirla en la misma semana).
-- - recordatorio_comidas / recordatorio_agua: avisos locales diarios.
--
-- Aditiva: solo agrega columnas con default (if not exists).

alter table public.nutri_perfil
  add column if not exists ritmo_kg_semana numeric(3,2) not null default 0.25
    check (ritmo_kg_semana between 0 and 1),
  add column if not exists ajuste_revisado_en date,
  add column if not exists recordatorio_comidas boolean not null default false,
  add column if not exists recordatorio_agua boolean not null default false;
