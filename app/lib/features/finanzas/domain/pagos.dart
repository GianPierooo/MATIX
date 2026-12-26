/// Pagos por hacer: une lo que ya existe sin duplicarlo. Los recibos,
/// cuotas, servicios y suscripciones son pagos programados (0068) y las
/// deudas que debes con fecha de vencimiento (0069) entran también. Puro.
library;

import 'deudas.dart';
import 'movimiento.dart';
import 'planificacion.dart';

enum OrigenPago { programado, deuda }

class PagoPrevisto {
  const PagoPrevisto({
    required this.origen,
    required this.id,
    required this.nombre,
    required this.monto,
    required this.fecha,
    required this.atrasado,
    this.programado,
    this.deuda,
  });

  final OrigenPago origen;

  /// id del programado o de la deuda.
  final String id;
  final String nombre;
  final double monto;
  final DateTime fecha;

  /// La fecha ya pasó y sigue sin pagarse.
  final bool atrasado;
  final Programado? programado;
  final Deuda? deuda;

  /// Solo la próxima fecha de un programado se puede marcar pagada (las
  /// siguientes aún no tocan).
  bool get sePuedePagar =>
      origen == OrigenPago.deuda ||
      (programado != null && _d(programado!.proximaFecha) == fecha);
}

DateTime _d(DateTime f) => DateTime(f.year, f.month, f.day);

/// Los pagos de [desde] a [hasta] (incluidos), más TODOS los atrasados
/// aunque sean de antes. Solo salidas de plata: gastos programados y deudas
/// que debes. Ordenados por fecha.
List<PagoPrevisto> pagosPrevistos({
  required Iterable<Programado> programados,
  required Iterable<Deuda> deudas,
  required DateTime desde,
  required DateTime hasta,
  required DateTime hoy,
}) {
  final h = _d(hoy);
  final ini = _d(desde);
  final out = <PagoPrevisto>[];
  for (final p in programados) {
    if (!p.activo || !p.tipo.esGasto) continue;
    for (final f in p.fechasHasta(hasta)) {
      final atrasado = f.isBefore(h);
      if (f.isBefore(ini) && !atrasado) continue;
      // Un programado atrasado se repite solo una vez: hasta registrar la
      // próxima fecha, las de después no avanzan.
      if (atrasado && f != _d(p.proximaFecha)) continue;
      out.add(PagoPrevisto(
        origen: OrigenPago.programado,
        id: p.id,
        nombre: p.nombre,
        monto: p.monto,
        fecha: f,
        atrasado: atrasado,
        programado: p,
      ));
    }
  }
  for (final d in deudas) {
    final v = d.vence;
    if (d.cerrada || d.direccion != DireccionDeuda.debo || v == null) continue;
    final f = _d(v);
    final atrasado = f.isBefore(h);
    if (f.isAfter(_d(hasta)) || (f.isBefore(ini) && !atrasado)) continue;
    if (d.pendiente <= 0) continue;
    out.add(PagoPrevisto(
      origen: OrigenPago.deuda,
      id: d.id,
      nombre: 'Devolver a ${d.persona}',
      monto: d.pendiente,
      fecha: f,
      atrasado: atrasado,
      deuda: d,
    ));
  }
  out.sort((a, b) => a.fecha.compareTo(b.fecha));
  return out;
}

/// Domingo de la semana de [hoy] (lunes a domingo).
DateTime finDeSemana(DateTime hoy) {
  final h = _d(hoy);
  return DateTime(h.year, h.month, h.day + (7 - h.weekday));
}

/// «Esta semana pagas S/ X»: de hoy al domingo, aparte lo atrasado.
({double estaSemana, int nSemana, double atrasado, int nAtrasados})
resumenPagosSemana(List<PagoPrevisto> pagos, DateTime hoy) {
  final h = _d(hoy);
  final fin = finDeSemana(hoy);
  var semana = 0, atr = 0, ns = 0, na = 0;
  for (final p in pagos) {
    final c = (p.monto * 100).round();
    if (p.atrasado) {
      atr += c;
      na++;
    } else if (!p.fecha.isBefore(h) && !p.fecha.isAfter(fin)) {
      semana += c;
      ns++;
    }
  }
  return (
    estaSemana: semana / 100,
    nSemana: ns,
    atrasado: atr / 100,
    nAtrasados: na,
  );
}

/// Pagos del mes agrupados por día (1..31), para el calendario. Los
/// atrasados de meses anteriores no entran aquí (salen arriba en rojo).
Map<int, List<PagoPrevisto>> pagosPorDia(
  Iterable<PagoPrevisto> pagos,
  int anio,
  int mes,
) {
  final out = <int, List<PagoPrevisto>>{};
  for (final p in pagos) {
    if (p.fecha.year != anio || p.fecha.month != mes) continue;
    (out[p.fecha.day] ??= []).add(p);
  }
  return out;
}

// ── Avisos de deudas que vencen (lógica pura para NOTIFICACIONES) ─────────

class AvisoPago {
  const AvisoPago({
    required this.clave,
    required this.titulo,
    required this.cuerpo,
    required this.cuando,
  });

  /// Única por deuda + fecha + momento: avisar una vez.
  final String clave;
  final String titulo;
  final String cuerpo;

  /// Cuándo avisar (hora de Lima, 9:00).
  final DateTime cuando;
}

/// Para cada deuda con vencimiento, la que debes y la que te deben: un aviso
/// [diasAntes] días antes y otro el mismo día, a las 9:00. Los de programados ya los pone
/// `aplicarAvisosProgramados` (no se duplican aquí). Solo futuros o de hoy.
List<AvisoPago> avisosDeudasPorVencer(
  Iterable<Deuda> deudas,
  DateTime ahora, {
  int diasAntes = 1,
  required String Function(double) soles,
}) {
  // Hora de pared contra hora de pared: `ahoraLima()` viene marcada como UTC.
  final a = DateTime(ahora.year, ahora.month, ahora.day, ahora.hour, ahora.minute);
  final out = <AvisoPago>[];
  for (final d in deudas) {
    final v = d.vence;
    if (d.cerrada || v == null) continue;
    if (d.pendiente <= 0) continue;
    final dia = _d(v);
    final iso = fechaIso(dia);
    final previo = DateTime(dia.year, dia.month, dia.day - diasAntes, 9);
    final elDia = DateTime(dia.year, dia.month, dia.day, 9);
    final debo = d.direccion == DireccionDeuda.debo;
    final cuerpo = debo
        ? '${soles(d.pendiente)}. Cuando le pagues, márcalo en '
              'Plata, Pagos por hacer.'
        : '${soles(d.pendiente)}. Cuando te pague, márcalo en '
              'Plata, Deudas.';
    if (diasAntes > 0 && previo.isAfter(a)) {
      out.add(AvisoPago(
        clave: 'fin-deuda-${d.id}-$iso-antes',
        titulo: '${diasAntes == 1 ? 'Mañana' : 'En $diasAntes días'} '
            '${debo ? 'vence lo de ${d.persona}' : 'te paga ${d.persona}'}',
        cuerpo: cuerpo,
        cuando: previo,
      ));
    }
    if (elDia.isAfter(a)) {
      out.add(AvisoPago(
        clave: 'fin-deuda-${d.id}-$iso-dia',
        titulo: debo
            ? 'Hoy vence lo de ${d.persona}'
            : 'Hoy te paga ${d.persona}',
        cuerpo: cuerpo,
        cuando: elDia,
      ));
    }
  }
  out.sort((a, b) => a.cuando.compareTo(b.cuando));
  return out;
}

/// Lo que falta pagar en el resto del mes, después de este domingo (sin
/// atrasados ni lo de esta semana). Para el boceto «esta semana / resto del
/// mes». Si la semana cruza de mes, el resto es 0.
double restoDelMes(List<PagoPrevisto> pagos, DateTime hoy) {
  final fin = finDeSemana(hoy);
  var c = 0;
  for (final p in pagos) {
    if (p.atrasado) continue;
    if (p.fecha.isAfter(fin) &&
        p.fecha.year == hoy.year &&
        p.fecha.month == hoy.month) {
      c += (p.monto * 100).round();
    }
  }
  return c / 100;
}

/// Los próximos pagos para la lista: los atrasados primero y luego los que
/// vencen de hoy a [dias] días, por fecha.
List<PagoPrevisto> proximosPagos(List<PagoPrevisto> pagos, DateTime hoy,
    {int dias = 30}) {
  final h = _d(hoy);
  final hasta = h.add(Duration(days: dias));
  final atr = pagos.where((p) => p.atrasado).toList()
    ..sort((a, b) => a.fecha.compareTo(b.fecha));
  final prox = pagos
      .where((p) => !p.atrasado && !p.fecha.isBefore(h) && !p.fecha.isAfter(hasta))
      .toList()
    ..sort((a, b) => a.fecha.compareTo(b.fecha));
  return [...atr, ...prox];
}

/// Clave estable de un pago previsto (para marcarlo pagado en pantalla).
String clavePago(PagoPrevisto p) =>
    '${p.origen.name}-${p.id}-${p.fecha.year}-${p.fecha.month}-${p.fecha.day}';

const _dias = ['lunes', 'martes', 'miércoles', 'jueves', 'viernes', 'sábado', 'domingo'];
const _mes = [
  'enero', 'febrero', 'marzo', 'abril', 'mayo', 'junio', 'julio', 'agosto', //
  'setiembre', 'octubre', 'noviembre', 'diciembre',
];

/// «hoy», «mañana», «el viernes 18 de diciembre», «el martes 5 de enero de
/// 2027».
String fechaDePago(DateTime f, DateTime hoy) {
  final dif = DateTime.utc(f.year, f.month, f.day)
      .difference(DateTime.utc(hoy.year, hoy.month, hoy.day))
      .inDays;
  if (dif == 0) return 'hoy';
  if (dif == 1) return 'mañana';
  return 'el ${_dias[f.weekday - 1]} ${f.day} de ${_mes[f.month - 1]}'
      '${f.year == hoy.year ? '' : ' de ${f.year}'}';
}

/// «. Te aviso un día antes y ese día a las 9:00 a. m.», según lo que de
/// verdad alcanza a sonar (los avisos de Plata salen a las 9). '' si ninguno.
String avisoDePagoDicho(DateTime f, DateTime ahora) {
  final dif = DateTime.utc(f.year, f.month, f.day)
      .difference(DateTime.utc(ahora.year, ahora.month, ahora.day))
      .inDays;
  final temprano = ahora.hour < 9;
  if (dif > 1 || dif == 1 && temprano) {
    return '. Te aviso un día antes y ese día a las 9 am';
  }
  if (dif == 1 || dif == 0 && temprano) return '. Te aviso ese día a las 9 am';
  return '';
}
