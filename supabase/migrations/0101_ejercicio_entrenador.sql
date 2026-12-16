-- 0101 · Entreno: lo que copiamos de las apps pro (sesión EJERCICIO).
-- Aditiva: el esfuerzo de cada serie (RIR, "cuántas te sobraban") para
-- autorregular la próxima sesión, y la semana suave (descarga) en el ajuste.

alter table public.ejercicio_series
  add column if not exists rir smallint;

do $$
begin
  if not exists (
    select 1 from pg_constraint where conname = 'ejercicio_series_rir_rango'
  ) then
    alter table public.ejercicio_series
      add constraint ejercicio_series_rir_rango check (rir is null or rir between 0 and 5);
  end if;
end $$;

-- Lunes de la semana suave (descarga) en curso; null = semana normal.
alter table public.ejercicio_config
  add column if not exists semana_suave date;
