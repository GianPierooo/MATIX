// Edge Function `google-calendar` (Plan sin servidor, Fase 2 · CALENDARIO).
//
// Reemplaza /api/v1/google/* del cerebro. Rutas:
//   POST {accion: "estado"}       → {configurado, conectado, email, tiene_escritura, ...}
//   POST {accion: "url"}          → {url} para autorizar en el navegador
//   GET  /google-calendar/callback → Google vuelve aquí; guarda tokens y sincroniza
//   POST {accion: "sincronizar"}  → sync en los dos sentidos (botón de la app)
//   POST {accion: "subir"}        → empuje inmediato hub → Google tras un cambio
//   POST {accion: "desconectar"}  → revoca y borra los tokens
//
// Los tokens viven en `oauth_google` (cerrada a la app: solo esta función, con
// la service_role, los lee). Secretos: GOOGLE_CLIENT_ID y GOOGLE_CLIENT_SECRET.
// Se despliega con --no-verify-jwt porque Google llama al callback sin JWT; las
// demás rutas exigen la anon key de la app. Nunca loguea datos personales.

import { createClient, SupabaseClient } from "jsr:@supabase/supabase-js@2";
import {
  cambiosDeRegla,
  COLUMNAS_REGLA,
  cuerpoGoogle,
  borrarPorTandas,
  clasificarRemotos,
  decisionSubida,
  esLimiteGoogle,
  estadoValido,
  Fila,
  planBorrado,
  ResultadoBorrado,
  todasLasPaginas,
  firmarEstado,
  googleGana,
  hubGana,
  refreshPideReconectar,
  reglaDesdeGoogle,
  SCOPES,
  tieneEscritura,
  VENTANA_ADELANTE_MS,
  VENTANA_ATRAS_MS,
} from "./logica.ts";

type Db = SupabaseClient;

const CLIENT_ID = Deno.env.get("GOOGLE_CLIENT_ID") ?? "";
const CLIENT_SECRET = Deno.env.get("GOOGLE_CLIENT_SECRET") ?? "";
const SUPABASE_URL = Deno.env.get("SUPABASE_URL")!;
// Claves públicas que la app puede mandar: la que el runtime expone como
// SUPABASE_ANON_KEY (en este proyecto es la "publishable") y, por si el build
// trae la anon antigua (JWT), las que se listen en el secret MATIX_ANON_KEYS
// separadas por comas. Son claves públicas: van dentro de la app.
const CLAVES_APP = [
  Deno.env.get("SUPABASE_ANON_KEY") ?? "",
  ...(Deno.env.get("MATIX_ANON_KEYS") ?? "").split(","),
].map((k) => k.trim()).filter((k) => k.length > 0);
const REDIRECT = `${SUPABASE_URL}/functions/v1/google-calendar/callback`;
const API = "https://www.googleapis.com/calendar/v3/calendars/primary/events";

class Reconectar extends Error {}

function db(): Db {
  return createClient(SUPABASE_URL, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!, {
    auth: { persistSession: false },
  });
}

function json(b: unknown, status = 200): Response {
  return new Response(JSON.stringify(b), {
    status,
    headers: { "Content-Type": "application/json" },
  });
}

function texto(t: string, status = 200): Response {
  return new Response(t, { status, headers: { "Content-Type": "text/plain; charset=utf-8" } });
}

async function filas(q: PromiseLike<{ data: unknown; error: unknown }>): Promise<Fila[]> {
  const { data, error } = await q;
  if (error) throw new Error(`consulta falló: ${(error as { code?: string }).code ?? "?"}`);
  return (data ?? []) as Fila[];
}

// ─── Tokens ──────────────────────────────────────────────────────────────

async function cuenta(base: Db): Promise<Fila | null> {
  const r = await filas(base.from("oauth_google").select("*").order("conectado_en", { ascending: false }).limit(1));
  return r[0] ?? null;
}

async function tokenVigente(base: Db, c: Fila): Promise<string> {
  const expira = Date.parse(String(c.token_expiry ?? ""));
  if (!isNaN(expira) && expira - Date.now() > 60_000) return String(c.access_token);
  const resp = await fetch("https://oauth2.googleapis.com/token", {
    method: "POST",
    headers: { "Content-Type": "application/x-www-form-urlencoded" },
    body: new URLSearchParams({
      client_id: CLIENT_ID,
      client_secret: CLIENT_SECRET,
      refresh_token: String(c.refresh_token ?? ""),
      grant_type: "refresh_token",
    }),
  });
  if (!resp.ok) {
    // invalid_grant (400/401) = revocado o vencido: hay que volver a conectar.
    // Un 5xx o 429 es pasajero: no se le pide a Gian reconectar por eso.
    if (refreshPideReconectar(resp.status)) throw new Reconectar(`refresh ${resp.status}`);
    throw new Error(`refresh ${resp.status}`);
  }
  const t = await resp.json();
  await base.from("oauth_google").update({
    access_token: t.access_token,
    token_expiry: new Date(Date.now() + Number(t.expires_in ?? 3600) * 1000).toISOString(),
  }).eq("email", c.email);
  return String(t.access_token);
}

async function google(token: string, url: string, init: RequestInit = {}): Promise<Response> {
  return await fetch(url, {
    ...init,
    headers: { Authorization: `Bearer ${token}`, "Content-Type": "application/json", ...(init.headers ?? {}) },
  });
}

// ─── Sync ────────────────────────────────────────────────────────────────

interface Resumen {
  email: string;
  creados: number;
  actualizados: number;
  mandados_a_papelera: number;
  total_remoto: number;
  empujados_a_google: number;
  /** Borrados en Matix que NO se mandaron a Google por ser masivos (falta
   *  que Gian lo confirme con `confirmar_borrado`). */
  retenidos_en_papelera?: number;
  /** Confirmados pero aún sin borrar en Google: van en la próxima llamada. */
  pendientes_borrado_google?: number;
}

/** Lee todas las filas de [consulta] por páginas (Supabase da 1000 como
 *  mucho por consulta). La consulta se arma de nuevo en cada página. */
async function todas(consulta: () => { range: (a: number, b: number) => PromiseLike<{ data: unknown; error: unknown }> }): Promise<Fila[]> {
  return await todasLasPaginas((a, b) => filas(consulta().range(a, b)));
}

/** DELETE en Google, con lo que se hace en el hub si salió bien. */
async function borrarEnGoogle(
  token: string, externalId: unknown, alBorrar: () => PromiseLike<unknown>,
): Promise<ResultadoBorrado> {
  const r = await google(token, `${API}/${encodeURIComponent(String(externalId))}`, { method: "DELETE" });
  if (r.ok || r.status === 404 || r.status === 410) {
    await alBorrar();
    return "ok";
  }
  const cuerpo = await r.json().catch(() => ({})) as Fila;
  const errores = ((cuerpo.error as Fila | undefined)?.errors ?? []) as Fila[];
  return esLimiteGoogle(r.status, errores[0]?.reason) ? "limite" : "error";
}

// Marca de "esto lo escribió el sync": el trigger de 0075 la cambia por now()
// (mismo reloj que actualizado_en). El valor que se manda da igual.
const SYNC = () => ({ sincronizado_en: new Date().toISOString() });
// Un sync colgado (la función murió a medias) libera el candado tras esto.
const CANDADO_MS = 3 * 60_000;

/** Corre [fn] sobre [items] con [n] a la vez (la función tiene tope de tiempo). */
async function enParalelo<T>(items: T[], n: number, fn: (x: T) => Promise<void>): Promise<void> {
  let i = 0;
  const trabajadores = Array.from({ length: Math.min(n, items.length) }, async () => {
    while (i < items.length) {
      const x = items[i++];
      try {
        await fn(x);
      } catch (e) {
        console.error("sync: un evento falló:", (e as Error).message);
      }
    }
  });
  await Promise.all(trabajadores);
}

function trozos<T>(xs: T[], n: number): T[][] {
  const out: T[][] = [];
  for (let i = 0; i < xs.length; i += n) out.push(xs.slice(i, i + n));
  return out;
}

async function tomarCandado(base: Db, email: string): Promise<boolean> {
  const viejo = new Date(Date.now() - CANDADO_MS).toISOString();
  const { data, error } = await base.from("oauth_google")
    .update({ sincronizando_desde: new Date().toISOString() })
    .eq("email", email)
    .or(`sincronizando_desde.is.null,sincronizando_desde.lt.${viejo}`)
    .select("email");
  if (error) throw new Error(`candado: ${error.code ?? "?"}`);
  return (data ?? []).length > 0;
}

async function sincronizar(base: Db, c: Fila, confirmado = false): Promise<Resumen> {
  const email = String(c.email);
  const res: Resumen = {
    email, creados: 0, actualizados: 0, mandados_a_papelera: 0, total_remoto: 0, empujados_a_google: 0,
  };
  // Otro sync ya está corriendo: no se pisan (evita subir dos veces lo mismo).
  if (!(await tomarCandado(base, email))) return res;
  try {
    await sincronizarConCandado(base, c, res, confirmado);
  } finally {
    await base.from("oauth_google").update({ sincronizando_desde: null }).eq("email", email);
  }
  return res;
}

/** Paso 1 del sync: lo nuevo, lo editado, lo de la papelera y lo borrado
 *  para siempre en Matix se manda a Google. Lo usa el sync completo y el
 *  empuje inmediato (`subir`), siempre con el candado tomado. */
async function subirHubAGoogle(
  base: Db, token: string, email: string, res: Resumen, desde: string, borradosEnHub: Set<string>,
  confirmado = false,
): Promise<void> {
  const urlEvento = (id: unknown) => `${API}/${encodeURIComponent(String(id))}`;
  const desligar = { external_id: null, external_account: null, google_updated_at: null };
  // a) Nuevos: sin external_id (series enteras o eventos desde la ventana).
  const nuevos = await filas(base.from("eventos").select("*")
    .is("external_id", null).is("eliminado_en", null)
    .or(`recurrencia_freq.not.is.null,inicia_en.gte.${desde}`).limit(500));
  await enParalelo(nuevos, 6, async (f) => {
    const r = await google(token, API, { method: "POST", body: JSON.stringify(cuerpoGoogle(f)) });
    if (!r.ok) return;
    const g = await r.json();
    await base.from("eventos").update({
      external_id: g.id, external_account: email, google_updated_at: g.updated, ...SYNC(),
    }).eq("id", f.id);
    res.empujados_a_google++;
  });
  // b) Editados en el hub después de la última escritura del sync.
  const ligados = await todas(() => base.from("eventos")
    .select("*").eq("external_account", email).not("external_id", "is", null)
    .is("eliminado_en", null).order("id"));
  const editados = ligados.filter((f) => hubGana(f.actualizado_en, f.sincronizado_en ?? f.google_updated_at));
  await enParalelo(editados, 6, async (f) => {
    const r = await google(token, urlEvento(f.external_id), {
      method: "PATCH", body: JSON.stringify(cuerpoGoogle(f)),
    });
    const g = r.ok ? await r.json() : null;
    if (g && g.status !== "cancelled") {
      await base.from("eventos").update({ google_updated_at: g.updated, ...SYNC() }).eq("id", f.id);
      res.empujados_a_google++;
    } else if (g || r.status === 404 || r.status === 410) {
      // Ya no existe allá: se desliga y el próximo sync lo vuelve a subir.
      await base.from("eventos").update({ ...desligar, ...SYNC() }).eq("id", f.id);
    }
  });
  // c) En la Papelera del hub y d) borrados para siempre (lápidas): se
  //    borran en Google. Muchos de golpe (limpiar una rutina) se retienen
  //    hasta que Gian lo confirme; confirmados, van por tandas a un ritmo
  //    que Google aguanta y lo que falte sigue en la próxima llamada. Lo que
  //    sigue pendiente no vuelve al hub (ver clasificarRemotos).
  const enPapelera = await todas(() => base.from("eventos").select("id,external_id")
    .eq("external_account", email).not("external_id", "is", null).not("eliminado_en", "is", null)
    .order("id"));
  const tareas: { externalId: unknown; alBorrar: () => PromiseLike<unknown> }[] = [
    ...enPapelera.map((f) => ({
      externalId: f.external_id,
      alBorrar: () => base.from("eventos").update({ ...desligar, ...SYNC() }).eq("id", f.id),
    })),
    ...[...borradosEnHub].map((id) => ({
      externalId: id,
      alBorrar: () => base.from("eventos_google_borrados").delete()
        .eq("external_account", email).eq("external_id", id),
    })),
  ];
  const plan = planBorrado(tareas.length, confirmado);
  if (plan.retener) {
    res.retenidos_en_papelera = tareas.length;
    return;
  }
  const r = await borrarPorTandas(tareas.slice(0, plan.lote),
    (t) => borrarEnGoogle(token, t.externalId, t.alBorrar));
  const faltan = tareas.length - r.borrados;
  if (faltan > 0) res.pendientes_borrado_google = faltan;
}

async function lapidasDe(base: Db, email: string): Promise<Set<string>> {
  const lapidas = await todas(() => base.from("eventos_google_borrados").select("external_id")
    .eq("external_account", email).order("external_id"));
  return new Set(lapidas.map((l) => String(l.external_id)));
}

/** Empuje inmediato: solo hub → Google, sin bajar nada. La app lo llama
 *  apenas se crea, edita o borra un evento. */
async function subir(base: Db, c: Fila, confirmado = false): Promise<Fila> {
  const email = String(c.email);
  const escritura = tieneEscritura(c.scopes);
  const libre = escritura ? await tomarCandado(base, email) : false;
  const decision = decisionSubida({ conectado: true, escritura, candadoLibre: libre });
  if (decision !== "subir") return { estado: decision };
  const res: Resumen = {
    email, creados: 0, actualizados: 0, mandados_a_papelera: 0, total_remoto: 0, empujados_a_google: 0,
  };
  try {
    const token = await tokenVigente(base, c);
    const desde = new Date(Date.now() - VENTANA_ATRAS_MS).toISOString();
    await subirHubAGoogle(base, token, email, res, desde, await lapidasDe(base, email), confirmado);
  } finally {
    await base.from("oauth_google").update({ sincronizando_desde: null }).eq("email", email);
  }
  return {
    estado: "subido",
    empujados_a_google: res.empujados_a_google,
    retenidos_en_papelera: res.retenidos_en_papelera ?? 0,
    pendientes_borrado_google: res.pendientes_borrado_google ?? 0,
  };
}

async function reglasDesdeGoogle(
  base: Db, token: string, c: Fila, delHub: Fila[], desde: string, res: Resumen,
): Promise<void> {
  const series = new Map(delHub
    .filter((f) => f.recurrencia_freq && !f.eliminado_en)
    .map((f) => [String(f.external_id), f]));
  if (!series.size) return;
  // Desde el último sync (con un margen) o, la primera vez, la ventana.
  const ultimo = Date.parse(String(c.ultimo_sync_en ?? ""));
  const updatedMin = isNaN(ultimo) ? desde : new Date(ultimo - 10 * 60_000).toISOString();
  const maestros: Fila[] = [];
  let pagina: string | undefined;
  do {
    const q = new URLSearchParams({
      singleEvents: "false", updatedMin, maxResults: "2500",
      fields: "items(id,status,updated,recurrence),nextPageToken",
      ...(pagina ? { pageToken: pagina } : {}),
    });
    const r = await google(token, `${API}?${q}`);
    if (!r.ok) return; // la regla se reintenta en el próximo sync
    const p = await r.json();
    maestros.push(...((p.items ?? []) as Fila[]));
    pagina = p.nextPageToken;
  } while (pagina);
  for (const m of maestros) {
    const hub = series.get(String(m.id));
    if (!hub || m.status === "cancelled" || !m.recurrence) continue;
    if (m.updated === hub.google_updated_at) continue; // ya es lo que subimos
    if (!googleGana(m.updated, hub.actualizado_en)) continue;
    const regla = reglaDesdeGoogle(m.recurrence);
    const cambios = regla && cambiosDeRegla(hub, regla);
    if (!cambios) continue;
    const { error } = await base.from("eventos")
      .update({ ...cambios, google_updated_at: m.updated, ...SYNC() }).eq("id", hub.id);
    if (!error) res.actualizados++;
  }
}

async function sincronizarConCandado(base: Db, c: Fila, res: Resumen, confirmado: boolean): Promise<void> {
  const email = String(c.email);
  const token = await tokenVigente(base, c);
  const ahora = Date.now();
  const desde = new Date(ahora - VENTANA_ATRAS_MS).toISOString();
  const hasta = new Date(ahora + VENTANA_ADELANTE_MS).toISOString();
  // Lápidas: eventos ligados a Google que se borraron para siempre en el hub.
  const borradosEnHub = await lapidasDe(base, email);

  // 1) hub → Google (solo con permiso de escritura).
  if (tieneEscritura(c.scopes)) {
    await subirHubAGoogle(base, token, email, res, desde, borradosEnHub, confirmado);
  }

  // 2) Google → hub: instancias de la ventana.
  const remotos: Fila[] = [];
  let pagina: string | undefined;
  do {
    const q = new URLSearchParams({
      timeMin: desde, timeMax: hasta, singleEvents: "true", maxResults: "2500",
      ...(pagina ? { pageToken: pagina } : {}),
    });
    const r = await google(token, `${API}?${q}`);
    if (r.status === 401) throw new Reconectar("401");
    if (!r.ok) throw new Error(`Google respondió ${r.status}`);
    const p = await r.json();
    remotos.push(...((p.items ?? []) as Fila[]));
    pagina = p.nextPageToken;
  } while (pagina);
  res.total_remoto = remotos.length;

  // TODAS las ligadas, también las de la Papelera (por páginas: con más de
  // 1000, las últimas no se veían y no se podían actualizar).
  const delHub = await todas(() => base.from("eventos")
    .select(`id,external_id,actualizado_en,eliminado_en,google_updated_at,sincronizado_en,${COLUMNAS_REGLA.join(",")}`)
    .eq("external_account", email).not("external_id", "is", null).order("id"));
  const porExternal = new Map(delHub.map((f) => [String(f.external_id), f]));
  // Series del hub subidas a Google: sus instancias no se importan aparte.
  const seriesHub = new Set(delHub.filter((f) => f.recurrencia_freq).map((f) => String(f.external_id)));

  const clasif = clasificarRemotos(remotos, porExternal, borradosEnHub, seriesHub, email);
  const vistos = clasif.vistos;
  const aInsertar = clasif.aInsertar.map((f) => ({ ...f, ...SYNC() }));
  const aActualizar = clasif.aActualizar.map(({ id, cambios }) => ({ id, cambios: { ...cambios, ...SYNC() } }));
  // Inserciones por lotes (la primera vez son cientos); si un lote choca con
  // el índice único, se reintenta fila por fila para no perder el resto.
  for (const lote of trozos(aInsertar, 200)) {
    const { error } = await base.from("eventos").insert(lote);
    if (!error) {
      res.creados += lote.length;
      continue;
    }
    await enParalelo(lote, 6, async (f) => {
      const { error: e } = await base.from("eventos").insert(f);
      if (!e) res.creados++;
    });
  }
  await enParalelo(aActualizar, 8, async ({ id, cambios }) => {
    const { error } = await base.from("eventos").update(cambios).eq("id", id);
    if (!error) res.actualizados++;
  });

  // 2b) Series del hub cuya regla se cambió en Google ("cada 2 semanas",
  //     hasta otra fecha…): se trae la regla. Lo demás de la serie lo manda
  //     el hub. Solo se miran las series editadas desde el último sync.
  await reglasDesdeGoogle(base, token, c, delHub, desde, res);

  // 3) Ligados a Google que ya no están allá (dentro de la ventana) →
  //    papelera, vengan de Google o de Matix (lo borraste en Google).
  const vivos = await todas(() => base.from("eventos").select("id,external_id")
    .eq("external_account", email).not("external_id", "is", null).is("eliminado_en", null)
    .is("recurrencia_freq", null).gte("inicia_en", desde).lte("inicia_en", hasta).order("id"));
  const idos = vivos.filter((f) => !vistos.has(String(f.external_id))).map((f) => f.id);
  for (const lote of trozos(idos, 200)) {
    const { error } = await base.from("eventos")
      .update({ eliminado_en: new Date().toISOString(), ...SYNC() }).in("id", lote);
    if (!error) res.mandados_a_papelera += lote.length;
  }

  await base.from("oauth_google").update({ ultimo_sync_en: new Date().toISOString() }).eq("email", email);
}

// ─── OAuth ───────────────────────────────────────────────────────────────

async function urlAutorizacion(): Promise<string> {
  const q = new URLSearchParams({
    client_id: CLIENT_ID,
    redirect_uri: REDIRECT,
    response_type: "code",
    scope: SCOPES.join(" "),
    access_type: "offline",
    prompt: "consent",
    include_granted_scopes: "true",
    state: await firmarEstado(CLIENT_SECRET, Date.now()),
  });
  return `https://accounts.google.com/o/oauth2/v2/auth?${q}`;
}

function emailDelIdToken(idToken: string): string | null {
  try {
    const p = idToken.split(".")[1].replace(/-/g, "+").replace(/_/g, "/");
    const datos = JSON.parse(atob(p + "=".repeat((4 - (p.length % 4)) % 4)));
    return typeof datos.email === "string" ? datos.email : null;
  } catch {
    return null;
  }
}

async function callback(url: URL): Promise<Response> {
  const error = url.searchParams.get("error");
  if (error) return texto(`No se pudo conectar Google (${error}). Vuelve a Matix e inténtalo de nuevo.`, 400);
  const code = url.searchParams.get("code") ?? "";
  const state = url.searchParams.get("state") ?? "";
  if (!code || !(await estadoValido(CLIENT_SECRET, state, Date.now()))) {
    return texto("El enlace venció o no es válido. Vuelve a Matix y toca Conectar Google otra vez.", 400);
  }
  const r = await fetch("https://oauth2.googleapis.com/token", {
    method: "POST",
    headers: { "Content-Type": "application/x-www-form-urlencoded" },
    body: new URLSearchParams({
      code, client_id: CLIENT_ID, client_secret: CLIENT_SECRET,
      redirect_uri: REDIRECT, grant_type: "authorization_code",
    }),
  });
  if (!r.ok) return texto("Google no aceptó la autorización. Vuelve a Matix e inténtalo de nuevo.", 400);
  const t = await r.json();
  const email = emailDelIdToken(String(t.id_token ?? ""));
  if (!email || !t.refresh_token) {
    return texto("Google no devolvió todo lo necesario. Vuelve a Matix e inténtalo de nuevo.", 400);
  }
  const base = db();
  // Una sola cuenta: la nueva reemplaza a cualquier otra.
  await base.from("oauth_google").delete().neq("email", email);
  const { error: e2 } = await base.from("oauth_google").upsert({
    email,
    access_token: t.access_token,
    refresh_token: t.refresh_token,
    token_expiry: new Date(Date.now() + Number(t.expires_in ?? 3600) * 1000).toISOString(),
    scopes: String(t.scope ?? "").split(" ").filter(Boolean),
    conectado_en: new Date().toISOString(),
  });
  if (e2) return texto("No pude guardar la conexión. Inténtalo de nuevo.", 500);
  // El primer sync puede traer cientos de eventos: corre en segundo plano
  // para que esta página responda al toque.
  const inicial = (async () => {
    try {
      const c = await cuenta(base);
      if (c) await sincronizar(base, c);
    } catch (e) {
      console.error("sync inicial falló:", (e as Error).message);
    }
  })();
  const rt = (globalThis as { EdgeRuntime?: { waitUntil?: (p: Promise<unknown>) => void } }).EdgeRuntime;
  if (rt?.waitUntil) rt.waitUntil(inicial);
  else await inicial;
  return texto("Listo, Google Calendar quedó conectado. Tus eventos van llegando a Matix en un momento. Ya puedes volver a Matix.");
}

// ─── Entrada ─────────────────────────────────────────────────────────────

function autorizado(req: Request): boolean {
  if (CLAVES_APP.length === 0) return false;
  const apikey = req.headers.get("apikey") ?? "";
  const bearer = (req.headers.get("Authorization") ?? "").replace(/^Bearer\s+/i, "");
  return CLAVES_APP.includes(apikey) || CLAVES_APP.includes(bearer);
}

Deno.serve(async (req) => {
  const url = new URL(req.url);
  try {
    if (req.method === "GET" && url.pathname.endsWith("/callback")) {
      return await callback(url);
    }
    if (!autorizado(req)) return json({ error: "no autorizado" }, 401);
    const body = req.method === "POST" ? await req.json().catch(() => ({})) : {};
    const accion = String((body as Fila).accion ?? url.searchParams.get("accion") ?? "estado");
    const configurado = Boolean(CLIENT_ID && CLIENT_SECRET);
    // Gian confirmó que los borrados masivos también van a su Google.
    const confirmado = (body as Fila).confirmar_borrado === true;
    const base = db();

    if (accion === "estado") {
      const c = await cuenta(base);
      return json({
        configurado,
        conectado: c !== null,
        email: c?.email ?? null,
        scopes: c?.scopes ?? [],
        tiene_escritura: tieneEscritura(c?.scopes),
        conectado_en: c?.conectado_en ?? null,
        ultimo_sync_en: c?.ultimo_sync_en ?? null,
      });
    }
    if (!configurado) return json({ error: "Google no está configurado en el servidor." }, 503);
    if (accion === "url") return json({ url: await urlAutorizacion() });
    if (accion === "sincronizar") {
      const c = await cuenta(base);
      if (!c) return json({ error: "No hay ninguna cuenta de Google conectada." }, 400);
      return json(await sincronizar(base, c, confirmado));
    }
    if (accion === "subir") {
      const c = await cuenta(base);
      if (!c) return json({ estado: decisionSubida({ conectado: false, escritura: false, candadoLibre: false }) });
      return json(await subir(base, c, confirmado));
    }
    if (accion === "desconectar") {
      const c = await cuenta(base);
      if (c) {
        await fetch(`https://oauth2.googleapis.com/revoke?token=${encodeURIComponent(String(c.refresh_token))}`,
          { method: "POST" }).catch(() => undefined);
        await base.from("oauth_google").delete().eq("email", c.email);
      }
      return json({ ok: true });
    }
    return json({ error: `acción desconocida: ${accion}` }, 400);
  } catch (e) {
    if (e instanceof Reconectar) {
      return json({ error: "La conexión con Google venció. Vuelve a conectar Google.", reconectar: true }, 409);
    }
    console.error("google-calendar falló:", (e as Error).message);
    return json({ error: "No pude hablar con Google. Inténtalo en un rato." }, 502);
  }
});
