// Lógica pura de `plata-captura` (sin red ni base), para poder probarla.

/** Un correo tal como lo manda el Apps Script. */
export interface CorreoEntrante {
  id: string;
  de: string;
  asunto: string;
  texto: string;
  fecha?: string;
}

/** Fila para `fin_capturas`. El parseo lo hace el trigger en SQL (0081). */
export interface FilaCaptura {
  via: "correo";
  origen_id: string;
  remitente: string;
  asunto: string;
  texto: string;
  recibido_en: string;
}

export const MAX_CORREOS = 300;
export const MAX_TEXTO = 8000;

/** Compara dos textos sin filtrar por tiempo cuánto coinciden. */
export function igualSeguro(a: string, b: string): boolean {
  const ea = new TextEncoder().encode(a);
  const eb = new TextEncoder().encode(b);
  let dif = ea.length ^ eb.length;
  const n = Math.max(ea.length, eb.length);
  for (let i = 0; i < n; i++) dif |= (ea[i] ?? 0) ^ (eb[i] ?? 0);
  return dif === 0;
}

function texto(v: unknown, max: number): string {
  return typeof v === "string" ? v.slice(0, max) : "";
}

/** Valida y normaliza el lote. Descarta lo que no trae id. */
export function filasDesde(body: unknown, ahora = new Date()): FilaCaptura[] {
  const lista = (body as { correos?: unknown })?.correos;
  if (!Array.isArray(lista)) return [];
  const vistos = new Set<string>();
  const filas: FilaCaptura[] = [];
  for (const c of lista.slice(0, MAX_CORREOS)) {
    const id = texto((c as CorreoEntrante)?.id, 200).trim();
    if (!id || vistos.has(id)) continue;
    vistos.add(id);
    const f = new Date(texto((c as CorreoEntrante).fecha, 40));
    filas.push({
      via: "correo",
      origen_id: id,
      remitente: texto((c as CorreoEntrante).de, 300),
      asunto: texto((c as CorreoEntrante).asunto, 300),
      texto: texto((c as CorreoEntrante).texto, MAX_TEXTO),
      recibido_en: (isNaN(f.getTime()) ? ahora : f).toISOString(),
    });
  }
  return filas;
}
