// Lógica PURA del motor de recordatorios (port de cerebro/app/matix/recordatorios.py).
//
// Sin red ni base: recibe filas crudas y `ahora`, devuelve qué push mandar.
// Se prueba con `node --test` (ver logica_test.ts) y la usa index.ts en la
// Edge Function. Textos en tú peruano, sin emojis ni markdown (reglas del proyecto, §0).

// America/Lima es UTC-5 todo el año (sin horario de verano desde 1994).
// Offset fijo = determinista y sin depender de la base de zonas del runtime.
const LIMA_OFFSET_MS = -5 * 3600_000;

export const LOOKBACK_MS = 10 * 60_000; // catch-up de recordatorios
export const GRACE_MS = 90_000; // alinea con el borde del minuto
export const VENTANA_RITUAL_MS = 2 * 3600_000; // catch-up de rituales

export type Fila = Record<string, unknown>;

export interface Push {
  titulo: string;
  cuerpo: string;
  payload: string; // deep link: 'tarea:<id>' / 'evento:<id>' / '<ritual>'
}

export interface Recordatorio extends Push {
  tipo: "tarea" | "evento";
  entidadId: string;
  recordarEn: Date;
}

export interface LimaLocal {
  fecha: string; // YYYY-MM-DD
  hora: number;
  minuto: number;
  isoDia: number; // 1 = lunes … 7 = domingo
}

export function parse(v: unknown): Date | null {
  if (v === null || v === undefined || v === "") return null;
  let s = String(v).trim();
  // Postgres devuelve "2026-12-10 13:00:00+00": lo pasamos a ISO.
  if (/^\d{4}-\d{2}-\d{2} /.test(s)) s = s.replace(" ", "T");
  if (/[+-]\d{2}$/.test(s)) s = s + ":00";
  if (!/(Z|[+-]\d{2}:?\d{2})$/.test(s)) s = s + "Z";
  const d = new Date(s);
  return isNaN(d.getTime()) ? null : d;
}

export function isoZ(d: Date): string {
  return d.toISOString().replace(/\.\d{3}Z$/, "Z");
}

export function enLima(d: Date): LimaLocal {
  const l = new Date(d.getTime() + LIMA_OFFSET_MS);
  const dow = l.getUTCDay(); // 0 = domingo
  return {
    fecha: l.toISOString().slice(0, 10),
    hora: l.getUTCHours(),
    minuto: l.getUTCMinutes(),
    isoDia: dow === 0 ? 7 : dow,
  };
}

/** Instante UTC de `fecha` (YYYY-MM-DD, Lima) a las hh:mm de Lima. */
export function instanteLima(fecha: string, hora: number, minuto: number): Date {
  const [y, m, d] = fecha.split("-").map(Number);
  return new Date(Date.UTC(y, m - 1, d, hora, minuto) - LIMA_OFFSET_MS);
}

function hhmm(d: Date): string {
  const l = enLima(d);
  return `${String(l.hora).padStart(2, "0")}:${String(l.minuto).padStart(2, "0")}`;
}

export function claveRecordatorio(tipo: string, id: string, r: Date): string {
  return `${tipo}|${id}|${Math.floor(r.getTime() / 1000)}`;
}

// ─── Recordatorios de tareas y eventos ──────────────────────────────────

export function cuerpoEvento(iniciaEn: Date | null, ubicacion: unknown): string {
  if (typeof ubicacion === "string" && ubicacion.trim()) return ubicacion.trim();
  if (iniciaEn) return `Empieza a las ${hhmm(iniciaEn)}.`;
  return "Tu evento está por empezar.";
}

/** Recordatorios que vencen en (ahora - LOOKBACK, ahora + GRACE] y no se
 *  mandaron aún (dedup por tipo + id + recordar_en). */
export function seleccionar(
  tareas: Fila[],
  eventos: Fila[],
  enviados: Set<string>,
  ahora: Date,
): Recordatorio[] {
  const inicio = ahora.getTime() - LOOKBACK_MS;
  const fin = ahora.getTime() + GRACE_MS;
  const out: Recordatorio[] = [];
  const dentro = (r: Date | null): r is Date =>
    r !== null && r.getTime() > inicio && r.getTime() <= fin;

  // Lo hecho, borrado o archivado en cualquier teléfono no avisa (la consulta
  // ya lo filtra; aquí se asegura y queda probado).
  const vivo = (f: Fila) => !f.completada && !f.eliminado_en && !f.archivada_en;
  for (const t of tareas) {
    const r = parse(t.recordar_en);
    if (!dentro(r) || !vivo(t)) continue;
    const id = String(t.id);
    if (enviados.has(claveRecordatorio("tarea", id, r))) continue;
    out.push({
      tipo: "tarea",
      entidadId: id,
      recordarEn: r,
      titulo: String(t.titulo ?? "").trim() || "Recordatorio",
      cuerpo: "Recordatorio de tu tarea.",
      payload: `tarea:${id}`,
    });
  }
  for (const e of eventos) {
    const r = parse(e.recordar_en);
    if (!dentro(r) || !vivo(e)) continue;
    const id = String(e.id);
    if (enviados.has(claveRecordatorio("evento", id, r))) continue;
    out.push({
      tipo: "evento",
      entidadId: id,
      recordarEn: r,
      titulo: String(e.titulo ?? "").trim() || "Evento",
      cuerpo: cuerpoEvento(parse(e.inicia_en), e.ubicacion),
      payload: `evento:${id}`,
    });
  }
  return out;
}

// ─── Rituales: briefing y cierre (diarios), repaso (semanal) ────────────

/** Fecha del dedup: hoy si es diario; el lunes de la semana si es semanal. */
export function fechaDedup(c: Fila, local: LimaLocal): string {
  if (c.dia_semana) {
    const lunes = instanteLima(local.fecha, 12, 0).getTime() -
      (local.isoDia - 1) * 86_400_000;
    return enLima(new Date(lunes)).fecha;
  }
  return local.fecha;
}

/** Rituales que toca mandar: activos, su hora ya pasó hace menos de
 *  VENTANA_RITUAL, en su día (si son semanales) y no enviados en su período. */
export function ritualesDue(configs: Fila[], enviados: Set<string>, ahora: Date): string[] {
  const local = enLima(ahora);
  const out: string[] = [];
  for (const c of configs) {
    if (!c.activo) continue;
    const ritual = c.ritual ? String(c.ritual) : "";
    if (!ritual || enviados.has(ritual)) continue;
    if (c.dia_semana && Number(c.dia_semana) !== local.isoDia) continue;
    const prog = instanteLima(local.fecha, Number(c.hora), Number(c.minuto));
    const diff = ahora.getTime() - prog.getTime();
    if (diff >= 0 && diff < VENTANA_RITUAL_MS) out.push(ritual);
  }
  return out;
}

/** "A, B y C" o "A, B, C y 2 más" (igual que `enumerar` de la app). */
export function enumerar(items: string[], max = 3): string {
  if (!items.length) return "";
  const vis = items.slice(0, max);
  const resto = items.length - vis.length;
  if (resto > 0) return `${vis.join(", ")} y ${resto} más`;
  if (vis.length === 1) return vis[0];
  return `${vis.slice(0, -1).join(", ")} y ${vis[vis.length - 1]}`;
}

/** Plazo "sin hora": 23:59 o 00:00 de Lima (igual que la app). */
export function sinHora(d: Date): boolean {
  const l = enLima(d);
  return (l.hora === 23 && l.minuto === 59) || (l.hora === 0 && l.minuto === 0);
}

const DESCANSO = /vacaci|descanso|feriado|libre|despertar|dormir|franco/i;
const INSTANCIA_GOOGLE = /_\d{8}(T\d{6}Z)?$/;

/** Evento de día entero que vale nombrar: de un solo día, que no es una
 *  instancia suelta de una serie de Google ni un descanso. */
export function esDiaEspecial(e: Fila): boolean {
  if (!e.todo_el_dia) return false;
  const ini = parse(e.inicia_en);
  const fin = parse(e.termina_en);
  if (ini && fin && enLima(fin).fecha > enLima(ini).fecha) return false;
  if (typeof e.external_id === "string" && INSTANCIA_GOOGLE.test(e.external_id)) return false;
  return !DESCANSO.test(String(e.titulo ?? ""));
}

/** Briefing con nombres: hasta tres (eventos especiales de día entero y
 *  tareas de hoy, con hora primero) y "y N más"; luego el primer evento con
 *  hora. Mismo texto que el resumen local de la app. */
export function textoBriefing(tareas: Fila[], eventos: Fila[], ahora: Date): [string, string] {
  const hoy = enLima(ahora).fecha;
  const deHoy = (v: unknown) => {
    const d = parse(v);
    return d !== null && enLima(d).fecha === hoy;
  };
  const ts = tareas
    .filter((t) => deHoy(t.vence_en))
    .map((t) => ({ titulo: String(t.titulo ?? "").trim(), v: parse(t.vence_en)! }))
    .sort((a, b) => {
      const sa = sinHora(a.v), sb = sinHora(b.v);
      if (sa !== sb) return sa ? 1 : -1;
      return a.v.getTime() - b.v.getTime();
    });
  const evs = eventos.filter((e) => deHoy(e.inicia_en));
  const nombres = [
    ...evs.filter(esDiaEspecial).map((e) => String(e.titulo ?? "").trim()),
    ...ts.map((t) => t.titulo),
  ].filter(Boolean);
  const conHora = evs
    .filter((e) => !e.todo_el_dia)
    .sort((a, b) => parse(a.inicia_en)!.getTime() - parse(b.inicia_en)!.getTime());
  const primero = conHora.length
    ? `Lo primero: ${String(conHora[0].titulo ?? "").trim()} a las ${hhmm(parse(conHora[0].inicia_en)!)}.`
    : "";
  if (nombres.length) {
    return ["Buenos días", `Hoy: ${enumerar(nombres)}.${primero ? " " + primero : ""}`];
  }
  if (conHora.length) {
    const n = conHora.length;
    return ["Buenos días", `Hoy tienes ${n === 1 ? "1 evento" : `${n} eventos`}. ${primero}`];
  }
  return ["Buenos días", "Hoy no tienes nada agendado. Buen día para avanzar lo tuyo."];
}

/** Lo de hoy sin hora que sigue pendiente, para el cierre ("" si nada). */
export function pendientesDeHoy(tareas: Fila[], ahora: Date): string {
  const hoy = enLima(ahora).fecha;
  const t = tareas
    .filter((f) => {
      const d = parse(f.vence_en);
      return d !== null && sinHora(d) && enLima(d).fecha === hoy;
    })
    .map((f) => String(f.titulo ?? "").trim())
    .filter(Boolean);
  if (!t.length) return "";
  const una = t.length === 1;
  return `Te ${una ? "quedó" : "quedaron"} ${enumerar(t)}: pásal${una ? "a" : "as"} a mañana o suéltal${una ? "a" : "as"}.`;
}

export function resumenCierre(hechos: number, total: number): [string, string] {
  if (total === 0) {
    return [
      "Cierre del día",
      "¿Qué aprendiste hoy? Anota 3 cosas que sí hiciste y haz tu descarga mental. " +
      "Toca para cerrar el día.",
    ];
  }
  if (hechos >= total) {
    return ["Set cerrado", `Cerraste las ${total} de hoy. Bien ahí, en serio. Toca para cerrar el día.`];
  }
  const pend = total - hechos;
  const cuerpo = hechos === 0
    ? "Hoy no salió el set, y está bien. Lo rodamos a mañana, sin drama. Toca para cerrar el día."
    : `Cerraste ${hechos} de ${total} hoy, eso suma. La(s) ${pend} que queda(n) la(s) movemos ` +
      "a mañana, sin culpa. Toca para cerrar el día.";
  return ["Cierre del día", cuerpo];
}

export const TEXTO_REPASO: [string, string] = [
  "Repaso de la semana",
  "Mira cómo te fue esta semana y planifica la próxima. Toca para abrir tu repaso.",
];

/** (hechos, total) del set de hoy: cuentan los ítems aceptados o hechos. */
export function contarSet(items: Fila[]): [number, number] {
  const cuenta = items.filter((i) => i.estado === "aceptado" || i.estado === "hecho");
  return [cuenta.filter((i) => i.estado === "hecho").length, cuenta.length];
}

/** Cuántas filas caen HOY (Lima) según la columna `col`. */
export function contarHoy(filas: Fila[], col: string, ahora: Date): number {
  const hoy = enLima(ahora).fecha;
  return filas.filter((f) => {
    const d = parse(f[col]);
    return d !== null && enLima(d).fecha === hoy;
  }).length;
}

// ─── Nudges de tareas con plazo ─────────────────────────────────────────

const NUDGES_NORMALES = [
  "Un paso pequeño ahora y avanzas. Tú puedes.",
  "Dedícale 10 minutos y mira qué pasa.",
  "Buen momento para adelantar esto.",
  "Con empezar ya ganaste la mitad. ¡Dale!",
  "Avanza un poco; tu yo de mañana te lo agradece.",
  "Un ratito ahora te quita el peso de después.",
  "Pequeño empujón: esto suma a tu día.",
  "¿Le metes mano? Solo arrancar y fluye.",
  "Hazlo por partes. El primer trozo es el más fácil.",
  "Tienes lo necesario para esto. A por ello.",
];
const NUDGES_URGENTES = [
  "Recta final: un empujón ahora y lo cierras.",
  "Queda poco tiempo, pero te alcanza. ¡Vamos!",
  "Últimas horas: 15 minutos enfocados marcan la diferencia.",
  "Casi en la meta. Dale el último empujón.",
  "El plazo se acerca; tú puedes cerrarlo ahora.",
  "Momento clave: arranca y no pares hasta terminar.",
  "Sprint final. Concéntrate un rato y listo.",
  "Esto se cierra hoy. Tú mandas.",
];

const MIN = 60_000;
const HORA = 3600_000;

/** Cada cuánto nudgear según lo que falta para el plazo. null = no nudgear. */
export function intervaloNudge(restanteMs: number, modoPrueba = false): number | null {
  const h = restanteMs / HORA;
  if (modoPrueba) {
    if (h < -1) return null;
    if (h <= 0.25) return 1 * MIN;
    if (h <= 0.5) return 2 * MIN;
    if (h <= 1) return 3 * MIN;
    return 5 * MIN;
  }
  if (h < -24) return null; // vencida hace más de un día: dejamos de insistir
  if (h <= 3) return 45 * MIN;
  if (h <= 6) return 90 * MIN;
  if (h <= 24) return 4 * HORA;
  if (h <= 72) return 12 * HORA;
  return 24 * HORA;
}

function enSilencio(hora: number, inicio: number, fin: number): boolean {
  if (inicio === fin) return false;
  if (inicio < fin) return inicio <= hora && hora < fin;
  return hora >= inicio || hora < fin; // cruza medianoche
}

/** ¿Se puede nudgear ahora? Fuera del silencio y dentro de la disponibilidad
 *  del día (hora de Lima). */
export function permitidoAhora(local: LimaLocal, cfg: Fila): boolean {
  const h = local.hora;
  if (enSilencio(h, Number(cfg.silencio_inicio ?? 22), Number(cfg.silencio_fin ?? 8))) {
    return false;
  }
  const disp = (cfg.disponibilidad ?? {}) as Record<string, Fila>;
  const dia = disp[String(local.isoDia)] ?? {};
  if (dia.activo === false) return false;
  return Number(dia.inicio ?? 0) <= h && h < Number(dia.fin ?? 24);
}

export function textoNudge(titulo: string, restanteMs: number, n: number): [string, string] {
  const pool = restanteMs <= 3 * HORA ? NUDGES_URGENTES : NUDGES_NORMALES;
  return [titulo || "Tu tarea", pool[n % pool.length]];
}

export interface Nudge extends Push {
  tareaId: string;
}

/** Nudges que tocan ahora. `envios` = filas de nudges_enviados (últimas 48 h). */
export function nudgesDue(tareas: Fila[], envios: Fila[], ahora: Date, modoPrueba: boolean): Nudge[] {
  const ultimo = new Map<string, number>();
  const conteo = new Map<string, number>();
  for (const e of envios) {
    const tid = String(e.tarea_id);
    conteo.set(tid, (conteo.get(tid) ?? 0) + 1);
    const d = parse(e.momento);
    if (d && d.getTime() > (ultimo.get(tid) ?? -Infinity)) ultimo.set(tid, d.getTime());
  }
  const out: Nudge[] = [];
  for (const t of tareas) {
    const tid = String(t.id);
    const vence = parse(t.vence_en);
    if (!vence) continue;
    const restante = vence.getTime() - ahora.getTime();
    const intervalo = intervaloNudge(restante, modoPrueba);
    if (intervalo === null) continue;
    const last = ultimo.get(tid);
    if (last !== undefined && ahora.getTime() - last < intervalo) continue;
    const [titulo, cuerpo] = textoNudge(String(t.titulo ?? ""), restante, conteo.get(tid) ?? 0);
    out.push({ tareaId: tid, titulo, cuerpo, payload: `tarea:${tid}` });
  }
  return out;
}

/** Minuto actual en UTC, para el dedup de nudges (unique tarea_id + momento). */
export function momentoMinuto(ahora: Date): string {
  const d = new Date(ahora.getTime());
  d.setUTCSeconds(0, 0);
  return isoZ(d);
}
