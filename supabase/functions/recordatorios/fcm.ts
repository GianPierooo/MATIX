// Envío de push por FCM HTTP v1 desde la Edge Function (port de push_fcm.py).
//
// El service account de Firebase llega como JSON en el secreto
// FIREBASE_SERVICE_ACCOUNT_JSON (secrets de Edge Functions de Supabase). Con
// él firmamos un JWT RS256 (WebCrypto), lo cambiamos por un access token de
// Google y llamamos a messages:send. Nunca se loguea ni el JSON ni el token.

export class TokenInvalido extends Error {}
export class FcmNoConfigurado extends Error {}

interface Cuenta {
  client_email: string;
  private_key: string;
  project_id: string;
}

let cuenta: Cuenta | null = null;
let acceso: { token: string; vence: number } | null = null;

function leerCuenta(): Cuenta {
  if (cuenta) return cuenta;
  const raw = (Deno.env.get("FIREBASE_SERVICE_ACCOUNT_JSON") ?? "").trim();
  if (!raw) throw new FcmNoConfigurado("falta FIREBASE_SERVICE_ACCOUNT_JSON");
  try {
    cuenta = JSON.parse(raw) as Cuenta;
  } catch {
    throw new FcmNoConfigurado("FIREBASE_SERVICE_ACCOUNT_JSON no es JSON válido");
  }
  return cuenta;
}

function b64url(datos: ArrayBuffer | Uint8Array | string): string {
  const bytes = typeof datos === "string"
    ? new TextEncoder().encode(datos)
    : new Uint8Array(datos as ArrayBuffer);
  let bin = "";
  for (const b of bytes) bin += String.fromCharCode(b);
  return btoa(bin).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
}

async function tokenGoogle(): Promise<string> {
  const ahora = Math.floor(Date.now() / 1000);
  if (acceso && acceso.vence - 60 > ahora) return acceso.token;
  const c = leerCuenta();
  const pem = c.private_key.replace(/-----[^-]+-----/g, "").replace(/\s+/g, "");
  const der = Uint8Array.from(atob(pem), (ch) => ch.charCodeAt(0));
  const llave = await crypto.subtle.importKey(
    "pkcs8",
    der,
    { name: "RSASSA-PKCS1-v1_5", hash: "SHA-256" },
    false,
    ["sign"],
  );
  const cabecera = b64url(JSON.stringify({ alg: "RS256", typ: "JWT" }));
  const cuerpo = b64url(JSON.stringify({
    iss: c.client_email,
    scope: "https://www.googleapis.com/auth/firebase.messaging",
    aud: "https://oauth2.googleapis.com/token",
    iat: ahora,
    exp: ahora + 3600,
  }));
  const firma = await crypto.subtle.sign(
    "RSASSA-PKCS1-v1_5",
    llave,
    new TextEncoder().encode(`${cabecera}.${cuerpo}`),
  );
  const jwt = `${cabecera}.${cuerpo}.${b64url(firma)}`;
  const r = await fetch("https://oauth2.googleapis.com/token", {
    method: "POST",
    headers: { "Content-Type": "application/x-www-form-urlencoded" },
    body: new URLSearchParams({
      grant_type: "urn:ietf:params:oauth:grant-type:jwt-bearer",
      assertion: jwt,
    }),
  });
  if (!r.ok) throw new FcmNoConfigurado(`Google OAuth respondió ${r.status}`);
  const j = await r.json();
  acceso = { token: j.access_token, vence: ahora + Number(j.expires_in ?? 3600) };
  return acceso.token;
}

/** Manda un push a un token. Lanza TokenInvalido si FCM dice que el token
 *  ya no existe (app desinstalada o token rotado). */
export async function enviarPush(
  token: string,
  titulo: string,
  cuerpo: string,
  data: Record<string, string>,
): Promise<void> {
  const c = leerCuenta();
  const acc = await tokenGoogle();
  const r = await fetch(
    `https://fcm.googleapis.com/v1/projects/${c.project_id}/messages:send`,
    {
      method: "POST",
      headers: { Authorization: `Bearer ${acc}`, "Content-Type": "application/json" },
      body: JSON.stringify({
        message: {
          token,
          notification: { title: titulo, body: cuerpo },
          data,
          android: {
            priority: "HIGH",
            notification: { channel_id: "matix_recordatorios" },
          },
          apns: { payload: { aps: { sound: "default" } } },
        },
      }),
    },
  );
  if (r.ok) return;
  const texto = await r.text();
  if (r.status === 404 || texto.includes("UNREGISTERED")) {
    throw new TokenInvalido("token no registrado");
  }
  if (r.status === 400 && texto.includes("registration token")) {
    throw new TokenInvalido("token inválido");
  }
  throw new Error(`FCM respondió ${r.status}`);
}
