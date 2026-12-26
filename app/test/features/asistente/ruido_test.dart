// El ruido del dictado, las correcciones pegadas y los nombres propios.
// Todos los nombres son inventados.
import 'package:flutter_test/flutter_test.dart';
import 'package:matix/features/asistente/entender/entender.dart';
import 'package:matix/features/asistente/entender/plata_dicha.dart';
import 'package:matix/features/asistente/entender/ruido.dart';

final _ahora = DateTime.utc(2026, 12, 17, 10);

void main() {
  test('quita lo que ensucia sin tocar lo dicho', () {
    for (final (dicho, queda) in const [
      ('le le debo 50 a luis', 'le debo 50 a luis'),
      ('este quiero quiero leer', 'quiero leer'),
      ('a ver a ver compré pan', 'compré pan'),
      ('gasté 1 200 en una laptop', 'gasté 1200 en una laptop'),
      ('tomé dos vasos de a gua', 'tomé dos vasos de agua'),
      ('pagué 3 del paje', 'pagué 3 del pasaje'),
      ('ya el sábado tengo que ir', 'el sábado tengo que ir'),
    ]) {
      expect(quitarRuido(dicho), queda);
    }
  });

  test('no toca lo que solo se parece', () {
    for (final s in const [
      'este viernes tengo examen',
      'ya pagué la luz',
      'muy muy rico el tacu tacu',
      'a las 5 200 soles de luz',
      'el 5 300 soles de luz',
      'comprar 2 500 ml de leche',
      'este mes gasté mucho',
    ]) {
      expect(quitarRuido(s), s);
    }
  });

  test('la corrección pegada deja solo lo último', () {
    for (final (dicho, monto) in const [
      ('vendí mi casaca en 70 no en 65', 65.0),
      ('compré unos audífonos a 1 200 no perdón a ciento veinte', 120.0),
      ('gasté 30 digo 40 en taxi', 40.0),
    ]) {
      final cs = entender(dicho, _ahora);
      expect(cs, hasLength(1), reason: dicho);
      expect(cs.single.monto, monto, reason: dicho);
    }
    expect(
      entender('le debo 80 a luis no a marco', _ahora).single.orden()!.persona,
      'Marco',
    );
  });

  test('plata que quedó como tarea pide verse; una tarea clara, no', () {
    Cosa tarea(String t) =>
        Cosa(tipo: TipoCosa.tarea, texto: t, titulo: t, segura: true);
    String? ve(String t) => porRevisar(t, [tarea(t)], _ahora);
    expect(ve('ayer cancelé algo raro 1180'), isNotNull);
    expect(ve('mi objetivo del próximo año conseguir clientes'), isNotNull);
    expect(ve('tengo que devolverle 60 soles a Ana'), isNull);
    expect(ve('comprar 3 cuadernos'), isNull);
  });

  group('sus nombres', () {
    const suyos = NombresPropios(
      personas: ['Yesenia Quispe', 'Mario', 'Jhon'],
      cosas: ['Yape', 'Zorvex', 'Casa', 'Tambora', 'Ahorros'],
      comunes: ['Comida', 'Transporte'],
    );
    String c(String s) => corregirNombres(s, suyos);

    test('corrige lo que suena igual o se parece mucho', () {
      expect(c('gasté 20 con llape'), 'gasté 20 con Yape');
      expect(c('reunión de sorvex mañana'), 'reunión de Zorvex mañana');
      expect(c('le debo 20 a llesenia'), 'le debo 20 a Yesenia');
      expect(c('jon me debe 30'), 'Jhon me debe 30');
      expect(c('avanzar el logo de tanpora'), 'avanzar el logo de Tambora');
      expect(c('avanzar el logo de tanvora'), 'avanzar el logo de Tambora');
    });

    test('nunca cambia a una persona por otra ni una palabra común', () {
      for (final s in const [
        'le debo 20 a María',
        'le debo 20 a Marco',
        'gasté 5 en la caja',
        'mi meta de ahorro es 1000',
        'hacer un canal de cocina',
        'comprar una cama para mi cuarto',
        'voy a casar a mi primo',
      ]) {
        expect(c(s), s);
      }
    });

    test('si se parece a dos, la deja', () {
      const dos = NombresPropios(cosas: ['Zorvex', 'Sorbex']);
      expect(corregirNombres('algo de zorbex', dos), 'algo de zorbex');
    });
  });
}
