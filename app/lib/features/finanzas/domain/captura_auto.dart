import 'package:flutter/foundation.dart';

import 'movimiento.dart';

/// Captura automática de Plata (migraciones 0081 y 0082).
///
/// Los yapeos, plineos y consumos con tarjeta llegan solos por dos vías: los
/// correos del banco (Apps Script → Edge Function) y los avisos de Android.
/// El parseo, el dedupe y la categoría los hace el trigger SQL; aquí solo se
/// modela lo que la app muestra y se escriben los textos (puros, probados).

enum EstadoCaptura {
  porRevisar('por_revisar'),
  guardado('guardado'),
  duplicado('duplicado'),
  ignorado('ignorado'),
  noEntendido('no_entendido'),
  descartado('descartado');

  const EstadoCaptura(this.valor);
  final String valor;

  static EstadoCaptura de(String? v) => EstadoCaptura.values.firstWhere(
    (e) => e.valor == v,
    orElse: () => EstadoCaptura.porRevisar,
  );
}

enum ModoCaptura { revisar, instante }

@immutable
class Captura {
  const Captura({
    required this.id,
    required this.via,
    required this.estado,
    required this.recibidoEn,
    this.fuente,
    this.tipo,
    this.monto,
    this.comercio,
    this.ocurridoEn,
    this.cuentaId,
    this.cuentaDestinoId,
    this.categoriaId,
    this.movimientoId,
    this.asunto = '',
    this.texto = '',
  });

  final String id;

  /// 'correo' o 'notificacion'.
  final String via;
  final EstadoCaptura estado;
  final DateTime recibidoEn;
  final String? fuente;
  final TipoMovimiento? tipo;
  final double? monto;
  final String? comercio;
  final DateTime? ocurridoEn;
  final String? cuentaId;
  final String? cuentaDestinoId;
  final String? categoriaId;
  final String? movimientoId;
  final String asunto;

  /// Solo lo no entendido guarda el texto (sin códigos).
  final String texto;

  DateTime get cuando => ocurridoEn ?? recibidoEn;
  bool get esCorreo => via == 'correo';

  /// Lo que falta para poder guardarla.
  bool get faltaCuentaDestino =>
      tipo == TipoMovimiento.transferencia &&
      (cuentaId == null || cuentaDestinoId == null);

  factory Captura.fromJson(Map<String, dynamic> j) {
    final tipo = j['tipo'] as String?;
    return Captura(
      id: j['id'] as String,
      via: j['via'] as String? ?? 'correo',
      estado: EstadoCaptura.de(j['estado'] as String?),
      recibidoEn: DateTime.parse(j['recibido_en'] as String),
      fuente: j['fuente'] as String?,
      tipo: tipo == null ? null : tipoMovimientoDe(tipo),
      monto: (j['monto'] as num?)?.toDouble(),
      comercio: j['comercio'] as String?,
      ocurridoEn: j['ocurrido_en'] == null
          ? null
          : DateTime.parse(j['ocurrido_en'] as String),
      cuentaId: j['cuenta_id'] as String?,
      cuentaDestinoId: j['cuenta_destino_id'] as String?,
      categoriaId: j['categoria_id'] as String?,
      movimientoId: j['movimiento_id'] as String?,
      asunto: j['asunto'] as String? ?? '',
      texto: j['texto'] as String? ?? '',
    );
  }
}

@immutable
class ConfigCaptura {
  const ConfigCaptura({
    this.modo = ModoCaptura.revisar,
    this.aliasDueno = const [],
    this.ultimoLatidoCorreo,
    this.ultimoImportCorreo,
  });

  final ModoCaptura modo;

  /// Cómo te nombran los bancos a ti (para reconocer un yapeo a ti mismo).
  final List<String> aliasDueno;
  final DateTime? ultimoLatidoCorreo;
  final DateTime? ultimoImportCorreo;

  factory ConfigCaptura.fromJson(Map<String, dynamic> j) => ConfigCaptura(
    modo: j['modo'] == 'instante' ? ModoCaptura.instante : ModoCaptura.revisar,
    aliasDueno: [for (final a in (j['alias_dueno'] as List? ?? [])) '$a'],
    ultimoLatidoCorreo: _fecha(j['ultimo_latido_correo']),
    ultimoImportCorreo: _fecha(j['ultimo_import_correo']),
  );
}

DateTime? _fecha(Object? v) => v == null ? null : DateTime.parse(v as String);

@immutable
class ReglaCaptura {
  const ReglaCaptura({
    required this.id,
    required this.palabra,
    required this.categoriaId,
  });
  final String id;
  final String palabra;
  final String categoriaId;

  factory ReglaCaptura.fromJson(Map<String, dynamic> j) => ReglaCaptura(
    id: j['id'] as String,
    palabra: j['palabra'] as String? ?? '',
    categoriaId: j['categoria_id'] as String,
  );
}

/// Estado del lector de avisos de Android (lo da el lado nativo).
@immutable
class EstadoLector {
  const EstadoLector({
    this.acceso = false,
    this.bateria = false,
    this.activo = false,
    this.ultimoAviso,
    this.ultimoEnvio,
    this.ultimoError,
    this.pendientes = 0,
  });

  final bool acceso;

  /// true = Android no lo apaga para ahorrar batería.
  final bool bateria;
  final bool activo;
  final DateTime? ultimoAviso;
  final DateTime? ultimoEnvio;
  final DateTime? ultimoError;
  final int pendientes;

  factory EstadoLector.fromMap(Map<Object?, Object?> m) {
    DateTime? ms(Object? v) {
      final n = (v as num?)?.toInt() ?? 0;
      return n <= 0 ? null : DateTime.fromMillisecondsSinceEpoch(n);
    }

    return EstadoLector(
      acceso: m['acceso'] == true,
      bateria: m['bateria'] == true,
      activo: m['activo'] == true,
      ultimoAviso: ms(m['ultimoAviso']),
      ultimoEnvio: ms(m['ultimoEnvio']),
      ultimoError: ms(m['ultimoError']),
      pendientes: (m['pendientes'] as num?)?.toInt() ?? 0,
    );
  }
}

/// Fuentes que el parser reconoce y que puedes atar a una cuenta.
const fuentesCaptura = <String, String>{
  'bcp_debito': 'Tarjeta de débito BCP',
  'bcp_credito': 'Tarjeta de crédito BCP',
  'bcp_yape': 'Yapeos desde BCP',
  'bcp_wardadito': 'Wardadito BCP',
  'yape': 'Yape (avisos)',
  'interbank': 'Interbank y Plin',
  'sip_credito': 'Tarjeta de crédito Sip',
  'agora': 'agora',
};

String etiquetaFuente(String? fuente) {
  if (fuente == null) return 'Banco';
  if (fuente.startsWith('notif:')) return 'Aviso del banco';
  return fuentesCaptura[fuente] ?? fuente;
}

/// "hace un momento", "hace 5 min", "hace 2 h", "hace 3 días".
String haceCuanto(DateTime t, DateTime ahora) {
  final d = ahora.difference(t);
  if (d.inMinutes < 1) return 'hace un momento';
  if (d.inMinutes < 60) return 'hace ${d.inMinutes} min';
  if (d.inHours < 24) return 'hace ${d.inHours} h';
  final dias = d.inDays;
  return dias == 1 ? 'hace 1 día' : 'hace $dias días';
}

/// Cómo va el lector de avisos, en una línea honesta.
String textoSaludLector(EstadoLector e, DateTime ahora) {
  if (!e.acceso) {
    return e.activo
        ? 'Android le quitó el acceso a tus avisos. Vuelve a dárselo.'
        : 'Aún no le das acceso a tus avisos.';
  }
  final error = e.ultimoError;
  if (e.pendientes > 0 &&
      error != null &&
      (e.ultimoEnvio == null || error.isAfter(e.ultimoEnvio!))) {
    final n = e.pendientes;
    return 'Vi $n ${n == 1 ? 'aviso' : 'avisos'} pero no pude '
        'mandarlos. Revisa tu internet; lo reintento solo.';
  }
  final u = e.ultimoAviso;
  if (u == null) return 'Todavía no llega ningún aviso de tus bancos.';
  return 'El último aviso de tus bancos llegó ${haceCuanto(u, ahora)}.';
}

/// Como Monedita: si en 3 días no llegó nada y Android puede apagarlo para
/// ahorrar batería, conviene quitarle esa restricción.
bool sugerirBateria(EstadoLector e, DateTime ahora) {
  if (!e.acceso || e.bateria) return false;
  final u = e.ultimoAviso;
  return u == null || ahora.difference(u).inDays >= 3;
}

/// Cómo va el script del correo, en una línea.
String textoSaludCorreo(ConfigCaptura c, DateTime ahora) {
  final l = c.ultimoLatidoCorreo;
  if (l == null) return 'Aún no conectas tu correo.';
  if (ahora.difference(l).inMinutes > 30) {
    return 'El script no revisa tu correo desde ${haceCuanto(l, ahora)}. '
        'Ábrelo en script.google.com y mira si se detuvo.';
  }
  return 'Revisé tu correo ${haceCuanto(l, ahora)}.';
}

/// Capturas ya guardadas cuyo movimiento sigue sin categoría (bandeja
/// "Sin categoría"). Las transferencias no llevan categoría.
List<Captura> sinCategoria(
  Iterable<Captura> capturas,
  Iterable<Movimiento> movimientos,
) {
  final porId = {for (final m in movimientos) m.id: m};
  return [
    for (final c in capturas)
      if (c.estado == EstadoCaptura.guardado && c.movimientoId != null)
        if (porId[c.movimientoId] case final m?)
          if (m.tipo != TipoMovimiento.transferencia && m.categoriaId == null)
            c,
  ];
}
