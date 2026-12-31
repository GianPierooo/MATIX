-- 0126 · Cuerpo: correr dentro del entreno y gustos de comida.
-- Solo aditiva: columnas nuevas opcionales y una tabla nueva.

-- Trote de la salida: {"minutos": 14, "km": 2.1} (km opcional).
alter table public.ejercicio_sesiones
  add column if not exists carrera jsonb;

-- Cómo se sintió el entreno entero: facil, bien o duro.
alter table public.ejercicio_sesiones
  add column if not exists sensacion text;

-- Cuántas veces aceptaste o pasaste cada comida sugerida (por conteo).
create table if not exists public.nutricion_gustos (
  clave          text primary key check (length(trim(clave)) > 0),
  aceptadas      integer not null default 0 check (aceptadas >= 0),
  descartadas    integer not null default 0 check (descartadas >= 0),
  actualizado_en timestamptz not null default now()
);

alter table public.nutricion_gustos enable row level security;
drop policy if exists app_anon_todo on public.nutricion_gustos;
create policy app_anon_todo on public.nutricion_gustos
  for all to anon, authenticated using (true) with check (true);
grant select, insert, update, delete on table public.nutricion_gustos
  to anon, authenticated;
