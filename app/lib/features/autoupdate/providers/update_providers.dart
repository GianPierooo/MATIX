import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart';

import '../../../config.dart';
import '../../../core/plataforma.dart';
import '../data/update_service.dart';

final updateServiceProvider = Provider<UpdateService>((ref) {
  final client = http.Client();
  ref.onDispose(client.close);
  return UpdateService(
    client: client,
    // Vacías en dev local sin defines: el chequeo devuelve
    // `RazonFallo.sinConfig` en vez de romperse.
    supabaseUrl: MatixConfig.supabaseUrl,
    anonKey: MatixConfig.supabaseAnonKey,
  );
});

/// `true` solo en Android: el APK por URL firmada es cosa de Android. En
/// iPhone la app llega por TestFlight, que avisa y actualiza solo.
bool get autoupdateDisponible => esAndroid;

/// Resultado del chequeo al iniciar. Se computa una vez al abrir la
/// app (lazy: cuando el HomeShell lo `watch`-ea). Para re-chequear
/// (botón "Buscar actualizaciones" en Ajustes),
/// `ref.invalidate(updateCheckProvider)`.
final updateCheckProvider = FutureProvider<UpdateCheckResult>((ref) async {
  if (!autoupdateDisponible) {
    return const Actualizado(buildLocal: MatixConfig.buildNumber);
  }
  final svc = ref.watch(updateServiceProvider);
  return svc.chequear();
});

/// versionCode del instalable nativo (el APK de verdad). Un patch de
/// Shorebird cambia el Dart pero no los recursos nativos (íconos), así que
/// ver los dos números juntos dice qué APK hay en el teléfono.
final versionNativaProvider = FutureProvider<String?>((ref) async {
  try {
    final p = await PackageInfo.fromPlatform();
    return p.buildNumber.isEmpty ? null : p.buildNumber;
  } catch (_) {
    return null;
  }
});

/// "versión 465", o "versión 465 · APK 448" si el instalable no coincide.
String textoVersion(int dart, String? nativa) =>
    nativa == null || nativa == '$dart'
    ? 'versión $dart'
    : 'versión $dart · APK $nativa';
