-- 0125_idiomas_y_habitos.sql: aprender un idioma y hábitos que aguantan un mal día.
--
-- Aditiva: columnas opcionales en `metas` y tres tablas nuevas.
--
--   metas.despues_de      a qué va pegado ("desayunar")
--   metas.version_minima  lo mínimo que cuenta en un día pesado
--   metas.aviso_hora      a qué hora avisa (Lima); null = la de siempre
--
--   idioma_tarjetas   frases en repaso. Las del curso solo guardan su clave
--                     (el texto vive en la app); las suyas guardan el texto.
--   idioma_practicas  cada práctica hecha. El audio de "Tu minuto" NO sube:
--                     se queda en el teléfono, aquí va solo el nombre.
--   idioma_fuentes    lo que escucha y cuánto entendió.
--
-- El repaso espaciado se calcula en la app, con reglas simples (sin IA).

alter table public.metas add column if not exists despues_de text;
alter table public.metas add column if not exists version_minima text;
alter table public.metas add column if not exists aviso_hora time;

create table if not exists public.idioma_tarjetas (
  id         uuid primary key default gen_random_uuid(),
  idioma     text not null default 'en',
  clave      text,
  es         text,
  texto      text,
  nivel      smallint not null default 0 check (nivel between 0 and 20),
  toca       date not null,
  repasos    integer not null default 0,
  fallos     integer not null default 0,
  empezada   date not null default ((now() at time zone 'America/Lima')::date),
  creado_en  timestamptz not null default now(),
  constraint idioma_tarjetas_contenido check (
    clave is not null
    or (length(trim(es)) > 0 and length(trim(texto)) > 0)
  )
);
-- Completo (no parcial): el upsert de la app usa on conflict (idioma, clave).
-- Las suyas llevan clave null y null nunca choca.
create unique index if not exists idioma_tarjetas_clave_uk
  on public.idioma_tarjetas (idioma, clave);

create table if not exists public.idioma_practicas (
  id         uuid primary key default gen_random_uuid(),
  idioma     text not null default 'en',
  dia        date not null default ((now() at time zone 'America/Lima')::date),
  tipo       text not null check (tipo in ('repaso', 'repetir', 'minuto', 'escuchar')),
  cuenta     integer not null default 0,
  tema       text,
  notas      text,
  archivo    text,
  creado_en  timestamptz not null default now()
);
create index if not exists idioma_practicas_dia_idx
  on public.idioma_practicas (idioma, dia desc);

create table if not exists public.idioma_fuentes (
  id         uuid primary key default gen_random_uuid(),
  idioma     text not null default 'en',
  titulo     text not null check (length(trim(titulo)) > 0),
  enlace     text,
  veces      integer not null default 0,
  entendi    smallint check (entendi between 0 and 100),
  ultima     date,
  creado_en  timestamptz not null default now()
);

do $$
declare t text;
begin
  foreach t in array array['idioma_tarjetas', 'idioma_practicas', 'idioma_fuentes'] loop
    execute format('alter table public.%I enable row level security', t);
    execute format('drop policy if exists app_anon_todo on public.%I', t);
    execute format('create policy app_anon_todo on public.%I for all to anon, authenticated using (true) with check (true)', t);
    execute format('grant select, insert, update, delete on table public.%I to anon, authenticated', t);
  end loop;
end $$;
