// Corre el banco de búsquedas (banco_busquedas.txt, escrito antes del
// buscador) y mide el porcentaje de aciertos. Datos inventados.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:matix/core/comandos/fechas_es.dart' show limaAInstante;
import 'package:matix/features/busqueda/domain/buscador.dart';
import 'package:matix/features/busqueda/domain/item_busqueda.dart';

DateTime _lima(String s) {
  final p = s.trim().split(RegExp(r'[-\s:]'));
  return limaAInstante(
    DateTime.utc(
      int.parse(p[0]),
      int.parse(p[1]),
      int.parse(p[2]),
      int.parse(p[3]),
      int.parse(p[4]),
    ),
  );
}

TipoBusqueda _tipo(String s) =>
    TipoBusqueda.values.firstWhere((t) => t.name == s.trim());

class _Caso {
  _Caso(this.consulta, this.clase, this.valor);
  final String consulta;
  final String clase;
  final String valor;
}

({DateTime ahora, List<ItemBusqueda> items, List<_Caso> casos}) cargarBanco(
  String archivo,
) {
  final lineas = File('test/features/busqueda/$archivo').readAsLinesSync();
  late DateTime ahora;
  final items = <ItemBusqueda>[];
  final casos = <_Caso>[];
  for (final raw in lineas) {
    final l = raw.trim();
    if (l.isEmpty || l.startsWith('#')) continue;
    if (l.startsWith('ahora ')) {
      ahora = _lima(l.substring(6));
    } else if (l.startsWith('@serie ')) {
      final c = l.substring(7).split('|').map((x) => x.trim()).toList();
      final rango = c[3].split(' ');
      final dias = rango[0].split('..');
      var d = _lima('${dias[0]} ${rango[1]}');
      final fin = _lima('${dias[1]} ${rango[1]}');
      while (!d.isAfter(fin)) {
        final lima = d.subtract(const Duration(hours: 5));
        final mmdd =
            '${lima.month.toString().padLeft(2, '0')}'
            '${lima.day.toString().padLeft(2, '0')}';
        items.add(
          ItemBusqueda(
            id: '${c[0]}-$mmdd',
            tipo: _tipo(c[1]),
            titulo: c[2],
            fecha: d,
          ),
        );
        d = d.add(const Duration(days: 1));
      }
    } else if (l.startsWith('@ ')) {
      final c = l.substring(2).split('|').map((x) => x.trim()).toList();
      final flags = c[6].split(',');
      items.add(
        ItemBusqueda(
          id: c[0],
          tipo: _tipo(c[1]),
          titulo: c[2],
          extras: c[3] == '-' ? const [] : c[3].split(';'),
          fecha: c[4] == '-' ? null : _lima(c[4]),
          monto: c[5] == '-' ? null : double.parse(c[5]),
          hecho: flags.contains('hecho'),
          ingreso: flags.contains('ingreso'),
        ),
      );
    } else if (l.startsWith('? ')) {
      final partes = l.substring(2).split('=>');
      final r = partes[1].trim();
      final i = r.indexOf(':');
      casos.add(
        _Caso(
          partes[0].trim(),
          i < 0 ? r : r.substring(0, i).trim(),
          i < 0 ? '' : r.substring(i + 1).trim(),
        ),
      );
    }
  }
  return (ahora: ahora, items: items, casos: casos);
}

String? _falla(_Caso c, ResultadoBusqueda r) {
  final ids = [for (final e in r.resultados) e.item.id];
  final esperados = c.valor.split(',').map((x) => x.trim()).toSet();
  switch (c.clase) {
    case 'top':
      if (ids.isEmpty || !esperados.contains(ids.first)) {
        return 'top esperado $esperados, salió ${ids.take(3)}';
      }
    case 'todos':
      if (ids.toSet().length != ids.length ||
          !ids.toSet().containsAll(esperados) ||
          !esperados.containsAll(ids)) {
        return 'esperado $esperados, salió $ids';
      }
    case 'serie':
      final pre = c.valor.split('-').first;
      final copias = ids.where((x) => x.startsWith('$pre-')).length;
      if (ids.isEmpty || ids.first != c.valor || copias != 1) {
        return 'esperado ${c.valor} una vez, salió ${ids.take(3)} ($copias copias)';
      }
    case 'orden':
      final orden = c.valor.split(',').map((x) => x.trim()).toList();
      if (ids.length < orden.length ||
          !_igualLista(ids.sublist(0, orden.length), orden)) {
        return 'orden esperado $orden, salió ${ids.take(orden.length + 2)}';
      }
    case 'total':
      final esperado = double.parse(c.valor);
      if (r.total == null || (r.total! - esperado).abs() > 0.005) {
        return 'total esperado $esperado, salió ${r.total} con $ids';
      }
    case 'nada':
      if (ids.isNotEmpty) return 'esperado nada, salió ${ids.take(3)}';
    case 'sugiere':
      if (ids.isNotEmpty || r.quisisteDecir != c.valor) {
        return 'esperado sugerir "${c.valor}", salió $ids / '
            '"${r.quisisteDecir}"';
      }
    default:
      return 'clase desconocida ${c.clase}';
  }
  return null;
}

bool _igualLista(List<String> a, List<String> b) {
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

double _correr(String archivo) {
  final b = cargarBanco(archivo);
  final indice = IndiceBusqueda(b.items);
  final fallas = <String>[];
  for (final c in b.casos) {
    final f = _falla(c, indice.buscar(c.consulta, b.ahora));
    if (f != null) fallas.add('"${c.consulta}": $f');
  }
  final ok = b.casos.length - fallas.length;
  final pct = (100 * ok / b.casos.length).toStringAsFixed(1);
  // ignore: avoid_print
  print('BANCO $archivo: $ok/${b.casos.length} ($pct %)');
  for (final f in fallas) {
    // ignore: avoid_print
    print('  FALLA $f');
  }
  expect(b.casos.length, greaterThanOrEqualTo(60));
  return ok / b.casos.length;
}

void main() {
  test('banco 1 (escrito por mí antes del buscador)', () {
    expect(_correr('banco_busquedas.txt'), greaterThanOrEqualTo(0.9));
  });

  test('banco 2 (escrito a ciegas por otro agente)', () {
    expect(_correr('banco_busquedas_2.txt'), greaterThanOrEqualTo(0.9));
  });
}
