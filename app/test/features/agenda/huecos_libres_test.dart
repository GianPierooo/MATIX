import 'package:flutter_test/flutter_test.dart';
import 'package:matix/features/agenda/domain/linea_tiempo.dart';
import 'package:matix/features/eventos/domain/evento.dart';
import 'package:matix/features/tareas/domain/tarea.dart';

// Lima = UTC-5.
DateTime lima(int d, int h, [int m = 0]) => DateTime.utc(2026, 12, d, h + 5, m);
DateTime pared(int d, int h, [int m = 0]) => DateTime.utc(2026, 12, d, h, m);
final base = DateTime.utc(2026, 1, 1);

ItemAgenda ev(DateTime ini, int min) => ItemAgenda.evento(
  Evento(
    id: 'e$ini',
    titulo: 'e',
    iniciaEn: ini,
    terminaEn: ini.add(Duration(minutes: min)),
    creadoEn: base,
    actualizadoEn: base,
  ),
);

ItemAgenda tarea(DateTime vence) => ItemAgenda.tarea(
  Tarea(
    id: 't',
    titulo: 't',
    venceEn: vence,
    creadaEn: base,
    actualizadaEn: base,
  ),
);

void main() {
  final dia12 = DateTime(2026, 12, 12);

  test('día futuro sin nada: un solo hueco de 8 a 22', () {
    final h = huecosLibres(dia12, const [], lima(11, 15));
    expect(h, hasLength(1));
    expect(h.first.inicio, pared(12, 8));
    expect(h.first.fin, pared(12, 22));
  });

  test('hoy arranca desde ahora redondeado a la media hora', () {
    final h = huecosLibres(dia12, const [], lima(12, 10, 10));
    expect(h.first.inicio, pared(12, 10, 30));
    final h2 = huecosLibres(dia12, const [], lima(12, 10, 40));
    expect(h2.first.inicio, pared(12, 11));
  });

  test('los eventos parten el día y los huecos cortos no salen', () {
    final items = [
      ev(lima(12, 9), 60), // 9-10
      ev(lima(12, 10, 30), 90), // 10:30-12 → hueco de 30 min, no sale
      ev(lima(12, 15), 60), // 15-16
    ];
    final h = huecosLibres(dia12, items, lima(11, 20));
    expect(h.map((x) => [x.inicio.hour, x.fin.hour]).toList(), [
      [8, 9],
      [12, 15],
      [16, 22],
    ]);
    expect(huecosLibres(dia12, items, lima(11, 20), maximo: 2), hasLength(2));
  });

  test('las tareas con hora no ocupan tiempo', () {
    final h = huecosLibres(dia12, [tarea(lima(12, 12))], lima(11, 20));
    expect(h, hasLength(1));
  });

  test('día pasado o ya tarde: sin huecos', () {
    expect(
      huecosLibres(DateTime(2026, 12, 10), const [], lima(11, 9)),
      isEmpty,
    );
    expect(huecosLibres(dia12, const [], lima(12, 21, 30)), isEmpty);
  });

  test('inicioInstante devuelve el instante real', () {
    final h = huecosLibres(dia12, const [], lima(11, 9));
    expect(h.first.inicioInstante.toUtc(), lima(12, 8));
  });
}
