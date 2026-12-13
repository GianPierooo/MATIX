/// Pagos programados y presupuestos (Fase 3 · bloque C, migración 0068).
///
/// Puro. La fecha siguiente de un pago la calcula Postgres al registrarlo
/// (`fin_siguiente_fecha`); [siguienteFecha] es su espejo en Dart para
/// mostrar los próximos pagos y proyectar el fin de mes sin ir a la base.
library;

import 'catalogo_finanzas.dart';
import 'movimiento.dart';

enum Frecuencia { unica, semanal, mensual, anual }

Frecuencia frecuenciaDe(String? s) => Frecuencia.values.firstWhere(
  (f) => f.name == s,
  orElse: () => Frecuencia.mensual,
);

extension FrecuenciaX on Frecuencia {
  String label(int cada) => switch (this) {
    Frecuencia.unica => 'Una vez',
    Frecuencia.semanal => cada == 1 ? 'Cada semana' : 'Cada $cada semanas',
    Frecuencia.mensual => cada == 1 ? 'Cada mes' : 'Cada $cada meses',
    Frecuencia.anual => cada == 1 ? 'Cada año' : 'Cada $cada años',
  };
}

DateTime _d(DateTime f) => DateTime(f.year, f.month, f.day);

String fechaIso(DateTime f) =>
    '${f.year.toString().padLeft(4, '0')}-${f.month.toString().padLeft(2, '0')}'
    '-${f.day.toString().padLeft(2, '0')}';

/// Espejo de `fin_siguiente_fecha`: el día [ancla] se respeta cuando el mes
/// lo tiene (31 → 28 en febrero → 31 en marzo).
DateTime? siguienteFecha(DateTime f, Frecuencia frec, int cada, int ancla) {
  switch (frec) {
    case Frecuencia.unica:
      return null;
    case Frecuencia.semanal:
      return DateTime(f.year, f.month, f.day + 7 * cada);
    case Frecuencia.mensual:
    case Frecuencia.anual:
      final meses = frec == Frecuencia.anual ? 12 * cada : cada;
      final base = DateTime(f.year, f.month + meses);
      final ultimo = DateTime(base.year, base.month + 1, 0).day;
      return DateTime(base.year, base.month, ancla < ultimo ? ancla : ultimo);
  }
}

class Programado {
  const Programado({
    required this.id,
    required this.nombre,
    required this.tipo,
    required this.monto,
    required this.proximaFecha,
    required this.diaAncla,
    this.categoriaId,
    this.cuentaId,
    this.cuentaDestinoId,
    this.nota = '',
    this.etiquetas = const [],
    this.frecuencia = Frecuencia.mensual,
    this.cada = 1,
    this.hasta,
    this.avisarDiasAntes = 1,
    this.activo = true,
  });

  final String id;
  final String nombre;
  final TipoMovimiento tipo;
  final double monto;
  final DateTime proximaFecha;
  final int diaAncla;
  final String? categoriaId;
  final String? cuentaId;
  final String? cuentaDestinoId;
  final String nota;
  final List<String> etiquetas;
  final Frecuencia frecuencia;
  final int cada;
  final DateTime? hasta;
  final int avisarDiasAntes;
  final bool activo;

  factory Programado.fromJson(Map<String, dynamic> j) => Programado(
    id: j['id'] as String,
    nombre: j['nombre'] as String,
    tipo: tipoMovimientoDe(j['tipo'] as String?),
    monto: (j['monto'] as num).toDouble(),
    proximaFecha: DateTime.parse(j['proxima_fecha'] as String),
    diaAncla: (j['dia_ancla'] as num).toInt(),
    categoriaId: j['categoria_id'] as String?,
    cuentaId: j['cuenta_id'] as String?,
    cuentaDestinoId: j['cuenta_destino_id'] as String?,
    nota: (j['nota'] as String?) ?? '',
    etiquetas: ((j['etiquetas'] as List?) ?? const []).cast<String>(),
    frecuencia: frecuenciaDe(j['frecuencia'] as String?),
    cada: (j['cada'] as num?)?.toInt() ?? 1,
    hasta: j['hasta'] == null ? null : DateTime.parse(j['hasta'] as String),
    avisarDiasAntes: (j['avisar_dias_antes'] as num?)?.toInt() ?? 1,
    activo: (j['activo'] as bool?) ?? true,
  );

  /// Las fechas de pago desde la próxima hasta [hasta] (incluida).
  List<DateTime> fechasHasta(DateTime limite, {int maximo = 60}) {
    final out = <DateTime>[];
    if (!activo) return out;
    DateTime? f = _d(proximaFecha);
    final fin = _d(limite);
    while (f != null && !f.isAfter(fin) && out.length < maximo) {
      if (hasta != null && f.isAfter(_d(hasta!))) break;
      out.add(f);
      f = siguienteFecha(f, frecuencia, cada, diaAncla);
    }
    return out;
  }

  /// Día en que avisa (la fecha menos los días de anticipación).
  DateTime get diaAviso => DateTime(
    proximaFecha.year,
    proximaFecha.month,
    proximaFecha.day - avisarDiasAntes,
  );
}

/// Fila para insertar o actualizar (pura, probada).
Map<String, dynamic> filaProgramado({
  required String nombre,
  required TipoMovimiento tipo,
  required double monto,
  required DateTime proximaFecha,
  String? categoriaId,
  String? cuentaId,
  String? cuentaDestinoId,
  String nota = '',
  Frecuencia frecuencia = Frecuencia.mensual,
  int cada = 1,
  int avisarDiasAntes = 1,
  bool activo = true,
}) => {
  'nombre': nombre.trim(),
  'tipo': tipo.apiValue,
  'monto': double.parse(monto.toStringAsFixed(2)),
  'proxima_fecha': fechaIso(proximaFecha),
  'dia_ancla': proximaFecha.day,
  'categoria_id': tipo.esTransferencia ? null : categoriaId,
  'cuenta_id': cuentaId,
  'cuenta_destino_id': tipo.esTransferencia ? cuentaDestinoId : null,
  'nota': nota.trim(),
  'frecuencia': frecuencia.name,
  'cada': cada,
  'avisar_dias_antes': avisarDiasAntes,
  'activo': activo,
};

enum EstadoPago { vencido, hoy, pronto, despues }

EstadoPago estadoPago(Programado p, DateTime hoy) {
  final f = _d(p.proximaFecha);
  final h = _d(hoy);
  if (f.isBefore(h)) return EstadoPago.vencido;
  if (f == h) return EstadoPago.hoy;
  if (!_d(p.diaAviso).isAfter(h)) return EstadoPago.pronto;
  return EstadoPago.despues;
}

/// Los que piden atención (vencidos, de hoy o dentro de su aviso), primero
/// los más urgentes.
List<Programado> porPagar(Iterable<Programado> todos, DateTime hoy) {
  final out =
      todos
          .where((p) => p.activo && estadoPago(p, hoy) != EstadoPago.despues)
          .toList()
        ..sort((a, b) => a.proximaFecha.compareTo(b.proximaFecha));
  return out;
}

// ── Presupuestos ────────────────────────────────────────────────────────────

/// `categoriaId` del tope general del mes (en la BD, categoria_id null).
const kTopeGeneral = '';

class Presupuesto {
  const Presupuesto({
    required this.id,
    required this.categoriaId,
    required this.monto,
    this.semanal = false,
    this.activo = true,
  });

  final String id;
  final String categoriaId;
  final double monto;
  final bool semanal;
  final bool activo;

  /// true si es el tope general del periodo (sin categoría, migración 0071):
  /// cuenta TODO el gasto.
  bool get esTopeGeneral => categoriaId == kTopeGeneral;

  factory Presupuesto.fromJson(Map<String, dynamic> j) => Presupuesto(
    id: j['id'] as String,
    categoriaId: (j['categoria_id'] as String?) ?? kTopeGeneral,
    monto: (j['monto'] as num).toDouble(),
    semanal: j['periodo'] == 'semanal',
    activo: (j['activo'] as bool?) ?? true,
  );
}

enum NivelPresupuesto { bien, alerta, excedido }

class AvancePresupuesto {
  const AvancePresupuesto({
    required this.presupuesto,
    required this.gastado,
    required this.diasRestantes,
    required this.diasTotales,
    required this.diaActual,
  });

  final Presupuesto presupuesto;
  final double gastado;

  /// Días que quedan del periodo, contando hoy.
  final int diasRestantes;
  final int diasTotales;

  /// Qué día del periodo es hoy (1 = el primero).
  final int diaActual;

  double get monto => presupuesto.monto;
  double get restante => monto - gastado;
  double get fraccion => monto <= 0 ? 0 : gastado / monto;

  NivelPresupuesto get nivel => fraccion >= 1
      ? NivelPresupuesto.excedido
      : fraccion >= 0.8
      ? NivelPresupuesto.alerta
      : NivelPresupuesto.bien;

  /// Cuánto puedes gastar por día lo que queda del periodo.
  double get porDia =>
      restante <= 0 || diasRestantes <= 0 ? 0 : restante / diasRestantes;

  /// Lo que «tocaría» llevar gastado a estas alturas si se gasta parejo.
  double get esperadoHoy => monto * diaActual / diasTotales;

  /// true si vas gastando más rápido de lo que el periodo aguanta.
  bool get adelantado => gastado > esperadoHoy * 1.1 && gastado > 0;
}

/// [desde, hasta] del periodo del presupuesto que contiene [hoy]. El semanal
/// va de lunes a domingo.
(DateTime, DateTime) periodoPresupuesto(bool semanal, DateTime hoy) {
  final h = _d(hoy);
  if (semanal) {
    final lunes = DateTime(h.year, h.month, h.day - (h.weekday - 1));
    return (lunes, DateTime(lunes.year, lunes.month, lunes.day + 6));
  }
  return (DateTime(h.year, h.month), DateTime(h.year, h.month + 1, 0));
}

bool _cuentaPara(Movimiento m, String categoriaId, ArbolCategorias arbol) {
  if (!m.tipo.esGasto) return false;
  if (categoriaId == kTopeGeneral) return true;
  if (m.categoriaId != null) {
    if (m.categoriaId == categoriaId) return true;
    return arbol.porId(m.categoriaId)?.padreId == categoriaId;
  }
  final c = arbol.porId(categoriaId);
  return c != null &&
      c.esPrincipal &&
      normalizarTexto(m.categoria) == normalizarTexto(c.nombre);
}

AvancePresupuesto avancePresupuesto(
  Presupuesto p,
  Iterable<Movimiento> movimientos,
  ArbolCategorias arbol,
  DateTime hoy,
) {
  final (desde, hasta) = periodoPresupuesto(p.semanal, hoy);
  var gastado = 0.0;
  for (final m in movimientos) {
    final f = _d(m.fecha);
    if (f.isBefore(desde) || f.isAfter(hasta)) continue;
    if (_cuentaPara(m, p.categoriaId, arbol)) gastado += m.monto;
  }
  final h = _d(hoy);
  final total = hasta.difference(desde).inDays + 1;
  final dia = h.difference(desde).inDays + 1;
  return AvancePresupuesto(
    presupuesto: p,
    gastado: double.parse(gastado.toStringAsFixed(2)),
    diasRestantes: total - dia + 1,
    diasTotales: total,
    diaActual: dia,
  );
}

/// Un tope cruzado: el presupuesto llegó al 80 % ([NivelPresupuesto.alerta])
/// o al 100 % ([NivelPresupuesto.excedido]) en su periodo actual.
class AvisoTope {
  const AvisoTope({
    required this.avance,
    required this.nombre,
    required this.titulo,
    required this.cuerpo,
    required this.clave,
  });

  final AvancePresupuesto avance;

  /// «tu tope del mes» o el nombre de la categoría.
  final String nombre;

  /// Para una notificación (sin markdown ni emojis).
  final String titulo;
  final String cuerpo;

  /// Única por presupuesto, periodo y nivel: sirve para avisar UNA sola vez
  /// (p. ej. `fin-tope-<id>-2026-12-01-alerta`).
  final String clave;

  NivelPresupuesto get nivel => avance.nivel;
}

/// El aviso del nivel ACTUAL de [p] (null si va bien). Basado en el estado,
/// no en el último gasto: atrapa también lo que entró por la cámara, el chat
/// u otro teléfono.
AvisoTope? avisoTope(
  Presupuesto p,
  Iterable<Movimiento> movimientos,
  ArbolCategorias arbol,
  DateTime hoy, {
  required String Function(double) soles,
}) {
  if (!p.activo || p.monto <= 0) return null;
  final a = avancePresupuesto(p, movimientos, arbol, hoy);
  if (a.nivel == NivelPresupuesto.bien) return null;
  final general = p.esTopeGeneral;
  final nombre = general
      ? 'tu tope ${p.semanal ? 'de la semana' : 'del mes'}'
      : (arbol.porId(p.categoriaId)?.nombre ?? 'esa categoría');
  final periodo = p.semanal ? 'esta semana' : 'este mes';
  final queDe = general ? nombre : 'el presupuesto de $nombre';
  final (desde, _) = periodoPresupuesto(p.semanal, hoy);
  final clave = 'fin-tope-${p.id}-${fechaIso(desde)}-${a.nivel.name}';
  if (a.nivel == NivelPresupuesto.excedido) {
    return AvisoTope(
      avance: a,
      nombre: nombre,
      titulo: general
          ? 'Te pasaste de tu tope $periodo'
          : 'Te pasaste en $nombre $periodo',
      cuerpo:
          'Llevas ${soles(a.gastado)} de ${soles(a.monto)}. '
          'Ábrelo en Finanzas y mira en qué se fue.',
      clave: clave,
    );
  }
  final pct = (a.fraccion * 100).round();
  return AvisoTope(
    avance: a,
    nombre: nombre,
    titulo: general
        ? 'Ya vas $pct % de tu tope $periodo'
        : 'Ya vas $pct % en $nombre $periodo',
    cuerpo:
        'Te quedan ${soles(a.restante)} de $queDe, unos '
        '${soles(a.porDia)} por día.',
    clave: clave,
  );
}

/// Todos los topes que hoy están en 80 % o más, el más grave primero. Para
/// que Notificaciones avise una vez por [AvisoTope.clave].
List<AvisoTope> avisosTope(
  Iterable<Presupuesto> presupuestos,
  Iterable<Movimiento> movimientos,
  ArbolCategorias arbol,
  DateTime hoy, {
  required String Function(double) soles,
}) {
  final out = [
    for (final p in presupuestos)
      ?avisoTope(p, movimientos, arbol, hoy, soles: soles),
  ];
  out.sort((a, b) => b.avance.fraccion.compareTo(a.avance.fraccion));
  return out;
}

/// Si un gasto nuevo hace cruzar el 80 % o el 100 % de algún presupuesto (o
/// del tope del mes), el aviso para mostrar (sin markdown). null si no cruza
/// nada.
String? avisoTrasGasto({
  required Movimiento nuevo,
  required Iterable<Movimiento> antes,
  required Iterable<Presupuesto> presupuestos,
  required ArbolCategorias arbol,
  required DateTime hoy,
  required String Function(double) soles,
}) {
  if (!nuevo.tipo.esGasto) return null;
  final sinNuevo = antes.where((m) => m.id != nuevo.id).toList();
  for (final p in presupuestos) {
    if (!p.activo || !_cuentaPara(nuevo, p.categoriaId, arbol)) continue;
    final a = avancePresupuesto(p, sinNuevo, arbol, hoy);
    final d = avancePresupuesto(p, [...sinNuevo, nuevo], arbol, hoy);
    if (a.nivel == d.nivel || d.nivel == NivelPresupuesto.bien) continue;
    final periodo = p.semanal ? 'esta semana' : 'este mes';
    final tope = 'tu tope ${p.semanal ? 'de la semana' : 'del mes'}';
    final cat =
        'presupuesto de ${arbol.porId(p.categoriaId)?.nombre ?? 'esa categoría'} $periodo';
    final que = p.esTopeGeneral ? 'de $tope' : 'del $cat';
    if (d.nivel == NivelPresupuesto.excedido) {
      return 'Ojo: te pasaste $que '
          '(${soles(d.gastado)} de ${soles(d.monto)}).';
    }
    return 'Ojo: ya vas ${(d.fraccion * 100).round()} % $que. '
        'Te quedan ${soles(d.restante)}, unos ${soles(d.porDia)} por día.';
  }
  return null;
}
