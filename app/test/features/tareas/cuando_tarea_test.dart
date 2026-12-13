import 'package:flutter_test/flutter_test.dart';
import 'package:matix/core/comandos/fechas_es.dart';
import 'package:matix/features/tareas/domain/cuando_tarea.dart';

void main() {
  test(
    'el chip del día es el próximo viernes, o el lunes en fin de semana',
    () {
      // 9 dic 2026 es miércoles.
      expect(diaAtajo(DateTime(2026, 12, 9, 10)), DateTime(2026, 12, 11));
      expect(nombreDia(DateTime(2026, 12, 11)), 'Viernes');
      // Viernes 11 y sábado 12: el lunes 14.
      expect(diaAtajo(DateTime(2026, 12, 11, 10)), DateTime(2026, 12, 14));
      expect(diaAtajo(DateTime(2026, 12, 12, 10)), DateTime(2026, 12, 14));
      // Domingo 13: el viernes 18.
      expect(diaAtajo(DateTime(2026, 12, 13, 10)), DateTime(2026, 12, 18));
    },
  );

  test('conserva la hora previa o usa las 9, sin quedar en el pasado', () {
    final ahora = DateTime(2026, 12, 11, 10, 20);
    final manana = DateTime(2026, 12, 12);
    expect(fechaCuando(manana, ahora), DateTime(2026, 12, 12, 9));
    expect(
      fechaCuando(manana, ahora, previa: DateTime(2026, 1, 1, 18, 30)),
      DateTime(2026, 12, 12, 18, 30),
    );
    // Hoy a las 9 ya pasó: la próxima hora en punto.
    expect(
      fechaCuando(DateTime(2026, 12, 11), ahora),
      DateTime(2026, 12, 11, 11),
    );
    // A las 23:30, hoy queda para las 23:59.
    expect(
      fechaCuando(DateTime(2026, 12, 11), DateTime(2026, 12, 11, 23, 30)),
      DateTime(2026, 12, 11, 23, 59),
    );
  });

  test('con la pared de Lima (UTC) devuelve UTC y respeta la hora de Lima', () {
    // 13-dic 22:30 en Lima = 14-dic 03:30 UTC: un teléfono en otra zona
    // vería otro día; el atajo usa el día y la hora de Lima.
    final ahora = ahoraLima(DateTime.utc(2026, 12, 14, 3, 30));
    expect(ahora.day, 13);
    final hoy = DateTime.utc(ahora.year, ahora.month, ahora.day);
    final f = fechaCuando(hoy, ahora);
    expect(f.isUtc, isTrue);
    expect((f.day, f.hour, f.minute), (13, 23, 0));
    expect(limaAInstante(f), DateTime.utc(2026, 12, 14, 4));
    final atajo = diaAtajo(ahora);
    expect(atajo.isUtc, isTrue);
    expect(atajo.weekday, DateTime.friday);
  });}
