// Tests de la lógica pura del sync con Google Calendar.
// Correr:  node --test supabase/functions/google-calendar/logica_test.ts
import { test } from "node:test";
import assert from "node:assert/strict";
import {
  avisoGoogleMin,
  cuerpoGoogle,
  decisionSubida,
  estadoValido,
  filaDesdeGoogle,
  firmarEstado,
  googleGana,
  hubGana,
  paginaResultado,
  recurrenciaGoogle,
  reglaDesdeGoogle,
  cambiosDeRegla,
  decisionExistente,
  retenerBorradoGoogle,
  LIMITE_BORRADO_GOOGLE,
  refreshPideReconectar,
  tieneEscritura,
  ultimoDiaTodoElDia,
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

test("dia entero de varios dias guarda su ultimo dia; de un dia, sin fin", () => {
  assert.deepEqual(ultimoDiaTodoElDia({ date: "2026-12-20" }, { date: "2026-12-21" }), null);
  assert.deepEqual(ultimoDiaTodoElDia({ date: "2026-12-20" }, { date: "2026-12-24" }), "2026-12-23T00:00:00-05:00");
  const f = filaDesdeGoogle({ id: "x", start: { date: "2026-12-20" }, end: { date: "2026-12-24" } }, "a@b.c")!;
  assert.deepEqual(f.termina_en, "2026-12-23T00:00:00-05:00");
  // Y al volver a subirlo, Google recibe los mismos 4 dias.
  const g = cuerpoGoogle({ ...f, todo_el_dia: true }) as Record<string, Record<string, string>>;
  assert.deepEqual(g.start.date, "2026-12-20");
  assert.deepEqual(g.end.date, "2026-12-24");
});

test("hubGana compara contra la ultima escritura del sync", () => {
  // Recien importado: actualizado_en ~ sincronizado_en -> no se sube.
  assert.deepEqual(hubGana("2026-12-13T10:00:00.500Z", "2026-12-13T10:00:00.500Z"), false);
  // Editado en Matix despues del sync -> se sube.
  assert.deepEqual(hubGana("2026-12-13T11:00:00Z", "2026-12-13T10:00:00Z"), true);
});

test("solo 400/401 del refresh piden reconectar", () => {
  assert.deepEqual(refreshPideReconectar(400), true);
  assert.deepEqual(refreshPideReconectar(401), true);
  assert.deepEqual(refreshPideReconectar(500), false);
  assert.deepEqual(refreshPideReconectar(429), false);
});

test("decisionSubida: sin cuenta, solo lectura, en cola o subir", () => {
  assert.equal(decisionSubida({ conectado: false, escritura: true, candadoLibre: true }), "sin_cuenta");
  assert.equal(decisionSubida({ conectado: true, escritura: false, candadoLibre: true }), "solo_lectura");
  assert.equal(decisionSubida({ conectado: true, escritura: true, candadoLibre: false }), "en_cola");
  assert.equal(decisionSubida({ conectado: true, escritura: true, candadoLibre: true }), "subir");
});

test("serie con intervalo → INTERVAL en la RRULE (y sin INTERVAL si es 1)", () => {
  assert.deepEqual(
    recurrenciaGoogle({ recurrencia_freq: "semanal", recurrencia_intervalo: 2, recurrencia_dias_semana: [1] }),
    ["RRULE:FREQ=WEEKLY;INTERVAL=2;BYDAY=MO"],
  );
  assert.deepEqual(recurrenciaGoogle({ recurrencia_freq: "mensual", recurrencia_intervalo: 3 }),
    ["RRULE:FREQ=MONTHLY;INTERVAL=3"]);
  assert.deepEqual(recurrenciaGoogle({ recurrencia_freq: "diaria", recurrencia_intervalo: 1 }),
    ["RRULE:FREQ=DAILY"]);
});

test("RRULE de Google → regla del hub, ida y vuelta", () => {
  const fila = {
    recurrencia_freq: "semanal", recurrencia_intervalo: 2, recurrencia_dias_semana: [1, 3],
    recurrencia_fin_tipo: "hasta", recurrencia_hasta: "2027-03-31", recurrencia_conteo: null,
    inicia_en: "2026-12-14T15:00:00Z",
  };
  const vuelta = reglaDesdeGoogle(recurrenciaGoogle(fila));
  assert.deepEqual(vuelta, {
    recurrencia_freq: "semanal", recurrencia_intervalo: 2, recurrencia_dias_semana: [1, 3],
    recurrencia_fin_tipo: "hasta", recurrencia_hasta: "2027-03-31", recurrencia_conteo: null,
  });
  assert.equal(cambiosDeRegla(fila, vuelta!), null);
  assert.deepEqual(reglaDesdeGoogle(["RRULE:FREQ=MONTHLY;INTERVAL=3;COUNT=4"]), {
    recurrencia_freq: "mensual", recurrencia_intervalo: 3, recurrencia_dias_semana: null,
    recurrencia_fin_tipo: "conteo", recurrencia_hasta: null, recurrencia_conteo: 4,
  });
  assert.equal(reglaDesdeGoogle(["RRULE:FREQ=DAILY;UNTIL=20270110"])!.recurrencia_hasta, "2027-01-10");
});

test("lo que el hub no guarda deja la serie como está", () => {
  assert.equal(reglaDesdeGoogle(["RRULE:FREQ=YEARLY"]), null);
  assert.equal(reglaDesdeGoogle(["RRULE:FREQ=MONTHLY;BYDAY=1MO"]), null);
  assert.equal(reglaDesdeGoogle(["RRULE:FREQ=WEEKLY;BYSETPOS=1;BYDAY=MO"]), null);
  assert.equal(reglaDesdeGoogle(["RRULE:FREQ=WEEKLY", "RRULE:FREQ=DAILY"]), null);
  assert.equal(reglaDesdeGoogle(undefined), null);
});

test("cambiosDeRegla: cambiar a cada 2 semanas en Google reescribe la regla entera", () => {
  const hub = {
    recurrencia_freq: "semanal", recurrencia_intervalo: 1, recurrencia_dias_semana: [1],
    recurrencia_fin_tipo: "nunca", recurrencia_hasta: null, recurrencia_conteo: null,
  };
  const google = reglaDesdeGoogle(["RRULE:FREQ=WEEKLY;INTERVAL=2;BYDAY=MO", "EXDATE;TZID=America/Lima:20261221T100000"])!;
  assert.deepEqual(cambiosDeRegla(hub, google), { ...hub, recurrencia_intervalo: 2 });
});

test("lo que mandaste a la Papelera de Matix no vuelve aunque cambie en Google", () => {
  // Gian lo borró hoy en Matix (actualizado_en después del último sync).
  const enPapelera = {
    eliminado_en: "2026-12-26T15:00:00Z", actualizado_en: "2026-12-26T15:00:00Z",
    sincronizado_en: "2026-12-17T12:00:00Z", google_updated_at: "2026-12-10T00:00:00Z",
  };
  assert.equal(decisionExistente(enPapelera, "2026-12-27T09:00:00Z"), "saltar");
  assert.equal(decisionExistente(enPapelera, "2026-12-10T00:00:00Z"), "saltar");
  // El sync lo mandó a la papelera (se borró en Google) y luego se restauró allá.
  const porSync = {
    eliminado_en: "2026-12-20T10:00:00Z", actualizado_en: "2026-12-20T10:00:00Z",
    sincronizado_en: "2026-12-20T10:00:00Z",
  };
  assert.equal(decisionExistente(porSync, "2026-12-22T10:00:00Z"), "actualizar");
  // Vivo: gana el más reciente; una serie del hub la manda el hub.
  const vivo = { actualizado_en: "2026-12-20T10:00:00Z", sincronizado_en: "2026-12-20T10:00:00Z" };
  assert.equal(decisionExistente(vivo, "2026-12-22T10:00:00Z"), "actualizar");
  assert.equal(decisionExistente(vivo, "2026-12-19T10:00:00Z"), "saltar");
  assert.equal(decisionExistente({ ...vivo, recurrencia_freq: "semanal" }, "2027-01-01T00:00:00Z"), "saltar");
});

test("un borrado masivo en Matix no se manda a Google", () => {
  assert.equal(retenerBorradoGoogle(1), false);
  assert.equal(retenerBorradoGoogle(LIMITE_BORRADO_GOOGLE), false);
  assert.equal(retenerBorradoGoogle(LIMITE_BORRADO_GOOGLE + 1), true);
  assert.equal(retenerBorradoGoogle(717), true);
});
