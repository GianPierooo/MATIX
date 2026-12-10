-- ============================================================================
-- 0068 · Finanzas: pagos programados y presupuestos (Plan sin servidor,
--        Fase 3 · bloque C)
-- ----------------------------------------------------------------------------
-- Pagos programados (como los "planned payments" de Wallet): alquiler,
-- Netflix, sueldo… con su próxima fecha y frecuencia. La app avisa con una
-- notificación local y, al confirmar ("Pagado"), la RPC registra el
-- movimiento y pasa a la siguiente fecha EN UNA SOLA TRANSACCIÓN, con la
-- fecha esperada como candado: si el Android y el iPhone confirman a la vez,
-- solo uno registra (el otro recibe null).
--
-- Presupuestos: un monto mensual (o semanal) por categoría. El avance, el
-- ritmo diario y los avisos al 80 % / 100 % se calculan en Dart.
--
-- ADITIVA: tablas y una columna nuevas (`movimientos.programado_id`).
-- ============================================================================

-- 1) Pagos programados -------------------------------------------------------
create table if not exists public.fin_programados (
  id                 uuid          primary key default gen_random_uuid(),
  nombre             text          not null check (length(trim(nombre)) > 0),
  tipo               text          not null default 'gasto'
                       check (tipo in ('gasto', 'ingreso', 'transferencia')),
  monto              numeric(12,2) not null check (monto > 0),
  categoria_id       uuid          references public.fin_categorias (id) on delete set null,
  cuenta_id          uuid          references public.fin_cuentas (id) on delete set null,
  cuenta_destino_id  uuid          references public.fin_cuentas (id) on delete set null,
  nota               text          not null default '',
  etiquetas          text[]        not null default '{}',
  frecuencia         text          not null default 'mensual'
                       check (frecuencia in ('unica', 'semanal', 'mensual', 'anual')),
  -- Cada cuántas semanas/meses/años (1 = todos).
  cada               smallint      not null default 1 check (cada between 1 and 24),
  proxima_fecha      date          not null,
  -- Día del mes original: un pago del 31 cae el 28/29 en febrero y vuelve al
  -- 31 en marzo (no se va corriendo).
  dia_ancla          smallint      not null check (dia_ancla between 1 and 31),
  hasta              date,
  avisar_dias_antes  smallint      not null default 1 check (avisar_dias_antes between 0 and 7),
  activo             boolean       not null default true,
  creado_en          timestamptz   not null default now(),
  actualizado_en     timestamptz   not null default now(),
  check (tipo <> 'transferencia'
         or (cuenta_id is not null and cuenta_destino_id is not null
             and cuenta_id <> cuenta_destino_id)),
  check (tipo = 'transferencia' or cuenta_destino_id is null)
);
create index if not exists ix_fin_programados_proxima
  on public.fin_programados (proxima_fecha) where activo;

drop trigger if exists trg_fin_programados_actualizado on public.fin_programados;
create trigger trg_fin_programados_actualizado
  before update on public.fin_programados
  for each row execute function public.tocar_actualizado();

alter table public.movimientos
  add column if not exists programado_id uuid
    references public.fin_programados (id) on delete set null;
create index if not exists ix_movimientos_programado
  on public.movimientos (programado_id) where programado_id is not null;

-- 2) Presupuestos -----------------------------------------------------------
create table if not exists public.fin_presupuestos (
  id              uuid          primary key default gen_random_uuid(),
  -- Principal (cuenta sus subcategorías) o subcategoría.
  categoria_id    uuid          not null references public.fin_categorias (id) on delete cascade,
  monto           numeric(12,2) not null check (monto > 0),
  periodo         text          not null default 'mensual'
                    check (periodo in ('mensual', 'semanal')),
  activo          boolean       not null default true,
  creado_en       timestamptz   not null default now(),
  actualizado_en  timestamptz   not null default now()
);
create unique index if not exists uq_fin_presupuestos_categoria
  on public.fin_presupuestos (categoria_id, periodo);

drop trigger if exists trg_fin_presupuestos_actualizado on public.fin_presupuestos;
create trigger trg_fin_presupuestos_actualizado
  before update on public.fin_presupuestos
  for each row execute function public.tocar_actualizado();

-- 3) Siguiente fecha ---------------------------------------------------------
create or replace function public.fin_siguiente_fecha(
  p_fecha date, p_frecuencia text, p_cada smallint, p_ancla smallint
) returns date
language plpgsql
immutable
set search_path = public
as $$
declare
  base date;
  ultimo int;
begin
  if p_frecuencia = 'unica' then
    return null;
  elsif p_frecuencia = 'semanal' then
    return p_fecha + (7 * p_cada);
  end if;
  base := (date_trunc('month', p_fecha)
           + make_interval(months => case when p_frecuencia = 'anual'
                                          then 12 * p_cada else p_cada end))::date;
  ultimo := extract(day from (base + interval '1 month - 1 day'))::int;
  return make_date(extract(year from base)::int, extract(month from base)::int,
                   least(p_ancla, ultimo));
end;
$$;

-- Avanza a la siguiente fecha (o desactiva si ya no hay más).
create or replace function public._fin_avanzar_programado(p public.fin_programados)
returns void
language plpgsql
set search_path = public
as $$
declare
  sig date := public.fin_siguiente_fecha(p.proxima_fecha, p.frecuencia, p.cada, p.dia_ancla);
begin
  if sig is null or (p.hasta is not null and sig > p.hasta) then
    update public.fin_programados set activo = false where id = p.id;
  else
    update public.fin_programados set proxima_fecha = sig where id = p.id;
  end if;
end;
$$;

-- 4) Registrar / saltar ------------------------------------------------------
-- Registra el pago de [p_fecha_esperada] como movimiento (con el monto que
-- se diga, o el del programado) y avanza. Devuelve el id del movimiento, o
-- null si ese pago ya no está pendiente (otro dispositivo lo registró).
create or replace function public.fin_registrar_programado(
  p_id uuid,
  p_fecha_esperada date,
  p_monto numeric default null,
  p_fecha date default null,
  p_categoria_texto text default null
) returns uuid
language plpgsql
set search_path = public
as $$
declare
  p public.fin_programados;
  nuevo uuid;
begin
  select * into p from public.fin_programados where id = p_id for update;
  if not found or not p.activo or p.proxima_fecha <> p_fecha_esperada then
    return null;
  end if;
  if p_monto is not null and p_monto <= 0 then
    raise exception 'monto_invalido' using errcode = '22023';
  end if;
  insert into public.movimientos
    (tipo, monto, categoria, fecha, nota, categoria_id, cuenta_id,
     cuenta_destino_id, etiquetas, programado_id)
  values
    (p.tipo, coalesce(p_monto, p.monto),
     case when p.tipo = 'transferencia' then 'Transferencia'
          else coalesce(nullif(trim(p_categoria_texto), ''), 'Otros') end,
     coalesce(p_fecha, p.proxima_fecha),
     case when p.nota = '' then p.nombre else p.nota end,
     case when p.tipo = 'transferencia' then null else p.categoria_id end,
     p.cuenta_id, p.cuenta_destino_id, p.etiquetas, p.id)
  returning id into nuevo;
  perform public._fin_avanzar_programado(p);
  return nuevo;
end;
$$;

-- Salta el pago de [p_fecha_esperada] sin registrar nada. true si saltó.
create or replace function public.fin_saltar_programado(
  p_id uuid, p_fecha_esperada date
) returns boolean
language plpgsql
set search_path = public
as $$
declare
  p public.fin_programados;
begin
  select * into p from public.fin_programados where id = p_id for update;
  if not found or not p.activo or p.proxima_fecha <> p_fecha_esperada then
    return false;
  end if;
  perform public._fin_avanzar_programado(p);
  return true;
end;
$$;

-- 5) Acceso (app sin login, ver 0051) ----------------------------------------
alter table public.fin_programados  enable row level security;
alter table public.fin_presupuestos enable row level security;
drop policy if exists app_anon_todo on public.fin_programados;
create policy app_anon_todo on public.fin_programados for all
  to anon, authenticated using (true) with check (true);
drop policy if exists app_anon_todo on public.fin_presupuestos;
create policy app_anon_todo on public.fin_presupuestos for all
  to anon, authenticated using (true) with check (true);
grant select, insert, update, delete on table public.fin_programados  to anon, authenticated;
grant select, insert, update, delete on table public.fin_presupuestos to anon, authenticated;
grant execute on function public.fin_siguiente_fecha(date, text, smallint, smallint) to anon, authenticated;
grant execute on function public.fin_registrar_programado(uuid, date, numeric, date, text) to anon, authenticated;
grant execute on function public.fin_saltar_programado(uuid, date) to anon, authenticated;
