import 'package:flutter_test/flutter_test.dart';
import 'package:matix/features/widgets_inicio/domain/cola_widgets.dart';

void main() {
  test('lee lo que escribe el nativo y descarta lo raro', () {
    const json =
        '[{"id":"1-1","t":"agua","a":"250","en":1765900000000},'
        '{"id":"","t":"agua","a":"250","en":1},'
        '{"id":"2-1","t":"volar","a":"","en":2},'
        '{"id":"3-1","t":"dormir","a":"","en":1765890000000}, 7]';
    final l = leerCola(json);
    expect(l.map((a) => a.id), ['1-1', '3-1']);
    expect(l.first.tipo, TipoAccionWidget.agua);
    expect(l.first.arg, '250');
    expect(l.first.en.isUtc, isTrue);
  });

  test('cola vacía o rota no rompe', () {
    expect(leerCola(null), isEmpty);
    expect(leerCola(''), isEmpty);
    expect(leerCola('{no es json'), isEmpty);
    expect(leerHechos('x'), isEmpty);
  });

  test('ida y vuelta', () {
    final a = AccionWidget(
      id: 'a',
      tipo: TipoAccionWidget.completar,
      arg: 't1',
      en: DateTime.utc(2026, 12, 16, 12),
    );
    final b = leerCola(escribirCola([a])).single;
    expect(b.id, 'a');
    expect(b.tipo, TipoAccionWidget.completar);
    expect(b.arg, 't1');
    expect(b.en, a.en);
  });

  test('pendientes: en orden de toque y sin lo ya subido', () {
    AccionWidget acc(String id, int min) => AccionWidget(
      id: id,
      tipo: TipoAccionWidget.agua,
      arg: '250',
      en: DateTime.utc(2026, 12, 16, 12, min),
    );
    final l = pendientes([acc('c', 3), acc('a', 1), acc('b', 2)], {'b'});
    expect(l.map((a) => a.id), ['a', 'c']);
  });

  test('restar: lo que el widget sumó mientras se subía se queda', () {
    AccionWidget acc(String id) => AccionWidget(
      id: id,
      tipo: TipoAccionWidget.dormir,
      arg: '',
      en: DateTime.utc(2026, 12, 16),
    );
    final quedan = restar([acc('a'), acc('b'), acc('nuevo')], {'a', 'b'});
    expect(quedan.map((a) => a.id), ['nuevo']);
  });

  test('hechos: se queda con los últimos', () {
    final previos = [for (var i = 0; i < kMaxHechos; i++) 'v$i'];
    final h = leerHechos(escribirHechos(previos, ['n1', 'n2']));
    expect(h.length, kMaxHechos);
    expect(h, containsAll(['n1', 'n2']));
    expect(h.contains('v0'), isFalse);
  });
}
