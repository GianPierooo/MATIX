-- 0111_asistente_no_entendido.sql — frases que el asistente sin IA no
-- entendió, para mejorar sus reconocedores con pedidos reales.
--
-- Se guardan SOLO aquí (nunca en logs): la frase tal como llegó, su forma
-- normalizada (una fila por frase), cuántas veces se dijo y cuándo fue la
-- última. `resuelta` se marca cuando un reconocedor nuevo ya la entiende.
--
-- anotar_no_entendido() suma una vez de forma atómica (insert ... on
-- conflict), sin leer antes. Aditiva: tabla y función nuevas.

create table if not exists public.asistente_no_entendido (
  id          uuid primary key default gen_random_uuid(),
  frase       text not null check (length(trim(frase)) > 0),
  frase_norm  text not null unique check (length(trim(frase_norm)) > 0),
  veces       int not null default 1,
  ultima_vez  timestamptz not null default now(),
  resuelta    boolean not null default false,
  creado_en   timestamptz not null default now()
);

alter table public.asistente_no_entendido enable row level security;
drop policy if exists app_anon_todo on public.asistente_no_entendido;
create policy app_anon_todo on public.asistente_no_entendido for all to anon, authenticated
  using (true) with check (true);
grant select, insert, update, delete on table public.asistente_no_entendido to anon, authenticated;

create or replace function public.anotar_no_entendido(
  p_frase text,
  p_frase_norm text,
  p_veces int default 1
) returns void
language sql
security invoker
set search_path = public
as $$
  insert into public.asistente_no_entendido (frase, frase_norm, veces)
  values (left(p_frase, 300), left(p_frase_norm, 300), greatest(p_veces, 1))
  on conflict (frase_norm) do update
    set veces = public.asistente_no_entendido.veces + greatest(p_veces, 1),
        frase = excluded.frase,
        ultima_vez = now(),
        resuelta = false;
$$;

grant execute on function public.anotar_no_entendido(text, text, int) to anon, authenticated;
