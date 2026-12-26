import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/comandos/fechas_es.dart' show ahoraLima;
import '../domain/moneda.dart';

/// Tipo de cambio del día (bloque 4 de Plata): se baja de una fuente gratis
/// y sin llave (open.er-api.com; si falla, currency-api en jsDelivr), sin
/// servidor propio y sin IA. Se guarda en el teléfono: sin internet se usa
/// el último y se avisa. La consulta no lleva ningún dato tuyo.

const kTipoCambioValor = 'matix.plata.tc.valor';
const kTipoCambioFecha = 'matix.plata.tc.fecha';

const _fuentes = [
  'https://open.er-api.com/v6/latest/USD',
  'https://cdn.jsdelivr.net/npm/@fawazahmed0/currency-api@latest/v1/currencies/usd.json',
];

/// Baja los soles por dólar de hoy. Null si no hay internet o ninguna
/// fuente responde bien.
Future<double?> bajarTipoCambio({http.Client? cliente}) async {
  final c = cliente ?? http.Client();
  try {
    for (final url in _fuentes) {
      try {
        final r = await c
            .get(Uri.parse(url))
            .timeout(const Duration(seconds: 8));
        if (r.statusCode != 200) continue;
        final v = leerTipoCambio(jsonDecode(r.body));
        if (v != null) return v;
      } catch (_) {
        // Siguiente fuente.
      }
    }
    return null;
  } finally {
    if (cliente == null) c.close();
  }
}

/// Cómo se baja el tipo de cambio (los tests lo cambian por uno fijo).
final bajarTipoCambioProvider = Provider<Future<double?> Function()>(
  (ref) => bajarTipoCambio,
);

class TipoCambioNotifier extends Notifier<TipoCambio> {
  bool _bajando = false;
  // Se apaga al desechar el notifier: lo que siga tras una espera (leer
  // preferencias, bajar el de hoy) ya no debe tocar `ref` ni `state`.
  bool _vivo = true;
  final _cargado = Completer<void>();

  /// Se completa cuando ya se leyó el guardado (y, si tocaba, se intentó
  /// bajar el de hoy). El widget lo espera en segundo plano.
  Future<void> get cargado => _cargado.future;

  @override
  TipoCambio build() {
    ref.onDispose(() => _vivo = false);
    unawaited(_cargar());
    return TipoCambio.referencia;
  }

  Future<void> _cargar() async {
    try {
      final p = await SharedPreferences.getInstance();
      if (!_vivo) return;
      final f = p.getString(kTipoCambioFecha);
      state = tipoCambioVigente(
        guardado: p.getDouble(kTipoCambioValor),
        fechaGuardado: f == null ? null : DateTime.tryParse(f),
        hoy: ahoraLima(),
      );
    } catch (_) {
      // Sin preferencias: se queda el de referencia.
    }
    try {
      if (!state.esDeHoy) await actualizar();
    } finally {
      if (!_cargado.isCompleted) _cargado.complete();
    }
  }

  /// Baja el de hoy si aún no se tiene. Sin internet, deja el guardado.
  Future<void> actualizar() async {
    if (_bajando || !_vivo) return;
    _bajando = true;
    try {
      final v = await ref.read(bajarTipoCambioProvider)();
      if (v == null || !_vivo) return;
      final hoy = ahoraLima();
      final dia = DateTime(hoy.year, hoy.month, hoy.day);
      state = TipoCambio(valor: v, fecha: dia, fuente: FuenteCambio.hoy);
      try {
        final p = await SharedPreferences.getInstance();
        await p.setDouble(kTipoCambioValor, v);
        await p.setString(
          kTipoCambioFecha,
          '${dia.year.toString().padLeft(4, '0')}-'
          '${dia.month.toString().padLeft(2, '0')}-'
          '${dia.day.toString().padLeft(2, '0')}',
        );
      } catch (_) {}
    } finally {
      _bajando = false;
    }
  }
}

/// El tipo de cambio que se usa hoy (del día, el último guardado o el de
/// referencia, con su aviso).
final tipoCambioProvider = NotifierProvider<TipoCambioNotifier, TipoCambio>(
  TipoCambioNotifier.new,
);
