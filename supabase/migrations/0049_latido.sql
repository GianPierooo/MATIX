-- 0049_latido.sql — latido anti-pausa del plan free de Supabase.
--
-- Contexto (10-dic-2026): el proyecto se volvio a pausar entre el 4 y el 8 de
-- diciembre aunque el keep-alive hacia un SELECT cada ~3 dias. Supabase mide
-- "actividad de la base", y un SELECT de solo lectura no basto. El keep-alive
-- ahora ESCRIBE: llama a latir(), que actualiza una fila con la hora actual.
--
-- Aditiva: crea una tabla de una sola fila y una funcion. No toca datos.

create table if not exists public.latido (
  id smallint primary key default 1 check (id = 1),
  ultimo timestamptz not null default now(),
  veces bigint not null default 0
);

-- RLS activo y sin politicas: anon y authenticated no ven nada.
-- Solo el service_role (keep-alive del CI) llama a latir().
alter table public.latido enable row level security;

insert into public.latido (id) values (1) on conflict (id) do nothing;

create or replace function public.latir()
returns timestamptz
language sql
security invoker
set search_path = public
as $$
  update public.latido
     set ultimo = now(), veces = veces + 1
   where id = 1
  returning ultimo;
$$;

revoke all on function public.latir() from public, anon, authenticated;
grant execute on function public.latir() to service_role;
