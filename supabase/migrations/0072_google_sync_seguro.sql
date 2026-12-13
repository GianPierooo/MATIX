-- ============================================================================
-- Matix · Calendario · Sync con Google sin eco, sin duplicados y sin
-- borrados que reaparecen (auditoría 13-dic-2026). Solo ADITIVA.
-- ----------------------------------------------------------------------------
-- 1. `eventos.sincronizado_en`: cuándo el sync escribió la fila por última
--    vez. "El hub cambió después del sync" = actualizado_en > sincronizado_en.
--    Antes se comparaba contra google_updated_at (el reloj de Google), pero el
--    trigger de actualizado_en lo deja siempre por delante tras cada escritura
--    del sync: cada evento importado se volvía a subir a Google (eco).
--    Un trigger pone now() cuando el sync lo escribe, así comparte el mismo
--    reloj que actualizado_en (sin desfase entre la función y la base).
-- 2. `eventos_google_borrados`: lápidas de eventos ligados a Google que se
--    borraron para siempre en el hub antes de que el sync los quitara de
--    Google. Sin esto, el siguiente sync los volvía a importar.
-- 3. `oauth_google.sincronizando_desde`: candado para que dos syncs a la vez
--    (callback + apertura de la app) no suban el mismo evento dos veces.
-- 4. restaurar_evento ya no borra el vínculo con Google: si el evento sigue
--    allá, se actualiza; si ya no existe, el sync lo vuelve a subir. Antes, al
--    restaurar antes del sync, el evento quedaba duplicado en Google y en Matix.
-- ============================================================================

alter table public.eventos
  add column if not exists sincronizado_en timestamptz;

create or replace function public.evento_marcar_sincronizado()
returns trigger
language plpgsql
set search_path = public
as $$
begin
  if tg_op = 'INSERT' then
    if new.sincronizado_en is not null then
      new.sincronizado_en := now();
    end if;
  elsif new.sincronizado_en is distinct from old.sincronizado_en
        and new.sincronizado_en is not null then
    new.sincronizado_en := now();
  end if;
  return new;
end;
$$;

drop trigger if exists trg_eventos_sincronizado on public.eventos;
create trigger trg_eventos_sincronizado
  before insert or update on public.eventos
  for each row execute function public.evento_marcar_sincronizado();

-- Lo que ya está ligado a Google se da por sincronizado HOY (corta el eco que
-- tenía en cola cientos de eventos importados). Sin tocar actualizado_en, para
-- que lo editado en Google desde entonces igual baje en el próximo sync.
alter table public.eventos disable trigger trg_eventos_actualizado;
update public.eventos
   set sincronizado_en = now()
 where external_id is not null and sincronizado_en is null;
alter table public.eventos enable trigger trg_eventos_actualizado;

-- ── Lápidas ─────────────────────────────────────────────────────────────────

create table if not exists public.eventos_google_borrados (
  external_account text not null,
  external_id      text not null,
  borrado_en       timestamptz not null default now(),
  primary key (external_account, external_id)
);

-- Solo la Edge Function (service_role) la lee y la limpia.
alter table public.eventos_google_borrados enable row level security;

create or replace function public.evento_lapida_google()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if old.external_id is not null and old.external_account is not null then
    insert into public.eventos_google_borrados (external_account, external_id)
    values (old.external_account, old.external_id)
    on conflict do nothing;
  end if;
  return old;
end;
$$;

drop trigger if exists trg_eventos_lapida_google on public.eventos;
create trigger trg_eventos_lapida_google
  before delete on public.eventos
  for each row execute function public.evento_lapida_google();

-- ── Candado del sync ────────────────────────────────────────────────────────

alter table public.oauth_google
  add column if not exists sincronizando_desde timestamptz;

-- ── restaurar_evento conserva el vínculo con Google ─────────────────────────

create or replace function public.restaurar_evento(p_id uuid)
returns jsonb
language plpgsql
set search_path = public
as $$
declare
  r public.eventos;
begin
  update public.eventos
     set eliminado_en = null
   where id = p_id
  returning * into r;
  if not found then
    raise exception 'Ese evento ya no está en el hub.' using errcode = 'PT404';
  end if;
  return to_jsonb(r);
end;
$$;
