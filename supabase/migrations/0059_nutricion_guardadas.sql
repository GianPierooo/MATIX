-- 0059_nutricion_guardadas.sql — Nutrición, fase N2 (docs/Nutricion.md).
--
-- Comidas guardadas ("Mi desayuno de siempre"): una plantilla con sus
-- alimentos que se registra de un toque. Cada ítem guarda COPIA de kcal y
-- macros, igual que nutri_registros, para que registrar la plantilla no
-- dependa de que el catálogo siga igual.
--
-- Aditiva: solo crea tablas (if not exists). Acceso de la app como en 0051.

create table if not exists public.nutri_guardadas (
  id             uuid primary key default gen_random_uuid(),
  nombre         text not null unique check (length(trim(nombre)) > 0),
  comida         text not null default 'desayuno'
                   check (comida in ('desayuno', 'almuerzo', 'cena', 'snack')),
  usos           int not null default 0,
  creado_en      timestamptz not null default now(),
  actualizado_en timestamptz not null default now()
);

create table if not exists public.nutri_guardada_items (
  id          uuid primary key default gen_random_uuid(),
  guardada_id uuid not null references public.nutri_guardadas(id) on delete cascade,
  alimento_id uuid references public.nutri_alimentos(id) on delete set null,
  nombre      text not null,
  porcion     text not null default '',
  cantidad    numeric(6,2) not null default 1 check (cantidad > 0),
  gramos      numeric(7,2),
  kcal        numeric(7,2) not null check (kcal >= 0),
  proteina    numeric(6,2) not null default 0,
  carbos      numeric(6,2) not null default 0,
  grasa       numeric(6,2) not null default 0,
  orden       int not null default 0
);
create index if not exists nutri_guardada_items_guardada_idx
  on public.nutri_guardada_items (guardada_id, orden);

drop trigger if exists nutri_guardadas_tocar on public.nutri_guardadas;
create trigger nutri_guardadas_tocar before update on public.nutri_guardadas
  for each row execute function public.tocar_actualizado();

do $$
declare
  t text;
begin
  foreach t in array array['nutri_guardadas', 'nutri_guardada_items'] loop
    execute format('alter table public.%I enable row level security', t);
    execute format('drop policy if exists app_anon_todo on public.%I', t);
    execute format(
      'create policy app_anon_todo on public.%I for all to anon, authenticated '
      'using (true) with check (true)', t);
    execute format(
      'grant select, insert, update, delete on table public.%I to anon, authenticated', t);
  end loop;
end $$;
