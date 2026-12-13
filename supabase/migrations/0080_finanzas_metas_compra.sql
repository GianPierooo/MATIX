-- ============================================================================
-- 0080 · Finanzas: metas de compra
-- ----------------------------------------------------------------------------
-- "Quiero comprar X por S/ N para tal fecha". Lo que apartas para la meta NO
-- es un movimiento: la plata sigue en tu cuenta (el saldo no cambia), solo
-- queda "apartada". La app resta lo apartado para mostrar lo libre de cada
-- cuenta. Al comprar se crea UN gasto normal (movimiento_id) y la meta deja
-- de apartar, así el saldo baja una sola vez.
--
-- ADITIVA: dos tablas nuevas.
-- ============================================================================

create table if not exists public.fin_metas (
  id              uuid          primary key default gen_random_uuid(),
  nombre          text          not null check (length(trim(nombre)) > 0),
  monto           numeric(12,2) not null check (monto > 0),
  fecha_meta      date,
  -- Cuenta donde vive lo apartado (la "alcancía"). NULL = sin cuenta.
  cuenta_id       uuid          references public.fin_cuentas (id) on delete set null,
  icono           text          not null default 'meta',
  -- activa: juntando. comprada: ya la compraste (creó un gasto).
  -- archivada: la dejaste (lo apartado se libera).
  estado          text          not null default 'activa'
                    check (estado in ('activa', 'comprada', 'archivada')),
  logrado_en      timestamptz,
  movimiento_id   uuid          references public.movimientos (id) on delete set null,
  nota            text          not null default '',
  creado_en       timestamptz   not null default now(),
  actualizado_en  timestamptz   not null default now()
);
create index if not exists ix_fin_metas_estado
  on public.fin_metas (estado, creado_en desc);

drop trigger if exists trg_fin_metas_actualizado on public.fin_metas;
create trigger trg_fin_metas_actualizado
  before update on public.fin_metas
  for each row execute function public.tocar_actualizado();

create table if not exists public.fin_meta_aportes (
  id         uuid          primary key default gen_random_uuid(),
  meta_id    uuid          not null references public.fin_metas (id) on delete cascade,
  -- Positivo = apartas. Negativo = sacas de la meta.
  monto      numeric(12,2) not null check (monto <> 0),
  fecha      date          not null default ((now() at time zone 'America/Lima')::date),
  -- cuenta: plata que ya tenías. ahorro: un gasto que no hiciste.
  origen     text          not null default 'cuenta' check (origen in ('cuenta', 'ahorro')),
  nota       text          not null default '',
  creado_en  timestamptz   not null default now()
);
create index if not exists ix_fin_meta_aportes_meta
  on public.fin_meta_aportes (meta_id);

alter table public.fin_metas        enable row level security;
alter table public.fin_meta_aportes enable row level security;
drop policy if exists app_anon_todo on public.fin_metas;
create policy app_anon_todo on public.fin_metas for all
  to anon, authenticated using (true) with check (true);
drop policy if exists app_anon_todo on public.fin_meta_aportes;
create policy app_anon_todo on public.fin_meta_aportes for all
  to anon, authenticated using (true) with check (true);
grant select, insert, update, delete on table public.fin_metas        to anon, authenticated;
grant select, insert, update, delete on table public.fin_meta_aportes to anon, authenticated;
