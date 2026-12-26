// Edge Function `recordatorios` (Plan sin servidor, Fase 0.4).
//
// Port de cerebro/app/matix/recordatorios.py. pg_cron la llama cada minuto
// (migración 0056_cron_recordatorios.sql) y en cada tick:
//   1. recordatorios de tareas y eventos (`recordar_en`), con ventana de
//      recuperación de 10 min y dedup en `recordatorios_enviados`. Es el
//      RESPALDO del aviso local del teléfono (otro teléfono, app sin abrir,
//      alarmas que el sistema mata): puede llegar junto al local;
//   2. rituales: briefing, cierre (con el set del día) y repaso semanal, con
//      catch-up de 2 h y dedup en `rituales_enviados`;
//   3. nudges de tareas con plazo según la curva de intensidad, respetando
//      silencio y disponibilidad (`config_nudges`), dedup en `nudges_enviados`.
// Con body {"prueba": true} manda un push de prueba a todos los tokens (botón
// de Ajustes) y devuelve {enviados, fallidos, detalle}.
//
// Acceso a la base con la service_role (variable automática de Supabase), así
// que puede escribir las bitácoras cerradas a la app. Nunca loguea datos
// personales: solo conteos y tipos de error.

import { createClient, SupabaseClient } from "jsr:@supabase/supabase-js@2";
import { enviarPush, FcmNoConfigurado, TokenInvalido } from "./fcm.ts";
import {
  claveRecordatorio,
  contarSet,
  enLima,
  fechaDedup,
  Fila,
  instanteLima,
  isoZ,
  LOOKBACK_MS,
  momentoMinuto,
  nudgesDue,
  parse,
  pendientesDeHoy,
  permitidoAhora,
  Push,
  resumenCierre,
  ritualesDue,
  seleccionar,
  TEXTO_REPASO,
  textoBriefing,
} from "./logica.ts";

type Db = SupabaseClient;

function db(): Db {
  return createClient(
    Deno.env.get("SUPABASE_URL")!,
    Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!,
    { auth: { persistSession: false } },
  );
}

async function filas(q: PromiseLike<{ data: unknown; error: unknown }>): Promise<Fila[]> {
  const { data, error } = await q;
  if (error) throw new Error(`consulta falló: ${(error as { code?: string }).code ?? "?"}`);
  return (data ?? []) as Fila[];
}

/** Manda un push a todos los tokens. Borra los inválidos. true si llegó a
 *  alguno. Lanza FcmNoConfigurado si falta el service account. */
async function aTodos(base: Db, tokens: string[], p: Push): Promise<boolean> {
  let alguno = false;
  for (const tok of [...tokens]) {
    try {
      await enviarPush(tok, p.titulo, p.cuerpo, { payload: p.payload });
      alguno = true;
    } catch (e) {
      if (e instanceof TokenInvalido) {
        await base.from("device_tokens").delete().eq("token", tok);
        tokens.splice(tokens.indexOf(tok), 1);
      } else if (e instanceof FcmNoConfigurado) {
        throw e;
      } else {
        console.error("push falló:", (e as Error).message);
      }
    }
  }
  return alguno;
}

async function tokens(base: Db): Promise<string[]> {
  return (await filas(base.from("device_tokens").select("token").limit(100)))
    .map((t) => String(t.token));
}

async function tickRecordatorios(base: Db, ahora: Date, toks: string[]) {
  const desde = isoZ(new Date(ahora.getTime() - LOOKBACK_MS));
  const [tareas, eventos, env] = await Promise.all([
    filas(base.from("tareas").select("id,titulo,recordar_en,completada,eliminado_en,archivada_en")
      .gte("recordar_en", desde).eq("completada", false).is("eliminado_en", null).is("archivada_en", null).limit(500)),
    filas(base.from("eventos").select("id,titulo,recordar_en,inicia_en,ubicacion,eliminado_en")
      .gte("recordar_en", desde).is("eliminado_en", null).limit(500)),
    filas(base.from("recordatorios_enviados").select("tipo,entidad_id,recordar_en")
      .gte("recordar_en", desde).limit(1000)),
  ]);
  const enviados = new Set<string>();
  for (const r of env) {
    const d = parse(r.recordar_en);
    if (d) enviados.add(claveRecordatorio(String(r.tipo), String(r.entidad_id), d));
  }
  const pendientes = seleccionar(tareas, eventos, enviados, ahora);
  if (!pendientes.length || !toks.length) {
    return { pendientes: pendientes.length, enviados: 0 };
  }
  let ok = 0;
  for (const rec of pendientes) {
    if (!(await aTodos(base, toks, rec))) continue;
    const { error } = await base.from("recordatorios_enviados").insert({
      tipo: rec.tipo,
      entidad_id: rec.entidadId,
      recordar_en: isoZ(rec.recordarEn),
    });
    if (!error) ok++; // un conflicto del unique = ya marcado (carrera)
  }
  return { pendientes: pendientes.length, enviados: ok };
}

async function contenidoRitual(base: Db, ritual: string, ahora: Date): Promise<[string, string]> {
  const hoy = enLima(ahora).fecha;
  if (ritual === "repaso") return TEXTO_REPASO;
  // Lo de hoy en Lima (ventana amplia y filtro exacto en logica.ts).
  const desde = isoZ(instanteLima(hoy, 0, 0));
  const hasta = isoZ(new Date(instanteLima(hoy, 0, 0).getTime() + 86_400_000));
  const tareasHoy = () =>
    filas(base.from("tareas").select("titulo,vence_en").gte("vence_en", desde)
      .lt("vence_en", hasta).eq("completada", false).is("eliminado_en", null).is("archivada_en", null).limit(500));
  if (ritual === "cierre") {
    const [items, tareas] = await Promise.all([
      filas(base.from("set_diario_items").select("estado").eq("fecha", hoy)),
      tareasHoy(),
    ]);
    const [hechos, total] = contarSet(items);
    const [titulo, cuerpo] = resumenCierre(hechos, total);
    // Lo de hoy sin hora que se creó tarde no queda mudo: lo nombra el cierre.
    const quedan = pendientesDeHoy(tareas, ahora);
    return [titulo, quedan ? `${quedan} ${cuerpo}` : cuerpo];
  }
  // briefing: con nombres, igual que el resumen local de la app.
  const [eventos, tareas] = await Promise.all([
    filas(base.from("eventos").select("titulo,inicia_en,termina_en,todo_el_dia,external_id")
      .gte("inicia_en", desde).lt("inicia_en", hasta).is("eliminado_en", null).limit(500)),
    tareasHoy(),
  ]);
  return textoBriefing(tareas, eventos, ahora);
}

async function tickRituales(base: Db, ahora: Date, toks: string[]) {
  const configs = await filas(base.from("config_rituales").select("*").limit(10));
  if (!configs.length) return { rituales: 0 };
  const local = enLima(ahora);
  const porRitual = new Map(configs.map((c) => [String(c.ritual), c]));
  const desde = enLima(new Date(ahora.getTime() - 8 * 86_400_000)).fecha;
  const env = await filas(base.from("rituales_enviados").select("ritual,fecha")
    .gte("fecha", desde).limit(50));
  const enviados = new Set(
    env.filter((r) => {
      const c = porRitual.get(String(r.ritual));
      return c !== undefined && String(r.fecha) === fechaDedup(c, local);
    }).map((r) => String(r.ritual)),
  );
  const due = ritualesDue(configs, enviados, ahora);
  if (!due.length || !toks.length) return { rituales: 0, due: due.length };
  let ok = 0;
  for (const ritual of due) {
    const [titulo, cuerpo] = await contenidoRitual(base, ritual, ahora);
    if (!(await aTodos(base, toks, { titulo, cuerpo, payload: ritual }))) continue;
    const { error } = await base.from("rituales_enviados").insert({
      ritual,
      fecha: fechaDedup(porRitual.get(ritual)!, local),
    });
    if (!error) ok++;
  }
  return { rituales: ok };
}

async function tickNudges(base: Db, ahora: Date, toks: string[]) {
  const cfgs = await filas(base.from("config_nudges").select("*").limit(1));
  const cfg = cfgs[0];
  if (!cfg || !cfg.activo) return { nudges: 0, off: true };
  if (!permitidoAhora(enLima(ahora), cfg)) return { nudges: 0, fuera_de_ventana: true };
  const tareas = await filas(base.from("tareas").select("id,titulo,vence_en")
    .not("vence_en", "is", null).eq("completada", false).is("eliminado_en", null).is("archivada_en", null)
    .eq("nudges_silenciada", false).limit(500));
  if (!tareas.length || !toks.length) return { nudges: 0 };
  const desde = isoZ(new Date(ahora.getTime() - 48 * 3600_000));
  const env = await filas(base.from("nudges_enviados").select("tarea_id,momento")
    .gte("momento", desde).limit(2000));
  const momento = momentoMinuto(ahora);
  let ok = 0;
  for (const n of nudgesDue(tareas, env, ahora, Boolean(cfg.modo_prueba))) {
    if (!(await aTodos(base, toks, n))) continue;
    const { error } = await base.from("nudges_enviados").insert({ tarea_id: n.tareaId, momento });
    if (!error) ok++;
  }
  return { nudges: ok };
}

/** Corre un paso aislado: si falla, se registra el tipo de error y sigue. */
async function paso<T>(nombre: string, f: () => Promise<T>): Promise<T | { error: string }> {
  try {
    return await f();
  } catch (e) {
    if (e instanceof FcmNoConfigurado) throw e;
    console.error(`paso ${nombre} falló: ${(e as Error).message}`);
    return { error: (e as Error).message };
  }
}

/**
 * Push de prueba, como mucho uno por minuto. La función se llama con la anon
 * key (que va dentro de la app), así que sin este tope cualquiera con la llave
 * podría llenar el teléfono de avisos. La marca va en `pruebas_push`, cerrada.
 */
async function prueba(base: Db) {
  const haceUnMinuto = new Date(Date.now() - 60_000).toISOString();
  const { data: recientes } = await base.from("pruebas_push").select("id").gte("en", haceUnMinuto).limit(1);
  if (recientes?.length) return { enviados: 0, fallidos: 0, detalle: ["espera_un_minuto"] };
  await base.from("pruebas_push").insert({});
  const toks = await tokens(base);
  let enviados = 0;
  let fallidos = 0;
  const detalle: string[] = [];
  for (const tok of toks) {
    try {
      await enviarPush(tok, "Prueba de Matix", "Si ves esto, los recordatorios por push funcionan.", {
        payload: "prueba",
      });
      enviados++;
      detalle.push(`ok:${tok.slice(0, 6)}`);
    } catch (e) {
      if (e instanceof FcmNoConfigurado) throw e;
      fallidos++;
      detalle.push(`error:${tok.slice(0, 6)}`);
      if (e instanceof TokenInvalido) await base.from("device_tokens").delete().eq("token", tok);
    }
  }
  return { enviados, fallidos, detalle };
}

Deno.serve(async (req) => {
  const json = (b: unknown, status = 200) =>
    new Response(JSON.stringify(b), { status, headers: { "Content-Type": "application/json" } });
  try {
    const base = db();
    let body: Record<string, unknown> = {};
    try {
      body = await req.json();
    } catch { /* sin body = tick normal */ }
    if (body.prueba === true) return json(await prueba(base));

    const ahora = new Date();
    const toks = await tokens(base);
    const resultado = {
      tokens: toks.length,
      // Respaldo del aviso local: si la app no sincronizó en ese teléfono o
      // el sistema mató la alarma, este push igual llega (ver ESTADO).
      recordatorios: await paso("recordatorios", () => tickRecordatorios(base, ahora, toks)),
      rituales: await paso("rituales", () => tickRituales(base, ahora, toks)),
      nudges: await paso("nudges", () => tickNudges(base, ahora, toks)),
    };
    return json(resultado);
  } catch (e) {
    if (e instanceof FcmNoConfigurado) return json({ error: "fcm_no_config" }, 503);
    console.error("tick falló:", (e as Error).message);
    return json({ error: "interno" }, 500);
  }
});
