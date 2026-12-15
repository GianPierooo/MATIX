// Edge Function `plata-captura` (captura automática de Plata, vía correo).
//
// El Apps Script del Gmail del dueño (tools/apps-script/) la llama cada 5 min
// con los correos de los bancos:
//   POST {correos: [{id, de, asunto, texto, fecha}], importacion?: bool}
//   header x-plata-secreto: <secreto>
// Inserta cada correo en `fin_capturas`; el trigger SQL (0081) los parsea,
// deduplica y categoriza. Un correo ya visto (mismo id) se ignora.
// Responde {recibidos, nuevos, estados: {por_revisar: n, ...}}.
//
// Seguridad: --no-verify-jwt (Apps Script no tiene JWT); se exige el secreto
// PLATA_CAPTURA_SECRETO (variable de Supabase, nunca en el repo). Escribe con
// la service_role. Nunca loguea el contenido de los correos: solo conteos.

import { createClient } from "jsr:@supabase/supabase-js@2";
import { filasDesde, igualSeguro } from "./logica.ts";

const SECRETO = Deno.env.get("PLATA_CAPTURA_SECRETO") ?? "";

function json(cuerpo: unknown, status = 200): Response {
  return new Response(JSON.stringify(cuerpo), {
    status,
    headers: { "Content-Type": "application/json" },
  });
}

Deno.serve(async (req) => {
  if (req.method !== "POST") return json({ error: "usa POST" }, 405);
  if (!SECRETO) return json({ error: "falta configurar el secreto" }, 503);
  if (!igualSeguro(req.headers.get("x-plata-secreto") ?? "", SECRETO)) {
    return json({ error: "no autorizado" }, 401);
  }
  try {
    const body = await req.json().catch(() => ({}));
    const filas = filasDesde(body);
    const db = createClient(
      Deno.env.get("SUPABASE_URL")!,
      Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!,
      { auth: { persistSession: false } },
    );
    const estados: Record<string, number> = {};
    let nuevos = 0;
    if (filas.length) {
      const { data, error } = await db
        .from("fin_capturas")
        .upsert(filas, { onConflict: "via,origen_id", ignoreDuplicates: true })
        .select("estado");
      if (error) throw new Error(`insert: ${error.code ?? "?"}`);
      for (const f of data ?? []) {
        nuevos++;
        estados[f.estado] = (estados[f.estado] ?? 0) + 1;
      }
    }
    const ahora = new Date().toISOString();
    const latido: Record<string, string> = { ultimo_latido_correo: ahora };
    if ((body as { importacion?: boolean }).importacion) {
      latido.ultimo_import_correo = ahora;
    }
    await db.from("fin_captura_config").update(latido).eq("id", true);
    console.log(`plata-captura: ${filas.length} recibidos, ${nuevos} nuevos`);
    return json({ recibidos: filas.length, nuevos, estados });
  } catch (e) {
    console.error(`plata-captura: ${(e as Error).message}`);
    return json({ error: "no pude guardar" }, 500);
  }
});
