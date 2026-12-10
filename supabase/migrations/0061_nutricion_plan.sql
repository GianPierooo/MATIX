-- 0061_nutricion_plan.sql — Nutrición, fase N3 (docs/Nutricion.md).
--
-- Plan de comidas semanal armado por reglas en la app (sin IA): un ítem por
-- alimento de cada comida de cada día. Guarda COPIA de kcal y macros, igual
-- que nutri_registros. "hecho" se marca al registrarlo con un toque, y
-- registro_id apunta al registro creado.
--
-- Aditiva: solo crea la tabla (if not exists). Acceso de la app como en 0051.

create table if not exists public.nutri_plan (
  id             uuid primary key default gen_random_uuid(),
  fecha          date not null,
  comida         text not null
                   check (comida in ('desayuno', 'almuerzo', 'cena', 'snack')),
  rol            text not null default '',
  alimento_id    uuid references public.nutri_alimentos(id) on delete set null,
  nombre         text not null,
  porcion        text not null default '',
  cantidad       numeric(6,2) not null default 1 check (cantidad > 0),
  gramos         numeric(7,2),
  kcal           numeric(7,2) not null check (kcal >= 0),
  proteina       numeric(6,2) not null default 0,
  carbos         numeric(6,2) not null default 0,
  grasa          numeric(6,2) not null default 0,
  orden          int not null default 0,
  hecho          boolean not null default false,
  registro_id    uuid references public.nutri_registros(id) on delete set null,
  creado_en      timestamptz not null default now(),
  actualizado_en timestamptz not null default now()
);
create index if not exists nutri_plan_fecha_idx
  on public.nutri_plan (fecha, comida, orden);

drop trigger if exists nutri_plan_tocar on public.nutri_plan;
create trigger nutri_plan_tocar before update on public.nutri_plan
  for each row execute function public.tocar_actualizado();

alter table public.nutri_plan enable row level security;
drop policy if exists app_anon_todo on public.nutri_plan;
create policy app_anon_todo on public.nutri_plan for all to anon, authenticated
  using (true) with check (true);
grant select, insert, update, delete on table public.nutri_plan to anon, authenticated;
