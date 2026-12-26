// Acceso a la base del conector: SOLO lectura, con tablas y columnas
// elegidas a mano. No hay SQL libre ni filtros que vengan de afuera: los
// valores de los filtros los arma el propio conector (fechas ya validadas).
//
// Cada tabla pertenece a un ÁREA. Si el área está apagada, la lectura se
// niega aquí mismo (además de no listarse la herramienta): apagado de verdad
// en el servidor.

export type Area =
  | "agenda" | "tareas" | "plata" | "deudas" | "sueno" | "cuerpo" | "metas" | "apuntes";

export const AREAS: Area[] = ["agenda", "tareas", "plata", "deudas", "sueno", "cuerpo", "metas", "apuntes"];

/** Prendidas si no se dice nada: lo sensible (plata, deudas, apuntes) va
 *  apagado por defecto. */
export const AREAS_POR_DEFECTO: Area[] = ["agenda", "tareas", "sueno", "cuerpo", "metas"];

type Tabla = { area: Area; columnas: string[] };

/** Lo único que el conector puede leer. Fuera quedan, entre otras:
 *  device_tokens, fin_captura_* (textos crudos de avisos y correos),
 *  google tokens, configuraciones y la nota interna de los proyectos. */
export const ESQUEMA: Record<string, Tabla> = {
  eventos: {
    area: "agenda",
    columnas: ["titulo", "inicia_en", "termina_en", "todo_el_dia", "ubicacion", "eliminado_en",
      "recurrencia_freq", "recurrencia_dias_semana", "recurrencia_intervalo", "recurrencia_fin_tipo",
      "recurrencia_hasta", "recurrencia_conteo", "recurrencia_excepciones"],
  },
  tareas: {
    area: "tareas",
    columnas: ["id", "titulo", "vence_en", "prioridad", "completada", "completada_en", "eliminado_en",
      "archivada_en", "proyecto_id"],
  },
  movimientos: {
    area: "plata",
    columnas: ["tipo", "monto", "categoria", "categoria_id", "fecha", "nota"],
  },
  fin_categorias: { area: "plata", columnas: ["id", "nombre", "tipo", "padre_id"] },
  fin_programados: {
    area: "deudas",
    columnas: ["nombre", "tipo", "monto", "frecuencia", "cada", "proxima_fecha", "dia_ancla", "hasta", "activo"],
  },
  fin_deudas: {
    area: "deudas",
    columnas: ["id", "persona", "direccion", "monto", "fecha", "vence", "cerrada"],
  },
  fin_deuda_abonos: { area: "deudas", columnas: ["deuda_id", "monto", "fecha"] },
  sueno_registros: {
    area: "sueno",
    columnas: ["noche", "acostado", "despertado", "dormido_en", "dormido_confirmado"],
  },
  sueno_horario: { area: "sueno", columnas: ["dia_semana", "dormir", "despertar"] },
  nutri_registros: {
    area: "cuerpo",
    columnas: ["comido_en", "comida", "nombre", "kcal", "proteina", "carbos", "grasa"],
  },
  nutri_agua: { area: "cuerpo", columnas: ["registrado_en", "ml"] },
  ejercicio_sesiones: { area: "cuerpo", columnas: ["tipo", "titulo", "dia", "inicio", "fin", "minutos", "box"] },
  metas: {
    area: "metas",
    columnas: ["id", "titulo", "tipo", "estado", "siguiente_paso", "inicio", "fecha_limite", "objetivo",
      "unidad", "veces_semana", "dias_semana", "orden"],
  },
  metas_avances: { area: "metas", columnas: ["meta_id", "fecha", "cantidad"] },
  metas_pasos: { area: "metas", columnas: ["meta_id", "titulo", "hecho", "orden"] },
  proyectos: {
    area: "metas",
    columnas: ["id", "nombre", "estado", "linea_meta", "tarea_siguiente_id", "ultima_actividad_en", "fecha_meta"],
  },
  arbol_nodos: { area: "metas", columnas: ["id", "proyecto_id", "parent_id", "estado", "tamano", "orden"] },
  apuntes: {
    area: "apuntes",
    columnas: ["titulo", "contenido", "etiquetas", "actualizado_en", "archivado_en", "eliminado_en"],
  },
};

export type Filtro =
  | { col: string; op: "eq" | "neq" | "gte" | "lte" | "lt" | "gt"; val: string | number | boolean }
  | { col: string; op: "es_nulo" | "no_nulo" }
  | { col: string; op: "en"; val: string[] };

export type Consulta = {
  select: string[];
  filtros?: Filtro[];
  orden?: { col: string; desc?: boolean };
  limite: number;
};

export type Fila = Record<string, unknown>;

/** El que de verdad trae filas (PostgREST en producción, memoria en tests). */
export interface Fuente {
  traer(tabla: string, c: Consulta): Promise<Fila[]>;
}

/** Tope duro de filas por consulta, pase lo que pase. */
export const MAX_FILAS = 5000;

export class AreaApagada extends Error {
  area: Area;
  constructor(area: Area) {
    super(`area apagada: ${area}`);
    this.area = area;
  }
}

/** Lector con las reglas: tabla conocida, columnas permitidas, área
 *  prendida y tope de filas. Lanza si algo no calza (error del conector). */
export class Lector {
  private fuente: Fuente;
  private prendidas: Set<Area>;

  constructor(fuente: Fuente, prendidas: Iterable<Area>) {
    this.fuente = fuente;
    this.prendidas = new Set(prendidas);
  }

  prendida(a: Area): boolean {
    return this.prendidas.has(a);
  }

  async leer(tabla: string, c: Consulta): Promise<Fila[]> {
    const t = ESQUEMA[tabla];
    if (!t) throw new Error(`tabla no permitida: ${tabla}`);
    if (!this.prendidas.has(t.area)) throw new AreaApagada(t.area);
    const usadas = [...c.select, ...(c.filtros ?? []).map((f) => f.col), ...(c.orden ? [c.orden.col] : [])];
    for (const col of usadas) {
      if (!t.columnas.includes(col)) throw new Error(`columna no permitida: ${tabla}.${col}`);
    }
    const limite = Math.max(1, Math.min(MAX_FILAS, Math.trunc(c.limite)));
    return await this.fuente.traer(tabla, { ...c, limite });
  }
}

/** Valor dentro de una lista `in.(...)`: siempre citado, para que una coma o
 *  un paréntesis no corten la lista (igual que supabase-js con los reservados). */
function valorLista(v: string): string {
  return `"${v.replace(/\\/g, "\\\\").replace(/"/g, '\\"')}"`;
}

/** Parámetros de PostgREST de una consulta ya validada. */
export function urlConsulta(base: string, tabla: string, c: Consulta): string {
  const p = new URLSearchParams();
  p.set("select", c.select.join(","));
  // Como supabase-js: en un filtro simple el valor llega tal cual hasta el
  // final del parámetro (va codificado en la URL, así que no puede abrir otro
  // filtro). Los valores los arma el conector, nunca vienen de afuera.
  for (const f of c.filtros ?? []) {
    switch (f.op) {
      case "es_nulo": p.append(f.col, "is.null"); break;
      case "no_nulo": p.append(f.col, "not.is.null"); break;
      case "en": p.append(f.col, `in.(${f.val.map(valorLista).join(",")})`); break;
      default: p.append(f.col, `${f.op}.${String(f.val)}`);
    }
  }
  if (c.orden) p.set("order", `${c.orden.col}.${c.orden.desc ? "desc" : "asc"}`);
  p.set("limit", String(c.limite));
  return `${base.replace(/\/$/, "")}/rest/v1/${tabla}?${p.toString()}`;
}

/** Fuente real: GET a PostgREST (nunca POST, PATCH ni DELETE). */
export class FuentePostgrest implements Fuente {
  private base: string;
  private clave: string;
  private fetchFn: typeof fetch;

  constructor(base: string, clave: string, fetchFn: typeof fetch = fetch) {
    this.base = base;
    this.clave = clave;
    this.fetchFn = fetchFn;
  }

  async traer(tabla: string, c: Consulta): Promise<Fila[]> {
    const r = await this.fetchFn(urlConsulta(this.base, tabla, c), {
      method: "GET",
      headers: { apikey: this.clave, Authorization: `Bearer ${this.clave}`, Accept: "application/json" },
      signal: AbortSignal.timeout(8000),
    });
    if (!r.ok) {
      await r.body?.cancel();
      throw new Error(`lectura fallida (${r.status})`);
    }
    const j = await r.json();
    return Array.isArray(j) ? j as Fila[] : [];
  }
}
