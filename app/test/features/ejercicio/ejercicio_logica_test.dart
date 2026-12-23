import 'package:flutter_test/flutter_test.dart';
import 'package:matix/features/ejercicio/domain/entreno_hoy.dart';
import 'package:matix/features/ejercicio/domain/entreno_vivo.dart';
import 'package:matix/features/ejercicio/domain/historial.dart';
import 'package:matix/features/ejercicio/domain/meta_ejercicio.dart';
import 'package:matix/features/ejercicio/domain/plan_semanal.dart';
import 'package:matix/features/ejercicio/domain/plantillas.dart';
import 'package:matix/features/ejercicio/domain/progresiones.dart';
import 'package:matix/features/ejercicio/domain/rutina.dart';
import 'package:matix/features/ejercicio/domain/sesion.dart';
import 'package:matix/features/ejercicio/domain/temporizador.dart';
import 'package:matix/features/metas/domain/resumen_meta.dart';

DateTime d(int y, int m, int day, [int h = 0, int min = 0]) =>
    DateTime.utc(y, m, day, h, min);

// 14-dic-2026 es lunes.
final lunes = d(2026, 12, 14);

PlanSemanal planLMV({int hora = 7}) => PlanSemanal([
  DiaPlan(dia: 1, rutinaId: 'r1', hora: hora),
  const DiaPlan(dia: 3, rutinaId: 'r2'),
  DiaPlan(dia: 5, tipo: TipoDia.box, hora: 18, minuto: 30),
]);

void main() {
  group('progresiones', () {
    test('las claves son únicas y cada nivel tiene meta', () {
      final claves = progresiones.map((p) => p.clave).toSet();
      expect(claves.length, progresiones.length);
      for (final p in progresiones) {
        expect(p.niveles, isNotEmpty);
        for (final n in p.niveles) {
          expect(n.meta, greaterThan(0));
        }
      }
    });

    test('flexiones: inclinadas → normales → diamante → arquero', () {
      final p = progresionDe('flexion')!;
      final nombres = p.niveles.map((n) => n.nombre).toList();
      expect(
        nombres.indexOf('Flexión inclinada') <
            nombres.indexOf('Flexión normal'),
        isTrue,
      );
      expect(
        nombres.indexOf('Flexión diamante') <
            nombres.indexOf('Flexión arquero'),
        isTrue,
      );
      expect(p.esPorLado(nombres.indexOf('Flexión arquero')), isTrue);
    });

    test('sugiere subir solo si todas las series llegan a la meta', () {
      // Flexión normal: 3 × 15.
      const bien = [
        SerieHecha(reps: 15),
        SerieHecha(reps: 16),
        SerieHecha(reps: 15),
      ];
      const casi = [
        SerieHecha(reps: 15),
        SerieHecha(reps: 14),
        SerieHecha(reps: 15),
      ];
      const pocas = [SerieHecha(reps: 20), SerieHecha(reps: 20)];
      final s = sugerirSubida('flexion', 2, bien);
      expect(s, isNotNull);
      expect(s!.hacia, 3);
      expect(s.texto, contains('Flexión diamante'));
      expect(sugerirSubida('flexion', 2, casi), isNull);
      expect(sugerirSubida('flexion', 2, pocas), isNull);
    });

    test('cuenta las mejores series aunque haga de más', () {
      const series = [
        SerieHecha(reps: 8),
        SerieHecha(reps: 15),
        SerieHecha(reps: 15),
        SerieHecha(reps: 15),
      ];
      expect(sugerirSubida('flexion', 2, series), isNotNull);
    });

    test('en el último nivel no sugiere nada', () {
      final p = progresionDe('fondo')!;
      expect(
        sugerirSubida('fondo', p.ultimo, const [
          SerieHecha(reps: 99),
          SerieHecha(reps: 99),
          SerieHecha(reps: 99),
          SerieHecha(reps: 99),
        ]),
        isNull,
      );
    });

    test('las de tiempo miden segundos', () {
      // Tuck front lever: 3 × 15 s.
      const s = [
        SerieHecha(segundos: 15),
        SerieHecha(segundos: 18),
        SerieHecha(segundos: 15),
      ];
      expect(sugerirSubida('frontlever', 0, s), isNotNull);
      expect(
        sugerirSubida('frontlever', 0, const [SerieHecha(reps: 50)]),
        isNull,
      );
    });

    test('resolverEjercicio toma el nombre del nivel del usuario', () {
      const e = EjercicioRutina(
        nombre: 'Flexiones',
        repsMin: 8,
        repsMax: 15,
        progresion: 'flexion',
      );
      final r = resolverEjercicio(e, {'flexion': 3});
      expect(r.nombre, 'Flexión diamante');
      expect(r.nivel, 3);
      expect(r.repsMax, 12);
      // Nivel fijo en la rutina manda sobre el del usuario.
      const f = EjercicioRutina(nombre: 'x', progresion: 'flexion', nivel: 0);
      expect(resolverEjercicio(f, {'flexion': 3}).nombre, 'Flexión en pared');
    });
  });

  group('plantillas y rutinas', () {
    test('hay empuje, tirón, piernas, core y cuerpo completo', () {
      final enfoques = plantillasBasicas.map((p) => p.rutina.enfoque).toSet();
      expect(
        enfoques,
        containsAll(Enfoque.values.where((e) => e != Enfoque.otro)),
      );
      expect(plantillasBloque2.length, 6);
    });

    test('las progresiones de las plantillas existen', () {
      for (final p in todasLasPlantillas) {
        for (final e in p.rutina.ejercicios) {
          if (e.progresion != null) {
            expect(progresionDe(e.progresion), isNotNull, reason: e.nombre);
          }
        }
      }
    });

    test('rutina ida y vuelta por json', () {
      final r = plantillaDe('b2_tiron_fuerte')!.paraGuardar(orden: 2);
      final fila = r.toFila();
      final de = Rutina.fromJson({...fila, 'id': 'x'});
      expect(de.nombre, 'Tirón fuerte');
      expect(de.plantilla, 'b2_tiron_fuerte');
      expect(de.ejercicios.length, r.ejercicios.length);
      expect(de.ejercicios.first.lastre, isTrue);
      expect(de.ejercicios.first.prescripcion, '6 × 3-5');
      expect(de.ejercicios.last.tipo, TipoEjercicio.tiempo);
      expect(de.minutosEstimados, greaterThan(20));
      expect(de.minutosEstimados % 5, 0);
    });

    test('json raro no revienta', () {
      final e = EjercicioRutina.fromJson({
        'series': '4',
        'reps_min': 99.4,
        'tipo': '??',
      });
      expect(e.series, 4);
      expect(e.repsMin, 99);
      expect(e.tipo, TipoEjercicio.reps);
      expect(e.nombre, 'Ejercicio');
    });
  });

  group('plan semanal (hora de Lima)', () {
    test('qué toca cada día', () {
      final p = planLMV();
      expect(p.diasPorSemana, 3);
      expect(p.queToca(lunes)!.rutinaId, 'r1');
      expect(p.tocaEl(lunes.add(const Duration(days: 1))), isFalse);
      expect(p.queToca(lunes.add(const Duration(days: 4)))!.tipo, TipoDia.box);
    });

    test('próximos entrenos con hora, saltando los que ya pasaron', () {
      final p = planLMV();
      // Lunes 8:00 am en Lima: el de las 7 ya pasó.
      final xs = p.proximos(d(2026, 12, 14, 8), n: 3);
      expect(xs.first.cuando, d(2026, 12, 18, 18, 30)); // viernes box
      expect(xs[1].cuando, d(2026, 12, 21, 7)); // lunes siguiente
      // El miércoles no tiene hora: no cuenta para avisos.
      expect(xs.any((x) => x.cuando.weekday == 3), isFalse);
      // Lunes 6:00: todavía entra el de hoy.
      expect(p.proximos(d(2026, 12, 14, 6)).first.cuando, d(2026, 12, 14, 7));
    });

    test('fila de la base ida y vuelta', () {
      const dp = DiaPlan(
        dia: 5,
        tipo: TipoDia.box,
        rutinaId: 'r',
        hora: 18,
        minuto: 30,
      );
      final f = dp.toFila();
      expect(f['hora'], '18:30:00');
      expect(f['rutina_id'], isNull); // box no lleva rutina
      final de = DiaPlan.fromJson(f);
      expect(de.hora, 18);
      expect(de.minuto, 30);
      expect(de.horaTexto, '6:30 pm');
    });

    test('formato de hora', () {
      expect(formatoHora(0, 5), '12:05 am');
      expect(formatoHora(12, 0), '12:00 pm');
      expect(formatoHora(7, 0), '7:00 am');
    });
  });

  group('racha y progreso', () {
    test('descansar en día libre no corta la racha', () {
      final p = planLMV();
      // Lun 7, mié 9, vie 11 y lun 14 entrenó. Hoy lun 14.
      final dias = {
        d(2026, 12, 7),
        d(2026, 12, 9),
        d(2026, 12, 11),
        d(2026, 12, 14),
      };
      expect(rachaEntrenos(dias, p, d(2026, 12, 14, 20)), 4);
    });

    test('faltar un día del plan la corta', () {
      final p = planLMV();
      // Faltó el miércoles 9.
      final dias = {d(2026, 12, 7), d(2026, 12, 11), d(2026, 12, 14)};
      expect(rachaEntrenos(dias, p, d(2026, 12, 14, 20)), 2);
    });

    test('hoy pendiente no corta todavía', () {
      final p = planLMV();
      final dias = {d(2026, 12, 9), d(2026, 12, 11)};
      expect(rachaEntrenos(dias, p, d(2026, 12, 14, 6)), 2);
    });

    test('entrenar en día libre suma', () {
      final p = planLMV();
      final dias = {d(2026, 12, 11), d(2026, 12, 12), d(2026, 12, 14)};
      expect(rachaEntrenos(dias, p, d(2026, 12, 14, 20)), 3);
    });

    test('sin plan cuenta días seguidos', () {
      final dias = {d(2026, 12, 12), d(2026, 12, 13), d(2026, 12, 14)};
      expect(rachaEntrenos(dias, PlanSemanal.vacio, d(2026, 12, 14, 20)), 3);
      expect(
        rachaEntrenos({d(2026, 12, 12)}, PlanSemanal.vacio, d(2026, 12, 14)),
        0,
      );
    });

    test('semanas cumplidas', () {
      final dias = {
        d(2026, 11, 30), d(2026, 12, 2), d(2026, 12, 4), // semana del 30-nov: 3
        d(2026, 12, 7), d(2026, 12, 9), d(2026, 12, 10), // semana del 7: 3
        d(2026, 12, 14), // en curso: 1
      };
      expect(semanasCumplidas(dias, 3, d(2026, 12, 14)), 2);
      expect(semanasCumplidas(dias, 1, d(2026, 12, 14)), 3);
      expect(entrenosDeLaSemana(dias, d(2026, 12, 16)), 1);
    });

    Sesion ses(DateTime dia, List<SerieRegistrada> s) =>
        Sesion(dia: dia, series: s);

    test('volumen semanal y récords', () {
      final antes = [
        ses(d(2026, 12, 7), const [
          SerieRegistrada(ejercicio: 'Dominada', reps: 10),
          SerieRegistrada(ejercicio: 'Dominada', serie: 2, reps: 8),
          SerieRegistrada(ejercicio: 'Fondo lastrado', reps: 6, lastreKg: 10),
          SerieRegistrada(ejercicio: 'L-sit', segundos: 20),
        ]),
      ];
      final nueva = ses(d(2026, 12, 14), const [
        SerieRegistrada(ejercicio: 'Dominada', reps: 12),
        SerieRegistrada(ejercicio: 'Fondo lastrado', reps: 5, lastreKg: 12.5),
        SerieRegistrada(ejercicio: 'L-sit', segundos: 18),
        SerieRegistrada(ejercicio: 'Pistol squat', reps: 5),
      ]);
      final rs = recordsNuevos(antes, nueva);
      expect(rs, contains('Dominada: 12 reps (antes 10)'));
      expect(rs, contains('Fondo lastrado: +12.5 kg (antes 10)'));
      expect(rs.any((r) => r.startsWith('L-sit')), isFalse);
      expect(rs.any((r) => r.startsWith('Pistol')), isFalse); // estreno
      final rec = records([...antes, nueva]);
      expect(rec['Dominada']!.maxReps, 12);
      expect(rec['Dominada']!.mejorSesionReps, 18);
      expect(rec['Fondo lastrado']!.texto, '+12.5 kg · 6 reps');
      final vol = volumenSemanal(
        [...antes, nueva],
        d(2026, 12, 15),
        semanas: 2,
      );
      expect(vol.map((v) => v.reps).toList(), [24, 22]);
      expect(vol.last.lunes, lunes);
      expect(ultimaVez([...antes, nueva], 'Dominada').single.reps, 12);
    });
  });

  group('temporizadores', () {
    test('descanso contra el reloj', () {
      final ini = DateTime.utc(2026, 12, 14, 12);
      final dz = Descanso(inicio: ini, duracion: const Duration(seconds: 90));
      final t = ini.add(const Duration(seconds: 30));
      expect(dz.restante(t), const Duration(seconds: 60));
      expect(mmss(dz.restante(t)), '1:00');
      expect(dz.progreso(t), closeTo(1 / 3, 0.001));
      expect(dz.terminado(ini.add(const Duration(seconds: 90))), isTrue);
      expect(dz.restante(ini.add(const Duration(hours: 1))), Duration.zero);
      expect(dz.ajustar(t, 30).fin, ini.add(const Duration(seconds: 120)));
      // Restar más de lo que queda lo deja en "ya".
      expect(dz.ajustar(t, -300).terminado(t), isTrue);
    });

    test('rounds: preparación, round, descanso y fin', () {
      const c = ConfigRounds(roundSeg: 180, descansoSeg: 60, rounds: 3);
      expect(c.total, const Duration(seconds: 10 + 540 + 120));
      var e = estadoRounds(c, const Duration(seconds: 5));
      expect(e.fase, FaseRound.preparacion);
      e = estadoRounds(c, const Duration(seconds: 10));
      expect(
        (e.fase, e.round, e.restante.inSeconds),
        (FaseRound.round, 1, 180),
      );
      e = estadoRounds(c, const Duration(seconds: 10 + 175));
      expect(e.ultimos(10), isTrue);
      e = estadoRounds(c, const Duration(seconds: 10 + 180 + 30));
      expect(
        (e.fase, e.round, e.restante.inSeconds),
        (FaseRound.descanso, 2, 30),
      );
      e = estadoRounds(c, const Duration(seconds: 10 + 240 + 1));
      expect((e.fase, e.round), (FaseRound.round, 2));
      e = estadoRounds(c, c.total);
      expect(e.fase, FaseRound.terminado);
      expect(roundsHechos(c, const Duration(seconds: 10 + 240 + 1)), 1);
      expect(roundsHechos(c, c.total), 3);
    });

    test('campanas de rounds', () {
      const c = ConfigRounds(roundSeg: 180, descansoSeg: 60, rounds: 2);
      final ini = DateTime.utc(2026, 12, 14, 18);
      final cs = campanasRounds(c, ini);
      expect(cs.map((x) => x.tipo).toList(), [
        TipoCampana.inicioRound,
        TipoCampana.ultimosSegundos,
        TipoCampana.finRound,
        TipoCampana.inicioRound,
        TipoCampana.ultimosSegundos,
        TipoCampana.finTodo,
      ]);
      expect(cs.first.cuando, ini.add(const Duration(seconds: 10)));
      expect(cs[1].cuando, ini.add(const Duration(seconds: 180)));
      expect(cs[3].cuando, ini.add(const Duration(seconds: 250)));
      expect(cs.last.cuando, ini.add(c.total));
      expect(cs.last.titulo, 'Terminaste');
    });
  });

  group('entreno en vivo', () {
    const ejs = [
      EjercicioRutina(
        nombre: 'Dominada',
        series: 2,
        repsMax: 10,
        descansoSeg: 120,
      ),
      EjercicioRutina(
        nombre: 'Plancha',
        tipo: TipoEjercicio.tiempo,
        series: 1,
        segundos: 45,
        descansoSeg: 60,
      ),
    ];

    test('registrar avanza series y ejercicios con descanso', () {
      final t0 = DateTime.utc(2026, 12, 14, 12);
      var v = EntrenoVivo.empezar('Tirón', ejs, t0);
      expect(v.textoSerie, 'Serie 1 de 2');
      v = v.registrar(t0, reps: 9);
      expect(v.serie, 2);
      expect(v.descanso!.duracion, const Duration(seconds: 120));
      v = v.registrar(t0, reps: 8);
      expect(v.actual!.nombre, 'Plancha');
      expect(v.serie, 1);
      v = v.registrar(t0, segundos: 50, reps: 3);
      expect(v.terminado, isTrue);
      expect(v.descanso, isNull); // tras la última no hay descanso
      expect(v.registros.last.segundos, 50);
      expect(v.registros.last.reps, isNull);
      expect(v.progreso, 1);
      final s = v.aSesion(t0.add(const Duration(minutes: 20)), d(2026, 12, 14));
      expect(s.minutos, 20);
      expect(s.totalReps, 17);
    });

    test('deshacer vuelve a la serie', () {
      final t0 = DateTime.utc(2026, 12, 14, 12);
      var v = EntrenoVivo.empezar(
        'Tirón',
        ejs,
        t0,
      ).registrar(t0, reps: 9).registrar(t0, reps: 8);
      v = v.deshacer();
      expect(v.actual!.nombre, 'Dominada');
      expect(v.serie, 2);
      expect(v.registros.length, 1);
      expect(v.descanso, isNull);
      expect(v.saltarEjercicio().actual!.nombre, 'Plancha');
      expect(v.terminar().terminado, isTrue);
    });

    test('valor inicial: la vez pasada o la meta', () {
      const e = EjercicioRutina(nombre: 'Dominada', repsMax: 10);
      expect(valorInicial(e, 1, const []), 10);
      const ult = [
        SerieRegistrada(ejercicio: 'Dominada', serie: 1, reps: 9),
        SerieRegistrada(ejercicio: 'Dominada', serie: 2, reps: 7),
      ];
      expect(valorInicial(e, 2, ult), 7);
      expect(valorInicial(e, 4, ult), 7);
    });
  });

  group('entreno de hoy, avisos y meta', () {
    final rutinas = [
      const Rutina(
        id: 'r1',
        nombre: 'Empuje',
        ejercicios: [EjercicioRutina(nombre: 'x')],
      ),
    ];

    test('hoy toca, pendiente y aviso que sube al pasar la hora', () {
      final h = entrenoDeHoy(
        plan: planLMV(),
        rutinas: rutinas,
        sesionesDeHoy: const [],
        ahoraLima: d(2026, 12, 14, 6),
      );
      expect(h.toca, isTrue);
      expect(h.pendiente, isTrue);
      expect(h.titulo, 'Empuje');
      expect(h.textoCorto, 'Hoy toca Empuje · 7:00 am');
      final a1 = avisosEjercicio(h, d(2026, 12, 14, 6));
      final a2 = avisosEjercicio(h, d(2026, 12, 14, 9));
      expect(a1.single.accion, 'Empezar');
      expect(a2.single.prioridad, greaterThan(a1.single.prioridad));
      expect(avisosEjercicio(h, d(2026, 12, 14, 22, 30)), isEmpty);
    });

    test('sin plan no es descanso: pide elegir el plan', () {
      final h = entrenoDeHoy(
        plan: PlanSemanal.vacio,
        rutinas: rutinas,
        sesionesDeHoy: const [],
        ahoraLima: d(2026, 12, 14, 9),
      );
      expect(h.sinPlan, isTrue);
      expect(h.textoCorto, 'Elige tu plan');
      // Con plan, el día libre sigue siendo descanso.
      final libre = entrenoDeHoy(
        plan: planLMV(),
        rutinas: rutinas,
        sesionesDeHoy: const [],
        ahoraLima: d(2026, 12, 15, 9),
      );
      expect(libre.sinPlan, isFalse);
      expect(libre.textoCorto, 'Descanso');
    });

    test('hecho no avisa; día libre es descanso; box sin rutina', () {
      final h = entrenoDeHoy(
        plan: planLMV(),
        rutinas: rutinas,
        sesionesDeHoy: [Sesion(dia: lunes, titulo: 'Empuje', minutos: 50)],
        ahoraLima: d(2026, 12, 14, 9),
      );
      expect(h.hecho, isTrue);
      expect(h.entrena, isTrue);
      expect(h.minutosEstimados, 50);
      expect(avisosEjercicio(h, d(2026, 12, 14, 9)), isEmpty);
      final libre = entrenoDeHoy(
        plan: planLMV(),
        rutinas: rutinas,
        sesionesDeHoy: const [],
        ahoraLima: d(2026, 12, 15, 9),
      );
      expect(libre.entrena, isFalse);
      expect(libre.textoCorto, 'Descanso');
      final box = entrenoDeHoy(
        plan: planLMV(),
        rutinas: rutinas,
        sesionesDeHoy: const [],
        ahoraLima: d(2026, 12, 18, 9),
      );
      expect((box.titulo, box.tipo), ('Box', TipoEntreno.box));
    });

    test('meta semanal: activar el plan un martes no deja atrasado', () {
      final p = planLMV(); // lunes, miércoles y viernes
      final m = metaEjercicio(
        plan: p,
        diasEntrenados: const {},
        ahoraLima: d(2026, 12, 15, 20), // martes
        racha: 0,
        planDesde: d(2026, 12, 15),
      )!;
      expect(m.titulo, 'Entrenar 3 veces por semana');
      expect(m.estado, EstadoAvanceMeta.enCamino);
      expect(m.progreso, 0);
      expect(
        m.detalle,
        'Llevas 0 de 2 esta semana (desde el martes, que activaste el plan); '
        'te faltan 2.',
      );
      // Activado el sábado: ya no quedan días del plan, arranca el lunes.
      final s = metaEjercicio(
        plan: p,
        diasEntrenados: const {},
        ahoraLima: d(2026, 12, 19, 9),
        racha: 0,
        planDesde: d(2026, 12, 19),
      )!;
      expect(s.estado, EstadoAvanceMeta.enCamino);
      expect(s.detalle, 'Tu plan arranca el lunes.');
      // La semana siguiente ya cuenta entera.
      final l = metaEjercicio(
        plan: p,
        diasEntrenados: const {},
        ahoraLima: d(2026, 12, 23, 9),
        racha: 0,
        planDesde: d(2026, 12, 15),
      )!;
      expect(l.detalle, 'Llevas 0 de 3 esta semana; te faltan 3.');
    });

    test('meta semanal: al día, atrasada, en riesgo y cumplida', () {
      final p = planLMV();
      // Miércoles 16, entrenó el lunes: al día (hoy toca y está a tiempo).
      var m = metaEjercicio(
        plan: p,
        diasEntrenados: {d(2026, 12, 14)},
        ahoraLima: d(2026, 12, 16, 8),
        racha: 1,
      )!;
      expect(m.estado, EstadoAvanceMeta.enCamino);
      expect(m.titulo, 'Entrenar 3 veces por semana');
      expect(m.detalle, 'Llevas 1 de 3 esta semana; te faltan 2.');
      expect(m.siguientePaso, 'Hoy toca entreno.');
      // Entrenar en un día libre en vez del lunes también vale.
      m = metaEjercicio(
        plan: p,
        diasEntrenados: {d(2026, 12, 15)},
        ahoraLima: d(2026, 12, 16, 8),
        racha: 1,
      )!;
      expect(m.estado, EstadoAvanceMeta.enCamino);
      // Jueves sin nada: solo queda el viernes del plan; necesita días libres.
      m = metaEjercicio(
        plan: p,
        diasEntrenados: const {},
        ahoraLima: d(2026, 12, 17, 8),
        racha: 0,
      )!;
      expect(m.estado, EstadoAvanceMeta.atrasada);
      expect(m.siguientePaso, 'El viernes toca entreno.');
      // Sábado sin nada: quedan 2 días y faltan 3.
      m = metaEjercicio(
        plan: p,
        diasEntrenados: const {},
        ahoraLima: d(2026, 12, 19, 8),
        racha: 0,
      )!;
      expect(m.estado, EstadoAvanceMeta.enRiesgo);
      m = metaEjercicio(
        plan: p,
        diasEntrenados: {d(2026, 12, 14), d(2026, 12, 16), d(2026, 12, 18)},
        ahoraLima: d(2026, 12, 18, 20),
        racha: 5,
      )!;
      expect(m.estado, EstadoAvanceMeta.adelantada);
      expect(m.progreso, 1);
      expect(m.detalle, 'Semana cumplida: 3 de 3. Racha: 5 entrenos.');
      expect(m.siguientePaso, isNull);
      expect(
        metaEjercicio(
          plan: PlanSemanal.vacio,
          diasEntrenados: const {},
          ahoraLima: lunes,
          racha: 0,
        ),
        isNull,
      );
    });

    test('el domingo ya entrenado no cuenta días que no quedan', () {
      final m = metaEjercicio(
        plan: PlanSemanal([const DiaPlan(dia: 7)]),
        diasEntrenados: {d(2026, 12, 20)},
        ahoraLima: d(2026, 12, 20, 10),
        racha: 1,
      )!;
      expect(m.estado, EstadoAvanceMeta.adelantada);
    });
  });

  group('avance de progresiones', () {
    final flex = progresionDe('flexion')!;
    SerieRegistrada f(int reps, {int nivel = 3}) => SerieRegistrada(
      ejercicio: 'Flexión diamante',
      progresion: 'flexion',
      nivel: nivel,
      reps: reps,
    );

    test('sin series del nivel: sin datos', () {
      final a = avanceProgresion(flex, 3, const []);
      expect(a.estado, EstadoProgresion.sinDatos);
      expect(a.valor, 0);
      expect(a.detalle, 'Flexión diamante · meta 3 × 12');
    });

    test('al 80 % o más: casi subes; menos: en camino', () {
      final casi = avanceProgresion(flex, 3, [
        Sesion(dia: lunes, series: [f(12), f(10), f(9)]),
      ]);
      expect(casi.estado, EstadoProgresion.casiSubes);
      expect(casi.etiqueta, 'Casi subes');
      final lejos = avanceProgresion(flex, 3, [
        Sesion(dia: lunes, series: [f(6), f(5), f(4)]),
      ]);
      expect(lejos.estado, EstadoProgresion.enCamino);
      expect(lejos.valor, closeTo(15 / 36, 0.001));
    });

    test('cuenta la última sesión, y si cumplió toca subir', () {
      final a = avanceProgresion(flex, 3, [
        Sesion(dia: lunes, series: [f(4), f(4), f(4)]),
        Sesion(
          dia: lunes.add(const Duration(days: 2)),
          series: [f(12), f(13), f(12)],
        ),
      ]);
      expect(a.estado, EstadoProgresion.listo);
      expect(a.valor, 1);
      expect(a.etiqueta, 'Sube a Flexión arquero');
    });

    test('series de otro nivel no cuentan', () {
      final a = avanceProgresion(flex, 3, [
        Sesion(dia: lunes, series: [f(20, nivel: 2), f(20, nivel: 2)]),
      ]);
      expect(a.estado, EstadoProgresion.sinDatos);
    });

    test('etiqueta corta del día', () {
      const box = DiaPlan(dia: 1, tipo: TipoDia.box);
      const rut = DiaPlan(dia: 2, tipo: TipoDia.rutina);
      expect(etiquetaCortaDia(box, null, null), 'Box');
      expect(etiquetaCortaDia(rut, 'Empuje en casa', 'empuje'), 'Empuje');
      expect(etiquetaCortaDia(rut, 'Bloque2Fuerza', 'otro'), 'Bloque');
      expect(etiquetaCortaDia(rut, 'Día A', 'otro'), 'Día');
    });
  });
}
