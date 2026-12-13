// Tests de la lógica pura del sync con Google Calendar.
// Correr:  node --test supabase/functions/google-calendar/logica_test.ts
import { test } from "node:test";
import assert from "node:assert/strict";
import {
  avisoGoogleMin,
  cuerpoGoogle,
  estadoValido,
  filaDesdeGoogle,
  firmarEstado,
  googleGana,
  hubGana,
  paginaResultado,
  recurrenciaGoogle,
  tieneEscritura,
} from "./logica.ts";

test("evento de Google con hora → fila del hub", () => {
  const f = filaDesdeGoogle({
    id: "abc",
    summary: " Dentista ",
    location: "Miraflores",
    start: { dateTime: "2026-12-11T17:00:00-05:00" },
    end: { dateTime: "2026-12-11T18:00:00-05:00" },
  }, "yo@x.com")!;
  assert.equal(f.titulo, "Dentista");
  assert.equal(f.inicia_en, "2026-12-11T17:00:00-05:00");
  assert.equal(f.termina_en, "2026-12-11T18:00:00-05:00");
  assert.equal(f.todo_el_dia, false);
  assert.equal(f.origen, "google");
  assert.equal(f.external_id, "abc");
  assert.equal(f.descripcion, null);
});

test("día entero: medianoche de Lima y sin fin exclusivo", () => {
  const f = filaDesdeGoogle({
    id: "d", start: { date: "2026-12-24" }, end: { date: "2026-12-25" },
  }, "yo@x.com")!;
  assert.equal(f.inicia_en, "2026-12-24T00:00:00-05:00");
  assert.equal(f.termina_en, null);
  assert.equal(f.todo_el_dia, true);
  assert.equal(f.titulo, "(sin título)");
});

test("sin inicio no hay fila", () => {
  assert.equal(filaDesdeGoogle({ id: "x" }, "yo@x.com"), null);
});

test("quién gana el conflicto", () => {
  assert.equal(googleGana("2026-12-10T10:00:10Z", "2026-12-10T10:00:00Z"), true);
  assert.equal(googleGana("2026-12-10T10:00:02Z", "2026-12-10T10:00:00Z"), false);
  assert.equal(hubGana("2026-12-10T11:00:00Z", "2026-12-10T10:00:00Z"), true);
  assert.equal(hubGana("2026-12-10T10:00:01Z", "2026-12-10T10:00:00Z"), false);
  assert.equal(hubGana("2026-12-10T10:00:00Z", null), true);
});

test("serie semanal del hub → RRULE con días, fin y excepciones", () => {
  const r = recurrenciaGoogle({
    inicia_en: "2026-12-07T15:00:00+00:00",
    recurrencia_freq: "semanal",
    recurrencia_dias_semana: [5, 1, 3],
    recurrencia_fin_tipo: "hasta",
    recurrencia_hasta: "2026-12-31",
    recurrencia_excepciones: ["2026-12-09"],
  });
  assert.deepEqual(r, [
    "RRULE:FREQ=WEEKLY;BYDAY=MO,WE,FR;UNTIL=20270101T045959Z",
    "EXDATE;TZID=America/Lima:20261209T100000",
  ]);
  assert.deepEqual(recurrenciaGoogle({ recurrencia_freq: "diaria", recurrencia_fin_tipo: "conteo", recurrencia_conteo: 5 }),
    ["RRULE:FREQ=DAILY;COUNT=5"]);
  assert.deepEqual(recurrenciaGoogle({}), []);
});

test("cuerpo de Google: con hora y de día entero", () => {
  const b = cuerpoGoogle({
    titulo: "Clase", inicia_en: "2026-12-07T15:00:00+00:00", todo_el_dia: false,
  });
  assert.deepEqual(b.start, { dateTime: "2026-12-07T15:00:00+00:00", timeZone: "America/Lima" });
  assert.deepEqual(b.end, { dateTime: "2026-12-07T16:00:00.000Z", timeZone: "America/Lima" });
  assert.equal(b.recurrence, undefined);
  const d = cuerpoGoogle({ titulo: "Feriado", inicia_en: "2026-12-25T05:00:00+00:00", todo_el_dia: true });
  assert.deepEqual(d.start, { date: "2026-12-25" });
  assert.deepEqual(d.end, { date: "2026-12-26" });
});

test("scopes de escritura", () => {
  assert.equal(tieneEscritura(["https://www.googleapis.com/auth/calendar.events"]), true);
  assert.equal(tieneEscritura(["https://www.googleapis.com/auth/calendar.readonly"]), false);
  assert.equal(tieneEscritura(null), false);
});

test("state firmado: vale 15 min y no se puede falsificar", async () => {
  const t = 1_800_000_000_000;
  const s = await firmarEstado("clave", t);
  assert.equal(await estadoValido("clave", s, t + 60_000), true);
  assert.equal(await estadoValido("otra", s, t + 60_000), false);
  assert.equal(await estadoValido("clave", s, t + 16 * 60_000), false);
  assert.equal(await estadoValido("clave", s.replace(/.$/, "x"), t), false);
  assert.equal(await estadoValido("clave", "basura", t), false);
});

test("la página escapa el mensaje", () => {
  assert.match(paginaResultado(false, "<b>x</b>"), /&lt;b&gt;x&lt;\/b&gt;/);
});

test("aviso previo de Google: por defecto 10 min, emergente más temprano, o ninguno", () => {
  assert.equal(avisoGoogleMin({}), 10);
  assert.equal(avisoGoogleMin({ reminders: { useDefault: true } }), 10);
  assert.equal(avisoGoogleMin({
    reminders: { useDefault: false, overrides: [
      { method: "popup", minutes: 5 }, { method: "popup", minutes: 30 }, { method: "email", minutes: 1440 },
    ] },
  }), 30);
  assert.equal(avisoGoogleMin({ reminders: { useDefault: false, overrides: [{ method: "email", minutes: 60 }] } }), null);
  assert.equal(avisoGoogleMin({ reminders: { useDefault: false } }), null);
});

test("la fila de Google trae recordar_en futuro y nada en el pasado o día entero", () => {
  const ev = {
    id: "r", start: { dateTime: "2026-12-11T17:00:00-05:00" }, end: { dateTime: "2026-12-11T18:00:00-05:00" },
    reminders: { useDefault: false, overrides: [{ method: "popup", minutes: 30 }] },
  };
  const antes = Date.parse("2026-12-11T10:00:00-05:00");
  const f = filaDesdeGoogle(ev, "yo@x.com", antes)!;
  assert.equal(f.recordatorio_offset_min, 30);
  assert.equal(f.recordar_en, "2026-12-11T21:30:00.000Z");
  const tarde = Date.parse("2026-12-11T16:45:00-05:00");
  assert.equal(filaDesdeGoogle(ev, "yo@x.com", tarde)!.recordar_en, null);
  const dia = filaDesdeGoogle({ id: "d", start: { date: "2026-12-24" }, end: { date: "2026-12-25" } }, "yo@x.com", antes)!;
  assert.equal(dia.recordatorio_offset_min, null);
  assert.equal(dia.recordar_en, null);
});
