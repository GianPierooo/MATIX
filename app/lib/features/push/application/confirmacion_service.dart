import 'dart:convert';

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../../../config.dart';
import '../../tareas/domain/mover_tareas.dart';
import '../../tareas/domain/tarea.dart';

/// Servicio ÚNICO para aplicar la confirmación de tareas (rendición de cuentas)
/// y de asistencia a eventos. Lo usan TRES rutas:
///   - el handler de background de la noti (`manejarTapRendicionCuentas`,
///     `manejarTapAsistencia`), que sigue siendo top-level y simple;
///   - la UI in-app (Tu día + Cierre del día), que confirma con un toque
///     cuando el usuario VE el ítem pasado, sin esperar la noti;
///   - la pantalla de Diagnóstico, que dispara un "ping" y verifica que el
///     POST llegó al cerebro.
///
/// INSTRUMENTACIÓN: cada intento guarda un registro local con timestamp + ok/
/// error en `SharedPreferences`. La pantalla de Diagnóstico lo lee para que el
/// usuario vea evidencia ("último 'hecho': hace 12s, OK 200") en vez de
/// adivinar dónde se rompió la cadena. Es liviano (~30 entradas con rotación).
///
/// Acciones válidas:
///   - tareas: hecho | mas_tarde | manana
///   - asistencia: si_fui | no_fui | reprogramar

const Set<String> _accionesTarea = {'hecho', 'mas_tarde', 'manana'};
const Set<String> _accionesAsistencia = {'si_fui', 'no_fui', 'reprogramar'};

/// Tipo de evento confirmado, para diferenciar en el log de diagnóstico.
enum TipoConfirmacion { tarea, asistencia, diagnostico }

/// Una entrada del log local (instrumentación de la cadena).
class EntradaConfirmacion {
  const EntradaConfirmacion({
    required this.cuando,
    required this.tipo,
    required this.ref,
    required this.accion,
    required this.ok,
    this.statusCode,
    this.error,
  });

  final DateTime cuando;
  final TipoConfirmacion tipo;

  /// Id del ítem o etiqueta breve (tarea_id / evento_id / `diag:<accion>`).
  final String ref;
  final String accion;
  final bool ok;
  final int? statusCode;
  final String? error;

  Map<String, dynamic> toJson() => {
        'cuando': cuando.toIso8601String(),
        'tipo': tipo.name,
        'ref': ref,
        'accion': accion,
        'ok': ok,
        if (statusCode != null) 'status': statusCode,
        if (error != null) 'error': error,
      };

  static EntradaConfirmacion? fromJson(Map<String, dynamic> j) {
    try {
      return EntradaConfirmacion(
        cuando: DateTime.parse(j['cuando'] as String),
        tipo: TipoConfirmacion.values.byName(j['tipo'] as String),
        ref: j['ref'] as String,
        accion: j['accion'] as String,
        ok: j['ok'] as bool,
        statusCode: (j['status'] as num?)?.toInt(),
        error: j['error'] as String?,
      );
    } catch (_) {
      return null;
    }
  }
}

/// Resultado simple de un intento.
class ResultadoConfirmacion {
  const ResultadoConfirmacion({
    required this.ok,
    this.statusCode,
    this.mensaje,
  });
  final bool ok;
  final int? statusCode;
  final String? mensaje;
}

const String _kLogPrefs = 'confirmaciones_log_v1';
const int _topeLog = 30;

class ConfirmacionService {
  ConfirmacionService({http.Client? cliente})
      : _cliente = cliente ?? http.Client();

  final http.Client _cliente;

  Future<ResultadoConfirmacion> confirmarTarea({
    required String tareaId,
    required String accion,
    Duration timeout = const Duration(seconds: 15),
  }) async {
    if (tareaId.isEmpty || !_accionesTarea.contains(accion)) {
      return const ResultadoConfirmacion(ok: false, mensaje: 'argumentos inválidos');
    }
    // Sin cerebro: directo a Supabase por REST con la anon key (HTTP plano,
    // porque también corre en el isolate de fondo de la notificación).
    //   - hecho              → RPC `completar_tarea` (la misma de la app).
    //   - manana / mas_tarde → la tarea pasa a mañana con la misma regla que
    //     «Mañana» en Tareas (`cambiosMover`). Sin el planificador del
    //     cerebro no hay «próximo hueco de hoy», así que «más tarde» cae a
    //     mañana, que era su respaldo cuando no quedaba ventana.
    if (MatixConfig.usaSupabase('tareas') && MatixConfig.tieneSupabase) {
      if (accion == 'hecho') {
        return _post(
          path: '/rest/v1/rpc/completar_tarea',
          base: MatixConfig.supabaseUrl,
          headersExtra: _headersSupabase,
          body: {'p_id': tareaId},
          tipo: TipoConfirmacion.tarea,
          ref: tareaId,
          accion: accion,
          timeout: timeout,
        );
      }
      return _moverAMananaSupabase(tareaId, accion, timeout);
    }
    return _post(
      path: '/api/v1/push/rendicion-cuentas/accion',
      body: {'tarea_id': tareaId, 'accion': accion},
      tipo: TipoConfirmacion.tarea,
      ref: tareaId,
      accion: accion,
      timeout: timeout,
    );
  }

  Future<ResultadoConfirmacion> confirmarAsistencia({
    required String eventoId,
    required String accion,
    Duration timeout = const Duration(seconds: 15),
  }) async {
    if (eventoId.isEmpty || !_accionesAsistencia.contains(accion)) {
      return const ResultadoConfirmacion(ok: false, mensaje: 'argumentos inválidos');
    }
    // Sin cerebro: la RPC `marcar_asistencia_evento` (0063) por REST, con la
    // anon key. Va por HTTP plano (no por el SupabaseClient) porque esto
    // también corre en el isolate de background de la notificación.
    if (MatixConfig.usaSupabase('calendario') && MatixConfig.tieneSupabase) {
      return _post(
        path: '/rest/v1/rpc/marcar_asistencia_evento',
        base: MatixConfig.supabaseUrl,
        headersExtra: _headersSupabase,
        body: {'p_id': eventoId, 'p_accion': accion},
        tipo: TipoConfirmacion.asistencia,
        ref: eventoId,
        accion: accion,
        timeout: timeout,
      );
    }
    return _post(
      path: '/api/v1/push/asistencia/accion',
      body: {'evento_id': eventoId, 'accion': accion},
      tipo: TipoConfirmacion.asistencia,
      ref: eventoId,
      accion: accion,
      timeout: timeout,
    );
  }

  /// Para la pantalla de Diagnóstico: aplica una acción de prueba contra una
  /// `tareaId` real (la app la elige) o no hace POST si no la pasa — solo
  /// queremos comprobar la cadena handler→POST→cerebro. Loguea el intento.
  Future<ResultadoConfirmacion> diagnosticoPing({
    required String etiqueta,
  }) async {
    final ahora = DateTime.now();
    final res = const ResultadoConfirmacion(ok: true, mensaje: 'diagnóstico local');
    await _registrar(EntradaConfirmacion(
      cuando: ahora,
      tipo: TipoConfirmacion.diagnostico,
      ref: 'diag',
      accion: etiqueta,
      ok: res.ok,
    ));
    return res;
  }

  static const Map<String, String> _headersSupabase = {
    'apikey': MatixConfig.supabaseAnonKey,
    'Authorization': 'Bearer ${MatixConfig.supabaseAnonKey}',
  };

  /// Lee la tarea y la pasa a mañana (misma regla que «Mañana» en Tareas).
  Future<ResultadoConfirmacion> _moverAMananaSupabase(
    String tareaId,
    String accion,
    Duration timeout,
  ) async {
    final ahora = DateTime.now();
    final filtro = 'id=eq.${Uri.encodeQueryComponent(tareaId)}';
    try {
      final resp = await _cliente
          .get(
            Uri.parse('${MatixConfig.supabaseUrl}/rest/v1/tareas?$filtro&select=*'),
            headers: _headersSupabase,
          )
          .timeout(timeout);
      if (resp.statusCode != 200) {
        await _registrar(EntradaConfirmacion(
          cuando: ahora, tipo: TipoConfirmacion.tarea, ref: tareaId,
          accion: accion, ok: false, statusCode: resp.statusCode,
          error: _resumenError(resp.body),
        ));
        return ResultadoConfirmacion(
          ok: false, statusCode: resp.statusCode,
          mensaje: 'HTTP ${resp.statusCode}',
        );
      }
      final filas = json.decode(resp.body) as List<dynamic>;
      if (filas.isEmpty) {
        await _registrar(EntradaConfirmacion(
          cuando: ahora, tipo: TipoConfirmacion.tarea, ref: tareaId,
          accion: accion, ok: false, error: 'no existe',
        ));
        return const ResultadoConfirmacion(ok: false, mensaje: 'No existe esa tarea.');
      }
      final t = Tarea.fromJson(filas.first as Map<String, dynamic>);
      return await _post(
        path: '/rest/v1/tareas?$filtro',
        metodo: 'PATCH',
        base: MatixConfig.supabaseUrl,
        headersExtra: _headersSupabase,
        body: cambiosMover(t, DestinoRapido.manana, ahora),
        tipo: TipoConfirmacion.tarea,
        ref: tareaId,
        accion: accion,
        timeout: timeout,
      );
    } catch (e) {
      debugPrint('Confirmacion: mover a mañana fallo ($e).');
      await _registrar(EntradaConfirmacion(
        cuando: ahora, tipo: TipoConfirmacion.tarea, ref: tareaId,
        accion: accion, ok: false, error: '${e.runtimeType}',
      ));
      return ResultadoConfirmacion(ok: false, mensaje: '${e.runtimeType}');
    }
  }

  Future<ResultadoConfirmacion> _post({
    required String path,
    required Map<String, dynamic> body,
    String metodo = 'POST',
    required TipoConfirmacion tipo,
    required String ref,
    required String accion,
    required Duration timeout,
    String? base,
    Map<String, String> headersExtra = const {},
  }) async {
    final raiz = base ?? MatixConfig.apiUrl;
    if (raiz.isEmpty) {
      await _registrar(EntradaConfirmacion(
        cuando: DateTime.now(), tipo: tipo, ref: ref, accion: accion,
        ok: false, error: 'API URL vacía',
      ));
      return const ResultadoConfirmacion(ok: false, mensaje: 'API URL vacía');
    }
    final uri = Uri.parse('$raiz$path');
    final headers = <String, String>{
      'Content-Type': 'application/json',
      if (base == null && MatixConfig.hasApiKey) 'X-Matix-Key': MatixConfig.apiKey,
      ...headersExtra,
    };
    final ahora = DateTime.now();
    try {
      final cuerpo = json.encode(body);
      final resp = await (metodo == 'PATCH'
              ? _cliente.patch(uri, headers: headers, body: cuerpo)
              : _cliente.post(uri, headers: headers, body: cuerpo))
          .timeout(timeout);
      final ok = resp.statusCode >= 200 && resp.statusCode < 300;
      await _registrar(EntradaConfirmacion(
        cuando: ahora, tipo: tipo, ref: ref, accion: accion,
        ok: ok, statusCode: resp.statusCode,
        error: ok ? null : _resumenError(resp.body),
      ));
      return ResultadoConfirmacion(
        ok: ok,
        statusCode: resp.statusCode,
        mensaje: ok ? null : 'HTTP ${resp.statusCode}',
      );
    } catch (e) {
      debugPrint('Confirmacion: $tipo $accion fallo ($e).');
      await _registrar(EntradaConfirmacion(
        cuando: ahora, tipo: tipo, ref: ref, accion: accion,
        ok: false, error: '${e.runtimeType}',
      ));
      return ResultadoConfirmacion(ok: false, mensaje: '${e.runtimeType}');
    }
  }

  String _resumenError(String body) {
    if (body.length > 160) return body.substring(0, 160);
    return body;
  }

  /// Persistencia LOCAL del log de intentos (los últimos [_topeLog]).
  Future<void> _registrar(EntradaConfirmacion e) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final crudo = prefs.getStringList(_kLogPrefs) ?? const [];
      final nuevas = <String>[json.encode(e.toJson()), ...crudo];
      if (nuevas.length > _topeLog) {
        nuevas.removeRange(_topeLog, nuevas.length);
      }
      await prefs.setStringList(_kLogPrefs, nuevas);
    } catch (_) {
      // Logging es best-effort: jamás romper el flujo del usuario.
    }
  }

  Future<List<EntradaConfirmacion>> leerLog() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final crudo = prefs.getStringList(_kLogPrefs) ?? const [];
      return crudo
          .map((s) {
            try {
              return EntradaConfirmacion.fromJson(
                  json.decode(s) as Map<String, dynamic>);
            } catch (_) {
              return null;
            }
          })
          .whereType<EntradaConfirmacion>()
          .toList();
    } catch (_) {
      return const [];
    }
  }

  Future<void> limpiarLog() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_kLogPrefs);
    } catch (_) {}
  }

  void cerrar() => _cliente.close();
}

final confirmacionServiceProvider = Provider<ConfirmacionService>(
  (ref) => ConfirmacionService(),
);
