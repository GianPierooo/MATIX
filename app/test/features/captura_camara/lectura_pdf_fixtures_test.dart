// PDF INVENTADOS (tools/pdf_prueba/generar_pdfs.py): los renglones con su
// posición, tal como los da el lector del teléfono, rearmados y clasificados
// como lo hace la app. Sin datos reales.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:matix/features/captura_camara/domain/destino_ocr.dart';
import 'package:matix/features/captura_camara/domain/estado_cuenta.dart';
import 'package:matix/features/captura_camara/domain/lectura_local.dart';
import 'package:matix/features/captura_camara/domain/renglones.dart';
import 'package:matix/features/finanzas/domain/moneda.dart';

final _hoy = DateTime(2026, 12, 26);

class _Caso {
  _Caso(this.nombre, this.esperado, this.paginas);
  final String nombre;
  final Map<String, dynamic> esperado;
  final List<String> paginas;

  /// Lo que la app une: solo páginas con texto usable (las otras van al OCR).
  String get texto => paginas.where(textoUsable).join('\n\n');
}

_Caso _cargar(String nombre) {
  final f = File('test/fixtures/pdf/$nombre.json');
  final d = jsonDecode(f.readAsStringSync()) as Map<String, dynamic>;
  final paginas = [
    for (final p in d['paginas'] as List)
      textoDePagina([
        for (final r in p as List)
          Fragmento(
            '${r[0]}',
            (r[1] as num).toDouble(),
            (r[2] as num).toDouble(),
            (r[3] as num).toDouble(),
            (r[4] as num).toDouble(),
          ),
      ]),
  ];
  return _Caso(nombre, d['esperado'] as Map<String, dynamic>, paginas);
}

void main() {
  group('estados de cuenta', () {
    for (final nombre in ['estado_cuenta', 'tarjeta_dolares', 'europeo']) {
      test(nombre, () {
        final c = _cargar(nombre);
        expect(clasificarDocumento(c.texto, _hoy), DestinoOcr.movimientos);
        final m = movimientosDeTexto(c.texto, _hoy);
        expect(m, hasLength(c.esperado['movimientos']));
        expect(m.where((x) => x.esIngreso), hasLength(c.esperado['ingresos']));
        expect(
          m.map((x) => x.monto).toList(),
          (c.esperado['montos'] as List).map((x) => (x as num).toDouble()),
        );
        if (c.esperado['dolares'] == true) {
          expect(m.every((x) => x.moneda == Moneda.usd), isTrue);
        } else {
          expect(m.every((x) => x.moneda == Moneda.pen), isTrue);
        }
      });
    }
  });

  test('horario y cronograma: eventos', () {
    for (final n in ['horario', 'cronograma']) {
      final c = _cargar(n);
      expect(clasificarDocumento(c.texto, _hoy), DestinoOcr.eventos,
          reason: n);
      expect(eventosDeTexto(c.texto, _hoy), isNotEmpty, reason: n);
    }
    // El horario se vuelve 5 clases semanales.
    expect(eventosDeTexto(_cargar('horario').texto, _hoy), hasLength(5));
    expect(eventosDeTexto(_cargar('cronograma').texto, _hoy), hasLength(5));
  });

  test('lista de pendientes: tareas', () {
    final c = _cargar('tareas');
    expect(clasificarDocumento(c.texto, _hoy), DestinoOcr.tareas);
    expect(tareasDeTexto(c.texto, _hoy), hasLength(5));
  });

  test('boleta: recibo', () {
    final c = _cargar('boleta');
    expect(clasificarDocumento(c.texto, _hoy), DestinoOcr.recibo);
  });

  test('apunte y dos columnas: apunte con título', () {
    final a = _cargar('apunte');
    expect(clasificarDocumento(a.texto, _hoy), DestinoOcr.apunte);
    final (titulo, cuerpo) = tituloYCuerpo(a.texto, sugerido: 'biologia.pdf');
    expect(titulo, 'biologia');
    expect(cuerpo, contains('fotosintesis'));
    final d = _cargar('dos_columnas');
    expect(d.texto, contains(d.esperado['renglon']));
  });

  test('texto girado: se respeta el orden del PDF', () {
    final c = _cargar('girado');
    expect(c.texto.split('\n').first, 'Lista girada de pendientes');
    expect(clasificarDocumento(c.texto, _hoy), DestinoOcr.tareas);
  });

  test('escaneado, vacío y mixto: las páginas sin texto van al OCR', () {
    expect(_cargar('escaneado').paginas.every(textoUsable), isFalse);
    expect(_cargar('vacio').paginas.any(textoUsable), isFalse);
    final m = _cargar('mixto');
    expect(m.paginas.map(textoUsable).toList(), [true, false]);
  });

  test('muchas páginas: se cuentan todas', () {
    expect(_cargar('muchas_paginas').paginas, hasLength(40));
  });
}
