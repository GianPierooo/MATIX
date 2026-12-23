import 'package:flutter_test/flutter_test.dart';
import 'package:matix/widgets/hoja_posponer.dart';

void main() {
  // Viernes 11 de diciembre de 2026, 17:50 en Lima (hora de pared).
  final viernes = DateTime.utc(2026, 12, 11, 17, 50);

  test('opciones de un viernes por la tarde', () {
    final o = opcionesPosponer(viernes);
    expect(o.map((x) => x.nombre), [
      '10 minutos',
      '1 hora',
      'Esta noche',
      'Mañana',
      'El lunes',
      'Elegir…',
    ]);
    expect(etiquetaPosponer(o[0], viernes), '6:00 p. m.');
    expect(etiquetaPosponer(o[1], viernes), '6:50 p. m.');
    expect(etiquetaPosponer(o[2], viernes), '8:00 p. m.');
    expect(etiquetaPosponer(o[3], viernes), 'sáb 9:00 a. m.');
    expect(etiquetaPosponer(o[4], viernes), 'lun 9:00 a. m.');
  });

  test('de noche no ofrece Esta noche; un domingo no repite el lunes', () {
    final noche = DateTime.utc(2026, 12, 13, 21, 0); // domingo
    final o = opcionesPosponer(noche).map((x) => x.id).toList();
    expect(o, isNot(contains('noche')));
    expect(o, isNot(contains('lunes')));
    expect(o, contains('manana'));
  });

  test('lo más usado va primero y Elegir siempre al final', () {
    final o = ordenarPorUso(opcionesPosponer(viernes), {'manana': 5, '1h': 2});
    expect(o.first.id, 'manana');
    expect(o[1].id, '1h');
    expect(o.last.id, OpcionPosponer.idElegir);
  });
}
