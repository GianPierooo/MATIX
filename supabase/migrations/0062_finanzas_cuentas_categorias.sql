-- ============================================================================
-- 0062 · Finanzas: cuentas, categorías con subcategorías, etiquetas y
--        transferencias (Plan sin servidor, Fase 3 · bloque A)
-- ----------------------------------------------------------------------------
-- Inspirado en Wallet (BudgetBakers): categorías principales fijas con
-- subcategorías propias, cuentas con su saldo (efectivo, Yape, banco…),
-- etiquetas aparte de la categoría y transferencias entre cuentas que no
-- cuentan como gasto ni ingreso.
--
-- ADITIVA: no borra filas ni columnas. `movimientos.categoria` (texto) se
-- mantiene: la app escribe ahí el nombre de la categoría PRINCIPAL para que
-- lo viejo (Inicio, resúmenes) siga funcionando. Los movimientos existentes NO
-- se reasignan aquí (eso va aparte, con visto bueno de Gian).
-- Lo único que se reemplaza es el CHECK de `movimientos.tipo`, para admitir
-- 'transferencia' (no pierde datos).
-- Saldos por cuenta: se calculan en Dart sobre la lista de movimientos.
-- ============================================================================

-- 1) Cuentas ----------------------------------------------------------------
create table if not exists public.fin_cuentas (
  id              uuid          primary key default gen_random_uuid(),
  nombre          text          not null check (length(trim(nombre)) > 0),
  tipo            text          not null default 'efectivo'
                    check (tipo in ('efectivo', 'billetera', 'banco', 'tarjeta')),
  -- Lo que había en la cuenta antes del primer movimiento registrado.
  saldo_inicial   numeric(12,2) not null default 0,
  archivada       boolean       not null default false,
  orden           integer       not null default 0,
  creado_en       timestamptz   not null default now(),
  actualizado_en  timestamptz   not null default now()
);
create unique index if not exists uq_fin_cuentas_nombre
  on public.fin_cuentas (lower(nombre));

drop trigger if exists trg_fin_cuentas_actualizado on public.fin_cuentas;
create trigger trg_fin_cuentas_actualizado
  before update on public.fin_cuentas
  for each row execute function public.tocar_actualizado();

-- 2) Categorías (dos niveles: principal → subcategoría) ----------------------
create table if not exists public.fin_categorias (
  id              uuid          primary key default gen_random_uuid(),
  nombre          text          not null check (length(trim(nombre)) > 0),
  tipo            text          not null check (tipo in ('gasto', 'ingreso')),
  -- NULL = principal. Borrar una principal borra sus subcategorías; los
  -- movimientos quedan sin categoría (on delete set null). La app archiva en
  -- vez de borrar.
  padre_id        uuid          references public.fin_categorias (id) on delete cascade,
  -- Clave de ícono que la app traduce a un IconData (ver dominio en Dart).
  icono           text          not null default 'otros',
  archivada       boolean       not null default false,
  orden           integer       not null default 0,
  creado_en       timestamptz   not null default now(),
  actualizado_en  timestamptz   not null default now(),
  check (padre_id is distinct from id)
);
create unique index if not exists uq_fin_categorias_nombre
  on public.fin_categorias (
    tipo,
    coalesce(padre_id, '00000000-0000-0000-0000-000000000000'::uuid),
    lower(nombre)
  );
create index if not exists idx_fin_categorias_padre
  on public.fin_categorias (padre_id);

drop trigger if exists trg_fin_categorias_actualizado on public.fin_categorias;
create trigger trg_fin_categorias_actualizado
  before update on public.fin_categorias
  for each row execute function public.tocar_actualizado();

-- Invariante: una subcategoría cuelga de una PRINCIPAL del MISMO tipo (solo
-- dos niveles).
create or replace function public.fin_categorias_validar()
returns trigger
language plpgsql
set search_path = public
as $$
declare
  p record;
begin
  if new.padre_id is null then
    return new;
  end if;
  select padre_id, tipo into p from public.fin_categorias where id = new.padre_id;
  if not found then
    raise exception 'La categoría padre no existe';
  end if;
  if p.padre_id is not null then
    raise exception 'Solo hay dos niveles: la categoría padre debe ser principal';
  end if;
  if p.tipo <> new.tipo then
    raise exception 'La subcategoría debe ser del mismo tipo que su principal';
  end if;
  return new;
end;
$$;

drop trigger if exists trg_fin_categorias_validar on public.fin_categorias;
create trigger trg_fin_categorias_validar
  before insert or update on public.fin_categorias
  for each row execute function public.fin_categorias_validar();

-- 3) Movimientos: categoría, cuenta, etiquetas y transferencias ---------------
alter table public.movimientos
  add column if not exists categoria_id uuid
    references public.fin_categorias (id) on delete set null,
  add column if not exists cuenta_id uuid
    references public.fin_cuentas (id) on delete set null,
  add column if not exists cuenta_destino_id uuid
    references public.fin_cuentas (id) on delete set null,
  add column if not exists etiquetas text[] not null default '{}';

create index if not exists idx_movimientos_categoria_id on public.movimientos (categoria_id);
create index if not exists idx_movimientos_cuenta_id    on public.movimientos (cuenta_id);
create index if not exists idx_movimientos_cuenta_dest  on public.movimientos (cuenta_destino_id);
create index if not exists idx_movimientos_etiquetas    on public.movimientos using gin (etiquetas);

-- 'transferencia' mueve plata de una cuenta a otra: no es gasto ni ingreso.
alter table public.movimientos drop constraint if exists movimientos_tipo_check;
alter table public.movimientos
  add constraint movimientos_tipo_check
  check (tipo in ('ingreso', 'gasto', 'transferencia'));

-- Una transferencia necesita origen y destino distintos; los demás no llevan
-- destino. (on delete set null de una cuenta puede dejar una transferencia sin
-- origen/destino: por eso se exige solo cuando ambos existen o se escriben.)
alter table public.movimientos drop constraint if exists movimientos_transferencia_check;
alter table public.movimientos
  add constraint movimientos_transferencia_check
  check (
    (tipo = 'transferencia' and (cuenta_id is null or cuenta_destino_id is null
                                  or cuenta_id <> cuenta_destino_id))
    or (tipo <> 'transferencia' and cuenta_destino_id is null)
  );

-- 4) Acceso de la app (anon key, sin login: ver 0051) -----------------------
alter table public.fin_cuentas    enable row level security;
alter table public.fin_categorias enable row level security;
drop policy if exists app_anon_todo on public.fin_cuentas;
create policy app_anon_todo on public.fin_cuentas for all
  to anon, authenticated using (true) with check (true);
drop policy if exists app_anon_todo on public.fin_categorias;
create policy app_anon_todo on public.fin_categorias for all
  to anon, authenticated using (true) with check (true);
grant select, insert, update, delete on table public.fin_cuentas    to anon, authenticated;
grant select, insert, update, delete on table public.fin_categorias to anon, authenticated;

-- 5) Datos iniciales (idempotentes) -----------------------------------------
insert into public.fin_cuentas (nombre, tipo, orden) values
  ('Efectivo', 'efectivo', 0),
  ('Yape', 'billetera', 1),
  ('Banco', 'banco', 2)
on conflict do nothing;

insert into public.fin_categorias (nombre, tipo, icono, orden) values
  ('Comida', 'gasto', 'comida', 0),
  ('Transporte', 'gasto', 'transporte', 1),
  ('Casa', 'gasto', 'casa', 2),
  ('Servicios', 'gasto', 'servicios', 3),
  ('Salud', 'gasto', 'salud', 4),
  ('Universidad', 'gasto', 'universidad', 5),
  ('Ocio', 'gasto', 'ocio', 6),
  ('Compras', 'gasto', 'compras', 7),
  ('Suscripciones', 'gasto', 'suscripciones', 8),
  ('Personal', 'gasto', 'personal', 9),
  ('Envíos a personas', 'gasto', 'envios', 10),
  ('Otros', 'gasto', 'otros', 11),
  ('Sueldo', 'ingreso', 'sueldo', 0),
  ('Trabajos extra', 'ingreso', 'extra', 1),
  ('Regalos recibidos', 'ingreso', 'regalo', 2),
  ('Reembolsos', 'ingreso', 'reembolso', 3),
  ('Otros ingresos', 'ingreso', 'otros', 4)
on conflict do nothing;

insert into public.fin_categorias (nombre, tipo, padre_id, icono, orden)
select s.nombre, 'gasto', p.id, p.icono, s.orden
from (values
  ('Comida', 'Almuerzo', 0), ('Comida', 'Supermercado', 1),
  ('Comida', 'Delivery', 2), ('Comida', 'Snacks y café', 3),
  ('Transporte', 'Taxi', 0), ('Transporte', 'Pasaje', 1),
  ('Transporte', 'Combustible', 2),
  ('Casa', 'Alquiler', 0), ('Casa', 'Limpieza', 1), ('Casa', 'Muebles', 2),
  ('Servicios', 'Luz', 0), ('Servicios', 'Agua', 1),
  ('Servicios', 'Internet', 2), ('Servicios', 'Celular', 3),
  ('Salud', 'Farmacia', 0), ('Salud', 'Consultas', 1), ('Salud', 'Gimnasio', 2),
  ('Universidad', 'Pensión', 0), ('Universidad', 'Materiales', 1),
  ('Universidad', 'Copias', 2),
  ('Ocio', 'Salidas', 0), ('Ocio', 'Cine', 1), ('Ocio', 'Viajes', 2),
  ('Compras', 'Ropa', 0), ('Compras', 'Tecnología', 1), ('Compras', 'Regalos', 2),
  ('Suscripciones', 'Streaming', 0), ('Suscripciones', 'Software', 1),
  ('Personal', 'Peluquería', 0), ('Personal', 'Cuidado personal', 1)
) as s (padre, nombre, orden)
join public.fin_categorias p
  on p.tipo = 'gasto' and p.padre_id is null and p.nombre = s.padre
on conflict do nothing;
