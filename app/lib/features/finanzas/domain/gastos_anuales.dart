/// Gastos grandes del año repartidos en cuotas (bloque 3 de Plata, idea de
/// Goodbudget). Puro.
///
/// El SOAT, los regalos de diciembre o la matrícula no llegan cada mes, pero
/// si no los separas, el mes que tocan te descuadran. Se toman de tus pagos
/// programados que llegan una vez al año (o cada 3 meses o más, o una sola
/// vez lejos) y se dice cuánto apartar al mes. Si quieres juntarlo, se crea
/// una meta con su fecha y la sugerencia de «apartar al cobrar» ya lo incluye.
library;

import 'package:flutter/foundation.dart';

import 'catalogo_finanzas.dart' show normalizarTexto;
import 'metas.dart';
import 'movimiento.dart';
import 'planificacion.dart';

@immutable
class GastoAnual {
  const GastoAnual({
    required this.programado,
    required this.fecha,
    required this.meses,
    required this.cuota,
    this.meta,
  });

  final Programado programado;
  final DateTime fecha;

  /// Meses que quedan para juntarlo (1 o más).
  final int meses;

  /// Lo que toca apartar al mes (soles enteros hacia arriba).
  final double cuota;

  /// La meta con que ya lo estás juntando, si hay.
  final MetaCompra? meta;

  double get monto => programado.monto;
  double get apartado => meta?.apartado ?? 0;
}

DateTime _d(DateTime f) => DateTime(f.year, f.month, f.day);

/// ¿Este pago llega de golpe (no cada mes)?
bool esGastoGrande(Programado p, DateTime hoy) {
  if (!p.activo || p.tipo != TipoMovimiento.gasto) return false;
  return switch (p.frecuencia) {
    Frecuencia.anual => true,
    Frecuencia.mensual => p.cada >= 3,
    Frecuencia.unica => _d(p.proximaFecha).difference(_d(hoy)).inDays >= 45,
    Frecuencia.semanal => false,
  };
}

/// Los gastos grandes de los próximos 13 meses, el más cercano primero.
List<GastoAnual> gastosAnuales({
  required Iterable<Programado> programados,
  required Iterable<MetaCompra> metas,
  required DateTime hoy,
}) {
  final h = _d(hoy);
  final limite = DateTime(h.year, h.month + 13, h.day);
  final out = <GastoAnual>[];
  for (final p in programados) {
    if (!esGastoGrande(p, h)) continue;
    final f = _d(p.proximaFecha);
    if (f.isBefore(h) || f.isAfter(limite)) continue;
    final nombre = normalizarTexto(p.nombre);
    final meta = metas
        .where((m) => m.activa && normalizarTexto(m.nombre) == nombre)
        .firstOrNull;
    final meses = (f.year * 12 + f.month) - (h.year * 12 + h.month);
    final m = meses < 1 ? 1 : meses;
    final falta = p.monto - (meta?.apartado ?? 0);
    final cuota = falta <= 0 ? 0.0 : (falta / m).ceilToDouble();
    out.add(
      GastoAnual(programado: p, fecha: f, meses: m, cuota: cuota, meta: meta),
    );
  }
  out.sort((a, b) => a.fecha.compareTo(b.fecha));
  return out;
}

/// Lo que suman al mes todas las cuotas.
double cuotaMensualTotal(Iterable<GastoAnual> gastos) =>
    gastos.fold<double>(0, (s, g) => s + g.cuota);

/// La línea de cada gasto: qué falta y cuánto al mes.
String textoGastoAnual(GastoAnual g, String Function(double) soles) {
  if (g.meta != null) {
    if (g.cuota == 0) return 'Ya lo juntaste: ${soles(g.apartado)}.';
    return 'Llevas ${soles(g.apartado)} de ${soles(g.monto)}. '
        'Aparta ${soles(g.cuota)} al mes.';
  }
  return g.meses == 1
      ? 'Es este mes o el próximo: separa ${soles(g.monto)}.'
      : 'Aparta ${soles(g.cuota)} al mes durante ${g.meses} meses.';
}

/// La meta para juntarlo mes a mes.
Map<String, dynamic> filaMetaDeGasto(GastoAnual g) => filaMeta(
  nombre: g.programado.nombre,
  monto: g.monto,
  fechaMeta: g.fecha,
  cuentaId: g.programado.cuentaId,
);
