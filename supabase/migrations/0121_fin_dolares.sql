-- 0121: Dólares como moneda de verdad (bloque 4 de Plata).
--
-- Una cuenta (o tarjeta) puede ser en soles o en dólares. Cada movimiento
-- guarda SIEMPRE su monto en soles en `monto` (así los resúmenes, topes y
-- gráficos siguen sumando en soles) y, si fue en dólares, también el monto
-- original y el tipo de cambio usado ese día. Con eso el histórico no cambia
-- aunque el dólar suba o baje después.
--
-- ADITIVA: columnas nuevas con valor por defecto. Lo existente queda en soles.

alter table public.fin_cuentas
  add column if not exists moneda text not null default 'PEN';

alter table public.movimientos
  add column if not exists moneda text not null default 'PEN',
  add column if not exists monto_original numeric(14, 2),
  add column if not exists tipo_cambio numeric(10, 4);

do $$
begin
  if not exists (
    select 1 from pg_constraint where conname = 'fin_cuentas_moneda_chk'
  ) then
    alter table public.fin_cuentas
      add constraint fin_cuentas_moneda_chk check (moneda in ('PEN', 'USD'));
  end if;
  if not exists (
    select 1 from pg_constraint where conname = 'movimientos_moneda_chk'
  ) then
    alter table public.movimientos
      add constraint movimientos_moneda_chk check (
        moneda in ('PEN', 'USD')
        and (tipo_cambio is null or tipo_cambio > 0)
        and (monto_original is null or monto_original >= 0)
      );
  end if;
end $$;
