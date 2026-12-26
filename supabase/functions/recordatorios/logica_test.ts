// Tests de la lógica pura del motor de recordatorios.
// Correr:  node --test supabase/functions/recordatorios/logica_test.ts
// (Node 22.18+ quita los tipos solo; no hace falta Deno.)
import { test } from "node:test";
import assert from "node:assert/strict";
import {
  claveRecordatorio,
  contarHoy,
  contarSet,
  cuerpoEvento,
  enLima,
  fechaDedup,
  intervaloNudge,
  momentoMinuto,
  nudgesDue,
  parse,
  permitidoAhora,
  enumerar,
  esDiaEspecial,
  pendientesDeHoy,
  resumenCierre,
  ritualesDue,
  textoBriefing,
  seleccionar,
  textoNudge,
} from "./logica.ts";

const MIN = 60_000;
const HORA = 3600_000;
// 10-dic-2026 (jueves) 15:00 en Lima = 20:00 UTC.
const AHORA = new Date("2026-12-10T20:00:00Z");

test("parse entiende ISO con Z, con offset y el formato de Postgres", () => {
  assert.equal(parse("2026-12-10T20:00:00Z")?.getTime(), AHORA.getTime());
  assert.equal(parse("2026-12-10 20:00:00+00")?.getTime(), AHORA.getTime());
  assert.equal(parse("2026-12-10T15:00:00-05:00")?.getTime(), AHORA.getTime());
  assert.equal(parse(null), null);
  assert.equal(parse("basura"), null);
});

test("enLima: hora, fecha y día ISO en Lima", () => {
  assert.deepEqual(enLima(AHORA), { fecha: "2026-12-10", hora: 15, minuto: 0, isoDia: 4 });
  // 03:00 UTC del 11 = 22:00 del 10 en Lima
  assert.equal(enLima(new Date("2026-12-11T03:00:00Z")).fecha, "2026-12-10");
});

test("seleccionar: solo lo que vence en la ventana y no se mandó", () => {
  const tareas = [
    { id: "a", titulo: " Pagar luz ", recordar_en: "2026-12-10T19:55:00Z" }, // 5 min atrás: sí
    { id: "b", titulo: "Vieja", recordar_en: "2026-12-10T19:40:00Z" }, // 20 min atrás: no
    { id: "c", titulo: "Futura", recordar_en: "2026-12-10T20:05:00Z" }, // +5 min: no
    { id: "d", titulo: "Borde", recordar_en: "2026-12-10T20:01:00Z" }, // +60 s (grace): sí
    { id: "e", titulo: "Ya enviada", recordar_en: "2026-12-10T19:59:00Z" },
  ];
  const enviados = new Set([claveRecordatorio("tarea", "e", new Date("2026-12-10T19:59:00Z"))]);
  const eventos = [
    { id: "x", titulo: "Clase", recordar_en: "2026-12-10T19:58:00Z", inicia_en: "2026-12-10T20:10:00Z" },
  ];
  const r = seleccionar(tareas, eventos, enviados, AHORA);
  assert.deepEqual(r.map((x) => x.payload), ["tarea:a", "tarea:d", "evento:x"]);
  assert.equal(r[0].titulo, "Pagar luz");
  assert.equal(r[2].cuerpo, "Empieza a las 15:10.");
});

test("cuerpoEvento prefiere la ubicación", () => {
  assert.equal(cuerpoEvento(AHORA, "Aula 301"), "Aula 301");
  assert.equal(cuerpoEvento(null, null), "Tu evento está por empezar.");
});

test("ritualesDue: hora pasada dentro de 2 h, no enviado, día correcto", () => {
  const configs = [
    { ritual: "briefing", activo: true, hora: 8, minuto: 0, dia_semana: null }, // 7 h atrás: no
    { ritual: "almuerzo", activo: true, hora: 14, minuto: 30, dia_semana: null }, // 30 min: sí
    { ritual: "cierre", activo: true, hora: 22, minuto: 0, dia_semana: null }, // futuro: no
    { ritual: "repaso", activo: true, hora: 14, minuto: 0, dia_semana: 7 }, // domingo: no
    { ritual: "jueves", activo: true, hora: 14, minuto: 0, dia_semana: 4 }, // jueves: sí
    { ritual: "apagado", activo: false, hora: 14, minuto: 0, dia_semana: null },
  ];
  assert.deepEqual(ritualesDue(configs, new Set(), AHORA), ["almuerzo", "jueves"]);
  assert.deepEqual(ritualesDue(configs, new Set(["almuerzo"]), AHORA), ["jueves"]);
});

test("fechaDedup: hoy si es diario, el lunes si es semanal", () => {
  const local = enLima(AHORA);
  assert.equal(fechaDedup({ dia_semana: null }, local), "2026-12-10");
  assert.equal(fechaDedup({ dia_semana: 7 }, local), "2026-12-07");
});

test("resumenCierre y contarSet", () => {
  assert.deepEqual(contarSet([{ estado: "hecho" }, { estado: "aceptado" }, { estado: "propuesto" }]), [1, 2]);
  assert.equal(resumenCierre(2, 2)[0], "Set cerrado");
  assert.match(resumenCierre(1, 3)[1], /Cerraste 1 de 3/);
  assert.match(resumenCierre(0, 0)[1], /3 cosas que sí hiciste/);
});

test("contarHoy cuenta en fecha de Lima", () => {
  const filas = [
    { inicia_en: "2026-12-11T03:00:00Z" }, // 22:00 del 10 en Lima: hoy
    { inicia_en: "2026-12-11T06:00:00Z" }, // 01:00 del 11: no
  ];
  assert.equal(contarHoy(filas, "inicia_en", AHORA), 1);
});

test("intervaloNudge: curva de intensidad", () => {
  assert.equal(intervaloNudge(2 * HORA), 45 * MIN);
  assert.equal(intervaloNudge(5 * HORA), 90 * MIN);
  assert.equal(intervaloNudge(20 * HORA), 4 * HORA);
  assert.equal(intervaloNudge(48 * HORA), 12 * HORA);
  assert.equal(intervaloNudge(100 * HORA), 24 * HORA);
  assert.equal(intervaloNudge(-25 * HORA), null);
  assert.equal(intervaloNudge(10 * MIN, true), 1 * MIN);
});

test("permitidoAhora: silencio que cruza medianoche y disponibilidad", () => {
  const cfg = { silencio_inicio: 22, silencio_fin: 8, disponibilidad: { "4": { activo: true, inicio: 9, fin: 18 } } };
  assert.equal(permitidoAhora(enLima(AHORA), cfg), true); // 15:00
  assert.equal(permitidoAhora(enLima(new Date("2026-12-11T04:00:00Z")), cfg), false); // 23:00
  assert.equal(permitidoAhora(enLima(new Date("2026-12-10T13:30:00Z")), cfg), false); // 8:30 < 9
});

test("nudgesDue respeta el intervalo desde el último envío y rota el texto", () => {
  const tareas = [
    { id: "t1", titulo: "Informe", vence_en: "2026-12-10T22:00:00Z" }, // 2 h: cada 45 min
    { id: "t2", titulo: "Ensayo", vence_en: "2026-12-10T22:00:00Z" },
  ];
  const envios = [
    { tarea_id: "t1", momento: "2026-12-10T19:30:00Z" }, // hace 30 min: aún no
    { tarea_id: "t2", momento: "2026-12-10T19:00:00Z" }, // hace 60 min: sí
  ];
  const r = nudgesDue(tareas, envios, AHORA, false);
  assert.deepEqual(r.map((n) => n.tareaId), ["t2"]);
  assert.equal(r[0].cuerpo, textoNudge("Ensayo", 2 * HORA, 1)[1]);
});

test("momentoMinuto trunca a minuto UTC", () => {
  assert.equal(momentoMinuto(new Date("2026-12-10T20:00:42.500Z")), "2026-12-10T20:00:00Z");
});

test("ningún texto lleva emojis", () => {
  const emoji = /\p{Extended_Pictographic}/u;
  for (let n = 0; n < 12; n++) {
    assert.ok(!emoji.test(textoNudge("x", HORA, n)[1]));
    assert.ok(!emoji.test(textoNudge("x", 10 * HORA, n)[1]));
  }
  assert.ok(!emoji.test(resumenCierre(1, 2).join(" ")));
});

// AHORA = 15:00 del 10-dic-2026 en Lima. 23:59 de Lima del 10 = 04:59Z del 11.
test("textoBriefing nombra hasta tres y luego 'y N más'", () => {
  const tareas = ["a", "b", "c", "d"].map((x) => ({ titulo: `Tarea ${x}`, vence_en: "2026-12-11T04:59:00Z" }));
  const eventos = [{ titulo: "Cumpleaños de Ana", inicia_en: "2026-12-10T05:00:00Z", todo_el_dia: true }];
  assert.deepEqual(textoBriefing(tareas, eventos, AHORA), [
    "Buenos días",
    "Hoy: Cumpleaños de Ana, Tarea a, Tarea b y 2 más.",
  ]);
});

test("textoBriefing: una tarea con nombre y el primer evento con hora", () => {
  const r = textoBriefing(
    [{ titulo: "Informe", vence_en: "2026-12-11T04:59:00Z" }],
    [{ titulo: "Clase", inicia_en: "2026-12-10T14:00:00Z", todo_el_dia: false }],
    AHORA,
  );
  assert.equal(r[1], "Hoy: Informe. Lo primero: Clase a las 09:00.");
  assert.ok(!/1 tarea/.test(r[1]));
});

test("textoBriefing no nombra repetidos de Google, bloques ni descansos", () => {
  const ev = (titulo: string, extra: Record<string, unknown> = {}) => ({
    titulo, inicia_en: "2026-12-10T05:00:00Z", todo_el_dia: true, ...extra,
  });
  const r = textoBriefing([], [
    ev("Gimnasio", { external_id: "abc_20261210" }),
    ev("Viaje", { termina_en: "2026-12-12T05:00:00Z" }),
    ev("DOMINGO descanso"),
    ev("A DORMIR"),
  ], AHORA);
  assert.match(r[1], /nada agendado/);
  assert.equal(esDiaEspecial(ev("Examen de cálculo")), true);
});

test("textoBriefing en el cruce de medianoche cuenta el día de Lima", () => {
  // 23:30 del 10 en Lima (04:30Z del 11): la de 23:59 del 10 es de hoy.
  const noche = new Date("2026-12-11T04:30:00Z");
  const r = textoBriefing([{ titulo: "X", vence_en: "2026-12-11T04:59:00Z" }], [], noche);
  assert.equal(r[1], "Hoy: X.");
  const manana = new Date("2026-12-11T05:30:00Z"); // 00:30 del 11
  assert.match(textoBriefing([{ titulo: "X", vence_en: "2026-12-11T04:59:00Z" }], [], manana)[1], /nada agendado/);
});

test("pendientesDeHoy: lo de hoy sin hora entra al cierre", () => {
  const t = [
    { titulo: "Llamar al banco", vence_en: "2026-12-11T04:59:00Z" }, // hoy sin hora
    { titulo: "Con hora", vence_en: "2026-12-10T20:00:00Z" },
  ];
  assert.equal(pendientesDeHoy(t, AHORA), "Te quedó Llamar al banco: pásala a mañana o suéltala.");
  assert.equal(pendientesDeHoy([], AHORA), "");
  assert.equal(enumerar(["a", "b"]), "a y b");
});

// Hecha, movida o borrada en el OTRO teléfono: el push lee la base de ese
// minuto, así que no avisa (o avisa a la hora nueva).
test("seleccionar: lo hecho, borrado o movido en otro teléfono no avisa", () => {
  const r = "2026-12-10T20:00:00Z"; // = AHORA
  const tareas = [
    { id: "hecha", titulo: "A", recordar_en: r, completada: true },
    { id: "papelera", titulo: "B", recordar_en: r, eliminado_en: "2026-12-10T19:00:00Z" },
    { id: "archivada", titulo: "C", recordar_en: r, archivada_en: "2026-12-10T19:00:00Z" },
    { id: "movida", titulo: "D", recordar_en: "2026-12-11T14:00:00Z" }, // mañana 9:00
    { id: "viva", titulo: "E", recordar_en: r, completada: false },
  ];
  const eventos = [
    { id: "ev-borrado", titulo: "F", recordar_en: r, eliminado_en: "2026-12-10T19:00:00Z" },
  ];
  const ids = seleccionar(tareas, eventos, new Set(), AHORA).map((x) => x.entidadId);
  assert.deepEqual(ids, ["viva"]);
  // La movida avisa a su hora nueva, no a la vieja.
  const manana = new Date("2026-12-11T14:00:00Z");
  assert.deepEqual(seleccionar(tareas, [], new Set(), manana).map((x) => x.entidadId), ["movida"]);
});
