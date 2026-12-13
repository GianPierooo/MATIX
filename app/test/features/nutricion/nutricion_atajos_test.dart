import 'package:flutter_test/flutter_test.dart';
import 'package:matix/features/nutricion/domain/alimento.dart';
import 'package:matix/features/nutricion/domain/atajos.dart';
import 'package:matix/features/nutricion/domain/guardada.dart';
import 'package:matix/features/nutricion/domain/registro.dart';

const _avena = Alimento(
  id: 'avena',
  nombre: 'Avena',
  kcal: 380,
  porciones: [Porcion(id: 'p1', nombre: '1 taza', gramos: 80)],
);
const _pan = Alimento(id: 'pan', nombre: 'Pan', kcal: 270);
const _palta = Alimento(
  id: 'palta',
  nombre: 'Palta',
  kcal: 160,
  favorito: true,
);

RegistroComida _r(
  String alimentoId,
  DateTime en, {
  String porcion = '1 taza',
  double cantidad = 1,
  Comida comida = Comida.desayuno,
}) => RegistroComida(
  id: '$alimentoId-${en.millisecondsSinceEpoch}',
  comidoEn: en,
  comida: comida,
  alimentoId: alimentoId,
  nombre: alimentoId,
  porcion: porcion,
  cantidad: cantidad,
  macros: const Macros(kcal: 300),
);

ComidaGuardada _g(String id, Comida c, int usos) => ComidaGuardada(
  id: id,
  nombre: 'Guardada $id',
  comida: c,
  usos: usos,
  items: const [ItemGuardado(nombre: 'x', macros: Macros(kcal: 400))],
);

void main() {
  // 8:00 de Lima = 13:00 UTC.
  final ahora = DateTime.utc(2026, 12, 10, 13);
  final ayer = ahora.subtract(const Duration(days: 1));

  test('orden: lo de ayer, guardadas más usadas, recientes y favoritos', () {
    final historial = [_r('avena', ayer, cantidad: 1.5), _r('pan', ayer)];
    final atajos = atajosRapidos(
      comida: Comida.desayuno,
      hoyEnComida: const [],
      ayerEnComida: historial,
      guardadas: [
        _g('a', Comida.desayuno, 1),
        _g('b', Comida.desayuno, 5),
        _g('c', Comida.desayuno, 3),
        _g('d', Comida.cena, 9),
      ],
      catalogo: const [_avena, _pan, _palta],
      historial: historial,
      ahora: ahora,
    );
    expect(atajos.first, isA<AtajoRepetirAyer>());
    final guardadas = atajos.whereType<AtajoGuardada>().toList();
    expect(guardadas.map((g) => g.guardada.id), ['b', 'c']);
    final alimentos = atajos.whereType<AtajoAlimento>().toList();
    expect(alimentos.map((a) => a.alimento.id), ['avena', 'pan', 'palta']);
    expect(atajos.length, 6);
  });

  test('usa la última porción y cantidad que registraste', () {
    final atajos = atajosRapidos(
      comida: Comida.desayuno,
      hoyEnComida: const [],
      ayerEnComida: const [],
      guardadas: const [],
      catalogo: const [_avena],
      historial: [_r('avena', ayer, cantidad: 1.5)],
      ahora: ahora,
    );
    final a = atajos.single as AtajoAlimento;
    expect(a.porcion.nombre, '1 taza');
    expect(a.cantidad, 1.5);
    // 80 g × 1.5 = 120 g de avena a 380 kcal/100 g.
    expect(a.kcal.round(), 456);
  });

  test('si hoy ya comiste algo, no propone lo de ayer ni lo repetido', () {
    final hoy = [_r('avena', ahora)];
    final atajos = atajosRapidos(
      comida: Comida.desayuno,
      hoyEnComida: hoy,
      ayerEnComida: [_r('pan', ayer)],
      guardadas: const [],
      catalogo: const [_avena, _pan],
      historial: [...hoy, _r('pan', ayer)],
      ahora: ahora,
    );
    expect(atajos.whereType<AtajoRepetirAyer>(), isEmpty);
    expect(atajos.map((a) => a.titulo), ['Pan']);
  });

  test('sin historial ni guardadas solo quedan los favoritos', () {
    final atajos = atajosRapidos(
      comida: Comida.almuerzo,
      hoyEnComida: const [],
      ayerEnComida: const [],
      guardadas: const [],
      catalogo: const [_avena, _palta],
      historial: const [],
      ahora: ahora,
    );
    expect(atajos.map((a) => a.titulo), ['Palta']);
  });

  test('nunca pasa del máximo', () {
    final atajos = atajosRapidos(
      comida: Comida.desayuno,
      hoyEnComida: const [],
      ayerEnComida: const [],
      guardadas: const [],
      catalogo: [
        for (var i = 0; i < 10; i++)
          Alimento(id: 'f$i', nombre: 'F$i', kcal: 100, favorito: true),
      ],
      historial: const [],
      ahora: ahora,
      maximo: 4,
    );
    expect(atajos.length, 4);
  });
}
