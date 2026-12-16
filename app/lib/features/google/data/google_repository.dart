import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../api/matix_client.dart';

/// Estado de la conexión Google del usuario (lo que devuelve
/// `GET /api/v1/google/status`).
class GoogleStatus {
  const GoogleStatus({
    required this.conectado,
    this.email,
    this.scopes = const [],
    this.tieneEscritura = false,
    this.conectadoEn,
    this.ultimoSyncEn,
  });

  final bool conectado;
  final String? email;
  final List<String> scopes;

  /// `true` si la cuenta autorizó el scope `calendar` (o
  /// `calendar.events`) en el flujo OAuth. Capa 4 Paso 2 lo agregó
  /// para el push bidireccional. Si la conexión es vieja (solo
  /// `calendar.readonly` del Paso 1), este flag viene en false y
  /// la UI muestra un banner pidiendo reconectar.
  final bool tieneEscritura;

  final DateTime? conectadoEn;
  final DateTime? ultimoSyncEn;

  factory GoogleStatus.fromJson(Map<String, dynamic> j) => GoogleStatus(
    conectado: j['conectado'] as bool? ?? false,
    email: j['email'] as String?,
    scopes: ((j['scopes'] as List?) ?? const [])
        .map((e) => e.toString())
        .toList(growable: false),
    tieneEscritura: j['tiene_escritura'] as bool? ?? false,
    conectadoEn: _parseTs(j['conectado_en']),
    ultimoSyncEn: _parseTs(j['ultimo_sync_en']),
  );
}

class GoogleSyncResumen {
  const GoogleSyncResumen({
    required this.email,
    required this.creados,
    required this.actualizados,
    required this.mandadosAPapelera,
    required this.totalRemoto,
    this.empujadosAGoogle = 0,
  });

  final String email;
  final int creados;
  final int actualizados;
  final int mandadosAPapelera;
  final int totalRemoto;

  /// Capa 4 Paso 2: cuántos eventos manuales del hub se pushearon
  /// a Google durante este sync (backfill).
  final int empujadosAGoogle;

  factory GoogleSyncResumen.fromJson(Map<String, dynamic> j) =>
      GoogleSyncResumen(
        email: j['email'] as String,
        creados: (j['creados'] as num).toInt(),
        actualizados: (j['actualizados'] as num).toInt(),
        mandadosAPapelera: (j['mandados_a_papelera'] as num).toInt(),
        totalRemoto: (j['total_remoto'] as num).toInt(),
        empujadosAGoogle: ((j['empujados_a_google'] as num?) ?? 0).toInt(),
      );
}

DateTime? _parseTs(dynamic v) => v == null ? null : DateTime.parse(v as String);

/// Conexión con Google Calendar. Dos implementaciones detrás del flag
/// `MatixConfig.usaSupabase('calendario')`: la Edge Function
/// `google-calendar` (por defecto) o el cerebro.
abstract class GoogleRepository {
  Future<GoogleStatus> status();

  /// URL OAuth a la que mandar al usuario (se abre en el navegador).
  Future<String> obtenerUrlOAuth();

  /// Sync en los dos sentidos: trae lo de Google y sube lo del hub.
  Future<GoogleSyncResumen> sincronizar();

  Future<void> desconectar();

  /// Empuje inmediato hub → Google tras crear, editar o borrar un evento.
  /// Devuelve 'subido', 'en_cola' (hay un sync corriendo), 'solo_lectura'
  /// (la conexión no deja escribir) o 'sin_cuenta'.
  Future<String> subir();
}

/// Implementación vieja: `/api/v1/google/*` del cerebro.
class GoogleRepositoryCerebro implements GoogleRepository {
  GoogleRepositoryCerebro(this._client);
  final MatixClient _client;

  @override
  Future<GoogleStatus> status() async {
    final j = await _client.getOne('/api/v1/google/status');
    return GoogleStatus.fromJson(j);
  }

  @override
  Future<String> obtenerUrlOAuth() async {
    final j = await _client.getOne('/api/v1/google/oauth/url');
    return j['url'] as String;
  }

  @override
  Future<GoogleSyncResumen> sincronizar() async {
    final j = await _client.post('/api/v1/google/sync', const {});
    return GoogleSyncResumen.fromJson(j);
  }

  @override
  Future<void> desconectar() async {
    await _client.delete('/api/v1/google/disconnect');
  }

  /// El cerebro empujaba al escribir: aquí no hay nada que hacer.
  @override
  Future<String> subir() async => 'sin_cuenta';
}

/// Implementación nueva: Edge Function `google-calendar` de Supabase
/// (`supabase/functions/google-calendar/`). Los tokens de Google nunca
/// llegan a la app: viven en `oauth_google`, cerrada a la anon key.
class GoogleRepositorySupabase implements GoogleRepository {
  GoogleRepositorySupabase(this._cliente);
  final SupabaseClient Function() _cliente;

  Future<Map<String, dynamic>> _llamar(String accion) async {
    try {
      final r = await _cliente().functions.invoke(
        'google-calendar',
        body: {'accion': accion},
      );
      return (r.data as Map).cast<String, dynamic>();
    } on FunctionException catch (e) {
      throw errorDeFuncion(e.status, e.details);
    }
  }

  /// Error legible de la Edge Function. Pura (testeable).
  static MatixApiException errorDeFuncion(int status, Object? details) {
    final msg = details is Map && details['error'] is String
        ? details['error'] as String
        : 'No pude hablar con Google. Inténtalo en un rato.';
    return MatixApiException(status, msg);
  }

  @override
  Future<GoogleStatus> status() async =>
      GoogleStatus.fromJson(await _llamar('estado'));

  @override
  Future<String> obtenerUrlOAuth() async =>
      (await _llamar('url'))['url'] as String;

  @override
  Future<GoogleSyncResumen> sincronizar() async =>
      GoogleSyncResumen.fromJson(await _llamar('sincronizar'));

  @override
  Future<void> desconectar() async {
    await _llamar('desconectar');
  }

  @override
  Future<String> subir() async =>
      (await _llamar('subir'))['estado'] as String? ?? 'subido';
}
