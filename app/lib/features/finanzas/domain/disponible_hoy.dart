/// "Disponible hoy" y día de cobro (hoja de ruta de Plata, bloque 1).
///
/// Lo que puedes gastar hoy sin quedarte corto antes del próximo sueldo:
///   libre = plata en tus cuentas (no tarjetas) − lo apartado para metas
///           − pagos por hacer, deudas y tarjetas que vencen antes del cobro
///   por día = (libre + lo que ya gastaste hoy de esas cuentas) / días que
///             faltan para el cobro, menos todo lo que gastaste hoy.
/// El cobro es el próximo ingreso programado (tu sueldo). Si no hay, se usa
/// el fin de mes. Idea de Emma / PocketGuard, sin IA. Puro.
///
/// Todo va en soles: [disponibleHoy] recibe los saldos ya pasados a soles y
/// convierte con [tipoCambio] lo que toca pagar de una tarjeta en dólares.
library;

import 'catalogo_finanzas.dart';
import 'moneda.dart';
import 'movimiento.dart';
import 'pagos.dart';
import 'planificacion.dart';
import 'tarjetas.dart';

DateTime _d(DateTime f) => DateTime(f.year, f.month, f.day);

/// El próximo [dia] del mes desde [hoy] (hoy incluido; 31 → fin de mes).
DateTime proximoDiaDelMes(int dia, DateTime hoy) {
  final h = _d(hoy);
  final este = fechaEnMes(h.year, h.month, dia);
  return este.isBefore(h) ? fechaEnMes(h.year, h.month + 1, dia) : este;
}

/// El próximo ingreso programado (hoy incluido), o null.
({DateTime fecha, Programado programado})? proximoCobro(
  Iterable<Programado> programados,
  DateTime hoy,
) {
  final h = _d(hoy);
  ({DateTime fecha, Programado programado})? mejor;
  for (final p in programados) {
    if (!p.activo || p.tipo != TipoMovimiento.ingreso) continue;
    for (final f in p.fechasHasta(h.add(const Duration(days: 400)))) {
      if (f.isBefore(h)) continue;
      if (mejor == null || f.isBefore(mejor.fecha)) {
        mejor = (fecha: f, programado: p);
      }
      break;
    }
  }
  return mejor;
}

class DisponibleHoy {
  const DisponibleHoy({
    required this.porDia,
    required this.libre,
    required this.liquido,
    required this.comprometido,
    required this.cobro,
    required this.dias,
    required this.gastadoHoy,
    this.nombreCobro,
  });

  /// Lo que puedes gastar hoy (negativo = ya te pasaste).
  final double porDia;

  /// Lo que queda libre hasta el cobro (negativo = te falta plata).
  final double libre;
  final double liquido;
  final double comprometido;

  /// Fecha del próximo cobro (o fin de mes si no hay sueldo programado).
  final DateTime cobro;
  final String? nombreCobro;
  final int dias;
  final double gastadoHoy;

  bool get tieneCobro => nombreCobro != null;

  /// "tu sueldo", "tu pago de Acme" o "fin de mes", para armar frases.
  String get nombreDelCobro {
    final n = nombreCobro;
    if (n == null) return 'fin de mes';
    final l = n.toLowerCase();
    return l.startsWith('tu ') ? l : 'tu $l';
  }

  /// "Te faltan S/ X antes del sueldo" (0 si alcanza).
  double get faltaAntesDelCobro => libre < 0 ? -libre : 0;
}

DisponibleHoy disponibleHoy({
  required Iterable<Cuenta> cuentas,
  required Map<String, double> saldos,
  required Map<String, double> apartado,
  required Iterable<Programado> programados,
  required Iterable<PagoPrevisto> pagos,
  required Iterable<EstadoTarjeta> tarjetas,
  required Iterable<Movimiento> movimientos,
  required DateTime hoy,
  double apartadoSinCuenta = 0,
  int? diaCobro,
  int? diaCobro2,
  double tipoCambio = tipoCambioReferencia,
}) {
  final h = _d(hoy);
  final c = proximoCobro(programados, h);
  // Sin sueldo programado: el día de pago que dijiste (por quincena, el que
  // llegue primero), o el fin de mes.
  DateTime? porDia = diaCobro == null ? null : proximoDiaDelMes(diaCobro, h);
  if (porDia != null && diaCobro2 != null) {
    final otro = proximoDiaDelMes(diaCobro2, h);
    if (otro.isBefore(porDia)) porDia = otro;
  }
  final cobro = c?.fecha ?? porDia ?? DateTime(h.year, h.month + 1, 0);
  final dias = cobro.difference(h).inDays < 1 ? 1 : cobro.difference(h).inDays;

  final liquidas = {
    for (final k in cuentas)
      if (!k.archivada && !k.esTarjeta) k.id,
  };
  var liquido = 0;
  for (final id in liquidas) {
    liquido += ((saldos[id] ?? 0) * 100).round();
    liquido -= ((apartado[id] ?? 0) * 100).round();
  }
  // Metas «Ninguna en especial»: su plata está en tus cuentas, se resta una
  // vez del total (no está en [apartado], así que no se cuenta dos veces).
  liquido -= (apartadoSinCuenta * 100).round();

  var comprometido = 0;
  for (final p in pagos) {
    if (p.atrasado || !p.fecha.isAfter(cobro)) {
      comprometido += (p.monto * 100).round();
    }
  }
  for (final t in tarjetas) {
    final v = t.vence;
    if (t.aPagar > 0 && v != null && !v.isAfter(cobro)) {
      comprometido +=
          (aSoles(t.aPagar, t.cuenta.moneda, tipoCambio) * 100).round();
    }
  }

  var hoyLiquido = 0;
  var hoyTotal = 0;
  for (final m in movimientos) {
    if (m.tipo != TipoMovimiento.gasto || _d(m.fecha) != h) continue;
    final v = (m.monto * 100).round();
    hoyTotal += v;
    if (m.cuentaId == null || liquidas.contains(m.cuentaId)) hoyLiquido += v;
  }

  final libre = liquido - comprometido;
  final cent = (libre + hoyLiquido) / dias - hoyTotal;
  return DisponibleHoy(
    porDia: cent.roundToDouble() / 100,
    libre: libre / 100,
    liquido: liquido / 100,
    comprometido: comprometido / 100,
    cobro: cobro,
    nombreCobro: c?.programado.nombre ?? (porDia == null ? null : 'tu sueldo'),
    dias: dias,
    gastadoHoy: hoyTotal / 100,
  );
}

enum TipoEventoPlata { pago, tarjeta, ingreso }

class EventoPlata {
  const EventoPlata({
    required this.fecha,
    required this.nombre,
    required this.monto,
    required this.tipo,
    this.atrasado = false,
    this.saldoDespues = 0,
  });
  final DateTime fecha;
  final String nombre;
  final double monto;
  final TipoEventoPlata tipo;
  final bool atrasado;

  /// Cómo quedaría tu plata libre después de este evento.
  final double saldoDespues;

  bool get esIngreso => tipo == TipoEventoPlata.ingreso;
}

/// Calendario de los próximos [dias] días: pagos, tarjetas e ingresos, con
/// la plata que te quedaría después de cada uno (partiendo de [liquido]).
List<EventoPlata> calendarioPlata({
  required Iterable<Programado> programados,
  required Iterable<PagoPrevisto> pagos,
  required Iterable<EstadoTarjeta> tarjetas,
  required double liquido,
  required DateTime hoy,
  int dias = 30,
  double tipoCambio = tipoCambioReferencia,
}) {
  final h = _d(hoy);
  final hasta = h.add(Duration(days: dias));
  final base = <EventoPlata>[];
  for (final p in pagos) {
    if (!p.atrasado && p.fecha.isAfter(hasta)) continue;
    base.add(
      EventoPlata(
        fecha: p.atrasado ? h : p.fecha,
        nombre: p.nombre,
        monto: p.monto,
        tipo: TipoEventoPlata.pago,
        atrasado: p.atrasado,
      ),
    );
  }
  for (final t in tarjetas) {
    final v = t.vence;
    if (t.aPagar <= 0 || v == null || v.isAfter(hasta)) continue;
    base.add(
      EventoPlata(
        fecha: t.atrasada ? h : v,
        nombre: 'Pagar ${t.cuenta.nombre}',
        monto: aSoles(t.aPagar, t.cuenta.moneda, tipoCambio),
        tipo: TipoEventoPlata.tarjeta,
        atrasado: t.atrasada,
      ),
    );
  }
  for (final p in programados) {
    if (!p.activo || p.tipo != TipoMovimiento.ingreso) continue;
    for (final f in p.fechasHasta(hasta)) {
      if (f.isBefore(h)) continue;
      base.add(
        EventoPlata(
          fecha: f,
          nombre: p.nombre,
          monto: p.monto,
          tipo: TipoEventoPlata.ingreso,
        ),
      );
    }
  }
  // Mismo día: primero lo atrasado, luego los ingresos, luego los pagos.
  base.sort((a, b) {
    final f = a.fecha.compareTo(b.fecha);
    if (f != 0) return f;
    if (a.atrasado != b.atrasado) return a.atrasado ? -1 : 1;
    if (a.esIngreso != b.esIngreso) return a.esIngreso ? -1 : 1;
    return 0;
  });
  var saldo = (liquido * 100).round();
  return [
    for (final e in base)
      EventoPlata(
        fecha: e.fecha,
        nombre: e.nombre,
        monto: e.monto,
        tipo: e.tipo,
        atrasado: e.atrasado,
        saldoDespues:
            (saldo += (e.esIngreso ? 1 : -1) * (e.monto * 100).round()) / 100,
      ),
  ];
}

/// Si aún no pusiste el saldo de ninguna cuenta (todas las que no son
/// tarjeta arrancan en 0 y siguen en 0 o menos): el «Hoy puedes gastar»
/// saldría S/ 0.00 y engañaría, así que se invita a poner el saldo.
bool faltanSaldos(Iterable<Cuenta> cuentas, Map<String, double> saldos) {
  final liquidas = [
    for (final c in cuentas)
      if (!c.archivada && !c.esTarjeta) c,
  ];
  return liquidas.isNotEmpty &&
      liquidas.every((c) => c.saldoInicial == 0 && (saldos[c.id] ?? 0) <= 0);
}
