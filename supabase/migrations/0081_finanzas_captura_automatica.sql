-- ============================================================================
-- 0081 · Finanzas: captura automática (yapeos, plineos y consumos con tarjeta)
-- ----------------------------------------------------------------------------
-- Plan: docs/Captura_Automatica_Plata.md. Dos vías dejan el texto crudo en
-- `fin_capturas`:
--   * correo: el Apps Script del Gmail del dueño llama a la Edge Function
--     `plata-captura`, que inserta con la service_role;
--   * notificación: el lector de notificaciones de Android inserta directo
--     (anon key, como el resto de la app: ver 0051).
-- Un único parser en SQL (este archivo) entiende las dos vías, así un formato
-- nuevo se arregla en un solo lugar. El trigger BEFORE INSERT parsea,
-- deduplica, deduce cuenta y categoría; el AFTER INSERT guarda el movimiento
-- al instante si el dueño eligió ese modo. Sin IA: solo regex y reglas.
--
-- Privacidad: el texto crudo vive solo en la BD (privada) para poder revisar
-- lo que no se entendió; nada de esto se loguea. Los nombres propios del dueño
-- (para reconocer envíos a sí mismo) se guardan en la config, nunca en el repo.
--
-- ADITIVA: tablas, funciones y triggers nuevos. No toca filas existentes.
-- ============================================================================

-- 1) Config (una sola fila) ---------------------------------------------------
create table if not exists public.fin_captura_config (
  id              boolean       primary key default true check (id),
  -- revisar: todo entra a "Por revisar". instante: se guarda solo.
  modo            text          not null default 'revisar'
                    check (modo in ('revisar', 'instante')),
  -- Nombres con los que los bancos te muestran a ti (yapeo a uno mismo).
  alias_dueno     text[]        not null default '{}',
  activo_correo   boolean       not null default true,
  activo_notif    boolean       not null default true,
  actualizado_en  timestamptz   not null default now()
);
insert into public.fin_captura_config (id) values (true) on conflict do nothing;

-- 2) A qué cuenta va cada fuente (BCP débito, Sip crédito, Yape…) -------------
create table if not exists public.fin_captura_fuentes (
  fuente     text  primary key,
  cuenta_id  uuid  references public.fin_cuentas (id) on delete set null
);

-- 3) Reglas por palabra clave (sin IA) ---------------------------------------
create table if not exists public.fin_captura_reglas (
  id            uuid         primary key default gen_random_uuid(),
  palabra       text         not null check (length(trim(palabra)) >= 2),
  categoria_id  uuid         not null references public.fin_categorias (id) on delete cascade,
  creado_en     timestamptz  not null default now()
);
create unique index if not exists uq_fin_captura_reglas_palabra
  on public.fin_captura_reglas (lower(palabra));

-- 4) Capturas ---------------------------------------------------------------
create table if not exists public.fin_capturas (
  id              uuid          primary key default gen_random_uuid(),
  via             text          not null check (via in ('correo', 'notificacion')),
  -- Id estable del origen (id del correo de Gmail, clave de la notificación):
  -- la misma captura nunca entra dos veces.
  origen_id       text          not null,
  remitente       text          not null default '',  -- correo: From. notif: paquete.
  asunto          text          not null default '',  -- correo: Subject. notif: título.
  texto           text          not null default '',
  recibido_en     timestamptz   not null default now(),
  -- Lo que entendió el parser.
  fuente          text,          -- bcp_debito, bcp_yape, interbank, sip_credito, yape…
  tipo            text           check (tipo in ('gasto', 'ingreso', 'transferencia')),
  monto           numeric(12,2)  check (monto is null or monto > 0),
  comercio        text,
  ocurrido_en     timestamptz,
  operacion       text,          -- número de operación del banco (dedupe fuerte)
  cuenta_id       uuid           references public.fin_cuentas (id) on delete set null,
  cuenta_destino_id uuid         references public.fin_cuentas (id) on delete set null,
  categoria_id    uuid           references public.fin_categorias (id) on delete set null,
  -- por_revisar: espera tu OK. guardado: ya es movimiento. duplicado: otra
  -- vía ya lo trajo. ignorado: no es plata (promo, aviso). no_entendido: de
  -- un remitente conocido pero el formato cambió. descartado: lo botaste tú.
  estado          text           not null default 'por_revisar'
                    check (estado in ('por_revisar', 'guardado', 'duplicado',
                                      'ignorado', 'no_entendido', 'descartado')),
  duplicado_de    uuid           references public.fin_capturas (id) on delete set null,
  movimiento_id   uuid           references public.movimientos (id) on delete set null,
  creado_en       timestamptz    not null default now(),
  actualizado_en  timestamptz    not null default now()
);
create unique index if not exists uq_fin_capturas_origen
  on public.fin_capturas (via, origen_id);
create index if not exists ix_fin_capturas_estado
  on public.fin_capturas (estado, ocurrido_en desc);
create index if not exists ix_fin_capturas_operacion
  on public.fin_capturas (fuente, operacion) where operacion is not null;

drop trigger if exists trg_fin_capturas_actualizado on public.fin_capturas;
create trigger trg_fin_capturas_actualizado
  before update on public.fin_capturas
  for each row execute function public.tocar_actualizado();

-- 5) Utilidades de parseo -----------------------------------------------------

-- Texto en minúsculas, sin tildes ni signos, espacios simples.
create or replace function public.fin_norm(t text)
returns text
language sql
immutable
as $$
  select trim(regexp_replace(
    translate(lower(coalesce(t, '')), 'áéíóúüñ', 'aeiouun'),
    '[^a-z0-9]+', ' ', 'g'))
$$;

-- '1,234.50' → 1234.50
create or replace function public.fin_monto(t text)
returns numeric
language sql
immutable
as $$
  select nullif(replace(coalesce(t, ''), ',', ''), '')::numeric(12,2)
$$;

-- Las tres formas de fecha de los bancos, en hora de Lima. NULL si no hay.
--   05 de enero de 2027 - 03:06 PM | 02 de diciembre de 2026 - 10:58:50
--   15 Dic. 2026 08:06 AM
--   12/12/2026 a las 11:22 | 14/12/2026 - 11:47
create or replace function public.fin_fecha_banco(t text)
returns timestamptz
language plpgsql
immutable
as $$
declare
  m   text[];
  mes int;
  h   int;
  meses constant text[] := array['ene','feb','mar','abr','may','jun',
                                 'jul','ago','set','oct','nov','dic'];
begin
  t := coalesce(t, '');
  -- dd de mes de yyyy - hh:mm[:ss] [AM|PM]
  m := regexp_match(t,
    '(\d{1,2})\s+de\s+([a-záéíóú]+)\s+de\s+(\d{4})\s*-\s*(\d{1,2}):(\d{2})(?::\d{2})?\s*([ap]\.?\s?m\.?)?',
    'i');
  if m is null then
    -- dd Mes. yyyy hh:mm AM
    m := regexp_match(t,
      '(\d{1,2})\s+([a-záéíóú]{3,})\.?\s+(\d{4})\s+(\d{1,2}):(\d{2})(?::\d{2})?\s*([ap]\.?\s?m\.?)?',
      'i');
  end if;
  if m is not null then
    mes := array_position(meses, left(public.fin_norm(m[2]), 3));
    if mes is null and left(public.fin_norm(m[2]), 3) = 'sep' then mes := 9; end if;
    if mes is null then return null; end if;
    h := m[4]::int;
    if m[6] is not null then
      if lower(left(m[6], 1)) = 'p' and h < 12 then h := h + 12; end if;
      if lower(left(m[6], 1)) = 'a' and h = 12 then h := 0; end if;
    end if;
    return make_timestamptz(m[3]::int, mes, m[1]::int, h, m[5]::int, 0, 'America/Lima');
  end if;
  -- dd/mm/yyyy (a las | -) hh:mm
  m := regexp_match(t, '(\d{2})/(\d{2})/(\d{4})\s*(?:a las|-)?\s*(\d{1,2}):(\d{2})', 'i');
  if m is not null then
    return make_timestamptz(m[3]::int, m[2]::int, m[1]::int, m[4]::int, m[5]::int, 0,
                            'America/Lima');
  end if;
  return null;
exception when others then
  return null;
end;
$$;

-- Primer grupo de una regex (case-insensitive) o NULL.
create or replace function public.fin_re(t text, patron text)
returns text
language sql
immutable
as $$
  select nullif(trim((regexp_match(coalesce(t, ''), patron, 'i'))[1]), '')
$$;

-- 6) El parser --------------------------------------------------------------
-- Devuelve lo que entendió de un correo o una notificación. estado:
-- 'ok' | 'ignorado' | 'no_entendido'. No decide cuenta ni categoría.
create or replace function public.fin_captura_parsear(
  p_via text, p_remitente text, p_asunto text, p_texto text,
  out estado text, out fuente text, out tipo text, out monto numeric,
  out comercio text, out ocurrido_en timestamptz, out operacion text,
  out destinatario text
)
language plpgsql
immutable
as $$
declare
  r   text := lower(coalesce(p_remitente, ''));
  a   text := coalesce(p_asunto, '');
  -- Sin negritas (*) ni espacios raros; se conservan los saltos de línea.
  t   text := regexp_replace(replace(replace(coalesce(p_texto, ''), '*', ''),
                                     chr(160), ' '), '[ \t]+', ' ', 'g');
  s   text := '(?:S/\.?|PEN)\s*([0-9][0-9,]*(?:\.[0-9]{1,2})?)';
  -- El mismo monto sin grupo, para usarlo como ancla antes de otro grupo.
  sn  text := '(?:S/\.?|PEN)\s*[0-9][0-9,]*(?:\.[0-9]{1,2})?';
  todo text := coalesce(p_asunto, '') || E'\n' || t;
begin
  estado := 'no_entendido';

  -- Lo que no es plata se ignora aunque venga de un remitente conocido.
  if todo ~* '(encuesta|medallia|estado de cuenta|promoci|oferta|empleo|comprobante electr)' then
    estado := 'ignorado';
    return;
  end if;
  -- Otra moneda: se deja para revisar a mano (no adivinamos el cambio).
  if todo ~* '(US\$|USD|\$\s*\d)' and todo !~* 'S/' then
    return;
  end if;

  if p_via = 'correo' then
    ---------------------------------------------------------------- BCP
    if r like '%bcp%' then
      if todo ~* 'wardadito' then
        fuente := 'bcp_wardadito';
        tipo := 'transferencia';
        monto := public.fin_monto(public.fin_re(t, '(?:retiro|dep[oó]sito|abono)\s+de\s+' || s));
        comercio := public.fin_re(t, 'wardadito\s+([^\n.]+)');
        -- Retiro: del wardadito a la cuenta. Depósito: al revés (se marca
        -- con destinatario = 'wardadito' para que el trigger invierta).
        if t ~* 'dep[oó]sito|abono' then destinatario := 'wardadito'; end if;
      elsif todo ~* 'yapeo' then
        fuente := 'bcp_yape';
        tipo := 'gasto';
        monto := public.fin_monto(public.fin_re(t, 'yapeo\s+a\s+celular\s+de\s+' || s));
        destinatario := public.fin_re(t, 'Enviado a\s*\|?\s*([^\n|]+)');
        comercio := destinatario;
      elsif todo ~* 'consumo' then
        fuente := case when t ~* 'Tarjeta de Cr[eé]dito' then 'bcp_credito' else 'bcp_debito' end;
        tipo := 'gasto';
        monto := public.fin_monto(public.fin_re(t, 'consumo\s+de\s+' || s));
        comercio := public.fin_re(t, 'BCP\s+en\s+([^\n]+?)\.?\s*(?:\n|Fecha|$)');
      end if;
      operacion := public.fin_re(t, 'N[uú]mero de operaci[oó]n\s*\|?\s*\[?\s*(\d+)');
    ---------------------------------------------------------- Interbank
    elsif r like '%interbank%' then
      fuente := 'interbank';
      tipo := 'gasto';
      monto := public.fin_monto(public.fin_re(t, 'Moneda y monto:?\s*\|?\s*' || s));
      operacion := public.fin_re(t, 'C[oó]digo de operaci[oó]n:?\s*\|?\s*(\d+)');
      destinatario := public.fin_re(t,
        '(?:Destinatario|Enviado a|Beneficiario|Para):?\s*\|?\s*([^\n|]+)');
      comercio := coalesce(destinatario,
        public.fin_re(t, 'Constancia de\s+([^\n|]+)'));
    ---------------------------------------------------------------- Sip
    elsif r like '%sip.pe%' then
      fuente := 'sip_credito';
      if todo ~* 'pago de tu Tarjeta' then
        tipo := 'transferencia';
        monto := public.fin_monto(public.fin_re(t, 'Monto[^\n0-9]*' || s));
        comercio := 'Pago de tarjeta Sip';
        destinatario := 'tarjeta';
      else
        tipo := 'gasto';
        monto := public.fin_monto(public.fin_re(t, 'Monto:?\s*\|?\s*' || s));
        comercio := public.fin_re(t, 'Establecimiento:?\s*\|?\s*([^\n|]+)');
      end if;
      operacion := public.fin_re(t, '(?:N[uú]mero|C[oó]digo) de operaci[oó]n:?\s*\|?\s*(\d+)');
    -------------------------------------------------------------- agora
    elsif r like '%agora.pe%' then
      fuente := 'agora';
      tipo := 'gasto';
      monto := public.fin_monto(public.fin_re(t, 'Monto\s*' || s));
      destinatario := public.fin_re(t, 'Enviado a\s*([^\n]+?)\s*(?:\n|Destino|$)');
      comercio := destinatario;
      operacion := public.fin_re(t, 'Nro\.? de Operaci[oó]n\s*(\d+)');
    end if;
  else
    ------------------------------------------------------ notificaciones
    -- Yape: "Yape! NOMBRE te envió un pago por S/ 20…"
    if t ~* 'te envi[oó] un pago por' then
      fuente := 'yape';
      tipo := 'ingreso';
      monto := public.fin_monto(public.fin_re(t, 'te envi[oó] un pago por\s+' || s));
      comercio := public.fin_re(t, '(?:Yape!?\s*)?([^\n!]+?)\s+te envi[oó] un pago');
    -- Plin / bancos: "NOMBRE te envió S/ 20", "Recibiste S/ 20 de NOMBRE"
    elsif t ~* '(te (?:envi[oó]|transfiri[oó]|deposit[oó])|recibiste)\s' then
      tipo := 'ingreso';
      monto := public.fin_monto(public.fin_re(t, s));
      comercio := coalesce(
        public.fin_re(t, '([^\n!.]+?)\s+te (?:envi[oó]|transfiri[oó]|deposit[oó])'),
        public.fin_re(t, 'recibiste\s+[^\n]*?\s+de\s+([^\n.]+)'));
    -- "Yapeaste S/ 20 a NOMBRE", "Enviaste/Pagaste S/ 20 a NOMBRE"
    elsif t ~* '(yapeaste|plineaste|enviaste|pagaste|transferiste)' then
      tipo := 'gasto';
      monto := public.fin_monto(public.fin_re(t, s));
      destinatario := public.fin_re(t, sn || '\s+a\s+([^\n.]+)');
      comercio := destinatario;
    -- Consumo con tarjeta: "Consumo de S/ 25.00 en COMERCIO"
    elsif t ~* '(consumo|compra|cargo)' then
      tipo := 'gasto';
      monto := public.fin_monto(public.fin_re(t, s));
      comercio := public.fin_re(t, sn || '\s+(?:en|a)\s+([^\n]+?)\.?\s*(?:\n|$)');
    end if;
    fuente := coalesce(fuente, 'notif:' || r);
    operacion := public.fin_re(t, '(?:operaci[oó]n|N[uú]mero de operaci[oó]n|Nro\.?)\s*:?\s*(\d{5,})');
  end if;

  if monto is null or tipo is null then
    estado := case when fuente is null then 'ignorado' else 'no_entendido' end;
    return;
  end if;
  ocurrido_en := public.fin_fecha_banco(t);
  comercio := nullif(left(trim(regexp_replace(coalesce(comercio, ''), '\s+', ' ', 'g')), 80), '');
  estado := 'ok';
end;
$$;

-- 7) Categoría por el último uso del comercio o por palabra clave ----------
create or replace function public.fin_captura_categoria(p_comercio text, p_tipo text)
returns uuid
language plpgsql
stable
set search_path = public
as $$
declare
  n   text := public.fin_norm(p_comercio);
  cat uuid;
begin
  if n = '' or p_tipo = 'transferencia' then
    return null;
  end if;
  -- 1) La última vez que guardaste este mismo comercio (aprende de ti).
  select m.categoria_id into cat
    from public.fin_capturas c
    join public.movimientos m on m.id = c.movimiento_id
   where public.fin_norm(c.comercio) = n
     and m.categoria_id is not null
     and m.tipo = p_tipo
   order by c.ocurrido_en desc nulls last
   limit 1;
  if cat is not null then
    return cat;
  end if;
  -- 2) Reglas por palabra (la más específica primero).
  select r.categoria_id into cat
    from public.fin_captura_reglas r
    join public.fin_categorias k on k.id = r.categoria_id and k.tipo = p_tipo
   where (' ' || n || ' ') like ('% ' || public.fin_norm(r.palabra) || ' %')
   order by length(r.palabra) desc
   limit 1;
  return cat;
end;
$$;

-- 8) Trigger: parsear, deduplicar, cuenta y categoría -----------------------
create or replace function public.fin_capturas_preparar()
returns trigger
language plpgsql
set search_path = public
as $$
declare
  p       record;
  cfg     record;
  cta     uuid;
  dup     uuid;
  wcta    uuid;
begin
  select * into cfg from public.fin_captura_config where id;
  select * into p from public.fin_captura_parsear(
    new.via, new.remitente, new.asunto, new.texto);

  new.fuente := coalesce(new.fuente, p.fuente);
  -- Privacidad: nunca se guardan códigos de seguridad ni claves. Y el texto
  -- crudo solo se conserva si no se entendió (para arreglar el formato);
  -- de lo demás bastan los campos.
  new.texto := left(regexp_replace(coalesce(new.texto, ''),
    '((?:c[oó]d(?:igo)?\.?|clave)[^0-9\n]{0,30})[0-9]{3,}', '\1***', 'gi'), 2000);
  if p.estado <> 'no_entendido' then
    new.texto := '';
  end if;
  if p.estado <> 'ok' then
    new.estado := p.estado;
    return new;
  end if;

  new.tipo := p.tipo;
  new.monto := p.monto;
  new.comercio := p.comercio;
  new.operacion := p.operacion;
  new.ocurrido_en := coalesce(p.ocurrido_en, new.recibido_en, now());

  -- Envío a ti mismo (yapeo a tu otra cuenta): transferencia, no gasto.
  if new.tipo = 'gasto' and p.destinatario is not null and exists (
       select 1 from unnest(coalesce(cfg.alias_dueno, '{}')) a
        where public.fin_norm(a) <> ''
          and public.fin_norm(p.destinatario) like '%' || public.fin_norm(a) || '%') then
    new.tipo := 'transferencia';
  end if;

  -- Cuenta según la fuente (la eliges una vez en la app).
  select cuenta_id into cta from public.fin_captura_fuentes where fuente = new.fuente;
  if new.tipo = 'transferencia' and new.fuente = 'bcp_wardadito' then
    select cuenta_id into wcta from public.fin_captura_fuentes where fuente = 'bcp_debito';
    if p.destinatario = 'wardadito' then
      new.cuenta_id := wcta; new.cuenta_destino_id := cta;
    else
      new.cuenta_id := cta; new.cuenta_destino_id := wcta;
    end if;
  elsif new.tipo = 'transferencia' and p.destinatario = 'tarjeta' then
    new.cuenta_destino_id := cta;  -- el origen lo eliges al revisar
  else
    new.cuenta_id := cta;
  end if;
  if new.cuenta_id = new.cuenta_destino_id then
    new.cuenta_destino_id := null;
  end if;

  -- Duplicado: mismo número de operación de la misma fuente, o mismo monto
  -- y tipo a ±3 min con comercio parecido (correo y notificación del mismo
  -- pago).
  select c.id into dup
    from public.fin_capturas c
   where c.id <> new.id
     and c.estado not in ('ignorado', 'no_entendido', 'descartado', 'duplicado')
     and (
       (new.operacion is not null and c.operacion = new.operacion
          and c.fuente = new.fuente)
       or (c.monto = new.monto and c.tipo = new.tipo
           and c.via <> new.via
           and abs(extract(epoch from (c.ocurrido_en - new.ocurrido_en))) <= 180
           and (c.comercio is null or new.comercio is null
                or public.fin_norm(c.comercio) like '%' || left(public.fin_norm(new.comercio), 6) || '%'
                or public.fin_norm(new.comercio) like '%' || left(public.fin_norm(c.comercio), 6) || '%'))
     )
   order by c.creado_en
   limit 1;
  if dup is not null then
    new.estado := 'duplicado';
    new.duplicado_de := dup;
    return new;
  end if;

  new.categoria_id := coalesce(new.categoria_id,
    public.fin_captura_categoria(new.comercio, new.tipo));
  new.estado := 'por_revisar';
  return new;
end;
$$;

drop trigger if exists trg_fin_capturas_preparar on public.fin_capturas;
create trigger trg_fin_capturas_preparar
  before insert on public.fin_capturas
  for each row execute function public.fin_capturas_preparar();

-- 9) De captura a movimiento ---------------------------------------------------
-- Crea el movimiento de una captura y la marca guardada. Los parámetros
-- opcionales sobreescriben lo deducido (lo que corriges al revisar).
create or replace function public.fin_captura_guardar(
  p_id                uuid,
  p_tipo              text default null,
  p_categoria_id      uuid default null,
  p_cuenta_id         uuid default null,
  p_cuenta_destino_id uuid default null,
  p_nota              text default null
)
returns uuid
language plpgsql
set search_path = public
as $$
declare
  c     public.fin_capturas%rowtype;
  v_tipo text;
  cat    uuid;
  nom    text;
  mov    uuid;
  dest   uuid;
begin
  select * into c from public.fin_capturas where id = p_id for update;
  if not found then
    raise exception 'La captura no existe';
  end if;
  if c.movimiento_id is not null then
    return c.movimiento_id;
  end if;
  if c.monto is null or c.tipo is null then
    raise exception 'La captura no tiene monto';
  end if;
  v_tipo := coalesce(p_tipo, c.tipo);
  cat := case when v_tipo = 'transferencia' then null
              else coalesce(p_categoria_id, c.categoria_id) end;
  dest := case when v_tipo = 'transferencia'
               then coalesce(p_cuenta_destino_id, c.cuenta_destino_id) end;
  -- movimientos.categoria (texto) lleva el nombre de la PRINCIPAL (ver 0062).
  select coalesce(pa.nombre, k.nombre) into nom
    from public.fin_categorias k
    left join public.fin_categorias pa on pa.id = k.padre_id
   where k.id = cat;

  insert into public.movimientos
    (tipo, monto, categoria, categoria_id, cuenta_id, cuenta_destino_id,
     fecha, nota)
  values
    (v_tipo, c.monto,
     coalesce(nom, case when v_tipo = 'transferencia' then 'Transferencia'
                        else 'Sin categoría' end),
     cat, coalesce(p_cuenta_id, c.cuenta_id), dest,
     (coalesce(c.ocurrido_en, c.recibido_en) at time zone 'America/Lima')::date,
     coalesce(p_nota, c.comercio, ''))
  returning id into mov;

  update public.fin_capturas f
     set movimiento_id = mov, estado = 'guardado', tipo = v_tipo,
         categoria_id = cat
   where f.id = p_id;
  return mov;
end;
$$;

-- Guardar al instante si el dueño eligió ese modo (y no falta la cuenta
-- destino de una transferencia).
create or replace function public.fin_capturas_al_instante()
returns trigger
language plpgsql
set search_path = public
as $$
begin
  if new.estado = 'por_revisar'
     and (select modo from public.fin_captura_config where id) = 'instante'
     and (new.tipo <> 'transferencia'
          or (new.cuenta_id is not null and new.cuenta_destino_id is not null)) then
    perform public.fin_captura_guardar(new.id);
  end if;
  return null;
end;
$$;

drop trigger if exists trg_fin_capturas_al_instante on public.fin_capturas;
create trigger trg_fin_capturas_al_instante
  after insert on public.fin_capturas
  for each row execute function public.fin_capturas_al_instante();

-- 10) Mapa inicial de reglas (suscripciones y lo obvio) ----------------------
insert into public.fin_captura_reglas (palabra, categoria_id)
select v.palabra, k.id
  from (values
    ('spotify', 'Suscripciones'), ('netflix', 'Suscripciones'),
    ('google', 'Suscripciones'), ('youtube', 'Suscripciones'),
    ('icloud', 'Suscripciones'), ('apple com', 'Suscripciones'),
    ('disney', 'Suscripciones'), ('hbo', 'Suscripciones'),
    ('prime video', 'Suscripciones'), ('amazon prime', 'Suscripciones'),
    ('crunchyroll', 'Suscripciones'), ('openai', 'Suscripciones'),
    ('chatgpt', 'Suscripciones'), ('claude ai', 'Suscripciones'),
    ('anthropic', 'Suscripciones'), ('canva', 'Suscripciones'),
    ('microsoft', 'Suscripciones'), ('adobe', 'Suscripciones'),
    ('uber', 'Transporte'), ('cabify', 'Transporte'), ('didi', 'Transporte'),
    ('indrive', 'Transporte'), ('tarjeta de transporte', 'Transporte'),
    ('metropolitano', 'Transporte'), ('primax', 'Transporte'),
    ('repsol', 'Transporte'), ('pecsa', 'Transporte'),
    ('rappi', 'Comida'), ('pedidosya', 'Comida'), ('starbucks', 'Comida'),
    ('kfc', 'Comida'), ('mcdonalds', 'Comida'), ('bembos', 'Comida'),
    ('norkys', 'Comida'), ('papa johns', 'Comida'), ('pizza hut', 'Comida'),
    ('tambo', 'Comida'), ('oxxo', 'Comida'),
    ('plaza vea', 'Compras'), ('tottus', 'Compras'), ('wong', 'Compras'),
    ('metro', 'Compras'), ('vivanda', 'Compras'), ('makro', 'Compras'),
    ('mass', 'Compras'), ('saga falabella', 'Compras'), ('ripley', 'Compras'),
    ('oechsle', 'Compras'), ('promart', 'Compras'), ('sodimac', 'Compras'),
    ('mercado libre', 'Compras'), ('aliexpress', 'Compras'), ('temu', 'Compras'),
    ('inkafarma', 'Salud'), ('mifarma', 'Salud'), ('boticas', 'Salud'),
    ('cineplanet', 'Ocio'), ('cinemark', 'Ocio'), ('steam', 'Ocio'),
    ('playstation', 'Ocio'),
    ('claro', 'Servicios'), ('movistar', 'Servicios'), ('entel', 'Servicios'),
    ('bitel', 'Servicios'), ('luz del sur', 'Servicios'), ('enel', 'Servicios'),
    ('sedapal', 'Servicios'), ('calidda', 'Servicios'),
    ('recarga', 'Servicios')
  ) as v (palabra, cat)
  join public.fin_categorias k
    on lower(k.nombre) = lower(v.cat) and k.tipo = 'gasto' and k.padre_id is null
on conflict do nothing;

-- 11) Acceso de la app (anon key, sin login: ver 0051) -----------------------
do $$
declare
  t text;
begin
  foreach t in array array['fin_captura_config', 'fin_captura_fuentes',
                           'fin_captura_reglas', 'fin_capturas'] loop
    execute format('alter table public.%I enable row level security', t);
    execute format('drop policy if exists app_anon_todo on public.%I', t);
    execute format(
      'create policy app_anon_todo on public.%I for all to anon, authenticated '
      'using (true) with check (true)', t);
    execute format(
      'grant select, insert, update, delete on table public.%I to anon, authenticated', t);
  end loop;
end $$;
grant execute on function public.fin_captura_guardar(uuid, text, uuid, uuid, uuid, text)
  to anon, authenticated;
