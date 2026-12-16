import 'package:flutter_test/flutter_test.dart';
import 'package:matix/features/eventos/domain/evento.dart';
import 'package:matix/features/tareas/domain/tarea.dart';
import 'package:matix/features/widgets_inicio/domain/widget_hoy.dart';

// Lima = UTC-5. Las 15:00 de Lima del 11-dic (viernes) son las 20:00 UTC.
DateTime lima(int d, int h, [int m = 0]) => DateTime.utc(2026, 12, d, h + 5, m);
final ahora = lima(11, 15);

Tarea t(String id, DateTime? vence, {bool hecha = false}) {
  final base = DateTime.utc(2026, 1, 1);
  return Tarea(
    id: id,
    titulo: id,
    venceEn: vence,
    completada: hecha,
    creadaEn: base,
    actualizadaEn: base,
  );
}

Evento ev(String id, DateTime ini, DateTime? fin, {bool todoElDia = false}) {
  final base = DateTime.utc(2026, 1, 1);
  return Evento(
    id: id,
    titulo: id,
    iniciaEn: ini,
    terminaEn: fin,
    todoElDia: todoElDia,
    creadoEn: base,
    actualizadoEn: base,
  );
}

void main() {
  test('sin datos todavía: estado "Abre Matix"', () {
    final d = construirDatosWidgetHoy(
      tareas: const [],
      eventosHoy: const [],
      ahora: ahora,
      datosListos: false,
    );
    expect(d.vacio, isTrue);
    expect(d.proximo, isNull);
  });

  test('sin nada pendiente: "todo hecho", no vacío', () {
    final d = construirDatosWidgetHoy(
      tareas: [t('lista', lima(11, 10), hecha: true)],
      eventosHoy: const [],
      ahora: ahora,
    );
    expect(d.vacio, isFalse);
    expect(d.sinPendientes, isTrue);
    expect(d.fecha, 'vie 11 dic');
  });

  test('mismo orden que Hoy: AHORA, luego por hora, sin hora y atrasadas', () {
    final d = construirDatosWidgetHoy(
      tareas: [
        t('sin hora', lima(11, 23, 59)),
        t('a las 17', lima(11, 17)),
        t('ayer', lima(10, 9)),
        t('hecha', lima(11, 18), hecha: true),
        t('vieja', lima(1, 9)), // más de 7 días: no va al widget
      ],
      eventosHoy: [
        ev('clase', lima(11, 14, 30), lima(11, 16)), // en curso
        ev('cena', lima(11, 20), lima(11, 21)),
        ev('almuerzo', lima(11, 12), lima(11, 13)), // ya pasó
      ],
      ahora: ahora,
      maxHoy: 10,
    );
    expect(d.proximo!.titulo, 'clase');
    expect(d.proximoRel, 'Ahora');
    expect(d.proximo!.payload, startsWith('evento:'));
    expect(d.hoy.map((i) => i.titulo).toList(), [
      'clase',
      'a las 17',
      'cena',
      'sin hora',
      'ayer',
    ]);
    expect(d.hoy.map((i) => i.hora).toList(), [
      '14:30',
      '17:00',
      '20:00',
      'Hoy',
      'Ayer',
    ]);
    expect(d.hoy.last.sub, 'Atrasada');
    expect(d.overflow, 0);
  });

  test('lo siguiente es una tarea: relativo "En 2 h" y payload de tarea', () {
    final d = construirDatosWidgetHoy(
      tareas: [t('llamar', lima(11, 17))],
      eventosHoy: const [],
      ahora: ahora,
    );
    expect(d.proximo!.titulo, 'llamar');
    expect(d.proximoRel, 'En 2 h');
    expect(d.proximo!.payload, 'tarea:llamar');
    expect(d.hoy.first.titulo, 'llamar');
  });

  test('sin nada con hora: la primera tarea de hoy, "Cuando puedas"', () {
    final d = construirDatosWidgetHoy(
      tareas: [t('comprar pan', lima(11, 23, 59))],
      eventosHoy: const [],
      ahora: ahora,
    );
    expect(d.proximo!.titulo, 'comprar pan');
    expect(d.proximo!.hora, 'Hoy');
    expect(d.proximoRel, 'Cuando puedas');
  });

  test('tope de filas con "+X más"', () {
    final d = construirDatosWidgetHoy(
      tareas: [for (var i = 0; i < 6; i++) t('t$i', lima(11, 23, 59))],
      eventosHoy: const [],
      ahora: ahora,
    );
    expect(d.hoy, hasLength(4));
    expect(d.overflow, 2);
  });

  test('medianoche de Lima: lo que falta más un minuto', () {
    expect(hastaMedianocheLima(lima(11, 23)), const Duration(minutes: 61));
    expect(
      hastaMedianocheLima(lima(11, 15)),
      const Duration(hours: 9, minutes: 1),
    );
  });

  group('pose de Matix', () {
    test('sin datos: visor-vacio', () {
      final d = construirDatosWidgetHoy(
        tareas: const [],
        eventosHoy: const [],
        ahora: ahora,
        datosListos: false,
      );
      expect(d.pose, 'visor-vacio');
    });

    test('todo hecho: celebra', () {
      final d = construirDatosWidgetHoy(
        tareas: [t('lista', lima(11, 10), hecha: true)],
        eventosHoy: const [],
        ahora: ahora,
      );
      expect(d.pose, 'celebra');
    });

    test('con algo atrasado: sorpresa', () {
      final d = construirDatosWidgetHoy(
        tareas: [t('vieja', lima(10, 9)), t('hoy', lima(11, 18))],
        eventosHoy: const [],
        ahora: ahora,
      );
      expect(d.atrasadas, 1);
      expect(d.pose, 'sorpresa');
    });

    test('con pendientes al día: feliz', () {
      final d = construirDatosWidgetHoy(
        tareas: [t('hoy', lima(11, 18))],
        eventosHoy: const [],
        ahora: ahora,
      );
      expect(d.pose, 'feliz');
    });
  });
}
