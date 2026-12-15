// deno test supabase/functions/plata-captura/logica_test.ts
import { assertEquals } from "jsr:@std/assert";
import { filasDesde, igualSeguro, MAX_TEXTO } from "./logica.ts";

Deno.test("filasDesde descarta sin id, repetidos y recorta", () => {
  const ahora = new Date("2026-12-15T12:00:00Z");
  const filas = filasDesde({
    correos: [
      { id: "a1", de: "banco@ejemplo.pe", asunto: "Consumo", texto: "x".repeat(MAX_TEXTO + 5), fecha: "2026-12-14T10:00:00Z" },
      { id: "a1", de: "otro", asunto: "", texto: "" },
      { de: "sin id" },
      { id: "b2", de: "banco@ejemplo.pe", asunto: "", texto: "", fecha: "no es fecha" },
    ],
  }, ahora);
  assertEquals(filas.length, 2);
  assertEquals(filas[0].texto.length, MAX_TEXTO);
  assertEquals(filas[0].recibido_en, "2026-12-14T10:00:00.000Z");
  assertEquals(filas[1].recibido_en, ahora.toISOString());
  assertEquals(filasDesde({}), []);
});

Deno.test("igualSeguro", () => {
  assertEquals(igualSeguro("abc", "abc"), true);
  assertEquals(igualSeguro("abc", "abd"), false);
  assertEquals(igualSeguro("abc", "abcd"), false);
});
