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

    DateTime lima(int m, int d) => limaAInstante(DateTime.utc(2026, m, d));

    test('día exacto, días de la semana y rangos', () {
      // Hoy es miércoles 16-dic-2026.
      expect(leerConsulta('24 de diciembre', _ahora).desde, lima(12, 24));
      expect(
        leerConsulta('eventos 5 de enero', _ahora).desde,
        limaAInstante(DateTime.utc(2027, 1, 5)),
      );
      expect(leerConsulta('gastos el viernes', _ahora).desde, lima(12, 11));
      expect(leerConsulta('eventos el viernes', _ahora).desde, lima(12, 18));
      expect(leerConsulta('viernes pasado', _ahora).desde, lima(12, 11));
      expect(leerConsulta('el miercoles pasado', _ahora).desde, lima(12, 9));
      expect(leerConsulta('proximo miercoles', _ahora).desde, lima(12, 23));
      final r = leerConsulta('gastos del 5 al 10', _ahora);
      expect((r.desde, r.hasta), (lima(12, 5), lima(12, 11)));
      expect(leerConsulta('desde el 5', _ahora).desde, lima(12, 5));
      expect(leerConsulta('hasta el 10', _ahora).hasta, lima(12, 11));
      final u = leerConsulta('ultimos 7 dias', _ahora);
      expect((u.desde, u.hasta), (lima(12, 10), lima(12, 17)));
      expect(leerConsulta('tareas el 20', _ahora).desde, lima(12, 20));
    });

    test('la pregunta por el total', () {
      final c = leerConsulta('¿Cuánto gasté en taxi en diciembre?', _ahora);
      expect(c.pideTotal, isTrue);
      expect(c.soloGastos, isTrue);
      expect(c.palabras, ['taxi']);
      expect(c.desde, lima(12, 1));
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
