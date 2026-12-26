// Lógica PURA del sync con Google Calendar (port de cerebro/app/google/
// calendar.py, sin red ni base). La usa index.ts; se prueba con
//   node --test supabase/functions/google-calendar/logica_test.ts

export type Fila = Record<string, unknown>;

export const SCOPES = [
  "openid",
  "https://www.googleapis.com/auth/userinfo.email",
  "https://www.googleapis.com/auth/calendar.events",
];

export const VENTANA_ATRAS_MS = 30 * 86_400_000;
export const VENTANA_ADELANTE_MS = 365 * 86_400_000;
// Margen para decidir quién ganó entre el hub y Google (last-write-wins).
export const EPSILON_MS = 5_000;
// Vigencia del `state` del OAuth (defensa CSRF).
export const ESTADO_VIGENCIA_MS = 15 * 60_000;

const TZ = "America/Lima";
const LIMA_OFFSET_MS = -5 * 3600_000;

/** ¿El token guardado permite escribir en el calendario? */
export function tieneEscritura(scopes: unknown): boolean {
  if (!Array.isArray(scopes)) return false;
  return scopes.some((s) =>
    s === "https://www.googleapis.com/auth/calendar" ||
    s === "https://www.googleapis.com/auth/calendar.events"
  );
}

// ─── Google → hub ────────────────────────────────────────────────────────

function fechaGoogle(d: unknown): { iso: string | null; todoElDia: boolean } {
  const o = (d ?? {}) as Record<string, string>;
  if (o.dateTime) return { iso: o.dateTime, todoElDia: false };
  // Día entero: medianoche de LIMA (la app muestra el día local).
  if (o.date) return { iso: `${o.date}T00:00:00-05:00`, todoElDia: true };
  return { iso: null, todoElDia: false };
}

/** Fila del hub para un evento de Google (instancia, singleEvents=true). */
/** Minutos de aviso cuando el evento usa los avisos por defecto de Google
 *  (la API no dice cuáles son): los mismos 10 min que el hub por defecto. */
export const AVISO_GOOGLE_POR_DEFECTO_MIN = 10;

/** Minutos de aviso previo de un evento de Google: el aviso emergente más
 *  temprano que tenga, o el por defecto si usa los de su calendario. null si
 *  el evento no tiene avisos emergentes (p. ej. solo correo o ninguno). */
export function avisoGoogleMin(ev: Fila): number | null {
  const r = ev.reminders as Fila | undefined;
  if (!r || r.useDefault !== false) return AVISO_GOOGLE_POR_DEFECTO_MIN;
  const mins = ((r.overrides as Fila[] | undefined) ?? [])
    .filter((o) => !o.method || o.method === "popup")
    .map((o) => Number(o.minutes))
    .filter((n) => Number.isFinite(n) && n >= 0);
  return mins.length ? Math.max(...mins) : null;
}

export function filaDesdeGoogle(ev: Fila, email: string, ahoraMs = Date.now()): Fila | null {
  const ini = fechaGoogle(ev.start);
  if (!ini.iso || !ev.id) return null;
  const fin = fechaGoogle(ev.end);
  // En Google el fin de un día entero es EXCLUSIVO (día siguiente). Un día
  // entero de UN día se guarda sin fin; uno de VARIOS días guarda su último
  // día (medianoche de Lima) para no recortarlo al volver a subirlo.
  const todo = ini.todoElDia || fin.todoElDia;
  const finTodo = todo ? ultimoDiaTodoElDia(ev.start, ev.end) : null;
  // Aviso previo (solo con hora): el push de `recordatorios` y las alarmas
  // locales de la app salen de recordar_en. Si ya pasó, no se pone.
  const aviso = todo ? null : avisoGoogleMin(ev);
  const recMs = aviso == null ? NaN : Date.parse(ini.iso) - aviso * 60_000;
  return {
    titulo: String(ev.summary ?? "").trim() || "(sin título)",
    descripcion: String(ev.description ?? "").trim() || null,
    inicia_en: ini.iso,
    termina_en: todo ? finTodo : fin.iso,
    todo_el_dia: todo,
    ubicacion: String(ev.location ?? "").trim() || null,
    origen: "google",
    external_id: String(ev.id),
    external_account: email,
    recordatorio_offset_min: aviso,
    recordar_en: Number.isFinite(recMs) && recMs > ahoraMs ? new Date(recMs).toISOString() : null,
  };
}

/** Último día (incluido) de un evento de día entero de varios días, como
 *  medianoche de Lima; null si dura un solo día. */
export function ultimoDiaTodoElDia(start: unknown, end: unknown): string | null {
  const ini = String(((start ?? {}) as Record<string, string>).date ?? "");
  const finExcl = String(((end ?? {}) as Record<string, string>).date ?? "");
  if (!/^\d{4}-\d{2}-\d{2}$/.test(ini) || !/^\d{4}-\d{2}-\d{2}$/.test(finExcl)) return null;
  const ultimo = new Date(Date.parse(`${finExcl}T00:00:00Z`) - 86_400_000).toISOString().slice(0, 10);
  return ultimo > ini ? `${ultimo}T00:00:00-05:00` : null;
}

/** ¿Google trae una versión más nueva que la del hub? */
export function googleGana(googleUpdated: unknown, hubActualizado: unknown): boolean {
  const g = Date.parse(String(googleUpdated ?? ""));
  const h = Date.parse(String(hubActualizado ?? ""));
  if (isNaN(g) || isNaN(h)) return true;
  return g > h + EPSILON_MS;
}

/** ¿El hub cambió después de la última vez que el sync escribió la fila?
 *  [ultimoSync] es `sincronizado_en` (mismo reloj que actualizado_en); si
 *  falta, se usa google_updated_at como antes. */
export function hubGana(hubActualizado: unknown, ultimoSync: unknown): boolean {
  const h = Date.parse(String(hubActualizado ?? ""));
  const g = Date.parse(String(ultimoSync ?? ""));
  if (isNaN(h)) return false;
  if (isNaN(g)) return true;
  return h > g + EPSILON_MS;
}

/** Qué hace el sync con un evento de Google que ya está en el hub:
 *  - una serie del hub la manda el hub ("saltar");
 *  - lo que TÚ mandaste a la Papelera de Matix no vuelve aunque cambie en
 *    Google (p. ej. el organizador edita la reunión y falló el borrado allá);
 *    solo revive lo que el propio sync mandó a la papelera porque se borró
 *    en Google y luego se restauró allá;
 *  - si no, gana el más reciente. */
export function decisionExistente(hub: Fila, googleUpdated: unknown): "saltar" | "actualizar" {
  if (hub.recurrencia_freq) return "saltar";
  if (hub.eliminado_en && hubGana(hub.actualizado_en, hub.sincronizado_en ?? hub.google_updated_at)) {
    return "saltar";
  }
  return googleGana(googleUpdated, hub.actualizado_en) ? "actualizar" : "saltar";
}

// ─── hub → Google ────────────────────────────────────────────────────────

/** Más de esto en la Papelera de Matix esperando borrarse en Google es un
 *  borrado masivo (p. ej. limpiar una rutina repetida en Matix): no se
 *  borra nada allá hasta que Gian lo decida. */
export const LIMITE_BORRADO_GOOGLE = 25;

export function retenerBorradoGoogle(pendientes: number): boolean {
  return pendientes > LIMITE_BORRADO_GOOGLE;
}

// ─── Lectura completa y borrado por tandas (26-dic) ─────────────────────

/** Supabase entrega como mucho 1000 filas por consulta (max_rows), aunque se
 *  pida `.limit(10000)`. Con más de 1000 eventos ligados a Google, el sync
 *  dejaba de ver los últimos. Se lee por páginas. */
export const PAGINA_DB = 1000;

/** Pide páginas [desde, hasta] (inclusivas, como `.range`) hasta que una
 *  venga incompleta. [tope] corta por seguridad. */
export async function todasLasPaginas<T>(
  pedir: (desde: number, hasta: number) => Promise<T[]>,
  tam = PAGINA_DB,
  tope = 100,
): Promise<T[]> {
  const out: T[] = [];
  for (let i = 0; i < tope; i++) {
    const pag = await pedir(i * tam, (i + 1) * tam - 1);
    out.push(...pag);
    if (pag.length < tam) break;
  }
  return out;
}

/** Cuántos borrados se mandan a Google en una llamada, y a qué ritmo: muy
 *  por debajo de la cuota de Google Calendar (unas 600 consultas por minuto
 *  por usuario) y del tope de tiempo de la función. */
export const LOTE_BORRADO_GOOGLE = 250;
export const BORRADOS_A_LA_VEZ = 4;
export const MS_MINIMO_POR_BORRADO = 1_000;

/** Qué hacer con los borrados pendientes en Google. Sin confirmar, más de
 *  [LIMITE_BORRADO_GOOGLE] se retienen todos; confirmados (o pocos), se
 *  manda una tanda y el resto queda para la próxima llamada. */
export function planBorrado(
  pendientes: number,
  confirmado: boolean,
): { retener: boolean; lote: number } {
  if (pendientes <= 0) return { retener: false, lote: 0 };
  if (!confirmado && retenerBorradoGoogle(pendientes)) {
    return { retener: true, lote: 0 };
  }
  return { retener: false, lote: Math.min(pendientes, LOTE_BORRADO_GOOGLE) };
}

/** Google pide bajar el ritmo: 429, o 403 por límite de uso. */
export function esLimiteGoogle(status: number, razon?: unknown): boolean {
  if (status === 429) return true;
  if (status !== 403) return false;
  return ["rateLimitExceeded", "userRateLimitExceeded", "quotaExceeded"]
    .includes(String(razon ?? ""));
}

export type ResultadoBorrado = "ok" | "limite" | "error";

/** Borra [items] de a [aLaVez], cada trabajador a lo sumo uno por
 *  [msMinimo]. Si Google pide bajar el ritmo, no manda más y el resto queda
 *  pendiente (se reintenta en la próxima llamada). Nunca lanza. */
export async function borrarPorTandas<T>(
  items: T[],
  borrar: (x: T) => Promise<ResultadoBorrado>,
  opciones: { aLaVez?: number; msMinimo?: number; esperar?: (ms: number) => Promise<void> } = {},
): Promise<{ borrados: number; fallidos: number; frenado: boolean; pendientes: number }> {
  const aLaVez = opciones.aLaVez ?? BORRADOS_A_LA_VEZ;
  const msMinimo = opciones.msMinimo ?? MS_MINIMO_POR_BORRADO;
  const esperar = opciones.esperar ?? ((ms: number) => new Promise((r) => setTimeout(r, ms)));
  let i = 0, borrados = 0, fallidos = 0, frenado = false, intentados = 0;
  const trabajador = async () => {
    while (!frenado && i < items.length) {
      const x = items[i++];
      intentados++;
      const t0 = Date.now();
      let r: ResultadoBorrado;
      try {
        r = await borrar(x);
      } catch {
        r = "error";
      }
      if (r === "ok") borrados++;
      else if (r === "limite") {
        frenado = true;
        intentados--; // ese no se borró: sigue pendiente
      } else fallidos++;
      const falta = msMinimo - (Date.now() - t0);
      if (!frenado && falta > 0) await esperar(falta);
    }
  };
  await Promise.all(Array.from({ length: Math.min(aLaVez, items.length) }, trabajador));
  return { borrados, fallidos, frenado, pendientes: items.length - intentados };
}

/** Paso 2 del sync, puro: qué hacer con cada evento que lista Google. Lo
 *  que Gian mandó a la Papelera de Matix (o borró para siempre) no vuelve
 *  aunque siga en Google; lo nuevo se inserta y lo editado en Google se
 *  actualiza. [porExternal] debe traer TODAS las filas ligadas (también
 *  las de la Papelera): leer con [todasLasPaginas]. */
export function clasificarRemotos(
  remotos: Fila[],
  porExternal: Map<string, Fila>,
  borradosEnHub: Set<string>,
  seriesHub: Set<string>,
  email: string,
  ahoraMs = Date.now(),
): { vistos: Set<string>; aInsertar: Fila[]; aActualizar: { id: unknown; cambios: Fila }[] } {
  const vistos = new Set<string>();
  const aInsertar: Fila[] = [];
  const aActualizar: { id: unknown; cambios: Fila }[] = [];
  for (const ev of remotos) {
    if (ev.status === "cancelled") continue;
    if (ev.recurringEventId && seriesHub.has(String(ev.recurringEventId))) continue;
    const id = String(ev.id);
    if (borradosEnHub.has(id)) continue; // lo borraste en Matix: no vuelve
    const fila = filaDesdeGoogle(ev, email, ahoraMs);
    if (!fila) continue;
    vistos.add(id);
    const existente = porExternal.get(id);
    if (existente) {
      if (decisionExistente(existente, ev.updated) === "saltar") continue;
      const { origen: _o, ...cambios } = fila;
      aActualizar.push({
        id: existente.id,
        cambios: { ...cambios, eliminado_en: null, google_updated_at: ev.updated },
      });
    } else {
      aInsertar.push({ ...fila, google_updated_at: ev.updated });
    }
  }
  return { vistos, aInsertar, aActualizar };
}

const DIA_RRULE = ["", "MO", "TU", "WE", "TH", "FR", "SA", "SU"];

function compacto(d: Date): string {
  return d.toISOString().replace(/[-:]/g, "").replace(/\.\d{3}Z$/, "Z");
}

/** Hora de pared de Lima `YYYYMMDDTHHMMSS` del instante `d`. */
function paredLima(d: Date): string {
  return new Date(d.getTime() + LIMA_OFFSET_MS).toISOString()
    .replace(/[-:]/g, "").replace(/\.\d{3}Z$/, "");
}

/** Líneas RRULE/EXDATE de una serie del hub, o [] si no se repite. */
export function recurrenciaGoogle(f: Fila): string[] {
  const freq = f.recurrencia_freq;
  if (!freq) return [];
  const partes: string[] = [];
  partes.push(`FREQ=${freq === "diaria" ? "DAILY" : freq === "semanal" ? "WEEKLY" : "MONTHLY"}`);
  const intervalo = Number(f.recurrencia_intervalo ?? 1);
  if (Number.isInteger(intervalo) && intervalo > 1) partes.push(`INTERVAL=${intervalo}`);
  const dias = (f.recurrencia_dias_semana as number[] | null) ?? [];
  if (freq === "semanal" && dias.length) {
    partes.push(`BYDAY=${[...dias].sort().map((d) => DIA_RRULE[d]).join(",")}`);
  }
  if (f.recurrencia_fin_tipo === "hasta" && f.recurrencia_hasta) {
    // Fin del día límite en Lima, en UTC.
    const hasta = new Date(`${f.recurrencia_hasta}T23:59:59-05:00`);
    partes.push(`UNTIL=${compacto(hasta)}`);
  } else if (f.recurrencia_fin_tipo === "conteo" && f.recurrencia_conteo) {
    partes.push(`COUNT=${f.recurrencia_conteo}`);
  }
  const lineas = [`RRULE:${partes.join(";")}`];
  const exc = (f.recurrencia_excepciones as string[] | null) ?? [];
  const ini = new Date(String(f.inicia_en));
  if (exc.length && !isNaN(ini.getTime())) {
    const hora = paredLima(ini).slice(8); // THHMMSS
    lineas.push(
      `EXDATE;TZID=${TZ}:${exc.map((d) => d.replaceAll("-", "") + hora).join(",")}`,
    );
  }
  return lineas;
}

// ─── Google → hub: la regla de una serie ────────────────────────────────

/** Columnas de la regla en el hub (las que compara y escribe el sync). */
export const COLUMNAS_REGLA = [
  "recurrencia_freq", "recurrencia_intervalo", "recurrencia_dias_semana",
  "recurrencia_fin_tipo", "recurrencia_hasta", "recurrencia_conteo",
] as const;

/** Lee la RRULE de una serie de Google como columnas del hub, o null si usa
 *  algo que el hub no guarda (anual, "el primer lunes", varias reglas…):
 *  entonces la serie se deja como está. Las EXDATE no se leen (las fechas
 *  sacadas de una serie del hub las maneja el hub). */
export function reglaDesdeGoogle(recurrence: unknown): Fila | null {
  if (!Array.isArray(recurrence)) return null;
  const rrules = recurrence.map(String).filter((l) => /^RRULE:/i.test(l));
  if (rrules.length !== 1) return null;
  const partes = new Map<string, string>();
  for (const p of rrules[0].slice(6).split(";")) {
    const [k, v] = p.split("=");
    if (k && v !== undefined) partes.set(k.trim().toUpperCase(), v.trim().toUpperCase());
  }
  const freq = ({ DAILY: "diaria", WEEKLY: "semanal", MONTHLY: "mensual" } as Record<string, string>)[
    partes.get("FREQ") ?? ""
  ];
  if (!freq) return null;
  const conocidas = new Set(["FREQ", "INTERVAL", "BYDAY", "UNTIL", "COUNT", "WKST", "BYMONTHDAY"]);
  for (const k of partes.keys()) if (!conocidas.has(k)) return null;
  const intervalo = partes.has("INTERVAL") ? Number(partes.get("INTERVAL")) : 1;
  if (!Number.isInteger(intervalo) || intervalo < 1 || intervalo > 99) return null;
  let dias: number[] | null = null;
  if (partes.has("BYDAY")) {
    if (freq !== "semanal") return null; // "el primer lunes de cada mes"
    dias = [];
    for (const d of partes.get("BYDAY")!.split(",")) {
      const iso = DIA_RRULE.indexOf(d);
      if (iso < 1) return null;
      dias.push(iso);
    }
    dias = [...new Set(dias)].sort((a, b) => a - b);
  }
  if (partes.has("BYMONTHDAY") && (freq !== "mensual" || partes.get("BYMONTHDAY")!.includes(","))) {
    return null; // mensual por día del mes = el día del inicio, como en el hub
  }
  let fin = "nunca";
  let hasta: string | null = null;
  let conteo: number | null = null;
  const until = partes.get("UNTIL");
  if (until) {
    const m = /^(\d{4})(\d{2})(\d{2})(?:T(\d{2})(\d{2})(\d{2})(Z?))?$/.exec(until);
    if (!m) return null;
    if (m[4] === undefined || m[7] !== "Z") {
      // Solo fecha, u hora de pared de la serie (sin Z): ese mismo día.
      hasta = `${m[1]}-${m[2]}-${m[3]}`;
    } else {
      const ms = Date.UTC(+m[1], +m[2] - 1, +m[3], +m[4], +m[5], +m[6]);
      hasta = new Date(ms + LIMA_OFFSET_MS).toISOString().slice(0, 10);
    }
    fin = "hasta";
  } else if (partes.has("COUNT")) {
    conteo = Number(partes.get("COUNT"));
    if (!Number.isInteger(conteo) || conteo < 1) return null;
    fin = "conteo";
  }
  return {
    recurrencia_freq: freq,
    recurrencia_intervalo: intervalo,
    recurrencia_dias_semana: dias && dias.length ? dias : null,
    recurrencia_fin_tipo: fin,
    recurrencia_hasta: hasta,
    recurrencia_conteo: conteo,
  };
}

/** Lo que cambió de la regla de Google respecto de la fila del hub (solo
 *  esas columnas), o null si es la misma. */
export function cambiosDeRegla(hub: Fila, google: Fila): Fila | null {
  const norm = (k: string, v: unknown): string => {
    if (k === "recurrencia_intervalo") return String(v ?? 1);
    if (k === "recurrencia_fin_tipo") return String(v ?? "nunca");
    if (k === "recurrencia_dias_semana") {
      const a = Array.isArray(v) ? v.map(Number).sort((x, y) => x - y) : [];
      return a.join(",");
    }
    if (k === "recurrencia_hasta") return v ? String(v).slice(0, 10) : "";
    return v == null ? "" : String(v);
  };
  const cambios: Fila = {};
  for (const k of COLUMNAS_REGLA) {
    if (norm(k, hub[k]) !== norm(k, google[k])) cambios[k] = google[k];
  }
  if (!Object.keys(cambios).length) return null;
  // Se escribe la regla entera para no dejar restos (p. ej. hasta → conteo).
  return Object.fromEntries(COLUMNAS_REGLA.map((k) => [k, google[k]]));
}

function diaLima(iso: string): string {
  return new Date(new Date(iso).getTime() + LIMA_OFFSET_MS).toISOString().slice(0, 10);
}

function masUnDia(fecha: string): string {
  const d = new Date(`${fecha}T00:00:00Z`);
  return new Date(d.getTime() + 86_400_000).toISOString().slice(0, 10);
}

/** Body de Google Calendar API para una fila del hub. */
export function cuerpoGoogle(f: Fila): Fila {
  const body: Fila = { summary: String(f.titulo ?? "") };
  if (f.descripcion) body.description = f.descripcion;
  if (f.ubicacion) body.location = f.ubicacion;
  const ini = String(f.inicia_en);
  if (f.todo_el_dia) {
    const d = diaLima(ini);
    body.start = { date: d };
    body.end = { date: masUnDia(f.termina_en ? diaLima(String(f.termina_en)) : d) };
  } else {
    const fin = f.termina_en ? String(f.termina_en)
      : new Date(new Date(ini).getTime() + 3600_000).toISOString();
    body.start = { dateTime: ini, timeZone: TZ };
    body.end = { dateTime: fin, timeZone: TZ };
  }
  const rec = recurrenciaGoogle(f);
  if (rec.length) body.recurrence = rec;
  return body;
}

// ─── state del OAuth firmado (sin tabla) ────────────────────────────────

async function hmac(clave: string, texto: string): Promise<string> {
  const k = await crypto.subtle.importKey(
    "raw", new TextEncoder().encode(clave), { name: "HMAC", hash: "SHA-256" }, false, ["sign"],
  );
  const firma = await crypto.subtle.sign("HMAC", k, new TextEncoder().encode(texto));
  return btoa(String.fromCharCode(...new Uint8Array(firma)))
    .replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
}

export async function firmarEstado(clave: string, ahoraMs: number): Promise<string> {
  const ts = String(ahoraMs);
  return `${ts}.${await hmac(clave, ts)}`;
}

export async function estadoValido(clave: string, estado: string, ahoraMs: number): Promise<boolean> {
  const [ts, firma] = estado.split(".");
  if (!ts || !firma) return false;
  const t = Number(ts);
  if (!Number.isFinite(t) || ahoraMs - t > ESTADO_VIGENCIA_MS || t - ahoraMs > 60_000) return false;
  return (await hmac(clave, ts)) === firma;
}

/** ¿El refresh del token falló porque Google lo revocó o venció (hay que
 *  reconectar) y no por un error pasajero de Google? */
export function refreshPideReconectar(status: number): boolean {
  return status === 400 || status === 401;
}

/** Qué hace el empuje inmediato (`subir`):
 *  - "sin_cuenta": Google no está conectado (nada que hacer, sin aviso);
 *  - "solo_lectura": la conexión no deja escribir (la app pide reconectar);
 *  - "en_cola": hay un sync corriendo; el cambio sale con él o en el
 *    reintento de la app (nunca dos subidas a la vez: sin duplicados);
 *  - "subir": se manda ya. */
export type DecisionSubida = "sin_cuenta" | "solo_lectura" | "en_cola" | "subir";

export function decisionSubida(
  o: { conectado: boolean; escritura: boolean; candadoLibre: boolean },
): DecisionSubida {
  if (!o.conectado) return "sin_cuenta";
  if (!o.escritura) return "solo_lectura";
  return o.candadoLibre ? "subir" : "en_cola";
}

/** Página que ve Gian en el navegador tras autorizar. Sin datos personales. */
export function paginaResultado(ok: boolean, mensaje: string): string {
  const titulo = ok ? "Google conectado" : "No se pudo conectar";
  const esc = (s: string) => s.replace(/[&<>"]/g, (c) =>
    ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;" })[c]!);
  return `<!doctype html><html lang="es"><meta charset="utf-8">` +
    `<meta name="viewport" content="width=device-width,initial-scale=1">` +
    `<title>${titulo}</title><body style="font-family:system-ui;padding:32px;max-width:520px;margin:auto">` +
    `<h2>${titulo}</h2><p>${esc(mensaje)}</p><p>Ya puedes volver a Matix.</p></body></html>`;
}
