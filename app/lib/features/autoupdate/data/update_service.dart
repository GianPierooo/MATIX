import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../../config.dart';

/// Info de una versión disponible en el servidor.
class UpdateDisponible {
  const UpdateDisponible({
    required this.version,
    required this.buildNumber,
    required this.apkUrl,
    required this.notas,
    this.sha,
  });

  final String version;
  final int buildNumber;
  final String apkUrl;
  final String notas;
  final String? sha;
}

/// Razón por la que falló el chequeo. Categorías diagnósticas para
/// que el UI muestre algo útil en lugar de "Sin conexión" siempre.
enum RazonFallo {
  /// No se pudo contactar a Supabase (sin red, DNS, timeout).
  sinRed,
  /// Supabase devolvió 401/403: la anon key embebida no sirve.
  authInvalida,
  /// Supabase devolvió un código no-2xx distinto a 401/403.
  errorServidor,
  /// La respuesta llegó pero no se pudo parsear (campos faltantes,
  /// tipos inesperados).
  parseo,
  /// Build local no inyectado (typically dev local sin --dart-define).
  /// NO es un fallo real, pero queremos verlo en la UI.
  buildLocalAusente,
  /// La app se compiló sin SUPABASE_URL / SUPABASE_ANON_KEY.
  sinConfig,
  /// Cualquier otra cosa.
  otro,
}

/// Resultado del chequeo de actualización.
sealed class UpdateCheckResult {
  const UpdateCheckResult({required this.buildLocal});

  /// Build local SIEMPRE disponible — incluso cuando el chequeo
  /// remoto falló. La UI lo muestra para que el usuario sepa qué
  /// versión está corriendo.
  final int buildLocal;
}

class Actualizado extends UpdateCheckResult {
  const Actualizado({required super.buildLocal, this.buildRemoto});

  /// Si pudimos leer el build remoto, lo guardamos para mostrar
  /// "estás al día (instalado X / disponible X)". `null` si la
  /// tabla `app_versions` está vacía.
  final int? buildRemoto;
}

class HayActualizacion extends UpdateCheckResult {
  const HayActualizacion({
    required super.buildLocal,
    required this.info,
  });
  final UpdateDisponible info;
}

class ChequeoFallido extends UpdateCheckResult {
  const ChequeoFallido({
    required super.buildLocal,
    required this.razon,
    required this.detalle,
  });
  final RazonFallo razon;
  /// String legible para mostrar al usuario (status code, mensaje
  /// del error, etc.). No se muestra solo — la UI lo combina con
  /// la `razon` que sabe interpretar.
  final String detalle;
}

/// Servicio de auto-actualización (Android), SIN cerebro.
///
/// Distribución privada (migración 0050): el CI sube el APK al bucket
/// PRIVADO `apks` de Supabase Storage y registra la versión en
/// `app_versions` con el nombre del objeto (`apk_objeto`). La app:
///   1. lee la última fila de `app_versions` (PostgREST, rol anon);
///   2. si el build remoto es mayor, pide una URL FIRMADA de corta vida
///      para ese objeto (`/storage/v1/object/sign/apks/<obj>`).
/// Nunca existe una URL pública del APK: el repo es público y el APK
/// lleva la anon key.
///
/// El build local NO se lee del manifest: lo inyecta el CI con
/// `--dart-define MATIX_BUILD_NUMBER=$GITHUB_RUN_NUMBER`, porque
/// `--split-per-abi` muta el versionCode (base * 1000 + abi).
class UpdateService {
  UpdateService({
    required http.Client client,
    required String supabaseUrl,
    required String anonKey,
    int? buildLocal,
  })  : _client = client,
        _url = supabaseUrl.endsWith('/')
            ? supabaseUrl.substring(0, supabaseUrl.length - 1)
            : supabaseUrl,
        _anonKey = anonKey,
        _buildLocal = buildLocal ?? MatixConfig.buildNumber;

  final http.Client _client;
  final String _url;
  final String _anonKey;
  final int _buildLocal;

  /// Vida de la URL firmada. Holgada para que el diálogo pueda quedar
  /// abierto un rato; corta para que un enlace copiado no sirva días.
  static const int vidaUrlSegundos = 6 * 60 * 60;

  Map<String, String> get _headers => {
        'apikey': _anonKey,
        'Authorization': 'Bearer $_anonKey',
        'Content-Type': 'application/json',
      };

  Future<UpdateCheckResult> chequear() async {
    final buildLocal = _buildLocal;
    if (_url.isEmpty || _anonKey.isEmpty) {
      return ChequeoFallido(
        buildLocal: buildLocal,
        razon: RazonFallo.sinConfig,
        detalle: 'Build sin SUPABASE_URL / SUPABASE_ANON_KEY',
      );
    }

    // 1. Última versión registrada.
    final http.Response resp;
    try {
      resp = await _client
          .get(
            Uri.parse(
              '$_url/rest/v1/app_versions'
              '?select=version,build_number,apk_objeto,notas,sha'
              '&order=build_number.desc&limit=1',
            ),
            headers: _headers,
          )
          .timeout(const Duration(seconds: 15));
    } catch (e) {
      return ChequeoFallido(
        buildLocal: buildLocal,
        razon: RazonFallo.sinRed,
        detalle: e.toString(),
      );
    }
    if (resp.statusCode < 200 || resp.statusCode >= 300) {
      return ChequeoFallido(
        buildLocal: buildLocal,
        razon: _razonDeStatus(resp.statusCode),
        detalle: 'HTTP ${resp.statusCode}',
      );
    }

    final String version;
    final int buildRemoto;
    final String objeto;
    final String notas;
    final String? sha;
    try {
      final filas = json.decode(utf8.decode(resp.bodyBytes)) as List;
      if (filas.isEmpty) return Actualizado(buildLocal: buildLocal);
      final j = filas.first as Map<String, dynamic>;
      version = j['version'] as String;
      buildRemoto = (j['build_number'] as num).toInt();
      objeto = j['apk_objeto'] as String;
      notas = (j['notas'] as String?) ?? '';
      sha = j['sha'] as String?;
    } catch (e) {
      return ChequeoFallido(
        buildLocal: buildLocal,
        razon: RazonFallo.parseo,
        detalle: 'Campos inesperados en app_versions: $e',
      );
    }

    if (buildRemoto <= buildLocal) {
      return Actualizado(buildLocal: buildLocal, buildRemoto: buildRemoto);
    }

    // 2. URL firmada del APK (solo si hay algo que bajar).
    final http.Response firma;
    try {
      firma = await _client
          .post(
            Uri.parse(
              '$_url/storage/v1/object/sign/apks/${Uri.encodeComponent(objeto)}',
            ),
            headers: _headers,
            body: json.encode({'expiresIn': vidaUrlSegundos}),
          )
          .timeout(const Duration(seconds: 15));
    } catch (e) {
      return ChequeoFallido(
        buildLocal: buildLocal,
        razon: RazonFallo.sinRed,
        detalle: e.toString(),
      );
    }
    if (firma.statusCode < 200 || firma.statusCode >= 300) {
      return ChequeoFallido(
        buildLocal: buildLocal,
        razon: _razonDeStatus(firma.statusCode),
        detalle: 'Firma del APK: HTTP ${firma.statusCode}',
      );
    }
    final String apkUrl;
    try {
      final f = json.decode(utf8.decode(firma.bodyBytes)) as Map;
      final rel = f['signedURL'] as String;
      apkUrl = '$_url/storage/v1${rel.startsWith('/') ? rel : '/$rel'}';
    } catch (e) {
      return ChequeoFallido(
        buildLocal: buildLocal,
        razon: RazonFallo.parseo,
        detalle: 'Respuesta inesperada al firmar el APK: $e',
      );
    }

    return HayActualizacion(
      buildLocal: buildLocal,
      info: UpdateDisponible(
        version: version,
        buildNumber: buildRemoto,
        apkUrl: apkUrl,
        notas: notas,
        sha: sha,
      ),
    );
  }

  RazonFallo _razonDeStatus(int code) {
    if (code == 401 || code == 403) return RazonFallo.authInvalida;
    return RazonFallo.errorServidor;
  }
}
