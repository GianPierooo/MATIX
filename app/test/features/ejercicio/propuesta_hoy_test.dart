import 'package:flutter_test/flutter_test.dart';
import 'package:matix/features/ejercicio/domain/carrera.dart';
import 'package:matix/features/ejercicio/domain/plan_semanal.dart';
import 'package:matix/features/ejercicio/domain/progresiones.dart';
import 'package:matix/features/ejercicio/domain/propuesta_hoy.dart';
import 'package:matix/features/ejercicio/domain/rutina.dart';
import 'package:matix/features/ejercicio/domain/sesion.dart';

/// Lunes 7 de septiembre de 2026, 7 am (pared de Lima).
final lunes = DateTime.utc(2026, 9, 7, 7);
DateTime mas(int dias) => lunes.add(Duration(days: dias));

Sesion fuerza(
  DateTime dia, {
  Sensacion? s = Sensacion.bien,
  int? trote = 12,
  List<String> claves = const ['dominada', 'flexion'],
}) => Sesion(
  titulo: 'Trote y barras',
  dia: diaDe(dia),
  sensacion: s,
  carrera: trote == null ? null : Carrera(minutos: trote),
  series: [
    for (final (i, k) in claves.indexed)
      SerieRegistrada(
        ejercicio: progresionDe(k)!.nivel(2).nombre,
        progresion: k,
        nivel: 2,
        orden: i,
        reps: 8,
      ),
  ],
);

Sesion trote(DateTime dia, int min, {Sensacion? s = Sensacion.bien}) => Sesion(
  tipo: TipoSesion.otro,
  titulo: 'Trote suave',
  dia: diaDe(dia),
  sensacion: s,
  carrera: Carrera(minutos: min),
);

Sesion suave(DateTime dia) => Sesion(
  titulo: tituloMovilidad,
  dia: diaDe(dia),
  series: const [SerieRegistrada(ejercicio: 'Gato-camello', segundos: 45)],
);

Propuesta de(
  DateTime ahora, {
  List<Sesion> sesiones = const [],
  AjustesHoy ajustes = const AjustesHoy(),
  Duration? dormido = const Duration(hours: 7, minutes: 30),
  int? bloque = 2,
  Map<String, int> niveles = const {},
  List<Ocupado> ocupados = const [],
  DateTime? dormir,
  bool planActivo = false,
  Rutina? rutina,
}) => proponerHoy(
  ContextoHoy(
    ahora: ahora,
    sesiones: sesiones,
    ajustes: ajustes,
    dormido: dormido,
    bloque: bloque,
    niveles: niveles,
    ocupados: ocupados,
    horaDormir: dormir,
    planActivo: planActivo,
    rutinaPlan: rutina,
  ),
);

Set<Pilar> pilares(Propuesta p) => {
  for (final e in p.ejercicios) ?pilarDe(e.nombre, e.progresion),
};

void main() {
  group('primer día', () {
    test('sale trote y barras, y completa lo que falta', () {
      final p = de(lunes);
      expect(p.tipo, TipoPropuesta.fuerza);
      expect(p.titulo, 'Trote y barras');
      expect(p.ida, 7);
      expect(p.vuelta, 5);
      expect(pilares(p), Pilar.values.toSet());
      expect(p.ejercicios.first.nombre, 'Dominada');
      expect(p.ejercicios.every((e) => e.series <= 2), isTrue);
      expect(p.minutos, inInclusiveRange(24, 30));
      expect(p.motivo, contains('empuje, piernas y abdomen'));
    });

    test('dice lo que no sabe en vez de inventarlo', () {
      final p = de(lunes, dormido: null);
      expect(p.supuestos.join(), contains('No sé cuánto dormiste'));
      expect(p.supuestos.join(), contains('No tengo trotes tuyos'));
      expect(p.supuestos.join(), contains('niveles'));
    });

    test('sin bloque guardado parte de variantes más fáciles', () {
      final p = de(lunes, bloque: null);
      expect(p.ejercicios.first.nombre, 'Remo australiano');
      expect(p.ejercicios.any((e) => e.nombre == 'Flexión inclinada'), isTrue);
    });
  });

  group('tiempo y lugar', () {
    test('15, 30 y 45 minutos entran en lo pedido', () {
      final base = [for (var i = 1; i < 6; i++) fuerza(mas(-i * 3), trote: 20)];
      int ultimo = 0;
      for (final m in [15, 30, 45]) {
        final p = de(
          lunes,
          sesiones: base,
          ajustes: AjustesHoy(minutos: m),
        );
        expect(p.minutos, lessThanOrEqualTo(m), reason: '$m');
        expect(p.minutos, greaterThan(ultimo));
        ultimo = p.minutos;
      }
    });

    test('en casa no hay barras ni trote, y lo explica', () {
      final p = de(lunes, ajustes: const AjustesHoy(lugar: Lugar.casa));
      expect(p.trote, 0);
      expect(pilares(p), isNot(contains(Pilar.barras)));
      expect(p.ejercicios.any((e) => e.nombre.contains('colgado')), isFalse);
      expect(p.ejercicios.any((e) => e.nombre.contains('paralelas')), isFalse);
      expect(p.motivo, contains('Sin barras'));
    });

    test('solo barras no trota ni propone piernas', () {
      final p = de(lunes, ajustes: const AjustesHoy(solo: Solo.barras));
      expect(p.trote, 0);
      expect(p.titulo, 'Barras');
      expect(pilares(p), isNot(contains(Pilar.piernas)));
    });

    test('solo trote vale aunque tocara fuerza', () {
      final p = de(lunes, ajustes: const AjustesHoy(solo: Solo.trote));
      expect(p.tipo, TipoPropuesta.trote);
      expect(p.ida, troteInicial);
    });
  });

  group('cómo llegas', () {
    test('cansado: la mitad de series', () {
      final s = [fuerza(mas(-3)), fuerza(mas(-6)), fuerza(mas(-9))];
      final normal = de(lunes, sesiones: s);
      final cansado = de(
        lunes,
        sesiones: s,
        ajustes: const AjustesHoy(cansado: true),
      );
      int total(Propuesta p) => p.ejercicios.fold(0, (a, e) => a + e.series);
      expect(total(cansado), lessThan(total(normal)));
      expect(cansado.trote, lessThan(normal.trote));
      expect(cansado.motivo, contains('cansado'));
    });

    test('menos de 6 h ligera; menos de 5 h, solo movilidad', () {
      final p = de(lunes, dormido: const Duration(hours: 5, minutes: 30));
      expect(p.tipo, TipoPropuesta.fuerza);
      expect(p.motivo, contains('mitad de series'));
      expect(
        de(lunes, dormido: const Duration(hours: 4)).tipo,
        TipoPropuesta.suave,
      );
    });

    test('hoy no puedo: descanso y mañana sigue tocando', () {
      final p = de(lunes, ajustes: const AjustesHoy(noPuedo: true));
      expect(p.tipo, TipoPropuesta.descanso);
      expect(p.motivo, contains('mañana'));
      expect(de(mas(1)).tipo, TipoPropuesta.fuerza);
    });

    test('la última dura baja series; la fácil suma una', () {
      List<Sesion> h(Sensacion x) => [
        fuerza(mas(-2), s: x),
        fuerza(mas(-5)),
        fuerza(mas(-8)),
      ];
      final bien = de(lunes, sesiones: h(Sensacion.bien));
      final duro = de(lunes, sesiones: h(Sensacion.duro));
      final facil = de(lunes, sesiones: h(Sensacion.facil));
      expect(duro.ejercicios.every((e) => e.series <= 2), isTrue);
      expect(facil.ejercicios.first.series, bien.ejercicios.first.series + 1);
    });

    test('ayer duro: hoy suave', () {
      final p = de(lunes, sesiones: [fuerza(mas(-1), s: Sensacion.duro)]);
      expect(p.tipo, TipoPropuesta.suave);
      expect(p.motivo, contains('Ayer te costó'));
    });
  });

  group('lo que ya hiciste', () {
    test('ayer fuerza: hoy trote suave', () {
      final p = de(lunes, sesiones: [fuerza(mas(-1))]);
      expect(p.tipo, TipoPropuesta.trote);
      expect(p.trote, 13); // 12 min más 10 %.
    });

    test('tres días seguidos: movilidad', () {
      final p = de(
        lunes,
        sesiones: [fuerza(mas(-1)), trote(mas(-2), 15), fuerza(mas(-3))],
      );
      expect(p.tipo, TipoPropuesta.suave);
      expect(p.motivo, contains('3 días seguidos'));
    });

    test('la movilidad no cuenta como día seguido', () {
      final p = de(
        lunes,
        sesiones: [suave(mas(-1)), fuerza(mas(-2)), fuerza(mas(-3))],
      );
      expect(p.tipo, TipoPropuesta.fuerza);
    });

    test('vuelta tras una pausa: menos series y trote corto', () {
      final p = de(lunes, sesiones: [fuerza(mas(-16), trote: 20)]);
      expect(p.motivo, contains('Pasaron 16 días'));
      expect(p.ejercicios.every((e) => e.series <= 2), isTrue);
      expect(p.trote, lessThanOrEqualTo(14));
    });

    test('más de un mes sin trotar: vuelve al inicio', () {
      final t = topeTrote([trote(mas(-40), 40)], lunes);
      expect(t.minutos, troteInicial);
      expect(t.supuesto, isTrue);
    });

    test('el trote nunca sube más de 10 % sobre el más largo del mes', () {
      for (var m = 10; m <= 50; m++) {
        final t = topeTrote([trote(mas(-2), m)], lunes);
        expect(t.minutos, lessThanOrEqualTo((m * 11 / 10).floor()));
      }
      expect(
        topeTrote([trote(mas(-2), 20, s: Sensacion.duro)], lunes).minutos,
        18,
      );
    });

    test('lo que menos tocaste pasa primero', () {
      final hechos = diasHechos([
        fuerza(mas(-2), claves: ['dominada', 'flexion', 'plancha']),
      ]);
      expect(pilaresPorDeuda(hechos, lunes).first, Pilar.piernas);
    });

    test('lo de hoy no cambia la propuesta de hoy', () {
      expect(de(lunes, sesiones: [fuerza(lunes)]).tipo, TipoPropuesta.fuerza);
    });

    test('una serie sin repeticiones cuenta como hecha', () {
      final h = diasHechos([
        Sesion(
          dia: diaDe(lunes),
          series: const [
            SerieRegistrada(ejercicio: 'Dominada', progresion: 'dominada'),
          ],
        ),
      ]);
      expect(h.values.single.pilares, {Pilar.barras});
    });
  });

  group('agenda', () {
    final domingo = DateTime.utc(2026, 9, 13, 14, 30);
    final evento = (
      inicio: DateTime.utc(2026, 9, 13, 16),
      fin: DateTime.utc(2026, 9, 13, 18),
      titulo: 'Reunión',
    );

    test('domingo con algo de 4 a 6: cabe antes si alcanza', () {
      final p = de(domingo, ocupados: [evento]);
      expect(p.cuando, 'Tienes libre hasta las 4 pm');
    });

    test('si no cabe antes, manda después', () {
      final p = de(
        domingo.add(const Duration(minutes: 50)),
        ocupados: [evento],
      );
      expect(p.cuando, 'Mejor desde las 6:15 pm, después de Reunión');
    });

    test('día apretado: ofrece la versión que sí entra', () {
      final p = de(
        DateTime.utc(2026, 9, 13, 19, 50),
        ajustes: const AjustesHoy(minutos: 45),
      );
      expect(p.minutosPedidos, 30);
      expect(p.motivo, contains('30 minutos'));
    });

    test('muy tarde: solo suave, para dormir bien', () {
      final p = de(DateTime.utc(2026, 9, 13, 21));
      expect(p.tipo, TipoPropuesta.suave);
      expect(p.motivo, contains('tarde'));
    });
  });

  group('metas de calistenia', () {
    test('alterna dominada con muscle-up y front lever', () {
      final vistos = <String>{};
      for (var n = 0; n < 4; n++) {
        final s = [for (var i = 0; i < n; i++) fuerza(mas(-2 - i * 2))];
        vistos.add(de(lunes, sesiones: s).ejercicios.first.progresion ?? '-');
      }
      expect(vistos, {'dominada', 'muscleup', 'frontlever'});
    });

    test('nunca propone lastre, aunque ese sea tu nivel', () {
      for (final lugar in Lugar.values) {
        for (var n = 0; n < 12; n++) {
          final p = de(
            lunes,
            sesiones: [for (var i = 0; i < n; i++) fuerza(mas(-2 - i * 2))],
            niveles: const {'dominada': 3, 'fondo': 3},
            ajustes: AjustesHoy(lugar: lugar, minutos: 45),
          );
          expect(
            p.ejercicios.any((e) => e.nombre.contains('lastrad')),
            isFalse,
          );
        }
      }
      expect(siguienteNivel(progresionDe('dominada')!, 2), 4);
      expect(siguienteNivel(progresionDe('fondo')!, 2), isNull);
    });
  });

  group('plan propio', () {
    const r = Rutina(
      id: 'r1',
      nombre: 'Empuje',
      ejercicios: [EjercicioRutina(nombre: 'Flexión normal', series: 4)],
    );
    test('si elegiste un plan, manda', () {
      final p = de(lunes, planActivo: true, rutina: r);
      expect(p.titulo, 'Empuje');
      expect(p.rutinaId, 'r1');
      expect(p.ejercicios.single.series, 4);
    });
    test('día libre del plan: descansa, salvo que quieras igual', () {
      expect(de(lunes, planActivo: true).descanso, isTrue);
      expect(
        de(
          lunes,
          planActivo: true,
          ajustes: const AjustesHoy(igual: true),
        ).entrena,
        isTrue,
      );
    });
  });

  group('la semana', () {
    test('siguiendo la propuesta salen 3 de fuerza, 2 trotes y descanso', () {
      final sesiones = <Sesion>[];
      final tipos = <TipoPropuesta>[];
      for (var i = 0; i < 7; i++) {
        final p = de(mas(i), sesiones: sesiones);
        tipos.add(p.tipo);
        if (p.tipo == TipoPropuesta.fuerza) {
          sesiones.add(
            fuerza(
              mas(i),
              trote: p.trote,
              claves: [for (final e in p.ejercicios) e.progresion!],
            ),
          );
        } else if (p.tipo == TipoPropuesta.trote) {
          sesiones.add(trote(mas(i), p.trote));
        } else if (p.tipo == TipoPropuesta.suave) {
          sesiones.add(suave(mas(i)));
        }
      }
      expect(tipos, [
        TipoPropuesta.fuerza,
        TipoPropuesta.trote,
        TipoPropuesta.fuerza,
        TipoPropuesta.suave,
        TipoPropuesta.fuerza,
        TipoPropuesta.trote,
        TipoPropuesta.descanso,
      ]);
      final a = avanceSemana(diasHechos(sesiones), mas(6));
      for (final p in Pilar.values) {
        expect(a.dias[p], greaterThanOrEqualTo(metaDiasPilar), reason: p.name);
      }
    });

    test('la vista previa coincide con lo que se propone cada día', () {
      final xs = semanaMatix(const {}, lunes, bloque: 2);
      expect(
        [for (final d in xs) d.etiqueta],
        ['Fuerza', 'Trote', 'Fuerza', 'Suave', 'Fuerza', 'Trote', 'Libre'],
      );
    });

    test('los días pasados sin nada quedan vacíos, sin reproche', () {
      final xs = semanaMatix(const {}, mas(3), bloque: 2);
      expect(xs.take(3).every((d) => d.etiqueta.isEmpty), isTrue);
    });
  });

  test('barrido: ninguna combinación rompe ni sale absurda', () {
    var casos = 0;
    for (var patron = 0; patron < 64; patron++) {
      final sesiones = [
        for (var i = 0; i < 6; i++)
          if (patron & (1 << i) != 0)
            i.isEven
                ? fuerza(mas(-1 - i), s: Sensacion.values[i % 3])
                : trote(mas(-1 - i), 10 + i * 5),
      ];
      for (final m in [15, 30, 45]) {
        for (final lugar in Lugar.values) {
          for (final solo in Solo.values) {
            for (final cansado in [true, false]) {
              for (final h in [null, 4, 5, 8]) {
                for (final hora in [5, 12, 20, 23]) {
                  final p = de(
                    DateTime.utc(2026, 9, 7, hora),
                    sesiones: sesiones,
                    bloque: patron % 3 + 1,
                    dormido: h == null ? null : Duration(hours: h, minutes: 15),
                    ajustes: AjustesHoy(
                      minutos: m,
                      lugar: lugar,
                      solo: solo,
                      cansado: cansado,
                    ),
                  );
                  casos++;
                  expect(p.motivo, isNotEmpty);
                  expect(p.motivo, endsWith('.'));
                  expect(p.motivo, isNot(contains('..')));
                  expect(p.ida, greaterThanOrEqualTo(0));
                  expect(p.vuelta, greaterThanOrEqualTo(0));
                  if (p.descanso) continue;
                  expect(p.ejercicios, isNotEmpty);
                  // La serie extra de "te salió fácil" puede pasarse 3 min.
                  expect(
                    p.minutos,
                    lessThanOrEqualTo(m + 3),
                    reason: '${p.titulo} $m $lugar $solo',
                  );
                  expect(p.ejercicios.every((e) => e.series >= 1), isTrue);
                }
              }
            }
          }
        }
      }
    }
    expect(casos, greaterThan(9000));
  });
}
