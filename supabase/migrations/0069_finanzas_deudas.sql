-- ============================================================================
-- 0069 · Finanzas: deudas (Plan sin servidor, Fase 3 · bloque E)
-- ----------------------------------------------------------------------------
-- Quién te debe y a quién le debes, con abonos parciales. Un préstamo NO es
-- gasto ni ingreso (no ensucia los resúmenes), pero sí mueve el saldo de la
-- cuenta de la que salió o a la que entró: la app lo suma en Dart al calcular
-- saldos por cuenta.
--
-- Invariante en Postgres: la deuda se cierra sola cuando los abonos cubren
-- el monto, y se reabre si se borra un abono.
--
-- ADITIVA: dos tablas nuevas.
-- ============================================================================

create table if not exists public.fin_deudas (
  id              uuid          primary key default gen_random_uuid(),
  persona         text          not null check (length(trim(persona)) > 0),
  -- me_deben: yo presté. debo: me prestaron.
  direccion       text          not null check (direccion in ('me_deben', 'debo')),
  monto           numeric(12,2) not null check (monto > 0),
  fecha           date          not null default current_date,
  vence           date,
  nota            text          not null default '',
  -- De qué cuenta salió (me_deben) o a cuál entró (debo). NULL = no afecta
  -- ningún saldo.
  cuenta_id       uuid          references public.fin_cuentas (id) on delete set null,
  cerrada         boolean       not null default false,
  creado_en       timestamptz   not null default now(),
  actualizado_en  timestamptz   not null default now()
);
create index if not exists ix_fin_deudas_abiertas
  on public.fin_deudas (cerrada, fecha desc);

drop trigger if exists trg_fin_deudas_actualizado on public.fin_deudas;
create trigger trg_fin_deudas_actualizado
  before update on public.fin_deudas
  for each row execute function public.tocar_actualizado();

create table if not exists public.fin_deuda_abonos (
  id         uuid          primary key default gen_random_uuid(),
  deuda_id   uuid          not null references public.fin_deudas (id) on delete cascade,
  monto      numeric(12,2) not null check (monto > 0),
  fecha      date          not null default current_date,
  -- A qué cuenta entró (me_deben) o de cuál salió (debo).
  cuenta_id  uuid          references public.fin_cuentas (id) on delete set null,
  nota       text          not null default '',
  creado_en  timestamptz   not null default now()
);
create index if not exists ix_fin_deuda_abonos_deuda
  on public.fin_deuda_abonos (deuda_id);

-- Cierra o reabre la deuda según lo abonado.
create or replace function public.fin_deuda_recalcular()
returns trigger
language plpgsql
set search_path = public
as $$
declare
  d_id uuid := coalesce(new.deuda_id, old.deuda_id);
  abonado numeric;
begin
  select coalesce(sum(monto), 0) into abonado
    from public.fin_deuda_abonos where deuda_id = d_id;
  update public.fin_deudas
     set cerrada = (abonado >= monto)
   where id = d_id and cerrada is distinct from (abonado >= monto);
  return null;
end;
$$;

drop trigger if exists trg_fin_deuda_abonos_recalcular on public.fin_deuda_abonos;
create trigger trg_fin_deuda_abonos_recalcular
  after insert or update or delete on public.fin_deuda_abonos
  for each row execute function public.fin_deuda_recalcular();

-- Si cambia el monto de la deuda, también se recalcula.
create or replace function public.fin_deuda_monto_cambia()
returns trigger
language plpgsql
set search_path = public
as $$
begin
  if new.monto is distinct from old.monto then
    new.cerrada := (select coalesce(sum(monto), 0) from public.fin_deuda_abonos
                     where deuda_id = new.id) >= new.monto;
  end if;
  return new;
end;
$$;

drop trigger if exists trg_fin_deudas_monto on public.fin_deudas;
create trigger trg_fin_deudas_monto
  before update of monto on public.fin_deudas
  for each row execute function public.fin_deuda_monto_cambia();

alter table public.fin_deudas       enable row level security;
alter table public.fin_deuda_abonos enable row level security;
drop policy if exists app_anon_todo on public.fin_deudas;
create policy app_anon_todo on public.fin_deudas for all
  to anon, authenticated using (true) with check (true);
drop policy if exists app_anon_todo on public.fin_deuda_abonos;
create policy app_anon_todo on public.fin_deuda_abonos for all
  to anon, authenticated using (true) with check (true);
grant select, insert, update, delete on table public.fin_deudas       to anon, authenticated;
grant select, insert, update, delete on table public.fin_deuda_abonos to anon, authenticated;
