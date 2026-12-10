import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../api/matix_client.dart';
import '../../../config.dart';
import '../../../core/providers.dart';
import '../../../core/supabase/supabase_base.dart';

/// Push (FCM): registra el token de este dispositivo y dispara un push de
/// prueba.
///
/// Es el EJEMPLO del patrón de repositorios del Plan sin servidor
/// (`docs/Guia_Repos_Supabase.md`): una interfaz, dos implementaciones
/// (cerebro / Supabase) y un provider que elige según
/// `MatixConfig.usaSupabase('push')`. La UI solo conoce la interfaz.
abstract class PushRepository {
  /// Guarda (upsert) el token de FCM para que el servidor mande push.
  Future<void> registrarToken(String token, {String plataforma = 'android'});

  /// Pide un push de prueba a los tokens registrados.
  /// Devuelve `{enviados, fallidos, detalle}`.
  Future<Map<String, dynamic>> probar();
}

/// Implementación vieja: endpoints del cerebro (FastAPI).
class PushRepositoryCerebro implements PushRepository {
  PushRepositoryCerebro(this._client);
  final MatixClient _client;

  @override
  Future<void> registrarToken(String token,
      {String plataforma = 'android'}) async {
    await _client.post(
      '/api/v1/push/registrar-token',
      {'token': token, 'plataforma': plataforma},
    );
  }

  @override
  Future<Map<String, dynamic>> probar() {
    return _client.post('/api/v1/push/probar', const {});
  }
}

/// Implementación nueva: tabla `device_tokens` y Edge Function
/// `recordatorios` de Supabase.
///
/// Recibe el cliente PEREZOSO (una función) porque `PushService` se crea al
/// arrancar la app: si el build no trae Supabase, el error sale al usar el
/// repo (y `PushService` lo atrapa), no al construirlo.
class PushRepositorySupabase implements PushRepository {
  PushRepositorySupabase(this._cliente);
  final SupabaseClient Function() _cliente;
  SupabaseClient get _db => _cliente();

  /// Fila que se guarda en `device_tokens`. Pura para poder testearla.
  static Map<String, dynamic> filaToken(String token, String plataforma,
          DateTime ahora) =>
      {
        'token': token,
        'plataforma': plataforma,
        'actualizado_en': ahora.toUtc().toIso8601String(),
      };

  @override
  Future<void> registrarToken(String token,
      {String plataforma = 'android'}) async {
    await _db.from('device_tokens').upsert(
          filaToken(token, plataforma, DateTime.now()),
          onConflict: 'token',
        );
  }

  @override
  Future<Map<String, dynamic>> probar() async {
    final res = await _db.functions.invoke(
      'recordatorios',
      body: const {'prueba': true},
    );
    return resumenPrueba(res.data);
  }

  /// Normaliza la respuesta de la Edge Function al formato de siempre.
  static Map<String, dynamic> resumenPrueba(dynamic data) {
    final m = data is Map ? Map<String, dynamic>.from(data) : const {};
    return {
      'enviados': (m['enviados'] as num?)?.toInt() ?? 0,
      'fallidos': (m['fallidos'] as num?)?.toInt() ?? 0,
      'detalle': m['detalle'] ?? const [],
    };
  }
}

final pushRepositoryProvider = Provider<PushRepository>((ref) {
  if (MatixConfig.usaSupabase('push')) {
    return PushRepositorySupabase(() => ref.read(supabaseClientProvider));
  }
  return PushRepositoryCerebro(ref.watch(matixClientProvider));
});
