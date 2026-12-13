-- 0090 · Metas generales (sesión METAS). Aditiva.
--
-- Tres tipos:
--   numerica  -> "leer 12 libros este año" (objetivo + unidad, avances suman)
--   habito    -> "gimnasio 3 veces por semana" (veces_semana, racha semanal,
--                dias_semana opcional para saber qué días "toca")
--   hito      -> "terminar el curso X" (sí/no, con pasos)
-- Las fechas de día (inicio, fecha_limite, metas_avances.fecha) son días de
-- Lima. El ritmo, la racha y el riesgo se calculan en la app
-- (app/lib/features/metas/domain/ritmo_metas.dart), no aquí.

create table if not exists public.metas (
  id              uuid primary key default gen_random_uuid(),
  titulo          text not null check (length(trim(titulo)) > 0),
  tipo            text not null check (tipo in ('numerica', 'habito', 'hito')),
  porque          text,
  siguiente_paso  text,
  estado          text not null default 'activa'
                  check (estado in ('activa', 'pausada', 'cumplida', 'archivada')),
  inicio          date not null default ((now() at time zone 'America/Lima')::date),
  fecha_limite    date,
  -- numerica
  objetivo        numeric(12, 2) check (objetivo is null or objetivo > 0),
  unidad          text,
  -- habito
  veces_semana    smallint check (veces_semana is null or veces_semana between 1 and 7),
  dias_semana     smallint[] ,  -- 1 = lunes ... 7 = domingo
  cumplida_en     timestamptz,
  orden           integer not null default 0,
  creado_en       timestamptz not null default now(),
  actualizado_en  timestamptz not null default now(),
  constraint metas_numerica_objetivo
    check (tipo <> 'numerica' or objetivo is not null),
  constraint metas_habito_veces
    check (tipo <> 'habito' or veces_semana is not null)
);

create table if not exists public.metas_avances (
  id         uuid primary key default gen_random_uuid(),
  meta_id    uuid not null references public.metas(id) on delete cascade,
  fecha      date not null default ((now() at time zone 'America/Lima')::date),
  cantidad   numeric(12, 2) not null default 1 check (cantidad <> 0),
  nota       text,
  creado_en  timestamptz not null default now()
);

create index if not exists metas_avances_meta_fecha_idx
  on public.metas_avances (meta_id, fecha);

create table if not exists public.metas_pasos (
  id         uuid primary key default gen_random_uuid(),
  meta_id    uuid not null references public.metas(id) on delete cascade,
  titulo     text not null check (length(trim(titulo)) > 0),
  hecho      boolean not null default false,
  hecho_en   timestamptz,
  orden      integer not null default 0,
  tarea_id   uuid references public.tareas(id) on delete set null,
  creado_en  timestamptz not null default now()
);

create index if not exists metas_pasos_meta_idx
  on public.metas_pasos (meta_id, orden);

drop trigger if exists metas_tocar_actualizado on public.metas;
create trigger metas_tocar_actualizado
  before update on public.metas
  for each row execute function public.tocar_actualizado();

-- Sin login (único usuario): la app entra con la anon key (patrón 0051).
alter table public.metas enable row level security;
alter table public.metas_avances enable row level security;
alter table public.metas_pasos enable row level security;

drop policy if exists app_anon_todo on public.metas;
create policy app_anon_todo on public.metas for all
  to anon, authenticated using (true) with check (true);
drop policy if exists app_anon_todo on public.metas_avances;
create policy app_anon_todo on public.metas_avances for all
  to anon, authenticated using (true) with check (true);
drop policy if exists app_anon_todo on public.metas_pasos;
create policy app_anon_todo on public.metas_pasos for all
  to anon, authenticated using (true) with check (true);

grant select, insert, update, delete on table public.metas to anon, authenticated;
grant select, insert, update, delete on table public.metas_avances to anon, authenticated;
grant select, insert, update, delete on table public.metas_pasos to anon, authenticated;
