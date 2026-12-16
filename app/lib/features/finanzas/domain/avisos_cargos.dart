/// Avisos inteligentes sin IA sobre lo que te cobran (bloque 3 de Plata).
/// Puro.
///
/// Mira tus gastos por comercio (la nota, que es lo que trae la captura) y
/// avisa de tres cosas, como Rocket Money o Monedita pero sin conectarse al
/// banco:
/// - suscripción nueva: el mismo comercio cobra cada mes y no está en tus
///   pagos programados;
/// - subió de precio: un cobro mensual que siempre fue igual vino más caro;
/// - cobro duplicado: el mismo monto en el mismo comercio dos veces en dos
///   días, cuando es algo que se cobra cada mes o es un monto grande.
library;

import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../hoy/domain/aviso_hoy.dart';

import 'catalogo_finanzas.dart' show normalizarTexto;
import 'movimiento.dart';
import 'planificacion.dart';

enum TipoAvisoCargo { duplicado, subePrecio, suscripcionNueva }

@immutable
class AvisoCargo {
  const AvisoCargo({
    required this.tipo,
    required this.nombre,
    required this.ultimo,
    this.antes,
    this.otro,
  });

  final TipoAvisoCargo tipo;

  /// Cómo se llama el comercio (la nota del último cobro).
  final String nombre;

  /// El último cobro (en un duplicado, el segundo).
  final Movimiento ultimo;

  /// Lo que costaba antes (solo en «subió de precio»).
  final double? antes;

  /// El otro cobro igual (solo en «duplicado»).
  final Movimiento? otro;

  double get monto => ultimo.monto;

  /// Única por situación: si dices «entendido», no vuelve.
  String get clave => switch (tipo) {
    TipoAvisoCargo.suscripcionNueva => 'cargo:nueva:${claveComercio(ultimo)}',
    TipoAvisoCargo.subePrecio => 'cargo:sube:${ultimo.id}',
    TipoAvisoCargo.duplicado => 'cargo:dup:${otro!.id}:${ultimo.id}',
  };

  /// Para «agregar a mis pagos»: el próximo cobro, un mes después.
  DateTime get proximaFecha {
    final f = ultimo.fecha;
    final ultimoDia = DateTime(f.year, f.month + 2, 0).day;
    return DateTime(f.year, f.month + 1, f.day > ultimoDia ? ultimoDia : f.day);
  }
}

const _relleno = {
  'pago',
  'compra',
  'consumo',
  'cargo',
  'cobro',
  'en',
  'de',
  'del',
  'la',
  'el',
  'a',
  'con',
  'por',
  'sac',
  'eirl',
  'srl',
  'sa',
  'com',
  'www',
  'pe',
};

/// El comercio de un gasto, normalizado (hasta 3 palabras). Vacío si el
/// gasto no tiene nota.
String claveComercio(Movimiento m) {
  final palabras = [
    for (final w in normalizarTexto(m.nota).split(RegExp(r'[^a-z]+')))
      if (w.length >= 2 && !_relleno.contains(w)) w,
  ];
  return palabras.take(3).join(' ');
}

DateTime _d(DateTime f) => DateTime(f.year, f.month, f.day);
int _c(double v) => (v * 100).round();

bool _esMensual(int dias) => dias >= 25 && dias <= 35;

/// Los cobros de un comercio sin los repetidos de pocos días (para medir
/// cada cuánto cobra).
List<Movimiento> _serie(List<Movimiento> cobros) {
  final out = <Movimiento>[];
  for (final m in cobros) {
    if (out.isNotEmpty &&
        _d(m.fecha).difference(_d(out.last.fecha)).inDays <= 3) {
      continue;
    }
    out.add(m);
  }
  return out;
}

bool _cobraCadaMes(List<Movimiento> serie) {
  if (serie.length < 2) return false;
  final a = serie[serie.length - 2];
  final b = serie.last;
  final dias = _d(b.fecha).difference(_d(a.fecha)).inDays;
  final parecido = (b.monto - a.monto).abs() <= a.monto * 0.25;
  return _esMensual(dias) && parecido;
}

/// ¿Algún pago programado activo ya cubre este comercio?
bool _enProgramados(String clave, Iterable<Programado> programados) {
  final palabras = clave.split(' ').where((w) => w.length >= 3).toSet();
  for (final p in programados) {
    if (!p.activo) continue;
    final suyas = normalizarTexto(p.nombre).split(RegExp(r'[^a-z]+')).toSet();
    if (palabras.intersection(suyas).isNotEmpty) return true;
  }
  return false;
}

/// Los avisos de cobros de hoy: duplicados, subidas y suscripciones nuevas.
List<AvisoCargo> avisosCargos({
  required Iterable<Movimiento> movimientos,
  required Iterable<Programado> programados,
  required DateTime hoy,
  Set<String> descartadas = const {},
}) {
  final h = _d(hoy);
  final desde = h.subtract(const Duration(days: 120));
  final reciente = h.subtract(const Duration(days: 10));
  final porComercio = <String, List<Movimiento>>{};
  for (final m in movimientos) {
    if (m.tipo != TipoMovimiento.gasto) continue;
    final f = _d(m.fecha);
    if (f.isBefore(desde) || f.isAfter(h)) continue;
    final k = claveComercio(m);
    if (k.isEmpty) continue;
    (porComercio[k] ??= []).add(m);
  }
  final out = <AvisoCargo>[];
  for (final e in porComercio.entries) {
    final cobros = e.value..sort((a, b) => a.fecha.compareTo(b.fecha));
    final serie = _serie(cobros);
    final mensual = _cobraCadaMes(serie);
    final enPagos =
        cobros.any((m) => m.programadoId != null) ||
        _enProgramados(e.key, programados);

    // Duplicado: mismo monto, dos días o menos, en los últimos 7 días.
    for (var i = 1; i < cobros.length; i++) {
      final a = cobros[i - 1];
      final b = cobros[i];
      if (_d(b.fecha).isBefore(h.subtract(const Duration(days: 7)))) continue;
      if (_c(a.monto) != _c(b.monto)) continue;
      if (_d(b.fecha).difference(_d(a.fecha)).inDays > 2) continue;
      if (!(mensual || enPagos || a.monto >= 100)) continue;
      out.add(
        AvisoCargo(
          tipo: TipoAvisoCargo.duplicado,
          nombre: b.nota.trim(),
          ultimo: b,
          otro: a,
        ),
      );
    }

    final ultimo = serie.isEmpty ? null : serie.last;
    if (ultimo == null || _d(ultimo.fecha).isBefore(reciente)) continue;

    // Subió de precio: antes cobraba siempre lo mismo (2+ veces), cada mes.
    if (serie.length >= 3 && mensual) {
      final previos = serie.sublist(0, serie.length - 1);
      final base = previos.last.monto;
      final estable = previos.every(
        (m) => (m.monto - base).abs() <= base * 0.02,
      );
      if (estable && ultimo.monto >= base * 1.05 && ultimo.monto - base >= 1) {
        out.add(
          AvisoCargo(
            tipo: TipoAvisoCargo.subePrecio,
            nombre: ultimo.nota.trim(),
            ultimo: ultimo,
            antes: base,
          ),
        );
      }
    }

    // Suscripción nueva: cobra cada mes y no está en tus pagos.
    if (mensual && !enPagos) {
      out.add(
        AvisoCargo(
          tipo: TipoAvisoCargo.suscripcionNueva,
          nombre: ultimo.nota.trim(),
          ultimo: ultimo,
        ),
      );
    }
  }
  out.removeWhere((a) => descartadas.contains(a.clave));
  out.sort((a, b) {
    final t = a.tipo.index.compareTo(b.tipo.index);
    return t != 0 ? t : b.ultimo.fecha.compareTo(a.ultimo.fecha);
  });
  return out;
}

String tituloAvisoCargo(AvisoCargo a) => switch (a.tipo) {
  TipoAvisoCargo.duplicado => '¿Te cobraron dos veces en ${a.nombre}?',
  TipoAvisoCargo.subePrecio => '${a.nombre} subió de precio',
  TipoAvisoCargo.suscripcionNueva =>
    'Parece una suscripción nueva: ${a.nombre}',
};

String detalleAvisoCargo(AvisoCargo a, String Function(double) soles) =>
    switch (a.tipo) {
      TipoAvisoCargo.duplicado =>
        'Dos cobros de ${soles(a.monto)} casi juntos. Si uno sobra, '
            'reclámalo al banco.',
      TipoAvisoCargo.subePrecio =>
        'Antes pagabas ${soles(a.antes!)} y ahora ${soles(a.monto)}.',
      TipoAvisoCargo.suscripcionNueva =>
        'Te cobra ${soles(a.monto)} cada mes. Si la agregas a tus pagos, '
            'te aviso antes del próximo cobro.',
    };

/// El pago programado para «agregar a mis pagos».
Map<String, dynamic> filaDeSuscripcion(AvisoCargo a) => filaProgramado(
  nombre: a.nombre.isEmpty ? 'Suscripción' : a.nombre,
  tipo: TipoMovimiento.gasto,
  monto: a.monto,
  proximaFecha: a.proximaFecha,
  categoriaId: a.ultimo.categoriaId,
  cuentaId: a.ultimo.cuentaId,
);

/// El aviso para «Lo importante hoy»: el botón agrega la suscripción a tus
/// pagos, o deja de avisar («Entendido»).
AvisoHoy avisoHoyDeCargo(
  AvisoCargo a, {
  required String Function(double) soles,
  FutureOr<void> Function()? alAccionar,
}) => AvisoHoy(
  id: a.clave,
  area: AreaAviso.plata,
  prioridad: a.tipo == TipoAvisoCargo.duplicado
      ? PrioridadAviso.alta
      : PrioridadAviso.media,
  titulo: tituloAvisoCargo(a),
  detalle: switch (a.tipo) {
    TipoAvisoCargo.subePrecio => '${soles(a.antes!)} a ${soles(a.monto)}',
    TipoAvisoCargo.duplicado => '2 cobros de ${soles(a.monto)}',
    TipoAvisoCargo.suscripcionNueva => '${soles(a.monto)} al mes',
  },
  accion: a.tipo == TipoAvisoCargo.suscripcionNueva
      ? 'Agregar a pagos'
      : 'Entendido',
  ruta: 'finanzas',
  alAccionar: alAccionar,
);
