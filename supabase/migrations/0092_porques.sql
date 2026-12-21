-- 0092 · Mis porqués (sesión METAS). Aditiva.
--
-- Las razones de fondo de Gian, con sus palabras: por qué quiere el dinero,
-- lo que no quiere volver a vivir, frases que lo empujan. Hoy muestra una
-- cada día (la rotación se calcula en la app:
-- app/lib/features/metas/domain/motivacion.dart).
--
--   tipo        porque | no_quiero | frase
--   sobre_plata se ve en todas las metas de plata
--   meta_id     ligado a una meta general (opcional)
--   fin_meta_id ligado a una meta de compra de Plata (opcional)
--
-- Texto muy personal: nunca va a logs ni al widget de la pantalla de bloqueo.

create table if not exists public.porques (
  id              uuid primary key default gen_random_uuid(),
  texto           text not null check (length(trim(texto)) > 0),
  tipo            text not null default 'porque'
                  check (tipo in ('porque', 'no_quiero', 'frase')),
  sobre_plata     boolean not null default false,
  meta_id         uuid references public.metas (id) on delete set null,
  fin_meta_id     uuid references public.fin_metas (id) on delete set null,
  orden           integer not null default 0,
  creado_en       timestamptz not null default now(),
  actualizado_en  timestamptz not null default now()
);

create index if not exists porques_creado_idx on public.porques (creado_en);
create index if not exists porques_meta_idx on public.porques (meta_id);
create index if not exists porques_fin_meta_idx on public.porques (fin_meta_id);

drop trigger if exists porques_tocar_actualizado on public.porques;
create trigger porques_tocar_actualizado
  before update on public.porques
  for each row execute function public.tocar_actualizado();

alter table public.porques enable row level security;
drop policy if exists app_anon_todo on public.porques;
create policy app_anon_todo on public.porques for all
  to anon, authenticated using (true) with check (true);

grant select, insert, update, delete on table public.porques to anon, authenticated;
