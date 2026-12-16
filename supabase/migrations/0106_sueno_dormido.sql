-- 0106 · Sueño: hora en que de verdad te quedaste dormido (sesión SUEÑO).
-- Aditiva.
--
-- acostado = cuándo tocaste "Me voy a dormir" (te metiste a la cama).
-- dormido_en = cuándo te quedaste dormido. En Android Matix lo estima con la
--   última vez que usaste el teléfono después de acostarte y te lo pregunta
--   en la mañana; también se puede poner a mano.
-- dormido_confirmado = lo confirmaste (o lo pusiste tú). Solo una hora
--   confirmada cuenta para las horas dormidas; si no, cuentan las horas en
--   cama (acostado a despertado), como antes.

alter table public.sueno_registros
  add column if not exists dormido_en timestamptz;

alter table public.sueno_registros
  add column if not exists dormido_confirmado boolean not null default false;
