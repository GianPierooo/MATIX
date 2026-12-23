-- 0122: Cuándo te pagan, guardado en la base (correcciones de Plata).
--
-- Antes el día de pago sin monto solo quedaba en el teléfono: si
-- reinstalabas o usabas otro teléfono, se perdía. Ahora vive aquí, con la
-- quincena (un segundo día de pago) y el pago irregular (sin día fijo: el
-- "Hoy puedes gastar" se calcula hasta fin de mes y no te pide el día).
--
-- ADITIVA: una tabla nueva de una sola fila. No toca datos existentes.

create table if not exists public.fin_config_plata (
  id               boolean      primary key default true check (id),
  dia_pago         smallint     check (dia_pago between 1 and 31),
  dia_pago_2       smallint     check (dia_pago_2 between 1 and 31),
  pago_irregular   boolean      not null default false,
  actualizado_en   timestamptz  not null default now()
);
insert into public.fin_config_plata (id) values (true) on conflict do nothing;

-- Acceso de la app (anon key, sin login: ver 0051).
alter table public.fin_config_plata enable row level security;
drop policy if exists app_anon_todo on public.fin_config_plata;
create policy app_anon_todo on public.fin_config_plata for all
  to anon, authenticated using (true) with check (true);
grant select, insert, update, delete on table public.fin_config_plata
  to anon, authenticated;
