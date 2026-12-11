// Edge Function `google-calendar` (Plan sin servidor, Fase 2 · CALENDARIO).
//
// Reemplaza /api/v1/google/* del cerebro. Rutas:
//   POST {accion: "estado"}       → {configurado, conectado, email, tiene_escritura, ...}
//   POST {accion: "url"}          → {url} para autorizar en el navegador
//   GET  /google-calendar/callback → Google vuelve aquí; guarda tokens y sincroniza
//   POST {accion: "sincronizar"}  → sync en los dos sentidos (botón de la app)
//   POST {accion: "desconectar"}  → revoca y borra los tokens
//
// Los tokens viven en `oauth_google` (cerrada a la app: solo esta función, con
// la service_role, los lee). Secretos: GOOGLE_CLIENT_ID y GOOGLE_CLIENT_SECRET.
// Se despliega con --no-verify-jwt porque Google llama al callback sin JWT; las
// demás rutas exigen la anon key de la app. Nunca loguea datos personales.

import { createClient, SupabaseClient } from "jsr:@supabase/supabase-js@2";
import {
  cuerpoGoogle,
  estadoValido,
  Fila,
  filaDesdeGoogle,
  firmarEstado,
  googleGana,
  hubGana,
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
    // invalid_grant = revocado o vencido: hay que volver a conectar.
    throw new Reconectar(`refresh ${resp.status}`);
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
}

async function sincronizar(base: Db, c: Fila): Promise<Resumen> {
  const email = String(c.email);
  const token = await tokenVigente(base, c);
  const ahora = Date.now();
  const desde = new Date(ahora - VENTANA_ATRAS_MS).toISOString();
  const hasta = new Date(ahora + VENTANA_ADELANTE_MS).toISOString();
  const res: Resumen = {
    email, creados: 0, actualizados: 0, mandados_a_papelera: 0, total_remoto: 0, empujados_a_google: 0,
  };

  // 1) hub → Google (solo con permiso de escritura).
  if (tieneEscritura(c.scopes)) {
    // a) Nuevos: sin external_id (series enteras o eventos desde la ventana).
    const nuevos = await filas(base.from("eventos").select("*")
      .is("external_id", null).is("eliminado_en", null)
      .or(`recurrencia_freq.not.is.null,inicia_en.gte.${desde}`).limit(500));
    for (const f of nuevos) {
      const r = await google(token, API, { method: "POST", body: JSON.stringify(cuerpoGoogle(f)) });
      if (!r.ok) continue;
      const g = await r.json();
      await base.from("eventos").update({
        external_id: g.id, external_account: email, google_updated_at: g.updated,
      }).eq("id", f.id);
      res.empujados_a_google++;
    }
    // b) Editados en el hub después del último sync.
    const sincronizados = await filas(base.from("eventos").select("*")
      .eq("external_account", email).not("external_id", "is", null).is("eliminado_en", null).limit(1000));
    for (const f of sincronizados) {
      if (!hubGana(f.actualizado_en, f.google_updated_at)) continue;
      const r = await google(token, `${API}/${encodeURIComponent(String(f.external_id))}`, {
        method: "PATCH", body: JSON.stringify(cuerpoGoogle(f)),
      });
      if (r.ok) {
        const g = await r.json();
        await base.from("eventos").update({ google_updated_at: g.updated }).eq("id", f.id);
        res.empujados_a_google++;
      } else if (r.status === 404 || r.status === 410) {
        // Ya no existe allá: se vuelve a subir en el próximo sync.
        await base.from("eventos").update({
          external_id: null, external_account: null, google_updated_at: null,
        }).eq("id", f.id);
      }
    }
    // c) Mandados a la papelera en el hub: se borran en Google.
    const borrados = await filas(base.from("eventos").select("id,external_id")
      .eq("external_account", email).not("external_id", "is", null).not("eliminado_en", "is", null).limit(500));
    for (const f of borrados) {
      const r = await google(token, `${API}/${encodeURIComponent(String(f.external_id))}`, { method: "DELETE" });
      if (r.ok || r.status === 404 || r.status === 410) {
        await base.from("eventos").update({
          external_id: null, external_account: null, google_updated_at: null,
        }).eq("id", f.id);
      }
    }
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

  const delHub = await filas(base.from("eventos")
    .select("id,external_id,recurrencia_freq,actualizado_en,eliminado_en")
    .eq("external_account", email).not("external_id", "is", null).limit(5000));
  const porExternal = new Map(delHub.map((f) => [String(f.external_id), f]));
  // Series del hub subidas a Google: sus instancias no se importan aparte.
  const seriesHub = new Set(delHub.filter((f) => f.recurrencia_freq).map((f) => String(f.external_id)));

  const vistos = new Set<string>();
  for (const ev of remotos) {
    if (ev.status === "cancelled") continue;
    if (ev.recurringEventId && seriesHub.has(String(ev.recurringEventId))) continue;
    const fila = filaDesdeGoogle(ev, email);
    if (!fila) continue;
    const id = String(ev.id);
    vistos.add(id);
    const existente = porExternal.get(id);
    if (existente) {
      if (existente.recurrencia_freq) continue; // la serie la manda el hub
      if (!googleGana(ev.updated, existente.actualizado_en)) continue;
      const { origen: _o, ...cambios } = fila;
      await base.from("eventos").update({
        ...cambios, eliminado_en: null, google_updated_at: ev.updated,
      }).eq("id", existente.id);
      res.actualizados++;
    } else {
      const { error } = await base.from("eventos").insert({ ...fila, google_updated_at: ev.updated });
      if (!error) res.creados++;
    }
  }

  // 3) Los de Google que ya no están allá (dentro de la ventana) → papelera.
  const vivos = await filas(base.from("eventos").select("id,external_id")
    .eq("origen", "google").eq("external_account", email).is("eliminado_en", null)
    .is("recurrencia_freq", null).gte("inicia_en", desde).lte("inicia_en", hasta).limit(5000));
  for (const f of vivos) {
    if (vistos.has(String(f.external_id))) continue;
    await base.from("eventos").update({ eliminado_en: new Date().toISOString() }).eq("id", f.id);
    res.mandados_a_papelera++;
  }

  await base.from("oauth_google").update({ ultimo_sync_en: new Date().toISOString() }).eq("email", email);
  return res;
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
  let nota = "Toca Sincronizar en Matix para traer tus eventos.";
  try {
    const c = await cuenta(base);
    if (c) {
      const s = await sincronizar(base, c);
      nota = `Traje ${s.creados} eventos nuevos y subí ${s.empujados_a_google} de Matix.`;
    }
  } catch (e) {
    console.error("sync inicial falló:", (e as Error).message);
  }
  return texto(`Listo, Google Calendar quedó conectado. ${nota} Ya puedes volver a Matix.`);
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
      return json(await sincronizar(base, c));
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
