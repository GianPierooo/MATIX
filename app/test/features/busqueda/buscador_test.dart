import 'package:flutter_test/flutter_test.dart';
import 'package:matix/core/comandos/fechas_es.dart' show limaAInstante;
import 'package:matix/features/busqueda/domain/buscador.dart';
import 'package:matix/features/busqueda/domain/consulta_busqueda.dart';
import 'package:matix/features/busqueda/domain/item_busqueda.dart';

// Miércoles 16-dic-2026, 10:00 en Lima.
final _ahora = limaAInstante(DateTime.utc(2026, 12, 16, 10));

void main() {
  group('leerConsulta', () {
    test('plural y raíz en las dos puntas', () {
      expect(raiz('regalos'), 'regalo');
      expect(raiz('examenes'), 'examen');
      expect(raiz('luces'), 'luz');
      expect(raiz('mas'), 'mas');
    });

    test('área, estado, monto y fecha', () {
      final c = leerConsulta('Gastos de más de 50 en diciembre', _ahora);
      expect(c.tipos, {TipoBusqueda.movimiento});
      expect(c.soloGastos, isTrue);
      expect(c.montoMin, 50);
      expect(c.desde, limaAInstante(DateTime.utc(2026, 12)));
      expect(c.hasta, limaAInstante(DateTime.utc(2027)));
      expect(c.palabras, isEmpty);
    });

    test('mes sin año: gastos miran atrás, eventos al más cercano', () {
      final g = leerConsulta('gastos de enero', _ahora);
      expect(g.desde, limaAInstante(DateTime.utc(2026, 1)));
      final e = leerConsulta('eventos de enero', _ahora);
      expect(e.desde, limaAInstante(DateTime.utc(2027, 1)));
    });

    test('"cita" no es un área: se busca como palabra', () {
      final c = leerConsulta('cita banco', _ahora);
      expect(c.tipos, isEmpty);
      expect(c.palabras, ['cita', 'banco']);
    });

    test('mañana en hora de Lima', () {
      final c = leerConsulta('eventos de mañana', _ahora);
      expect(c.desde, limaAInstante(DateTime.utc(2026, 12, 17)));
      expect(c.hasta, limaAInstante(DateTime.utc(2026, 12, 18)));
    });
  });

  test('las palabras escritas a medias encuentran (última palabra)', () {
    final i = IndiceBusqueda([
      const ItemBusqueda(
        id: 'a',
        tipo: TipoBusqueda.tarea,
        titulo: 'Zapatillas nuevas',
      ),
    ]);
    expect(i.buscar('zap', _ahora).resultados.single.item.id, 'a');
  });

  test('3000 elementos: cada búsqueda es inmediata', () {
    const palabras = [
      'pagar',
      'luz',
      'agua',
      'comprar',
      'regalo',
      'llamar',
      'dentista',
      'estudiar',
      'examen',
      'calculo',
      'reunion',
      'equipo',
      'tesis',
      'viaje',
      'cusco',
      'banco',
      'tarjeta',
      'informe',
      'laboratorio',
      'ropa',
      'pilas',
      'mercado',
      'cena',
      'cumpleanos',
      'partido',
      'futbol',
      'clase',
      'ingles',
    ];
    const tipos = TipoBusqueda.values;
    final items = [
      for (var n = 0; n < 3000; n++)
        ItemBusqueda(
          id: 'x$n',
          tipo: tipos[n % tipos.length],
          titulo:
              '${palabras[n % palabras.length]} ${palabras[(n * 7) % palabras.length]} $n',
          extras: [palabras[(n * 3) % palabras.length]],
          fecha: _ahora.add(Duration(hours: n - 1500)),
          monto: (n % 400).toDouble(),
        ),
    ];
    final reloj = Stopwatch()..start();
    final indice = IndiceBusqueda(items);
    final armar = reloj.elapsedMilliseconds;
    const consultas = [
      'pagar luz',
      'dentsta',
      'regalos navidad',
      'tareas vencidas',
      'gastos de mas de 50 en diciembre',
      'eventos de mañana',
      'calculo',
      'reunion tesis',
      'xyzzy',
      'cumple',
      'futbol clase',
      'ingles',
    ];
    reloj.reset();
    for (final q in consultas) {
      indice.buscar(q, _ahora);
    }
    final porConsulta = reloj.elapsedMilliseconds / consultas.length;
    // ignore: avoid_print
    print(
      'VELOCIDAD 3000 items: indice ${armar}ms, ${porConsulta.toStringAsFixed(1)} ms por busqueda',
    );
    expect(porConsulta, lessThan(150));
  });
}
