// Reglas puras del conector, PORTADAS de la app (mismas definiciones que las
// pantallas, para que un total no salga distinto). Cada bloque dice de qué
// archivo de la app sale. Sin red ni base: se prueba con node --test o deno.
//
// Hora de Lima: UTC-5 fijo (Perú no cambia de hora), igual que `ahoraLima` y
// `limaAInstante` de app/lib/core/comandos/fechas_es.dart. Una "pared" es un
// Date cuyos campos UTC son la hora de reloj en Lima.

export const DESFASE_LIMA_MS = 5 * 3600 * 1000;

/** Hora de reloj en Lima (campos UTC) de un instante real. */
export function paredDe(instante: Date): Date {
  return new Date(instante.getTime() - DESFASE_LIMA_MS);
}

/** Instante real de una hora de reloj de Lima. */
export function instanteDe(pared: Date): Date {
  return new Date(pared.getTime() + DESFASE_LIMA_MS);
}

const d2 = (n: number) => String(n).padStart(2, "0");

/** 'AAAA-MM-DD' de una pared (o de una fecha a medianoche UTC). */
export function fechaIso(p: Date): string {
  return `${p.getUTCFullYear()}-${d2(p.getUTCMonth() + 1)}-${d2(p.getUTCDate())}`;
}

/** 'AAAA-MM-DD HH:MM' de una pared. */
export function horaIso(p: Date): string {
  return `${fechaIso(p)} ${d2(p.getUTCHours())}:${d2(p.getUTCMinutes())}`;
}

/** Día (medianoche UTC) de 'AAAA-MM-DD'; null si no es una fecha real. */
export function diaDe(s: unknown): Date | null {
  if (typeof s !== "string") return null;
  const m = /^(\d{4})-(\d{2})-(\d{2})/.exec(s);
  if (!m) return null;
  const d = new Date(Date.UTC(+m[1], +m[2] - 1, +m[3]));
  if (d.getUTCMonth() !== +m[2] - 1 || d.getUTCDate() !== +m[3]) return null;
  return d;
}

/** Medianoche (UTC) del día de una pared. */
export function soloDia(p: Date): Date {
  return new Date(Date.UTC(p.getUTCFullYear(), p.getUTCMonth(), p.getUTCDate()));
}

export function sumarDias(d: Date, n: number): Date {
  return new Date(Date.UTC(d.getUTCFullYear(), d.getUTCMonth(), d.getUTCDate() + n));
}

/** Día ISO: 1 = lunes … 7 = domingo. */
export function diaIso(d: Date): number {
  const w = d.getUTCDay();
  return w === 0 ? 7 : w;
}

/** Días enteros entre dos días (hasta - desde). */
export function diasEntre(desde: Date, hasta: Date): number {
  return Math.round((soloDia(hasta).getTime() - soloDia(desde).getTime()) / 86400000);
}

/** Día de Lima (pared a medianoche) de un instante ISO de la base. */
export function diaLimaDe(iso: string): Date {
  return soloDia(paredDe(new Date(iso)));
}

// ── Recurrencia de eventos (app/lib/features/eventos/domain/recurrencia.dart)

export type Regla = {
  frecuencia: "diaria" | "semanal" | "mensual";
  diasSemana: number[];
  intervalo: number;
  fin: "nunca" | "hasta" | "conteo";
  hasta: Date | null;
  conteo: number | null;
  excepciones: Set<number>;
};

const clave = (d: Date) =>
  d.getUTCFullYear() * 10000 + (d.getUTCMonth() + 1) * 100 + d.getUTCDate();

export function reglaDe(f: Record<string, unknown>): Regla | null {
  const freq = f.recurrencia_freq;
  if (freq !== "diaria" && freq !== "semanal" && freq !== "mensual") return null;
  const dias = Array.isArray(f.recurrencia_dias_semana)
    ? (f.recurrencia_dias_semana as unknown[]).filter((x) => typeof x === "number") as number[]
    : [];
  const exc = new Set<number>();
  if (Array.isArray(f.recurrencia_excepciones)) {
    for (const e of f.recurrencia_excepciones) {
      const d = diaDe(e);
      if (d) exc.add(clave(d));
    }
  }
  const iv = typeof f.recurrencia_intervalo === "number" ? Math.trunc(f.recurrencia_intervalo) : 1;
  const finTipo = f.recurrencia_fin_tipo === "hasta" || f.recurrencia_fin_tipo === "conteo"
    ? f.recurrencia_fin_tipo
    : "nunca";
  return {
    frecuencia: freq,
    diasSemana: dias,
    intervalo: iv < 1 ? 1 : iv,
    fin: finTipo,
    hasta: diaDe(f.recurrencia_hasta),
    conteo: typeof f.recurrencia_conteo === "number" ? f.recurrencia_conteo : null,
    excepciones: exc,
  };
}

function sumaMesesEstricto(base: Date, meses: number): Date | null {
  const total = base.getUTCMonth() + meses;
  const anio = base.getUTCFullYear() + Math.floor(total / 12);
  const mes = ((total % 12) + 12) % 12;
  const ultimo = new Date(Date.UTC(anio, mes + 1, 0)).getUTCDate();
  if (base.getUTCDate() > ultimo) return null;
  return new Date(Date.UTC(anio, mes, base.getUTCDate(), base.getUTCHours(),
    base.getUTCMinutes(), base.getUTCSeconds()));
}

/** Ocurrencias (paredes de Lima) cuyo inicio cae en [desde, hasta]. */
export function ocurrenciasEntre(regla: Regla, inicioSerie: Date, desde: Date, hasta: Date): Date[] {
  const TOPE = 5000;
  const fuera: Date[] = [];
  const limite = regla.fin === "hasta" ? regla.hasta : null;
  const maxConteo = regla.fin === "conteo" ? regla.conteo : null;
  if (maxConteo !== null && maxConteo <= 0) return fuera;
  let emitidas = 0;
  const paso = regla.intervalo < 1 ? 1 : regla.intervalo;
  const dentroDeFin = (o: Date) => !(limite && clave(o) > clave(limite));
  const registrar = (o: Date) => {
    if (!regla.excepciones.has(clave(o)) && o >= desde && o <= hasta) fuera.push(o);
    emitidas++;
    return maxConteo === null || emitidas < maxConteo;
  };
  if (regla.frecuencia === "diaria") {
    for (let i = 0; i < TOPE; i++) {
      const o = new Date(inicioSerie.getTime() + i * paso * 86400000);
      if (!dentroDeFin(o) || o > hasta || !registrar(o)) break;
    }
  } else if (regla.frecuencia === "semanal") {
    const dias = regla.diasSemana.length ? [...regla.diasSemana].sort((a, b) => a - b) : [diaIso(inicioSerie)];
    const ancla = soloDia(inicioSerie);
    const lunes = sumarDias(ancla, -(diaIso(ancla) - 1));
    let corta = false;
    for (let semana = 0; semana < TOPE * paso && !corta; semana += paso) {
      for (const iso of dias) {
        const dia = sumarDias(lunes, semana * 7 + (iso - 1));
        const o = new Date(Date.UTC(dia.getUTCFullYear(), dia.getUTCMonth(), dia.getUTCDate(),
          inicioSerie.getUTCHours(), inicioSerie.getUTCMinutes(), inicioSerie.getUTCSeconds()));
        if (o < inicioSerie) continue;
        if (!dentroDeFin(o) || o > hasta || !registrar(o)) {
          corta = true;
          break;
        }
      }
    }
  } else {
    for (let i = 0; i < TOPE; i++) {
      const o = sumaMesesEstricto(inicioSerie, i * paso);
      if (!o) continue;
      if (!dentroDeFin(o) || o > hasta || !registrar(o)) break;
    }
  }
  return fuera.sort((a, b) => a.getTime() - b.getTime());
}

// ── Sueño (app/lib/features/sueno/domain/registro_sueno.dart) ─────────────

/** Minutos dormidos: desde que se durmió si lo confirmó (y cae dentro de la
 *  noche); si no, las horas en cama. null si la noche no está completa. */
export function minutosDormidos(n: Record<string, unknown>): number | null {
  if (typeof n.acostado !== "string" || typeof n.despertado !== "string") return null;
  const a = new Date(n.acostado).getTime();
  const d = new Date(n.despertado).getTime();
  if (d - a < 0) return null;
  if (n.dormido_confirmado === true && typeof n.dormido_en === "string") {
    const i = new Date(n.dormido_en).getTime();
    if (i >= a && i < d) return Math.floor((d - i) / 60000);
  }
  return Math.floor((d - a) / 60000);
}

// ── Plata (app/lib/features/finanzas/domain/consultas_finanzas.dart) ──────

export type Periodo = "hoy" | "ayer" | "semana" | "mes" | "mes_pasado" | "anio";

/** [desde, hasta] (días incluidos), como `rangoDe` de la app. */
export function rangoDe(p: Periodo, hoy: Date): [Date, Date] {
  const y = hoy.getUTCFullYear(), m = hoy.getUTCMonth();
  switch (p) {
    case "hoy": return [hoy, hoy];
    case "ayer": return [sumarDias(hoy, -1), sumarDias(hoy, -1)];
    case "semana": return [sumarDias(hoy, -(diaIso(hoy) - 1)), hoy];
    case "mes": return [new Date(Date.UTC(y, m, 1)), new Date(Date.UTC(y, m + 1, 0))];
    case "mes_pasado": return [new Date(Date.UTC(y, m - 1, 1)), new Date(Date.UTC(y, m, 0))];
    case "anio": return [new Date(Date.UTC(y, 0, 1)), new Date(Date.UTC(y, 11, 31))];
  }
}

/** Sin tildes, minúsculas y espacios simples (como `normalizarTexto`). */
export function normalizar(s: string): string {
  return s.normalize("NFD").replace(/[\u0300-\u036f]/g, "").toLowerCase()
    .replace(/\s+/g, " ").trim();
}

/** Céntimos exactos al sumar (evita 0.1 + 0.2). */
export function redondear2(v: number): number {
  return Math.round(v * 100) / 100;
}

// ── Pagos programados (app/lib/features/finanzas/domain/planificacion.dart)

export function siguienteFecha(f: Date, frec: string, cada: number, ancla: number): Date | null {
  switch (frec) {
    case "unica": return null;
    case "semanal": return sumarDias(f, 7 * cada);
    default: {
      const meses = frec === "anual" ? 12 * cada : cada;
      const base = new Date(Date.UTC(f.getUTCFullYear(), f.getUTCMonth() + meses, 1));
      const ultimo = new Date(Date.UTC(base.getUTCFullYear(), base.getUTCMonth() + 1, 0)).getUTCDate();
      return new Date(Date.UTC(base.getUTCFullYear(), base.getUTCMonth(), ancla < ultimo ? ancla : ultimo));
    }
  }
}

/** Fechas de un programado hasta [limite] (como `fechasHasta`). */
export function fechasHasta(p: Record<string, unknown>, limite: Date, maximo = 60): Date[] {
  const out: Date[] = [];
  if (p.activo !== true) return out;
  let f = diaDe(p.proxima_fecha);
  const hasta = diaDe(p.hasta);
  const frec = ["unica", "semanal", "mensual", "anual"].includes(p.frecuencia as string)
    ? p.frecuencia as string
    : "mensual";
  const cada = typeof p.cada === "number" && p.cada > 0 ? p.cada : 1;
  const ancla = typeof p.dia_ancla === "number" ? p.dia_ancla : (f ? f.getUTCDate() : 1);
  while (f && f <= limite && out.length < maximo) {
    if (hasta && f > hasta) break;
    out.push(f);
    f = siguienteFecha(f, frec, cada, ancla);
  }
  return out;
}

// ── Metas (app/lib/features/metas/domain/ritmo_metas.dart) ─────────────────

export type EstadoMeta =
  | "en_riesgo" | "atrasada" | "al_dia" | "sin_fecha" | "adelantada" | "cumplida" | "en_pausa";

export type Ritmo = { estado: EstadoMeta; progreso: number; linea: string };

function numMeta(v: number): string {
  if (Math.abs(v - Math.round(v)) < 1e-9) return String(Math.round(v));
  return v.toFixed(2).replace(/0+$/, "").replace(".", ",");
}
const plural = (n: number, uno: string, varios: string) => (n === 1 ? uno : varios);
const diasTxt = (n: number) => `${n} ${plural(n, "día", "días")}`;

function lunesDe(d: Date): Date {
  return sumarDias(soloDia(d), -(diaIso(d) - 1));
}

type Avance = { fecha: Date; cantidad: number };

function diasConAvance(av: Avance[], desde: Date, hasta: Date): Set<number> {
  const s = new Set<number>();
  for (const a of av) if (a.cantidad > 0 && a.fecha >= desde && a.fecha <= hasta) s.add(a.fecha.getTime());
  return s;
}

/** Ritmo de una meta general. [hoy] es el día de Lima. */
export function ritmoMeta(
  meta: Record<string, unknown>,
  avances: Record<string, unknown>[],
  pasos: Record<string, unknown>[],
  hoy: Date,
): Ritmo {
  const av: Avance[] = avances
    .map((a) => ({ fecha: diaDe(a.fecha), cantidad: Number(a.cantidad) || 0 }))
    .filter((a): a is Avance => a.fecha !== null);
  const inicio = diaDe(meta.inicio) ?? new Date(Date.UTC(2026, 0, 1));
  const limite = diaDe(meta.fecha_limite);
  const tipo = meta.tipo === "habito" || meta.tipo === "hito" ? meta.tipo : "numerica";
  let base: Ritmo;
  if (tipo === "numerica") {
    base = ritmoNumerica(meta, av, inicio, limite, hoy);
  } else if (tipo === "habito") {
    base = ritmoHabito(meta, av, inicio, hoy);
  } else {
    base = ritmoHito(pasos, inicio, limite, hoy);
  }
  if (meta.estado === "pausada") return { ...base, estado: "en_pausa", linea: `En pausa. ${base.linea}` };
  if (meta.estado === "cumplida" && base.estado !== "cumplida") {
    return { estado: "cumplida", progreso: 1, linea: "Meta cumplida." };
  }
  return base;
}

function ritmoNumerica(m: Record<string, unknown>, av: Avance[], inicio: Date, limite: Date | null, hoy: Date): Ritmo {
  const objetivo = typeof m.objetivo === "number" ? m.objetivo : Number(m.objetivo) || 1;
  const real = av.filter((a) => a.fecha <= hoy).reduce((s, a) => s + a.cantidad, 0);
  const progreso = Math.min(1, Math.max(0, real / objetivo));
  const u = typeof m.unidad === "string" && m.unidad.trim() ? ` ${m.unidad.trim()}` : "";
  const txt = `${numMeta(real)} de ${numMeta(objetivo)}${u}`;
  if (real >= objetivo - 1e-9) return { estado: "cumplida", progreso: 1, linea: `Meta cumplida: ${txt}.` };
  if (!limite) return { estado: "sin_fecha", progreso, linea: `Llevas ${txt}.` };
  const restantes = diasEntre(hoy, limite) + 1;
  if (restantes <= 0) return { estado: "en_riesgo", progreso, linea: `Se pasó la fecha y llevas ${txt}.` };
  const total = Math.max(1, diasEntre(inicio, limite) + 1);
  const transcurridos = Math.min(total, Math.max(0, diasEntre(inicio, hoy) + 1));
  const esperado = (objetivo * transcurridos) / total;
  const tol = objetivo * 0.05;
  const diff = real - esperado;
  const falta = objetivo - real;
  const ritmoPasado = transcurridos > 0 ? real / transcurridos : 0;
  const ritmoNecesario = falta / restantes;
  const enRiesgo = diff < -tol &&
    ((ritmoPasado === 0 && transcurridos >= 7) ||
      (ritmoPasado > 0 && ritmoNecesario > 2 * ritmoPasado) ||
      (restantes <= 7 && progreso < 0.8));
  if (enRiesgo) {
    return { estado: "en_riesgo", progreso, linea: `En riesgo: te faltan ${numMeta(falta)} y quedan ${diasTxt(restantes)} (${txt}).` };
  }
  if (diff > tol) {
    return { estado: "adelantada", progreso, linea: `Vas adelantado: ${txt}; a esta fecha tocaban ${numMeta(Math.round(esperado * 10) / 10)}.` };
  }
  if (diff >= -tol) return { estado: "al_dia", progreso, linea: `Vas al día: ${txt}.` };
  const entero = Math.abs(objetivo - Math.round(objetivo)) < 1e-9;
  let alDia: number;
  if (entero) {
    alDia = Math.ceil(esperado - real);
  } else {
    const r = Math.ceil((esperado - real) * 10) / 10;
    alDia = r - Math.floor(r) >= 0.5 || r < 1 ? Math.ceil(r) : r;
  }
  return { estado: "atrasada", progreso, linea: `Te faltan ${numMeta(alDia)} para ir al día (${txt}).` };
}

function ritmoHabito(m: Record<string, unknown>, av: Avance[], inicio: Date, hoy: Date): Ritmo {
  const veces = typeof m.veces_semana === "number" && m.veces_semana > 0 ? m.veces_semana : 1;
  const lunes = lunesDe(hoy);
  const dias = diasConAvance(av, lunes, hoy);
  const hechas = dias.size;
  const hechoHoy = dias.has(hoy.getTime());
  const faltan = Math.max(0, veces - hechas);
  const quedan = 8 - diaIso(hoy);
  const disponibles = quedan - (hechoHoy ? 1 : 0);
  // Racha de semanas cumplidas (rachaSemanas).
  let racha = 0;
  if (diasConAvance(av, lunes, hoy).size >= veces) racha++;
  const lunesInicio = lunesDe(inicio);
  for (let l = sumarDias(lunes, -7); l >= lunesInicio; l = sumarDias(l, -7)) {
    if (diasConAvance(av, l, sumarDias(l, 6)).size < veces) break;
    racha++;
  }
  const progreso = Math.min(1, Math.max(0, hechas / veces));
  const llevas = `Llevas ${hechas} de ${veces} esta semana`;
  const rachaTxt = racha >= 2 ? ` Racha de ${racha} semanas.` : "";
  if (faltan === 0) return { estado: "adelantada", progreso, linea: `Semana cumplida: ${hechas} de ${veces}.${rachaTxt}` };
  if (faltan > disponibles) {
    return {
      estado: "en_riesgo", progreso,
      linea: disponibles <= 0
        ? `${llevas}; esta semana ya no llegas. La próxima va.`
        : `${llevas}; te faltan ${faltan} y solo ${plural(disponibles, "queda 1 día", `quedan ${disponibles} días`)}.`,
    };
  }
  if (faltan === disponibles) {
    return {
      estado: "en_riesgo", progreso,
      linea: `${llevas}; te faltan ${faltan} y quedan ${diasTxt(disponibles)}: ${disponibles === 1 ? "hoy sí o sí" : "toca todos"}.`,
    };
  }
  const esperadas = Math.floor((veces * (diaIso(hoy) - 1)) / 7);
  if (hechas < esperadas) {
    return { estado: "atrasada", progreso, linea: `Te ${plural(faltan, "falta 1", `faltan ${faltan}`)} esta semana (llevas ${hechas} de ${veces}).` };
  }
  return { estado: "al_dia", progreso, linea: `${llevas}; te ${plural(faltan, "falta 1", `faltan ${faltan}`)}.${rachaTxt}` };
}

function ritmoHito(pasos: Record<string, unknown>[], inicio: Date, limite: Date | null, hoy: Date): Ritmo {
  const total = pasos.length;
  const hechos = pasos.filter((p) => p.hecho === true).length;
  const progreso = total === 0 ? 0 : hechos / total;
  const pasosTxt = total === 0 ? "Sin pasos todavía" : `${hechos} de ${total} ${plural(total, "paso", "pasos")}`;
  if (total > 0 && hechos === total) {
    return { estado: "adelantada", progreso: 1, linea: "Todos los pasos hechos. Márcala como cumplida." };
  }
  if (!limite) {
    return { estado: "sin_fecha", progreso, linea: total === 0 ? "Sin pasos todavía: agrega el primero." : `${pasosTxt}.` };
  }
  const restantes = diasEntre(hoy, limite) + 1;
  if (restantes <= 0) return { estado: "en_riesgo", progreso, linea: `Se pasó la fecha (${pasosTxt}).` };
  const totalDias = Math.max(1, diasEntre(inicio, limite) + 1);
  const transcurridos = Math.min(totalDias, Math.max(0, diasEntre(inicio, hoy) + 1));
  const esperado = transcurridos / totalDias;
  const quedaTxt = restantes === 1 ? "Vence hoy" : `Quedan ${diasTxt(restantes)}`;
  let estado: EstadoMeta;
  if (restantes <= 7 && progreso < 0.7) estado = "en_riesgo";
  else if (progreso < esperado - 0.15) estado = "atrasada";
  else if (total > 0 && progreso > esperado + 0.15) estado = "adelantada";
  else estado = "al_dia";
  return { estado, progreso, linea: `${quedaTxt}; ${pasosTxt}.` };
}

/** Orden de Mis metas: primero lo que más necesita atención. */
export const PRIORIDAD_ESTADO: EstadoMeta[] =
  ["en_riesgo", "atrasada", "al_dia", "sin_fecha", "adelantada", "cumplida", "en_pausa"];

// ── Avance de proyectos (app/lib/features/proyectos/domain/avance.dart) ───

const VALOR_ESTADO: Record<string, number> = { hecho: 1, en_curso: 0.5, pendiente: 0 };
const PESO_TAMANO: Record<string, number> = { chico: 1, medio: 2, grande: 3 };
const pesoNodo = (n: Record<string, unknown>) =>
  PESO_TAMANO[String(n.tamano ?? "").trim().toLowerCase()] ?? 1;

/** % de avance (0..100) desde el árbol del proyecto, o null sin árbol. */
export function porcentajeAvance(nodos: Record<string, unknown>[]): number | null {
  if (!nodos.length) return null;
  const hijos = new Map<unknown, Record<string, unknown>[]>();
  for (const n of nodos) {
    const k = n.parent_id ?? null;
    if (!hijos.has(k)) hijos.set(k, []);
    hijos.get(k)!.push(n);
  }
  const completitud = (n: Record<string, unknown>, prof: number): number => {
    const hs = hijos.get(n.id);
    if (!hs || !hs.length || prof > 50) return VALOR_ESTADO[String(n.estado)] ?? 0;
    const tot = hs.reduce((a, h) => a + pesoNodo(h), 0);
    if (tot === 0) return 0;
    return hs.reduce((a, h) => a + pesoNodo(h) * completitud(h, prof + 1), 0) / tot;
  };
  const raices = hijos.get(null) ?? [];
  if (!raices.length) return null;
  const total = raices.reduce((a, r) => a + pesoNodo(r), 0);
  if (total === 0) return null;
  const x = (raices.reduce((a, r) => a + pesoNodo(r) * completitud(r, 0), 0) / total) * 100;
  // Redondeo al par en .5, como la app (que replica a Python).
  const piso = Math.floor(x);
  if (Math.abs(x - piso - 0.5) < 1e-9) return piso % 2 === 0 ? piso : piso + 1;
  return Math.round(x);
}
