// Paridad Dart ↔ Python (Plan_Sin_Servidor, Fase 1.3/1.4): corre las MISMAS
// fixtures que `cerebro/tests/test_fixtures_compartidas.py`. Si falla, el port
// se separó del original. Las fixtures se regeneran desde el Python con
// `uv run python scripts/generar_fixtures_comandos.py` (en `cerebro/`).
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:matix/core/comandos/fechas_es.dart' as fechas;
import 'package:matix/core/comandos/ruta_rapida.dart' as ruta;

Map<String, dynamic> _leer(String nombre) {
  // `flutter test` corre con cwd = app/.
  final f = File('../docs/fixtures/$nombre');
  return jsonDecode(f.readAsStringSync()) as Map<String, dynamic>;
}

DateTime _pared(String iso) {
  final d = DateTime.parse(iso);
  return DateTime.utc(d.year, d.month, d.day, d.hour, d.minute, d.second);
}

void main() {
  final fx = _leer('fechas_es.json');
  final rx = _leer('ruta_rapida.json');

  group('fechas_es.parsear', () {
    for (final c in (fx['parsear'] as List).cast<Map<String, dynamic>>()) {
      test('«${c['texto']}» @ ${c['ahora']}', () {
        final r = fechas.parsear(c['texto'] as String, _pared(c['ahora'] as String));
        final obtenido = r == null
            ? null
            : {'fecha': fechas.isoPared(r.fecha), 'texto_limpio': r.textoLimpio};
        expect(obtenido, c['esperado']);
      });
    }
  });

  group('fechas_es.haySenalDeFecha', () {
    for (final c in (fx['hay_senal_de_fecha'] as List).cast<Map<String, dynamic>>()) {
      test('«${c['texto']}»', () {
        expect(fechas.haySenalDeFecha(c['texto'] as String), c['esperado']);
      });
    }
  });

  group('ruta_rapida.detectar', () {
    for (final c in (rx['detectar'] as List).cast<Map<String, dynamic>>()) {
      final msg = c['mensaje'] as String;
      test('«${msg.length > 40 ? msg.substring(0, 40) : msg}» '
          'img=${c['hay_imagen']} doc=${c['hay_documento']} modo=${c['modo_activo']} '
          'ahora=${c['ahora']}', () {
        final i = ruta.detectar(
          msg,
          hayImagen: c['hay_imagen'] as bool,
          hayDocumento: c['hay_documento'] as bool,
          modoActivo: c['modo_activo'] as String?,
          ahora: c['ahora'] == null ? null : _pared(c['ahora'] as String),
        );
        Map<String, dynamic>? obtenido;
        if (i != null) {
          final args = i.args == null ? null : Map<String, dynamic>.of(i.args!);
          final v = args?['vence_en'] as String?;
          if (v != null) {
            // Dart lo da con zona de Lima; la fixture, en hora de pared.
            expect(v.endsWith('-05:00'), isTrue, reason: v);
            args!['vence_en'] = v.substring(0, v.length - 6);
          }
          obtenido = {
            'tipo': i.tipo,
            'nombre': i.nombre,
            'args': args,
            'mensaje': i.mensaje,
            'etiqueta_motivo': i.etiquetaMotivo,
          };
        }
        expect(obtenido, c['esperado']);
      });
    }
  });

  group('helpers de Lima', () {
    test('ahoraLima y limaAInstante son inversos (UTC-5 fijo)', () {
      final inst = DateTime.utc(2026, 12, 10, 3, 30);
      final pared = fechas.ahoraLima(inst);
      expect(fechas.isoPared(pared), '2026-12-09T22:30:00');
      expect(fechas.limaAInstante(pared), inst);
      expect(fechas.isoLima(pared), '2026-12-09T22:30:00-05:00');
    });
  });
}
