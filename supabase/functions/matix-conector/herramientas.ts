// Las herramientas del conector: todas de SOLO lectura. Cada una dice de qué
// área es; si el área está apagada no se lista ni se puede llamar.
//
// Los textos que salen (títulos, notas, apuntes) son DATOS escritos por el
// usuario: se limpian, se recortan y van marcados como datos. Nunca son
// instrucciones para quien lee la respuesta.

import { type Area, AreaApagada, type Fila, type Filtro, Lector } from "./datos.ts";
import {
  diaDe, diaIso, diaLimaDe, diasEntre, fechaIso, fechasHasta, horaIso, instanteDe, minutosDormidos,
  normalizar, ocurrenciasEntre, paredDe, type Periodo, porcentajeAvance, PRIORIDAD_ESTADO, rangoDe,
  redondear2, reglaDe, ritmoMeta, soloDia, sumarDias,
} from "./dominio.ts";

export type Contexto = { lector: Lector; ahora: Date };

export class ErrorUso extends Error {}

export type Herramienta = {
  nombre: string;
  titulo: string;
  /** null: se arma con lo que esté prendido. */
  area: Area | null;
  descripcion: string;
  esquema: Record<string, unknown>;
  ejecutar: (args: Record<string, unknown>, ctx: Contexto) => Promise<Record<string, unknown>>;
};

// ── utilidades ────────────────────────────────────────────────────────────

/** Texto del usuario, sin caracteres de control y recortado. */
export function limpio(v: unknown, max = 200): string {
  if (typeof v !== "string") return "";
  // deno-lint-ignore no-control-regex
  const s = v.replace(/[\u0000-\u0008\u000B-\u001F\u007F\u200B-\u200F\u202A-\u202E\u2066-\u2069]/g, " ")
    .replace(/\s+/g, " ").trim();
  return s.length > max ? `${s.slice(0, max - 1)}…` : s;
}

const hoyLima = (ctx: Contexto) => soloDia(paredDe(ctx.ahora));

function fechaArg(args: Record<string, unknown>, k: string, porDefecto: Date): Date {
  const v = args[k];
  if (v === undefined || v === null || v === "") return porDefecto;
  const d = diaDe(v);
  if (!d || typeof v !== "string" || !/^\d{4}-\d{2}-\d{2}$/.test(v)) {
    throw new ErrorUso(`${k} debe ser una fecha AAAA-MM-DD`);
  }
  return d;
}

function rangoArg(args: Record<string, unknown>, hoy: Date, porDefecto: [Date, Date], maxDias: number): [Date, Date] {
  const desde = fechaArg(args, "desde", porDefecto[0]);
  const hasta = fechaArg(args, "hasta", args.desde ? desde : porDefecto[1]);
  if (hasta < desde) throw new ErrorUso("hasta no puede ser antes que desde");
  if (diasEntre(desde, hasta) + 1 > maxDias) throw new ErrorUso(`el rango máximo es de ${maxDias} días`);
  if (Math.abs(diasEntre(hoy, desde)) > 3660) throw new ErrorUso("fecha fuera de rango");
  return [desde, hasta];
}

function enteroArg(args: Record<string, unknown>, k: string, def: number, min: number, max: number): number {
  const v = args[k];
  if (v === undefined || v === null) return def;
  if (typeof v !== "number" || !Number.isInteger(v) || v < min || v > max) {
    throw new ErrorUso(`${k} debe ser un entero entre ${min} y ${max}`);
  }
  return v;
}

function opcionArg<T extends string>(args: Record<string, unknown>, k: string, opciones: readonly T[], def: T): T {
  const v = args[k];
  if (v === undefined || v === null) return def;
  if (typeof v !== "string" || !(opciones as readonly string[]).includes(v)) {
    throw new ErrorUso(`${k} debe ser uno de: ${opciones.join(", ")}`);
  }
  return v as T;
}

const isoInstante = (pared: Date) => instanteDe(pared).toISOString();
const n2 = (v: unknown) => (typeof v === "number" ? v : Number(v) || 0);

// ── lecturas compartidas ──────────────────────────────────────────────────

type Ocurrencia = { titulo: string; inicio: string; fin: string | null; todo_el_dia: boolean; ubicacion: string; repite: boolean };

/** Eventos del rango [desde, hasta] (días de Lima), como `ocurrenciasPara` de
 *  la app: un evento suelto entra si se cruza con el rango (termina, o empieza
 *  si no tiene fin, desde el inicio del rango, y empieza antes de que acabe);
 *  una serie entra con cada repetición que empieza en el rango. Sin Papelera. */
export async function eventosEnRango(l: Lector, desde: Date, hasta: Date): Promise<Ocurrencia[]> {
  const ini = desde;
  const fin = new Date(sumarDias(hasta, 1).getTime() - 1);
  const cols = ESQ_EVENTOS;
  const sueltos = await l.leer("eventos", {
    select: cols,
    filtros: [
      { col: "eliminado_en", op: "es_nulo" },
      { col: "recurrencia_freq", op: "es_nulo" },
      // Un evento suelto de varios días que empezó hasta 60 días antes todavía
      // puede cruzarse con el rango; se filtra fino abajo.
      { col: "inicia_en", op: "gte", val: isoInstante(sumarDias(ini, -60)) },
      { col: "inicia_en", op: "lte", val: isoInstante(fin) },
    ],
    orden: { col: "inicia_en" },
    limite: 3000,
  });
  const series = await l.leer("eventos", {
    select: cols,
    filtros: [
      { col: "eliminado_en", op: "es_nulo" },
      { col: "recurrencia_freq", op: "no_nulo" },
      { col: "inicia_en", op: "lte", val: isoInstante(fin) },
    ],
    limite: 2000,
  });
  const out: { t: number; o: Ocurrencia }[] = [];
  const dur = (e: Fila) =>
    typeof e.termina_en === "string" ? new Date(e.termina_en).getTime() - new Date(String(e.inicia_en)).getTime() : null;
  for (const e of sueltos) {
    const i = paredDe(new Date(String(e.inicia_en)));
    const d = dur(e);
    const termina = d !== null && d >= 0 ? new Date(i.getTime() + d) : i;
    if (termina < ini) continue;
    out.push({ t: i.getTime(), o: ocurrencia(e, i, d) });
  }
  for (const e of series) {
    const regla = reglaDe(e);
    if (!regla) continue;
    const d = dur(e);
    for (const occ of ocurrenciasEntre(regla, paredDe(new Date(String(e.inicia_en))), ini, fin)) {
      out.push({ t: occ.getTime(), o: ocurrencia(e, occ, d, true) });
    }
  }
  return out.sort((a, b) => a.t - b.t).map((x) => x.o);
}

const ESQ_EVENTOS = ["titulo", "inicia_en", "termina_en", "todo_el_dia", "ubicacion", "recurrencia_freq",
  "recurrencia_dias_semana", "recurrencia_intervalo", "recurrencia_fin_tipo", "recurrencia_hasta",
  "recurrencia_conteo", "recurrencia_excepciones"];

function ocurrencia(e: Fila, inicio: Date, durMs: number | null, repite = false): Ocurrencia {
  const todo = e.todo_el_dia === true;
  return {
    titulo: limpio(e.titulo),
    inicio: todo ? fechaIso(inicio) : horaIso(inicio),
    fin: durMs === null || durMs < 0 || todo ? null : horaIso(new Date(inicio.getTime() + durMs)),
    todo_el_dia: todo,
    ubicacion: limpio(e.ubicacion, 120),
    repite,
  };
}

/** Tareas vivas (sin Papelera ni archivadas), como `listar()` de la app. */
async function tareasVivas(l: Lector, extra: Filtro[] = [], limite = 3000): Promise<Fila[]> {
  return await l.leer("tareas", {
    select: ["titulo", "vence_en", "prioridad", "completada", "completada_en"],
    filtros: [{ col: "eliminado_en", op: "es_nulo" }, { col: "archivada_en", op: "es_nulo" }, ...extra],
    orden: { col: "vence_en" },
    limite,
  });
}

function tareaSalida(t: Fila, hoy: Date) {
  const vence = typeof t.vence_en === "string" ? paredDe(new Date(t.vence_en)) : null;
  return {
    titulo: limpio(t.titulo),
    vence: vence ? horaIso(vence) : null,
    prioridad: typeof t.prioridad === "string" ? t.prioridad : null,
    vencida: vence !== null && t.completada !== true && soloDia(vence) < hoy,
  };
}

// ── herramientas ──────────────────────────────────────────────────────────

const ANOTACIONES = { readOnlyHint: true, destructiveHint: false, idempotentHint: true, openWorldHint: false };
export { ANOTACIONES };

const PROPS_RANGO = {
  desde: { type: "string", description: "Primer día, AAAA-MM-DD (hora de Lima)." },
  hasta: { type: "string", description: "Último día incluido, AAAA-MM-DD." },
};

export const HERRAMIENTAS: Herramienta[] = [
  {
    nombre: "resumen_del_dia",
    titulo: "Resumen del día",
    area: null,
    descripcion:
      "Resumen de un día de Matix (por defecto hoy, hora de Lima): eventos, tareas que vencen y vencidas, " +
      "y según las áreas prendidas la noche de sueño, comida y entreno, gasto del día y pagos que tocan.",
    esquema: { type: "object", properties: { fecha: { type: "string", description: "AAAA-MM-DD; por defecto hoy." } }, additionalProperties: false },
    async ejecutar(args, ctx) {
      const hoy = hoyLima(ctx);
      const dia = fechaArg(args, "fecha", hoy);
      if (Math.abs(diasEntre(hoy, dia)) > 3660) throw new ErrorUso("fecha fuera de rango");
      const l = ctx.lector;
      const r: Record<string, unknown> = { fecha: fechaIso(dia), areas_apagadas: [] as string[] };
      const apagadas = r.areas_apagadas as string[];
      if (l.prendida("agenda")) r.eventos = await eventosEnRango(l, dia, dia);
      else apagadas.push("agenda");
      if (l.prendida("tareas")) {
        const ts = (await tareasVivas(l, [{ col: "completada", op: "eq", val: false }, { col: "vence_en", op: "no_nulo" }]))
          .map((t) => ({ t, d: diaLimaDe(String(t.vence_en)) }));
        r.tareas_del_dia = ts.filter((x) => x.d.getTime() === dia.getTime()).map((x) => tareaSalida(x.t, hoy));
        r.tareas_vencidas = ts.filter((x) => x.d < hoy).length;
      } else apagadas.push("tareas");
      if (l.prendida("sueno")) {
        const noche = fechaIso(sumarDias(dia, -1));
        const ns = await l.leer("sueno_registros", {
          select: ["noche", "acostado", "despertado", "dormido_en", "dormido_confirmado"],
          filtros: [{ col: "noche", op: "eq", val: noche }],
          limite: 1,
        });
        r.noche_anterior = ns.length ? nocheSalida(ns[0]) : null;
      } else apagadas.push("sueno");
      if (l.prendida("cuerpo")) {
        const c = await comidaYEntreno(l, dia, dia);
        r.cuerpo = c.dias[0] ?? null;
      } else apagadas.push("cuerpo");
      if (l.prendida("plata")) {
        const p = await plataEnRango(l, dia, dia, null, false);
        r.plata = { gastos: p.gastos, ingresos: p.ingresos, moneda: "PEN" };
      } else apagadas.push("plata");
      if (l.prendida("deudas")) {
        const p = await pagosYDeudas(l, hoy, 0);
        r.pagos = { atrasados: p.atrasados, de_hoy: (p.proximos as { fecha: string }[]).filter((x) => x.fecha === fechaIso(hoy)) };
      } else apagadas.push("deudas");
      return r;
    },
  },
  {
    nombre: "agenda",
    titulo: "Agenda por rango",
    area: "agenda",
    descripcion:
      "Eventos de Matix entre dos días (hora de Lima), con las series ya repetidas y sin lo de la Papelera; " +
      "si el área de tareas está prendida, también las tareas pendientes que vencen en ese rango. Máximo 62 días; " +
      "por defecto hoy y los 6 días siguientes.",
    esquema: { type: "object", properties: PROPS_RANGO, additionalProperties: false },
    async ejecutar(args, ctx) {
      const hoy = hoyLima(ctx);
      const [desde, hasta] = rangoArg(args, hoy, [hoy, sumarDias(hoy, 6)], 62);
      const eventos = await eventosEnRango(ctx.lector, desde, hasta);
      const r: Record<string, unknown> = { desde: fechaIso(desde), hasta: fechaIso(hasta), eventos };
      if (ctx.lector.prendida("tareas")) {
        const ts = await tareasVivas(ctx.lector, [
          { col: "completada", op: "eq", val: false },
          { col: "vence_en", op: "gte", val: isoInstante(desde) },
          { col: "vence_en", op: "lt", val: isoInstante(sumarDias(hasta, 1)) },
        ]);
        r.tareas = ts.map((t) => tareaSalida(t, hoy));
      }
      return r;
    },
  },
  {
    nombre: "tareas",
    titulo: "Tareas",
    area: "tareas",
    descripcion:
      "Tareas de Matix (sin Papelera ni archivadas). filtro: pendientes (todas), hoy, vencidas, semana (de hoy " +
      "al domingo), sin_fecha o completadas (últimos 30 días). buscar filtra por palabras del título.",
    esquema: {
      type: "object",
      properties: {
        filtro: { type: "string", enum: ["pendientes", "hoy", "vencidas", "semana", "sin_fecha", "completadas"] },
        buscar: { type: "string", maxLength: 80 },
        limite: { type: "integer", minimum: 1, maximum: 100 },
      },
      additionalProperties: false,
    },
    async ejecutar(args, ctx) {
      const hoy = hoyLima(ctx);
      const filtro = opcionArg(args, "filtro", ["pendientes", "hoy", "vencidas", "semana", "sin_fecha", "completadas"] as const, "pendientes");
      const limite = enteroArg(args, "limite", 50, 1, 100);
      const buscar = normalizar(limpio(args.buscar, 80));
      let ts: Fila[];
      if (filtro === "completadas") {
        ts = (await tareasVivas(ctx.lector, [
          { col: "completada", op: "eq", val: true },
          { col: "completada_en", op: "gte", val: isoInstante(sumarDias(hoy, -30)) },
        ])).sort((a, b) => String(b.completada_en).localeCompare(String(a.completada_en)));
      } else {
        ts = await tareasVivas(ctx.lector, [{ col: "completada", op: "eq", val: false }]);
        const domingo = sumarDias(hoy, 7 - diaIso(hoy));
        ts = ts.filter((t) => {
          const d = typeof t.vence_en === "string" ? diaLimaDe(t.vence_en) : null;
          switch (filtro) {
            case "hoy": return d !== null && d.getTime() === hoy.getTime();
            case "vencidas": return d !== null && d < hoy;
            case "semana": return d !== null && d >= hoy && d <= domingo;
            case "sin_fecha": return d === null;
            default: return true;
          }
        });
      }
      if (buscar) ts = ts.filter((t) => normalizar(String(t.titulo ?? "")).includes(buscar));
      return { filtro, total: ts.length, tareas: ts.slice(0, limite).map((t) => tareaSalida(t, hoy)) };
    },
  },
  {
    nombre: "plata",
    titulo: "Plata por periodo y categoría",
    area: "plata",
    descripcion:
      "Gastos, ingresos y balance de Plata en un periodo, en soles, con los mismos totales que la app " +
      "(las transferencias entre cuentas no cuentan). periodo: hoy, ayer, semana (lunes a hoy), mes, " +
      "mes_pasado o anio; o desde/hasta (máximo 366 días). categoria filtra por categoría (incluye sus " +
      "subcategorías). detalle lista hasta 50 movimientos.",
    esquema: {
      type: "object",
      properties: {
        periodo: { type: "string", enum: ["hoy", "ayer", "semana", "mes", "mes_pasado", "anio"] },
        ...PROPS_RANGO,
        categoria: { type: "string", maxLength: 60 },
        detalle: { type: "boolean" },
      },
      additionalProperties: false,
    },
    async ejecutar(args, ctx) {
      const hoy = hoyLima(ctx);
      let rango: [Date, Date];
      if (args.desde || args.hasta) {
        rango = rangoArg(args, hoy, [hoy, hoy], 366);
      } else {
        rango = rangoDe(opcionArg(args, "periodo", ["hoy", "ayer", "semana", "mes", "mes_pasado", "anio"] as const, "mes") as Periodo, hoy);
      }
      const cat = limpio(args.categoria, 60);
      return await plataEnRango(ctx.lector, rango[0], rango[1], cat || null, args.detalle === true);
    },
  },
  {
    nombre: "pagos_y_deudas",
    titulo: "Pagos y deudas",
    area: "deudas",
    descripcion:
      "Pagos programados que tocan (y los atrasados) de hoy a N días, y las deudas abiertas: cuánto te deben y " +
      "cuánto debes, ya descontados los abonos. dias entre 1 y 90 (por defecto 30).",
    esquema: { type: "object", properties: { dias: { type: "integer", minimum: 1, maximum: 90 } }, additionalProperties: false },
    async ejecutar(args, ctx) {
      return await pagosYDeudas(ctx.lector, hoyLima(ctx), enteroArg(args, "dias", 30, 1, 90));
    },
  },
  {
    nombre: "sueno",
    titulo: "Sueño",
    area: "sueno",
    descripcion:
      "Noches registradas en Sueño de los últimos N días (por defecto 7, máximo 60): a qué hora se acostó y se " +
      "despertó (Lima), cuánto durmió y el promedio, como la app (cuenta desde que se durmió si lo confirmó).",
    esquema: { type: "object", properties: { dias: { type: "integer", minimum: 1, maximum: 60 } }, additionalProperties: false },
    async ejecutar(args, ctx) {
      const hoy = hoyLima(ctx);
      const dias = enteroArg(args, "dias", 7, 1, 60);
      const ns = await ctx.lector.leer("sueno_registros", {
        select: ["noche", "acostado", "despertado", "dormido_en", "dormido_confirmado"],
        filtros: [{ col: "noche", op: "gte", val: fechaIso(sumarDias(hoy, -dias)) }, { col: "noche", op: "lte", val: fechaIso(hoy) }],
        orden: { col: "noche" },
        limite: 100,
      });
      const noches = ns.map(nocheSalida);
      const con = noches.filter((n) => n.dormido_min !== null);
      const prom = con.length ? Math.floor(con.reduce((s, n) => s + (n.dormido_min ?? 0), 0) / con.length) : null;
      const horario = await ctx.lector.leer("sueno_horario", { select: ["dia_semana", "dormir", "despertar"], limite: 7 });
      return {
        noches,
        promedio_min: prom,
        noches_con_dato: con.length,
        horario_objetivo: horario.map((h) => ({ dia_semana: h.dia_semana, dormir: h.dormir, despertar: h.despertar })),
      };
    },
  },
  {
    nombre: "comida_y_entreno",
    titulo: "Comida y entreno",
    area: "cuerpo",
    descripcion:
      "Por día (hora de Lima): kcal y macros de lo comido, agua y entrenos registrados. Máximo 31 días; " +
      "por defecto hoy.",
    esquema: { type: "object", properties: PROPS_RANGO, additionalProperties: false },
    async ejecutar(args, ctx) {
      const hoy = hoyLima(ctx);
      const [desde, hasta] = rangoArg(args, hoy, [hoy, hoy], 31);
      return await comidaYEntreno(ctx.lector, desde, hasta);
    },
  },
  {
    nombre: "metas_y_proyectos",
    titulo: "Metas y proyectos",
    area: "metas",
    descripcion:
      "Metas generales (no archivadas) con su avance y ritmo calculados como en Mis metas, y los proyectos " +
      "activos y en pausa con su % de avance, días sin movimiento y siguiente tarea.",
    esquema: { type: "object", properties: {}, additionalProperties: false },
    async ejecutar(_args, ctx) {
      return await metasYProyectos(ctx.lector, ctx.ahora);
    },
  },
  {
    nombre: "buscar_apuntes",
    titulo: "Buscar en apuntes",
    area: "apuntes",
    descripcion:
      "Busca palabras en el título, el texto y las etiquetas de los apuntes (sin la Papelera). Devuelve el título, " +
      "las etiquetas y un fragmento corto alrededor de lo encontrado. Máximo 20 resultados.",
    esquema: {
      type: "object",
      properties: { texto: { type: "string", minLength: 2, maxLength: 80 }, limite: { type: "integer", minimum: 1, maximum: 20 } },
      required: ["texto"],
      additionalProperties: false,
    },
    async ejecutar(args, ctx) {
      const q = normalizar(limpio(args.texto, 80));
      if (q.length < 2) throw new ErrorUso("texto debe tener al menos 2 letras");
      const limite = enteroArg(args, "limite", 10, 1, 20);
      const filas = await ctx.lector.leer("apuntes", {
        select: ["titulo", "contenido", "etiquetas", "actualizado_en", "archivado_en"],
        filtros: [{ col: "eliminado_en", op: "es_nulo" }],
        orden: { col: "actualizado_en", desc: true },
        limite: 3000,
      });
      const palabras = q.split(" ").filter((p) => p.length >= 2);
      const hits = [];
      for (const a of filas) {
        const etiquetas = Array.isArray(a.etiquetas) ? (a.etiquetas as unknown[]).map((e) => limpio(e, 40)) : [];
        const cuerpo = typeof a.contenido === "string" ? a.contenido : "";
        const todo = normalizar(`${a.titulo ?? ""} ${etiquetas.join(" ")} ${cuerpo}`);
        if (!palabras.every((p) => todo.includes(p))) continue;
        hits.push({
          titulo: limpio(a.titulo),
          etiquetas,
          actualizado: typeof a.actualizado_en === "string" ? fechaIso(diaLimaDe(a.actualizado_en)) : null,
          archivado: typeof a.archivado_en === "string",
          fragmento: fragmento(cuerpo, palabras[0]),
        });
      }
      return { texto: q, total: hits.length, apuntes: hits.slice(0, limite) };
    },
  },
];

function fragmento(cuerpo: string, palabra: string): string {
  const plano = limpio(cuerpo, 20000);
  const i = normalizar(plano).indexOf(palabra);
  // normalizar no cambia el largo salvo espacios repetidos, ya colapsados.
  const ini = Math.max(0, (i < 0 ? 0 : i) - 120);
  const s = plano.slice(ini, ini + 300);
  return `${ini > 0 ? "…" : ""}${s}${ini + 300 < plano.length ? "…" : ""}`;
}

// ── lógica por área ───────────────────────────────────────────────────────

function nocheSalida(n: Fila) {
  const h = (v: unknown) => (typeof v === "string" ? horaIso(paredDe(new Date(v))) : null);
  return { noche: String(n.noche ?? ""), acostado: h(n.acostado), despertado: h(n.despertado), dormido_min: minutosDormidos(n) };
}

async function plataEnRango(l: Lector, desde: Date, hasta: Date, categoria: string | null, detalle: boolean) {
  const movs = await l.leer("movimientos", {
    select: ["tipo", "monto", "categoria", "categoria_id", "fecha", "nota"],
    filtros: [{ col: "fecha", op: "gte", val: fechaIso(desde) }, { col: "fecha", op: "lte", val: fechaIso(hasta) }],
    orden: { col: "fecha" },
    limite: 5000,
  });
  const cats = await l.leer("fin_categorias", { select: ["id", "nombre", "tipo", "padre_id"], limite: 2000 });
  const porId = new Map(cats.map((c) => [String(c.id), c]));
  const principal = (id: unknown): Fila | undefined => {
    const c = porId.get(String(id));
    if (!c) return undefined;
    return c.padre_id ? porId.get(String(c.padre_id)) ?? c : c;
  };
  // Como `categoriaDeFiltro` + `enCategoria` de la app.
  let filtroCat: Fila | null = null;
  let lista = movs.filter((m) => m.tipo === "gasto" || m.tipo === "ingreso");
  if (categoria) {
    const n = normalizar(categoria);
    const sinS = n.endsWith("s") ? n.slice(0, -1) : `${n}s`;
    filtroCat = cats.find((c) => normalizar(String(c.nombre)) === n) ??
      cats.find((c) => normalizar(String(c.nombre)) === sinS) ?? null;
    if (filtroCat) {
      const id = String(filtroCat.id);
      lista = lista.filter((m) =>
        m.categoria_id
          ? String(m.categoria_id) === id || String(porId.get(String(m.categoria_id))?.padre_id) === id
          : normalizar(String(m.categoria ?? "")) === normalizar(String(filtroCat!.nombre)));
    } else {
      lista = lista.filter((m) =>
        normalizar(String(m.nota ?? "")).includes(n) || normalizar(String(m.categoria ?? "")).includes(n));
    }
  }
  const suma = (t: string) => redondear2(lista.filter((m) => m.tipo === t).reduce((s, m) => s + n2(m.monto), 0));
  const gastos = suma("gasto");
  const ingresos = suma("ingreso");
  const porCat = new Map<string, number>();
  for (const m of lista) {
    if (m.tipo !== "gasto") continue;
    const nombre = m.categoria_id ? String(principal(m.categoria_id)?.nombre ?? m.categoria ?? "Otros") : String(m.categoria ?? "Otros");
    porCat.set(nombre, (porCat.get(nombre) ?? 0) + n2(m.monto));
  }
  const r: Record<string, unknown> = {
    desde: fechaIso(desde),
    hasta: fechaIso(hasta),
    moneda: "PEN",
    nota: "Montos en soles; lo que fue en dólares ya está pasado a soles con el tipo de cambio de ese día, como en la app.",
    gastos,
    ingresos,
    balance: redondear2(ingresos - gastos),
    movimientos: lista.length,
    gastos_por_categoria: [...porCat.entries()].sort((a, b) => b[1] - a[1])
      .map(([categoria, monto]) => ({ categoria: limpio(categoria, 60), monto: redondear2(monto) })),
  };
  if (categoria) r.categoria = filtroCat ? limpio(filtroCat.nombre, 60) : `texto: ${limpio(categoria, 60)}`;
  if (movs.length >= 5000) r.aviso = "Hay demasiados movimientos en ese rango: el total puede estar incompleto. Pide un rango más corto.";
  if (detalle) {
    r.detalle = lista.slice(-50).map((m) => ({
      fecha: String(m.fecha), tipo: m.tipo, monto: redondear2(n2(m.monto)),
      categoria: limpio(m.categoria_id ? principal(m.categoria_id)?.nombre ?? m.categoria : m.categoria, 60),
      nota: limpio(m.nota, 120),
    }));
  }
  return r;
}

async function pagosYDeudas(l: Lector, hoy: Date, dias: number) {
  const progs = await l.leer("fin_programados", {
    select: ["nombre", "tipo", "monto", "frecuencia", "cada", "proxima_fecha", "dia_ancla", "hasta", "activo"],
    filtros: [{ col: "activo", op: "eq", val: true }],
    limite: 500,
  });
  const deudas = await l.leer("fin_deudas", {
    select: ["id", "persona", "direccion", "monto", "fecha", "vence", "cerrada"],
    filtros: [{ col: "cerrada", op: "eq", val: false }],
    limite: 500,
  });
  const abonos = deudas.length
    ? await l.leer("fin_deuda_abonos", {
      select: ["deuda_id", "monto", "fecha"],
      filtros: [{ col: "deuda_id", op: "en", val: deudas.map((d) => String(d.id)) }],
      limite: 5000,
    })
    : [];
  const pendiente = (d: Fila) => {
    const ab = abonos.filter((a) => String(a.deuda_id) === String(d.id)).reduce((s, a) => s + n2(a.monto), 0);
    const p = n2(d.monto) - ab;
    return p < 0 ? 0 : redondear2(p);
  };
  // Como `pagosPrevistos` + `proximosPagos` de la app.
  const limite = sumarDias(hoy, dias);
  const pagos: { nombre: string; monto: number; fecha: Date; atrasado: boolean; origen: string }[] = [];
  for (const p of progs) {
    if (p.tipo !== "gasto") continue;
    const prox = diaDe(p.proxima_fecha);
    for (const f of fechasHasta(p, limite)) {
      const atrasado = f < hoy;
      if (atrasado && (!prox || f.getTime() !== prox.getTime())) continue;
      pagos.push({ nombre: limpio(p.nombre, 80), monto: redondear2(n2(p.monto)), fecha: f, atrasado, origen: "programado" });
    }
  }
  for (const d of deudas) {
    const v = diaDe(d.vence);
    if (d.direccion !== "debo" || !v || v > limite) continue;
    const pen = pendiente(d);
    if (pen <= 0) continue;
    pagos.push({ nombre: `Devolver a ${limpio(d.persona, 60)}`, monto: pen, fecha: v, atrasado: v < hoy, origen: "deuda" });
  }
  pagos.sort((a, b) => a.fecha.getTime() - b.fecha.getTime());
  const sal = (p: typeof pagos[number]) => ({ nombre: p.nombre, monto: p.monto, fecha: fechaIso(p.fecha), origen: p.origen });
  let meDeben = 0, debo = 0;
  const abiertas = deudas.map((d) => {
    const pen = pendiente(d);
    if (d.direccion === "debo") debo += pen;
    else meDeben += pen;
    return {
      persona: limpio(d.persona, 60),
      direccion: d.direccion === "debo" ? "debo" : "me_deben",
      monto: redondear2(n2(d.monto)),
      pendiente: pen,
      vence: typeof d.vence === "string" ? d.vence : null,
    };
  });
  return {
    moneda: "PEN",
    hasta: fechaIso(limite),
    atrasados: pagos.filter((p) => p.atrasado).map(sal),
    proximos: pagos.filter((p) => !p.atrasado && p.fecha >= hoy).map(sal),
    deudas: { me_deben: redondear2(meDeben), debo: redondear2(debo), abiertas },
  };
}

async function comidaYEntreno(l: Lector, desde: Date, hasta: Date) {
  const ini = isoInstante(desde);
  const fin = isoInstante(sumarDias(hasta, 1));
  const comidas = await l.leer("nutri_registros", {
    select: ["comido_en", "comida", "nombre", "kcal", "proteina", "carbos", "grasa"],
    filtros: [{ col: "comido_en", op: "gte", val: ini }, { col: "comido_en", op: "lt", val: fin }],
    orden: { col: "comido_en" },
    limite: 3000,
  });
  const agua = await l.leer("nutri_agua", {
    select: ["registrado_en", "ml"],
    filtros: [{ col: "registrado_en", op: "gte", val: ini }, { col: "registrado_en", op: "lt", val: fin }],
    limite: 3000,
  });
  const sesiones = await l.leer("ejercicio_sesiones", {
    select: ["tipo", "titulo", "dia", "inicio", "fin", "minutos", "box"],
    filtros: [{ col: "dia", op: "gte", val: fechaIso(desde) }, { col: "dia", op: "lte", val: fechaIso(hasta) }],
    orden: { col: "dia" },
    limite: 500,
  });
  const dias = [];
  for (let d = desde; d <= hasta; d = sumarDias(d, 1)) {
    const k = d.getTime();
    const cs = comidas.filter((c) => diaLimaDe(String(c.comido_en)).getTime() === k);
    const suma = (campo: string) => Math.round(cs.reduce((s, c) => s + n2(c[campo]), 0) * 10) / 10;
    const ss = sesiones.filter((s) => diaDe(s.dia)?.getTime() === k);
    dias.push({
      fecha: fechaIso(d),
      kcal: Math.round(cs.reduce((s, c) => s + n2(c.kcal), 0)),
      proteina_g: suma("proteina"),
      carbos_g: suma("carbos"),
      grasa_g: suma("grasa"),
      comidas: cs.slice(0, 40).map((c) => ({ comida: typeof c.comida === "string" ? c.comida : null, nombre: limpio(c.nombre, 80), kcal: Math.round(n2(c.kcal)) })),
      agua_ml: agua.filter((a) => diaLimaDe(String(a.registrado_en)).getTime() === k).reduce((s, a) => s + n2(a.ml), 0),
      entrenos: ss.map((s) => ({ titulo: limpio(s.titulo, 80), tipo: typeof s.tipo === "string" ? s.tipo : null, minutos: minutosSesion(s) })),
    });
  }
  return { desde: fechaIso(desde), hasta: fechaIso(hasta), dias };
}

/** Como `Sesion.duracionMin` de la app. */
function minutosSesion(s: Fila): number | null {
  if (typeof s.minutos === "number") return s.minutos;
  if (typeof s.inicio === "string" && typeof s.fin === "string") {
    return Math.floor((new Date(s.fin).getTime() - new Date(s.inicio).getTime()) / 60000);
  }
  if (s.box && typeof s.box === "object") {
    const b = s.box as Record<string, unknown>;
    const rounds = n2(b.rounds), seg = b.round_seg === undefined ? 180 : n2(b.round_seg);
    const desc = b.descanso_seg === undefined ? 60 : n2(b.descanso_seg);
    return Math.round((rounds * seg + Math.min(99, Math.max(0, rounds - 1)) * desc) / 60);
  }
  return null;
}

async function metasYProyectos(l: Lector, ahora: Date) {
  const hoy = soloDia(paredDe(ahora));
  const metas = await l.leer("metas", {
    select: ["id", "titulo", "tipo", "estado", "siguiente_paso", "inicio", "fecha_limite", "objetivo", "unidad",
      "veces_semana", "dias_semana", "orden"],
    filtros: [{ col: "estado", op: "neq", val: "archivada" }],
    orden: { col: "orden" },
    limite: 300,
  });
  const ids = metas.map((m) => String(m.id));
  const avances = ids.length
    ? await l.leer("metas_avances", { select: ["meta_id", "fecha", "cantidad"], filtros: [{ col: "meta_id", op: "en", val: ids }], limite: 5000 })
    : [];
  const pasos = ids.length
    ? await l.leer("metas_pasos", { select: ["meta_id", "titulo", "hecho", "orden"], filtros: [{ col: "meta_id", op: "en", val: ids }], limite: 3000 })
    : [];
  const salidaMetas = metas.map((m) => {
    const ps = pasos.filter((p) => String(p.meta_id) === String(m.id)).sort((a, b) => n2(a.orden) - n2(b.orden));
    const r = ritmoMeta(m, avances.filter((a) => String(a.meta_id) === String(m.id)), ps, hoy);
    const propio = limpio(m.siguiente_paso, 160);
    const pendiente = ps.find((p) => p.hecho !== true);
    return {
      titulo: limpio(m.titulo),
      tipo: m.tipo,
      estado: r.estado,
      progreso_pct: Math.round(r.progreso * 100),
      ritmo: r.linea,
      siguiente_paso: propio || (r.estado !== "cumplida" && r.estado !== "en_pausa" && pendiente ? limpio(pendiente.titulo, 160) : null),
      fecha_limite: typeof m.fecha_limite === "string" ? m.fecha_limite : null,
    };
  }).sort((a, b) => PRIORIDAD_ESTADO.indexOf(a.estado) - PRIORIDAD_ESTADO.indexOf(b.estado) || a.progreso_pct - b.progreso_pct);

  const proyectos = await l.leer("proyectos", {
    select: ["id", "nombre", "estado", "linea_meta", "tarea_siguiente_id", "ultima_actividad_en", "fecha_meta"],
    filtros: [{ col: "estado", op: "en", val: ["activo", "aparcado"] }],
    limite: 100,
  });
  const pids = proyectos.map((p) => String(p.id));
  const nodos = pids.length
    ? await l.leer("arbol_nodos", { select: ["id", "proyecto_id", "parent_id", "estado", "tamano", "orden"], filtros: [{ col: "proyecto_id", op: "en", val: pids }], limite: 5000 })
    : [];
  const tids = proyectos.map((p) => p.tarea_siguiente_id).filter((x) => typeof x === "string") as string[];
  const siguientes = tids.length && l.prendida("tareas")
    ? await l.leer("tareas", {
      select: ["id", "titulo", "completada", "eliminado_en"],
      filtros: [{ col: "id", op: "en", val: tids }, { col: "eliminado_en", op: "es_nulo" }, { col: "completada", op: "eq", val: false }],
      limite: 100,
    })
    : [];
  const salidaProyectos = proyectos.map((p) => {
    const avance = porcentajeAvance(nodos.filter((n) => String(n.proyecto_id) === String(p.id)));
    const ult = typeof p.ultima_actividad_en === "string" ? new Date(p.ultima_actividad_en) : null;
    const quieto = ult ? Math.floor((ahora.getTime() - ult.getTime()) / 86400000) : null;
    const sig = siguientes.find((t) => String(t.id) === String(p.tarea_siguiente_id));
    return {
      nombre: limpio(p.nombre),
      estado: p.estado === "aparcado" ? "en_pausa" : "activo",
      avance_pct: avance,
      linea_meta: limpio(p.linea_meta, 200) || null,
      fecha_meta: typeof p.fecha_meta === "string" ? p.fecha_meta : null,
      dias_sin_movimiento: quieto,
      siguiente_tarea: sig ? limpio(sig.titulo) : null,
    };
  });
  return {
    metas: salidaMetas,
    proyectos: salidaProyectos,
    nota: "Las metas de Plata, Nutrición, Ejercicio y Sueño se ven en sus áreas; aquí van las metas generales y los proyectos.",
  };
}

/** Las herramientas que se pueden usar con estas áreas. */
export function herramientasPrendidas(l: Lector): Herramienta[] {
  return HERRAMIENTAS.filter((h) => h.area === null || l.prendida(h.area));
}

export { AreaApagada };
