import 'package:flutter_test/flutter_test.dart';
import 'package:matix/features/captura/domain/clasificar_captura.dart';
import 'package:matix/features/nutricion/domain/comandos_nutricion.dart';

TipoCaptura tipo(String t, {bool mov = false, bool hora = false}) => tipoSugerido(
  t,
  nutricion: detectarNutricion(t),
  hayMovimiento: mov,
  conHora: hora,
);

void main() {
  test('apunte por prefijo', () {
    expect(textoDeApunte('anota: comprar libro de Rust'), 'comprar libro de Rust');
    expect(textoDeApunte('Idea, una app de recetas'), 'una app de recetas');
    expect(textoDeApunte('pagar la luz'), isNull);
    expect(tipo('idea: app de recetas'), TipoCaptura.apunte);
  });

  test('agua y comida con el parser de nutrición', () {
    expect(tipo('tomé 2 vasos de agua'), TipoCaptura.agua);
    expect(tipo('almorcé lomo saltado'), TipoCaptura.comida);
  });

  test('gasto cuando el parser de finanzas entiende la frase', () {
    expect(tipo('gasté 15 en almuerzo', mov: true), TipoCaptura.gasto);
  });

  test('evento solo con hora y palabra de cita; si no, tarea', () {
    expect(mencionaHora('dentista mañana a las 5pm'), isTrue);
    expect(mencionaHora('pagar luz mañana'), isFalse);
    expect(tipo('Dentista mañana a las 5pm', hora: true), TipoCaptura.evento);
    expect(tipo('pagar luz mañana a las 5pm', hora: true), TipoCaptura.tarea);
    expect(tipo('pagar luz'), TipoCaptura.tarea);
    expect(tipo(''), TipoCaptura.tarea);
  });
}
