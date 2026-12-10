-- 0067 · Recordatorios de eventos que se repiten (Plan_Sin_Servidor, Fase 2)
--
-- Problema: la Edge Function `recordatorios` (BASE) manda el push cuando llega
-- `eventos.recordar_en`. En una serie ese campo apuntaba a la PRIMERA
-- ocurrencia (inicio de la serie − offset), así que una clase semanal solo
-- avisaba la primera semana.
--
-- Arreglo, todo en la base y sin tocar la Edge Function:
--   1. `evento_ocurre_en(e, fecha)` y `evento_proximo_inicio(e, desde)`: el
--      motor de recurrencia en SQL (port de `comandos/recurrencia.ocurre_en`:
--      diaria / semanal / mensual, fin hasta / conteo, excepciones).
--   2. Trigger BEFORE en `eventos`: en una serie con recordatorio
--      (`recordatorio_offset_min`), `recordar_en` = próxima ocurrencia cuyo
--      aviso aún no llega − offset. NULL si la serie ya terminó.
--   3. Trigger AFTER INSERT en `recordatorios_enviados`: al mandarse el aviso
--      de una ocurrencia, `recordar_en` salta a la siguiente.
--
-- Aditiva: funciones y triggers nuevos (create or replace / drop if exists),
-- más un recálculo de `recordar_en` en las series que tienen offset.

-- ── Motor de recurrencia ─────────────────────────────────────────────────────

-- ¿La regla (sin fin ni excepciones) cae en `f`? `ini` = día del ancla (Lima).
create or replace function public._evento_cae(e public.eventos, ini date, f date)
returns boolean
language sql
immutable
set search_path = public
as $$
  select case e.recurrencia_freq
    when 'diaria' then true
    when 'semanal' then extract(isodow from f)::smallint = any(
      coalesce(nullif(e.recurrencia_dias_semana, '{}'::smallint[]),
               array[extract(isodow from ini)::smallint]))
    when 'mensual' then extract(day from f) = extract(day from ini)
    else false
  end;
$$;

-- ¿El evento tiene una ocurrencia el día `f` (Lima)? Eventos sueltos: solo
-- su día. Las excepciones cuentan para el conteo pero no ocurren.
create or replace function public.evento_ocurre_en(e public.eventos, f date)
returns boolean
language plpgsql
stable
set search_path = public
as $$
declare
  ini date := (e.inicia_en at time zone 'America/Lima')::date;
  n int;
begin
  if e.recurrencia_freq is null then
    return f = ini;
  end if;
  if f < ini then
    return false;
  end if;
  if e.recurrencia_fin_tipo = 'hasta' and e.recurrencia_hasta is not null
     and f > e.recurrencia_hasta then
    return false;
  end if;
  if not public._evento_cae(e, ini, f) then
    return false;
  end if;
  if e.recurrencia_fin_tipo = 'conteo' and e.recurrencia_conteo is not null then
    select count(*) into n
      from generate_series(ini, f, interval '1 day') g
     where public._evento_cae(e, ini, g::date);
    if n > e.recurrencia_conteo then
      return false;
    end if;
  end if;
  if f = any(coalesce(e.recurrencia_excepciones, '{}'::date[])) then
    return false;
  end if;
  return true;
end;
$$;

-- Inicio de la primera ocurrencia que empieza en `desde` o después (busca
-- hasta ~400 días). NULL si no hay.
create or replace function public.evento_proximo_inicio(
  e public.eventos, desde timestamptz
) returns timestamptz
language plpgsql
stable
set search_path = public
as $$
declare
  ini_local timestamp := e.inicia_en at time zone 'America/Lima';
  hora time := ini_local::time;
  f date := greatest(ini_local::date, (desde at time zone 'America/Lima')::date);
  occ timestamptz;
begin
  for i in 0..400 loop
    if e.recurrencia_fin_tipo = 'hasta' and e.recurrencia_hasta is not null
       and f > e.recurrencia_hasta then
      return null;
    end if;
    if public.evento_ocurre_en(e, f) then
      occ := (f + hora) at time zone 'America/Lima';
      if occ >= desde then
        return occ;
      end if;
    end if;
    f := f + 1;
  end loop;
  return null;
end;
$$;

-- ── recordar_en de una serie = la próxima ocurrencia − offset ───────────────

create or replace function public.evento_recordatorio_serie()
returns trigger
language plpgsql
set search_path = public
as $$
declare
  prox timestamptz;
begin
  -- El salto tras un envío ya puso el valor correcto (ver abajo).
  if current_setting('matix.avanzando_recordatorio', true) = '1' then
    return new;
  end if;
  if new.recurrencia_freq is null or new.recordatorio_offset_min is null then
    return new;
  end if;
  -- Primera ocurrencia cuyo aviso todavía no llega.
  prox := public.evento_proximo_inicio(
    new, now() + make_interval(mins => new.recordatorio_offset_min));
  new.recordar_en := prox - make_interval(mins => new.recordatorio_offset_min);
  return new;
end;
$$;

drop trigger if exists trg_eventos_recordatorio_serie on public.eventos;
create trigger trg_eventos_recordatorio_serie
  before insert or update on public.eventos
  for each row execute function public.evento_recordatorio_serie();

-- Al mandarse el aviso de una ocurrencia, salta a la siguiente.
create or replace function public.evento_avanzar_recordatorio()
returns trigger
language plpgsql
set search_path = public
as $$
declare
  e public.eventos;
  prox timestamptz;
begin
  if new.tipo <> 'evento' then
    return new;
  end if;
  select * into e from public.eventos where id = new.entidad_id;
  if not found or e.recurrencia_freq is null
     or e.recordatorio_offset_min is null then
    return new;
  end if;
  -- La ocurrencia avisada empieza en recordar_en + offset: la siguiente,
  -- estrictamente después.
  prox := public.evento_proximo_inicio(
    e,
    new.recordar_en + make_interval(mins => e.recordatorio_offset_min)
      + interval '1 second');
  perform set_config('matix.avanzando_recordatorio', '1', true);
  update public.eventos
     set recordar_en = prox - make_interval(mins => e.recordatorio_offset_min)
   where id = e.id;
  perform set_config('matix.avanzando_recordatorio', '', true);
  return new;
end;
$$;

drop trigger if exists trg_recordatorios_enviados_evento on public.recordatorios_enviados;
create trigger trg_recordatorios_enviados_evento
  after insert on public.recordatorios_enviados
  for each row execute function public.evento_avanzar_recordatorio();

-- ── Recalcula las series que ya existen ──────────────────────────────────────

update public.eventos
   set recordatorio_offset_min = recordatorio_offset_min
 where recurrencia_freq is not null
   and recordatorio_offset_min is not null
   and eliminado_en is null;
