-- ============================================================================
-- 0082 · Finanzas: latido de la captura por correo
-- ----------------------------------------------------------------------------
-- La Edge Function `plata-captura` anota aquí cada vez que el Apps Script la
-- llama (haya o no correos nuevos). Así la app sabe si el script sigue vivo
-- ("revisé tu correo hace 3 min") aunque no haya gastos.
--
-- ADITIVA: dos columnas nuevas.
-- ============================================================================
alter table public.fin_captura_config
  add column if not exists ultimo_latido_correo timestamptz,
  add column if not exists ultimo_import_correo timestamptz;
