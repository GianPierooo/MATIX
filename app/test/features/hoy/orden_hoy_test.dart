import 'package:flutter_test/flutter_test.dart';
import 'package:matix/features/hoy/domain/hoy.dart';

// Lima = UTC-5.
DateTime lima(int h, [int m = 0]) => DateTime.utc(2026, 12, 11, h + 5, m);

void main() {
  test('tramos del día en Lima, con sus cortes', () {
    expect(tramoDe(lima(4, 59)), TramoDia.noche);
    expect(tramoDe(lima(5)), TramoDia.manana);
    expect(tramoDe(lima(11, 59)), TramoDia.manana);
    expect(tramoDe(lima(12)), TramoDia.tarde);
    expect(tramoDe(lima(18, 59)), TramoDia.tarde);
    expect(tramoDe(lima(19)), TramoDia.noche);
    expect(tramoDe(lima(23, 30)), TramoDia.noche);
  });

  test('nada importante se esconde por la hora: solo cambia de lugar', () {
    for (final t in TramoDia.values) {
      final o = ordenHoy(t);
      expect(o.first, BloqueHoy.importante, reason: '$t: lo urgente arriba');
      for (final b in BloqueHoy.values) {
        if (b == BloqueHoy.cierre) continue; // solo de noche
        expect(o, contains(b), reason: '$t sin $b');
      }
      expect(o.toSet().length, o.length, reason: '$t repite un bloque');
    }
  });

  test('la acción principal cambia con el momento', () {
    expect(ordenHoy(TramoDia.manana)[1], BloqueHoy.ahora);
    expect(ordenHoy(TramoDia.manana)[2], BloqueHoy.sueno);
    expect(ordenHoy(TramoDia.tarde)[1], BloqueHoy.ahora);
    expect(ordenHoy(TramoDia.noche)[1], BloqueHoy.cierre);
    expect(ordenHoy(TramoDia.manana), isNot(contains(BloqueHoy.cierre)));
  });

  test('el orden no salta mientras toca la pantalla', () {
    TramoDia elegir({bool tocando = false, bool hacePoco = false}) =>
        tramoSinSaltos(
          actual: TramoDia.manana,
          nuevo: TramoDia.tarde,
          tocando: tocando,
          tocoHacePoco: hacePoco,
        );
    expect(elegir(tocando: true), TramoDia.manana);
    expect(elegir(hacePoco: true), TramoDia.manana);
    expect(elegir(), TramoDia.tarde);
  });
}
