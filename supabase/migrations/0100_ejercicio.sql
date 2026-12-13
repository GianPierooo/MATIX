-- 0100 · Ejercicio (sesión EJERCICIO). Aditiva.
--
-- Cuerpo > Entreno: rutinas de calistenia en casa, plan semanal, sesiones
-- (calistenia y box), series registradas y el nivel actual de cada
-- progresión. Las plantillas y el catálogo de progresiones viven en la app
-- (app/lib/features/ejercicio/domain/), no aquí: la base guarda solo lo del
-- usuario. Días y horas son de Lima; el plan, la racha y los récords se
-- calculan en la app.
--
-- Calistenia deja de ser habilidad (proyecto es_skill): se aparca con una
-- nota, no se borra. Sus datos de nivel pasan a ejercicio_config.

create table if not exists public.ejercicio_rutinas (
  id              uuid primary key default gen_random_uuid(),
  nombre          text not null check (length(trim(nombre)) > 0),
  -- empuje | tiron | piernas | core | completo | otro
  enfoque         text not null default 'otro',
  -- Lista de ejercicios: [{nombre, tipo: reps|tiempo|rondas, series,
  -- reps_min, reps_max, segundos, descanso_seg, progresion, nivel,
  -- por_lado, lastre}]. Ver domain/rutina.dart.
  ejercicios      jsonb not null default '[]'::jsonb,
  -- Clave de la plantilla de la que salió (null si es propia).
  plantilla       text,
  orden           integer not null default 0,
  archivada       boolean not null default false,
  creado_en       timestamptz not null default now(),
  actualizado_en  timestamptz not null default now()
);

-- Plan semanal: un día (1 = lunes ... 7 = domingo) por fila.
create table if not exists public.ejercicio_plan (
  dia             smallint primary key check (dia between 1 and 7),
  tipo            text not null default 'rutina' check (tipo in ('rutina', 'box')),
  rutina_id       uuid references public.ejercicio_rutinas(id) on delete set null,
  hora            time,
  activo          boolean not null default true,
  actualizado_en  timestamptz not null default now()
);

create table if not exists public.ejercicio_sesiones (
  id          uuid primary key default gen_random_uuid(),
  tipo        text not null default 'calistenia' check (tipo in ('calistenia', 'box', 'otro')),
  titulo      text not null default 'Entreno',
  rutina_id   uuid references public.ejercicio_rutinas(id) on delete set null,
  -- Día de Lima del entreno (para racha y calendario).
  dia         date not null default ((now() at time zone 'America/Lima')::date),
  inicio      timestamptz,
  fin         timestamptz,
  minutos     smallint check (minutos is null or minutos >= 0),
  -- Box: {modalidad: saco|sombra|cuerda|sparring, rounds, round_seg, descanso_seg}
  box         jsonb,
  notas       text,
  creado_en   timestamptz not null default now()
);

create index if not exists ejercicio_sesiones_dia_idx
  on public.ejercicio_sesiones (dia desc);

create table if not exists public.ejercicio_series (
  id           uuid primary key default gen_random_uuid(),
  sesion_id    uuid not null references public.ejercicio_sesiones(id) on delete cascade,
  ejercicio    text not null,
  progresion   text,
  nivel        smallint,
  orden        smallint not null default 0,
  serie        smallint not null default 1,
  reps         smallint check (reps is null or reps >= 0),
  segundos     smallint check (segundos is null or segundos >= 0),
  lastre_kg    numeric(5, 1),
  creado_en    timestamptz not null default now()
);

create index if not exists ejercicio_series_sesion_idx
  on public.ejercicio_series (sesion_id, orden, serie);
create index if not exists ejercicio_series_ejercicio_idx
  on public.ejercicio_series (ejercicio);

-- Nivel actual en cada progresión (clave del catálogo de la app).
create table if not exists public.ejercicio_progresiones (
  progresion      text primary key,
  nivel           smallint not null default 0 check (nivel >= 0),
  actualizado_en  timestamptz not null default now()
);

-- Ajustes de Entreno (una sola fila, id = 1).
create table if not exists public.ejercicio_config (
  id                     smallint primary key default 1 check (id = 1),
  bloque                 smallint,
  nivel_texto            text,
  objetivo               text,
  -- Box: {round_seg, descanso_seg, rounds}
  box                    jsonb,
  proyecto_calistenia_id uuid,
  actualizado_en         timestamptz not null default now()
);

drop trigger if exists ejercicio_rutinas_tocar on public.ejercicio_rutinas;
create trigger ejercicio_rutinas_tocar
  before update on public.ejercicio_rutinas
  for each row execute function public.tocar_actualizado();

-- Sin login (único usuario): la app entra con la anon key (patrón 0051).
do $$
declare t text;
begin
  foreach t in array array['ejercicio_rutinas', 'ejercicio_plan',
    'ejercicio_sesiones', 'ejercicio_series', 'ejercicio_progresiones',
    'ejercicio_config']
  loop
    execute format('alter table public.%I enable row level security', t);
    execute format('drop policy if exists app_anon_todo on public.%I', t);
    execute format('create policy app_anon_todo on public.%I for all to anon, authenticated using (true) with check (true)', t);
    execute format('grant select, insert, update, delete on table public.%I to anon, authenticated', t);
  end loop;
end $$;

-- Calistenia pasa de habilidad a Ejercicio: se copia lo que sabíamos del
-- nivel y se aparca el proyecto (no se borra nada).
insert into public.ejercicio_config (id, bloque, nivel_texto, objetivo, proyecto_calistenia_id)
select 1,
       2,
       p.parametros ->> 'nivel_actual',
       coalesce(p.parametros ->> 'criterio_exito', p.objetivo),
       p.id
  from public.proyectos p
 where p.nombre = 'Calistenia' and p.es_skill
 order by p.creado_en
 limit 1
on conflict (id) do nothing;

insert into public.ejercicio_config (id) values (1) on conflict (id) do nothing;

update public.proyectos
   set estado = 'aparcado',
       nota_interna = trim(coalesce(nota_interna, '') || ' Paso a Ejercicio (Cuerpo > Entreno) el 13-dic-2026.')
 where nombre = 'Calistenia' and es_skill and estado = 'activo';
