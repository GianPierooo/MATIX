-- 0105 · Sueño y despertar (sesión SUEÑO). Aditiva.
--
-- sueno_horario: una fila por día de la semana (1 = lunes … 7 = domingo).
--   dormir    = hora de dormir de la noche que EMPIEZA ese día (hora de Lima).
--   despertar = hora de levantarse de la MAÑANA de ese día (hora de Lima).
--   alarma    = si suena la alarma esa mañana.
-- sueno_registros: una fila por noche (noche = día de Lima en que empieza).
--   acostado / despertado son instantes reales; las horas, la racha y la
--   meta se calculan en la app (app/lib/features/sueno/domain/).
-- La alarma en sí vive en el teléfono (AlarmManager / AlarmKit); aquí solo
-- queda el horario y lo que pasó.

create table if not exists public.sueno_horario (
  dia_semana      smallint primary key check (dia_semana between 1 and 7),
  dormir          time not null default '22:00',
  despertar       time not null default '06:00',
  alarma          boolean not null default true,
  actualizado_en  timestamptz not null default now()
);

create table if not exists public.sueno_registros (
  id              uuid primary key default gen_random_uuid(),
  noche           date not null unique,
  acostado        timestamptz,
  despertado      timestamptz,
  fuente          text not null default 'boton'
                  check (fuente in ('boton', 'salud', 'manual')),
  pospuso         smallint not null default 0 check (pospuso between 0 and 10),
  creado_en       timestamptz not null default now(),
  actualizado_en  timestamptz not null default now()
);

create index if not exists sueno_registros_noche_idx
  on public.sueno_registros (noche desc);

drop trigger if exists sueno_horario_tocar_actualizado on public.sueno_horario;
create trigger sueno_horario_tocar_actualizado
  before update on public.sueno_horario
  for each row execute function public.tocar_actualizado();

drop trigger if exists sueno_registros_tocar_actualizado on public.sueno_registros;
create trigger sueno_registros_tocar_actualizado
  before update on public.sueno_registros
  for each row execute function public.tocar_actualizado();

-- Sin login (único usuario): la app entra con la anon key (patrón 0051).
alter table public.sueno_horario enable row level security;
alter table public.sueno_registros enable row level security;

drop policy if exists app_anon_todo on public.sueno_horario;
create policy app_anon_todo on public.sueno_horario for all
  to anon, authenticated using (true) with check (true);
drop policy if exists app_anon_todo on public.sueno_registros;
create policy app_anon_todo on public.sueno_registros for all
  to anon, authenticated using (true) with check (true);

grant select, insert, update, delete on table public.sueno_horario to anon, authenticated;
grant select, insert, update, delete on table public.sueno_registros to anon, authenticated;

-- Horario por defecto: lo que pidió Gian (10 pm a 6 am todos los días).
insert into public.sueno_horario (dia_semana)
select d from generate_series(1, 7) as d
on conflict (dia_semana) do nothing;
