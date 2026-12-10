import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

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
