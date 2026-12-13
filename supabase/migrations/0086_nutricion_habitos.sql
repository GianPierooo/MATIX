-- ============================================================================
-- Matix · Nutrición · Hábitos como meta (13-dic-2026). Solo ADITIVA.
-- ----------------------------------------------------------------------------
-- nutri_habitos: "3 comidas caseras al día", "sin gaseosa entre semana"...
--   - veces_dia: cuántos checks pide el día (1 = un solo check).
--   - dias: 'diario', 'entre_semana' (lun-vie) o 'fin_de_semana'.
-- nutri_habito_checks: los checks de cada día (uno por hábito y fecha de Lima,
--   con cuántas veces lo cumpliste).
-- ============================================================================
create table if not exists public.nutri_habitos (
  id          uuid primary key default gen_random_uuid(),
  nombre      text not null check (char_length(nombre) between 1 and 80),
  veces_dia   smallint not null default 1 check (veces_dia between 1 and 10),
  dias        text not null default 'diario'
                check (dias in ('diario', 'entre_semana', 'fin_de_semana')),
  activo      boolean not null default true,
  orden       integer not null default 0,
  creado_en   timestamptz not null default now()
);

create table if not exists public.nutri_habito_checks (
  habito_id  uuid not null references public.nutri_habitos(id) on delete cascade,
  fecha      date not null,
  veces      smallint not null default 1 check (veces between 1 and 10),
  primary key (habito_id, fecha)
);

alter table public.nutri_habitos enable row level security;
drop policy if exists app_anon_todo on public.nutri_habitos;
create policy app_anon_todo on public.nutri_habitos for all to anon, authenticated
  using (true) with check (true);
grant select, insert, update, delete on table public.nutri_habitos to anon, authenticated;

alter table public.nutri_habito_checks enable row level security;
drop policy if exists app_anon_todo on public.nutri_habito_checks;
create policy app_anon_todo on public.nutri_habito_checks for all to anon, authenticated
  using (true) with check (true);
grant select, insert, update, delete on table public.nutri_habito_checks to anon, authenticated;
