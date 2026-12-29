import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Qué alarma puede dar este teléfono.
enum TipoAlarma {
  /// Android: `setAlarmClock` + pantalla completa.
  android,

  /// iPhone con iOS 26 o más: AlarmKit.
  alarmKit,

  /// iPhone anterior a iOS 26: solo avisos (no suenan en silencio).
  avisos,

  /// Web, tests o sin plugin.
  ninguna,
}

class EstadoAlarma {
  const EstadoAlarma({
    required this.tipo,
    required this.autorizada,
    required this.pantallaCompleta,
    required this.notificaciones,
    this.permiso,
  });

  static const ninguna = EstadoAlarma(
    tipo: TipoAlarma.ninguna,
    autorizada: false,
    pantallaCompleta: false,
    notificaciones: false,
  );

  final TipoAlarma tipo;

  /// Android: alarmas exactas permitidas. iPhone 26+: permiso de alarmas.
  final bool autorizada;

  /// Android 14+: puede mostrar la pantalla de alarma sobre el bloqueo.
  final bool pantallaCompleta;
  final bool notificaciones;

  /// iPhone: "autorizada", "denegada" o "sin_decidir".
  final String? permiso;

  bool get esAlarmaReal =>
      tipo == TipoAlarma.android || tipo == TipoAlarma.alarmKit;

  /// Lo que falta para que suene bien, en una línea (null si nada).
  String? get falta {
    switch (tipo) {
      case TipoAlarma.android:
        if (!autorizada) {
          return 'Falta permitir "Alarmas y recordatorios" para Matix.';
        }
        if (!pantallaCompleta) {
          return 'Falta permitir la pantalla completa para que la alarma se '
              'vea con el teléfono bloqueado.';
        }
        if (!notificaciones)
          return 'Las notificaciones de Matix están apagadas.';
        return null;
      case TipoAlarma.alarmKit:
        if (permiso == 'denegada') {
          return 'Las alarmas de Matix están apagadas en Ajustes del iPhone.';
        }
        if (permiso == 'sin_decidir') {
          return 'Falta darle permiso a Matix para poner alarmas.';
        }
        return null;
      case TipoAlarma.avisos:
        return 'Tu iPhone no tiene iOS 26: te aviso con notificaciones, pero no '
            'suenan en modo silencio.';
      case TipoAlarma.ninguna:
        return 'Este dispositivo no puede poner alarmas.';
    }
  }
}

/// Lo que el usuario tocó en la alarma con la app cerrada.
class EventoAlarma {
  const EventoAlarma(this.tipo, this.en);

  /// "sono", "despierto" o "pospuso".
  final String tipo;
  final DateTime en;
}

/// Puente con el código nativo (`AlarmaSueno.kt`, `AlarmaSueno.swift`).
class AlarmaNativa {
  const AlarmaNativa();

  static const _canal = MethodChannel('dev.matix.matix/alarma');

  bool get _disponible =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  Future<T?> _llamar<T>(String metodo, [Map<String, dynamic>? args]) async {
    if (!_disponible) return null;
    try {
      return await _canal.invokeMethod<T>(metodo, args);
    } on MissingPluginException {
      return null;
    } on PlatformException catch (e) {
      debugPrint('Alarma: $metodo falló (${e.code}).');
      return null;
    }
  }

  /// Reemplaza todas las alarmas. Devuelve cuántas quedaron programadas.
  Future<int> programar(
    List<DateTime> alarmas, {
    required String titulo,
    required int posponerMax,
    required int posponerMin,
    bool reto = false,
    bool comprobar = false,
    int comprobarMin = 5,
    bool suave = false,
  }) async {
    final n = await _llamar<int>('programar', {
      'titulo': titulo,
      'posponerMax': posponerMax,
      'posponerMin': posponerMin,
      'reto': reto,
      'comprobar': comprobar,
      'comprobarMin': comprobarMin,
      'suave': suave,
      'alarmas': [
        for (var i = 0; i < alarmas.length; i++)
          {'id': i + 1, 'en': alarmas[i].millisecondsSinceEpoch},
      ],
    });
    return n ?? 0;
  }

  Future<void> cancelar() => _llamar<bool>('cancelar');

  /// Toca 12 s del despertar suave (Android). false si no se pudo.
  Future<bool> muestraSuave() async =>
      await _llamar<bool>('muestraSuave') ?? false;

  Future<void> detenerMuestra() => _llamar<bool>('detenerMuestra');

  Future<void> detener() => _llamar<bool>('detener');

  Future<EstadoAlarma> estado() async {
    final m = await _llamar<Map<Object?, Object?>>('estado');
    if (m == null) return EstadoAlarma.ninguna;
    final tipo = switch (m['plataforma']) {
      'android' => TipoAlarma.android,
      'alarmkit' => TipoAlarma.alarmKit,
      'notificacion' => TipoAlarma.avisos,
      _ => TipoAlarma.ninguna,
    };
    return EstadoAlarma(
      tipo: tipo,
      autorizada: m['autorizada'] == true,
      pantallaCompleta: m['pantallaCompleta'] == true,
      notificaciones: m['notificaciones'] == true,
      permiso: m['permiso'] as String?,
    );
  }

  /// Pide el permiso que falta (iPhone: AlarmKit; Android: abre Ajustes).
  Future<bool> pedirPermiso() async =>
      await _llamar<bool>('pedirPermiso') ?? false;

  Future<void> abrirAjustesPantallaCompleta() =>
      _llamar<bool>('abrirAjustesPantallaCompleta');

  Future<List<EventoAlarma>> eventos() async {
    final l = await _llamar<List<Object?>>('eventos');
    if (l == null) return const [];
    return [
      for (final e in l)
        if (e is Map)
          EventoAlarma(
            '${e['tipo']}',
            DateTime.fromMillisecondsSinceEpoch(
              (e['en'] as num).toInt(),
              isUtc: true,
            ),
          ),
    ];
  }

  /// Solo iPhone: los ids de los avisos de rutina por noche ("yyyy-MM-dd"),
  /// para que "Me voy a dormir" desde Siri o Atajos los quite sin abrir Matix.
  Future<void> rutina(Map<String, List<int>> noches) =>
      _llamar<bool>('rutina', {
        'noches': [
          for (final e in noches.entries) {'noche': e.key, 'ids': e.value},
        ],
      });

  /// Solo iPhone: la actividad en vivo "Durmiendo" (pantalla de bloqueo e
  /// Isla dinámica). No hace nada mientras la extensión esté apagada.
  Future<void> actividadIniciar(DateTime acostado) => _llamar<bool>(
    'actividadIniciar',
    {'acostado': acostado.millisecondsSinceEpoch},
  );

  Future<void> actividadTerminar() => _llamar<bool>('actividadTerminar');

  /// Solo Android: abre las alarmas del Reloj del sistema. false si no se pudo.
  Future<bool> abrirReloj() async => await _llamar<bool>('abrirReloj') ?? false;

  /// Solo Android: abre el Reloj del sistema con la alarma lista.
  Future<bool> crearEnReloj({
    required int hora,
    required int minuto,
    required String mensaje,
  }) async =>
      await _llamar<bool>('crearEnReloj', {
        'hora': hora,
        'minuto': minuto,
        'mensaje': mensaje,
      }) ??
      false;
}
