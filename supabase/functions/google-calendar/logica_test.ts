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
  todasLasPaginas,
  planBorrado,
  esLimiteGoogle,
  borrarPorTandas,
  clasificarRemotos,
  LOTE_BORRADO_GOOGLE,
  PAGINA_DB,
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

// ─── 26-dic: 678 rutinas a la Papelera (Despertar y A dormir de Google) ──

// Una instancia de una serie de Google tal como la lista singleEvents.
const instancia = (n: number) => ({
  id: `rutina_2027${String(n).padStart(4, "0")}T130000Z`,
  recurringEventId: "rutina",
  status: "confirmed",
  summary: "Despertar 8:00",
  updated: "2026-12-27T09:00:00Z", // Google la tocó DESPUÉS del borrado
  start: { dateTime: "2027-01-01T08:00:00-05:00" },
  end: { dateTime: "2027-01-01T08:10:00-05:00" },
});
// La fila del hub que Gian mandó a la Papelera.
const enPapelera = (n: number) => ({
  id: `hub${n}`,
  external_id: instancia(n).id,
  eliminado_en: "2026-12-26T15:53:49Z",
  actualizado_en: "2026-12-26T15:53:49Z",
  sincronizado_en: "2026-12-17T10:00:00Z",
});

test("se leen todas las filas aunque pasen de 1000 (Supabase corta en 1000)", async () => {
  const total = 2_345;
  const pedidas: [number, number][] = [];
  const filas = await todasLasPaginas(async (a, b) => {
    pedidas.push([a, b]);
    const hasta = Math.min(b, total - 1);
    return Array.from({ length: Math.max(0, hasta - a + 1) }, (_, i) => a + i);
  });
  assert.equal(filas.length, total);
  assert.deepEqual(pedidas, [[0, 999], [1000, 1999], [2000, 2999]]);
  assert.equal(PAGINA_DB, 1000);
  // Justo 1000: pide una página más (vacía) y para.
  const justas = await todasLasPaginas(async (a) => (a === 0 ? Array(1000).fill(0) : []));
  assert.equal(justas.length, 1000);
});

test("lo que queda en Google sin borrar no vuelve a Matix, en ninguna tanda", () => {
  const N = 678;
  const hub = new Map<string, Record<string, unknown>>();
  for (let n = 0; n < N; n++) hub.set(instancia(n).id, enPapelera(n));
  // Primera tanda: se borraron 250 en Google; las demás siguen allá.
  const quedan = Array.from({ length: N - LOTE_BORRADO_GOOGLE }, (_, i) => instancia(LOTE_BORRADO_GOOGLE + i));
  const r = clasificarRemotos(quedan, hub, new Set(), new Set(), "yo@x.com");
  assert.equal(r.aInsertar.length, 0); // no se duplican
  assert.equal(r.aActualizar.length, 0); // no se sacan de la Papelera
  // Sin el freno: si la fila no se hubiera leído (corte de 1000), se
  // intentaría insertar; el índice único (cuenta, id de Google) lo impide,
  // pero ahora además se leen todas.
  const sinLeer = clasificarRemotos([instancia(5)], new Map(), new Set(), new Set(), "yo@x.com");
  assert.equal(sinLeer.aInsertar.length, 1);
  // Borrado para siempre (lápida): tampoco vuelve.
  const lapida = clasificarRemotos([instancia(1)], new Map(), new Set([instancia(1).id]), new Set(), "yo@x.com");
  assert.equal(lapida.aInsertar.length + lapida.aActualizar.length, 0);
  // Una nueva de Google sí entra, y una editada allá se actualiza.
  const vivo = { id: "hubV", external_id: "v1", actualizado_en: "2026-12-20T10:00:00Z", sincronizado_en: "2026-12-20T10:00:00Z" };
  const r2 = clasificarRemotos(
    [{ ...instancia(1), id: "nuevo" }, { ...instancia(2), id: "v1" }],
    new Map([["v1", vivo]]), new Set(), new Set(), "yo@x.com",
  );
  assert.equal(r2.aInsertar.length, 1);
  assert.equal(r2.aActualizar.length, 1);
});

test("plan de borrado: sin confirmar se retiene; confirmado va por tandas", () => {
  assert.deepEqual(planBorrado(0, false), { retener: false, lote: 0 });
  assert.deepEqual(planBorrado(10, false), { retener: false, lote: 10 });
  assert.deepEqual(planBorrado(678, false), { retener: true, lote: 0 });
  assert.deepEqual(planBorrado(678, true), { retener: false, lote: LOTE_BORRADO_GOOGLE });
  // 678 confirmados: 250 + 250 + 178, en tres llamadas.
  let faltan = 678, llamadas = 0;
  while (faltan > 0) {
    faltan -= planBorrado(faltan, true).lote;
    llamadas++;
  }
  assert.equal(llamadas, 3);
});

test("Google pide bajar el ritmo: 429 o 403 por límite, no un 403 de permiso", () => {
  assert.equal(esLimiteGoogle(429), true);
  assert.equal(esLimiteGoogle(403, "rateLimitExceeded"), true);
  assert.equal(esLimiteGoogle(403, "userRateLimitExceeded"), true);
  assert.equal(esLimiteGoogle(403, "forbidden"), false);
  assert.equal(esLimiteGoogle(500), false);
});

test("borrar por tandas: a ritmo, y si Google frena, el resto queda pendiente", async () => {
  const esperas: number[] = [];
  const esperar = async (ms: number) => { esperas.push(ms); };
  // Todo bien: borra los 250, de a 4 a la vez y esperando entre uno y otro.
  let aLaVez = 0, maximo = 0;
  const ok = await borrarPorTandas(Array.from({ length: 250 }, (_, i) => i), async () => {
    aLaVez++; maximo = Math.max(maximo, aLaVez);
    await new Promise((r) => setTimeout(r, 0));
    aLaVez--;
    return "ok";
  }, { esperar });
  assert.deepEqual(ok, { borrados: 250, fallidos: 0, frenado: false, pendientes: 0 });
  assert.equal(maximo, 4);
  assert.ok(esperas.length >= 240 && esperas.every((ms) => ms > 0 && ms <= 1000));
  // Google frena en el 30: no se manda nada más; lo no borrado queda pendiente.
  let llamadas = 0;
  const frenado = await borrarPorTandas(Array.from({ length: 250 }, (_, i) => i), async (i) => {
    llamadas++;
    return i === 30 ? "limite" : "ok";
  }, { esperar: async () => {}, aLaVez: 1 });
  assert.equal(frenado.frenado, true);
  assert.equal(frenado.borrados, 30);
  assert.equal(frenado.pendientes, 220);
  assert.equal(llamadas, 31);
  // Un error suelto (p. ej. un evento de otra persona) no frena el resto.
  const conError = await borrarPorTandas([1, 2, 3], async (i) => {
    if (i === 2) throw new Error("x");
    return "ok";
  }, { esperar: async () => {} });
  assert.deepEqual(conError, { borrados: 2, fallidos: 1, frenado: false, pendientes: 0 });
});
