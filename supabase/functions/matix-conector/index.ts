// Edge Function `matix-conector`: conector MCP remoto de SOLO lectura para
// que el dueño le pregunte a su Claude por sus cosas de Matix. La app no
// cambia y no usa IA; esto va aparte y es opcional.
//
// Despliegue (lo hace el dueño, nunca el CI):
//   supabase functions deploy matix-conector --no-verify-jwt
// Variables (Supabase > Edge Functions > Secrets; nunca en el repo):
//   CONECTOR_CLAVE_SHA256  huella SHA-256 (hex) de la clave; dos separadas por
//                          coma mientras se cambia de clave. Sin ella: apagado.
//   CONECTOR_AREAS         áreas que ve Claude: "todas", "ninguna" o lista con
//                          coma (agenda,tareas,plata,deudas,sueno,cuerpo,metas,
//                          apuntes). Vacía: todo menos plata, deudas y apuntes.
//   CONECTOR_APAGADO       "1" corta todo al instante.
//   CONECTOR_ORIGENES      (opcional) orígenes web extra permitidos.
// SUPABASE_URL y SUPABASE_SERVICE_ROLE_KEY las pone Supabase solo. La clave de
// servicio solo se usa aquí dentro para leer con GET; nunca sale.
//
// Detalle y guía: docs/Conector_Claude.md

import { FuentePostgrest } from "./datos.ts";
import { Limites, manejar } from "./servidor.ts";

const limites = new Limites();

Deno.serve((req) =>
  manejar(req, {
    entorno: (k) => Deno.env.get(k),
    fuente: () => new FuentePostgrest(Deno.env.get("SUPABASE_URL") ?? "", Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? ""),
    limites,
  })
);
