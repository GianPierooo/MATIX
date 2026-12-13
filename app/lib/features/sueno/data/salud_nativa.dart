import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../domain/salud_sueno.dart';

/// Lectura de Salud en iPhone (HealthKit). APAGADA: hace falta activar
/// HealthKit en el App ID y en la firma del CI antes (pasos en las notas de
/// SUEÑO). Mientras esté en false, la tarjeta no aparece en el iPhone y el
/// binario no trae HealthKit (el Swift va detrás de `MATIX_HEALTHKIT`).
const bool kSaludIos = false;

/// Qué puede hacer este teléfono con Salud.
enum DisponibleSalud {
  /// Health Connect (o Salud) está y se puede pedir permiso.
  disponible,

  /// Android sin la app Health Connect (Android 9 a 13).
  faltaInstalar,

  /// No hay (Android 8 o menos, web, iPhone con la bandera apagada).
  no,
}

class EstadoSalud {
  const EstadoSalud(this.disponible, {this.permiso = false});

  static const no = EstadoSalud(DisponibleSalud.no);

  final DisponibleSalud disponible;

  /// Ya dio permiso de leer el sueño.
  final bool permiso;
}

/// Puente con `SaludSueno.kt` / `SaludSueno.swift` (canal `dev.matix.matix/salud`).
class SaludNativa {
  const SaludNativa();

  static const _canal = MethodChannel('dev.matix.matix/salud');

  /// Solo Android, o iPhone si se enciende [kSaludIos].
  static bool get soportado =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          (kSaludIos && defaultTargetPlatform == TargetPlatform.iOS));

  Future<T?> _llamar<T>(String metodo, [Map<String, dynamic>? args]) async {
    if (!soportado) return null;
    try {
      return await _canal.invokeMethod<T>(metodo, args);
    } on MissingPluginException {
      return null;
    } on PlatformException catch (e) {
      debugPrint('Salud: $metodo falló (${e.code}).');
      return null;
    }
  }

  Future<EstadoSalud> estado() async {
    final m = await _llamar<Map<Object?, Object?>>('estado');
    if (m == null) return EstadoSalud.no;
    final d = switch (m['estado']) {
      'disponible' => DisponibleSalud.disponible,
      'falta_instalar' => DisponibleSalud.faltaInstalar,
      _ => DisponibleSalud.no,
    };
    return EstadoSalud(d, permiso: m['permiso'] == true);
  }

  /// Abre el diálogo del sistema. true si quedó con permiso.
  Future<bool> pedirPermiso() async =>
      await _llamar<bool>('pedirPermiso') ?? false;

  /// Abre la tienda para instalar Health Connect.
  Future<bool> abrirInstalar() async =>
      await _llamar<bool>('abrirInstalar') ?? false;

  /// Sesiones de sueño entre [desde] y [hasta].
  Future<List<SesionSalud>> leer(DateTime desde, DateTime hasta) async {
    final l = await _llamar<List<Object?>>('leerSueno', {
      'desde': desde.millisecondsSinceEpoch,
      'hasta': hasta.millisecondsSinceEpoch,
    });
    if (l == null) return const [];
    final out = <SesionSalud>[];
    for (final e in l) {
      if (e is! Map) continue;
      final i = e['inicio'], f = e['fin'];
      if (i is! num || f is! num) continue;
      out.add(
        SesionSalud(
          DateTime.fromMillisecondsSinceEpoch(i.toInt(), isUtc: true),
          DateTime.fromMillisecondsSinceEpoch(f.toInt(), isUtc: true),
        ),
      );
    }
    return out;
  }
}
