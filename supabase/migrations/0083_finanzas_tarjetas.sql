-- ============================================================================
-- 0083 · Finanzas: tarjetas de crédito con cierre, pago y línea
-- ----------------------------------------------------------------------------
-- Hoja de ruta de Plata, bloque 1 (docs/Captura_Automatica_Plata.md). Una
-- cuenta de tipo 'tarjeta' ya existe desde 0062: su saldo negativo es lo que
-- debes. Aquí se agregan los datos del estado de cuenta para calcular cuánto
-- pagar, cuándo vence y el mejor día para comprar. La compra (gasto) y su
-- pago (transferencia a la tarjeta) no se cuentan dos veces: eso ya lo
-- garantiza el modelo de transferencias.
--
-- ADITIVA: tres columnas nuevas, opcionales.
-- ============================================================================
alter table public.fin_cuentas
  add column if not exists dia_cierre    smallint
    check (dia_cierre is null or dia_cierre between 1 and 31),
  add column if not exists dia_pago      smallint
    check (dia_pago is null or dia_pago between 1 and 31),
  add column if not exists linea_credito numeric(12,2)
    check (linea_credito is null or linea_credito > 0);
