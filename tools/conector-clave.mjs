// Genera la clave del conector de Claude (docs/Conector_Claude.md).
//
//   node tools/conector-clave.mjs
//
// Muestra en TU pantalla, una sola vez:
//   - la clave (256 bits al azar) para pegarla en Claude como cabecera
//     "Authorization: Bearer <clave>";
//   - su huella SHA-256 para el secreto CONECTOR_CLAVE_SHA256 de Supabase.
// No guarda nada en disco ni en el repo. Si la pierdes, genera otra.

import { createHash, randomBytes } from "node:crypto";

const clave = randomBytes(32).toString("base64url");
const huella = createHash("sha256").update(clave).digest("hex");

console.log("Clave para Claude (cabecera authorization, con la palabra Bearer delante):");
console.log(`  Bearer ${clave}`);
console.log("");
console.log("Huella para Supabase (secreto CONECTOR_CLAVE_SHA256):");
console.log(`  ${huella}`);
console.log("");
console.log("No la guardes en el repo ni la mandes por chat. Cierra esta ventana al terminar.");
