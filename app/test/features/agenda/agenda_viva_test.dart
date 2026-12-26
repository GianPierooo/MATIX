import 'package:flutter_test/flutter_test.dart';
import 'package:matix/features/agenda/domain/agenda_viva.dart';
import 'package:matix/features/agenda/domain/linea_tiempo.dart';
import 'package:matix/features/eventos/domain/evento.dart';
import 'package:matix/features/eventos/domain/recurrencia.dart';
import 'package:matix/features/eventos/providers/eventos_providers.dart';
import 'package:matix/features/eventos/domain/titulo_visible.dart';
import 'package:matix/features/tareas/domain/tarea.dart';

// Lima = UTC-5.
DateTime lima(int d, int h, [int m = 0]) => DateTime.utc(2026, 12, d, h + 5, m);
DateTime pared(int d, int h, [int m = 0]) => DateTime.utc(2026, 12, d, h, m);
final base = DateTime.utc(2026, 1, 1);

Evento evento(String titulo, {DateTime? ini, int min = 60, String? curso}) {
  final i = ini ?? lima(26, 10);
  return Evento(
    id: '$titulo$i',
    titulo: titulo,
    iniciaEn: i,
    terminaEn: i.add(Duration(minutes: min)),
    cursoId: curso,
    creadoEn: base,
    actualizadoEn: base,
  );
}

ItemAgenda ev(String titulo, DateTime ini, [int min = 60]) =>
    ItemAgenda.evento(evento(titulo, ini: ini, min: min));

Tarea tarea(
  String titulo, {
  DateTime? vence,
  Prioridad prioridad = Prioridad.media,
  bool hecha = false,
}) => Tarea(
  id: titulo,
  titulo: titulo,
  venceEn: vence,
  prioridad: prioridad,
  completada: hecha,
  creadaEn: base,
  actualizadaEn: base,
);

void main() {
  group('títulos sin emojis', () {
    test('quita emojis y lo que cuelga, sin tocar el resto', () {
      expect(tituloVisible('🛌 A DORMIR — directo a la cama'),
          'A DORMIR — directo a la cama');
      expect(tituloVisible('☀️ Despertar 8:00'), 'Despertar 8:00');
      expect(tituloVisible('Reunión 👍🏽 con Ana'), 'Reunión con Ana');
      expect(tituloVisible('FLAMBO — Oficina'), 'FLAMBO — Oficina');
      expect(tituloVisible('Clase 1:1 de C++'), 'Clase 1:1 de C++');
      expect(tituloVisible('🇵🇪 Fiestas Patrias'), 'Fiestas Patrias');
      expect(tituloVisible('🎉'), 'Evento');
    });

    test('idempotente', () {
      const t = '☀️ Despertar 8:00';
      expect(tituloVisible(tituloVisible(t)), tituloVisible(t));
    });
  });

  group('tipo de bloque', () {
    test('por palabras del título', () {
      expect(tipoDeEvento(evento('🛌 A DORMIR — directo a la cama')),
          TipoBloque.sueno);
      expect(tipoDeEvento(evento('☀️ Despertar 8:00')), TipoBloque.sueno);
      expect(tipoDeEvento(evento('FLAMBO — Oficina')), TipoBloque.trabajo);
      expect(tipoDeEvento(evento('Catch-up semanal')), TipoBloque.trabajo);
      expect(tipoDeEvento(evento('Gimnasio')), TipoBloque.salud);
      expect(tipoDeEvento(evento('Dentista')), TipoBloque.salud);
      expect(tipoDeEvento(evento('Clase de inglés')), TipoBloque.estudio);
      expect(tipoDeEvento(evento('Almuerzo')), TipoBloque.comida);
      expect(tipoDeEvento(evento('Cena con amigos')), TipoBloque.social);
      expect(tipoDeEvento(evento('Cumpleaños de mamá')), TipoBloque.social);
      expect(tipoDeEvento(evento('Meditar')), TipoBloque.descanso);
      expect(tipoDeEvento(evento('Comprar regalo')), TipoBloque.personal);
    });

    test('los datos mandan: un curso ligado es estudio', () {
      expect(tipoDeEvento(evento('Repaso', curso: 'c1')), TipoBloque.estudio);
    });

    test('palabra entera: "clase" no se lee dentro de "clasesita" ni "u" en "su"',
        () {
      expect(tipoDeEvento(evento('Ver su casa')), TipoBloque.personal);
    });

    test('una tarea es tarea', () {
      expect(
        tipoDeItem(ItemAgenda.tarea(tarea('x', vence: lima(26, 15)))),
        TipoBloque.tarea,
      );
    });
  });

  group('ahora y lo que sigue', () {
    final items = [
      ev('Desayuno', lima(26, 8), 30),
      ev('Oficina', lima(26, 9), 240),
      ItemAgenda.tarea(tarea('Pagar luz', vence: lima(26, 11))),
      ev('Almuerzo', lima(26, 13)),
    ];

    test('marca el que está pasando y el siguiente evento', () {
      final v = enVivo(items, lima(26, 10, 35));
      expect(v.actual, 1);
      expect(v.siguiente, 3); // la tarea no cuenta
      expect(textoEnVivo(items[1], lima(26, 10, 35), esActual: true),
          'Ahora · termina en 2 h 25 min');
      expect(textoEnVivo(items[3], lima(26, 10, 35), esActual: false),
          'Empieza en 2 h 25 min');
    });

    test('sin nada en curso: solo el siguiente', () {
      final v = enVivo(items, lima(26, 7));
      expect(v.actual, -1);
      expect(v.siguiente, 0);
      final fin = enVivo(items, lima(26, 20));
      expect(fin, (actual: -1, siguiente: -1));
    });

    test('cuánto falta', () {
      expect(cuantoFalta(const Duration(minutes: 45)), '45 min');
      expect(cuantoFalta(const Duration(minutes: 60)), '1 h');
      expect(cuantoFalta(const Duration(minutes: 80)), '1 h 20 min');
      expect(cuantoFalta(const Duration(hours: 23, minutes: 10)), '23 h');
      expect(cuantoFalta(const Duration(seconds: 20)), '1 min');
    });
  });

  group('huecos', () {
    test('cortado por la hora de dormir lo dice', () {
      final h = HuecoLibre(pared(26, 18), pared(26, 22));
      final hora = textoHueco(h, null).replaceFirst('Libre hasta las ', '');
      expect(textoHueco(h, lima(26, 22)),
          'Libre hasta tu hora de dormir, $hora');
      // Otro corte (un evento) no habla de dormir.
      final h2 = HuecoLibre(pared(26, 14), pared(26, 16));
      expect(textoHueco(h2, lima(26, 22)), startsWith('Libre hasta las '));
      // Dormir a las 23:30: el hueco de 22 no es "tu hora de dormir".
      expect(textoHueco(h, lima(26, 23, 30)), startsWith('Libre hasta las '));
    });

    test('a cada hueco una tarea distinta: hoy primero, luego atrasadas, por prioridad',
        () {
      final huecos = [
        HuecoLibre(pared(26, 14), pared(26, 16)),
        HuecoLibre(pared(26, 17), pared(26, 18)),
        HuecoLibre(pared(26, 19), pared(26, 21)),
      ];
      final tareas = [
        tarea('atrasada', vence: lima(24, 0)),
        tarea('hoy media', vence: lima(26, 0)),
        tarea('hoy alta', vence: lima(26, 0), prioridad: Prioridad.alta),
        tarea('hecha', vence: lima(26, 0), hecha: true),
        tarea('mañana', vence: lima(27, 0)),
        tarea('con hora', vence: lima(26, 15)),
        tarea('sin fecha'),
      ];
      final s = tareasParaHuecos(huecos, tareas, DateTime(2026, 12, 26),
          lima(26, 13));
      expect(s.map((t) => t?.titulo), ['hoy alta', 'hoy media', 'atrasada']);
      expect(
        tareasParaHuecos(huecos, const [], DateTime(2026, 12, 26), lima(26, 13)),
        [null, null, null],
      );
      expect(minutosParaTarea(huecos[0]), 60);
    });
  });

  group('rutinas', () {
    DiaAgenda dia(int d, List<ItemAgenda> items) => DiaAgenda(
      dia: DateTime(2026, 12, d),
      todoElDia: const [],
      conHora: items,
      sinHora: const [],
    );

    test('lo que se repite en 3 días o más es rutina; lo demás no', () {
      final dias = [
        for (final d in [27, 28, 29])
          dia(d, [
            ev('☀️ Despertar 8:00', lima(d, 8), 10),
            ev('🛌 A DORMIR', lima(d, 23, 30), 30),
            if (d == 28) ev('Dentista', lima(d, 11)),
          ]),
      ];
      final r = titulosRutina(dias);
      expect(r, hasLength(2));
      final d28 = dias[1].conHora;
      expect(d28.where((it) => esRutina(it, r)), hasLength(2));
      expect(esRutina(d28.firstWhere((it) => it.titulo == 'Dentista'), r),
          isFalse);
      final linea = lineaRutinas(
        d28.where((it) => esRutina(it, r)).toList(),
      );
      expect(linea, startsWith('Despertar 8:00 '));
      expect(linea, contains(' · A DORMIR '));
      expect(linea, isNot(contains('☀')));
    });
  });

  // El CI corre en UTC: estas pruebas fallaban si los días se armaban con la
  // zona del teléfono en vez de la de Lima.
  group('días en hora de Lima, en cualquier zona', () {
    test('un evento de 6 a 7:30 pm solo cae en su día', () {
      final e = evento('Clase', ini: lima(26, 18), min: 90);
      expect(e.ocurreEn(DateTime(2026, 12, 26)), isTrue);
      expect(e.ocurreEn(DateTime(2026, 12, 27)), isFalse);
    });

    test('una serie diaria a las 11:30 pm cae cada día a esa hora de Lima', () {
      final serie = Evento(
        id: 's',
        titulo: 'A dormir',
        iniciaEn: lima(20, 23, 30),
        terminaEn: lima(21, 0),
        regla: const ReglaRecurrencia(
          frecuencia: FrecuenciaRecurrencia.diaria,
        ),
        creadoEn: base,
        actualizadoEn: base,
      );
      final d = eventosDelDia([serie], DateTime(2026, 12, 26));
      expect(d.map((e) => e.iniciaEn), [lima(26, 23, 30)]);
      expect(eventosDelDia([serie], DateTime(2026, 12, 19)), isEmpty);
    });
  });
}
