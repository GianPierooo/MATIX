/// Metas de compra (migración 0080): "quiero comprar X por S/ N para tal
/// fecha". Puro.
///
/// Regla de saldos: lo que apartas NO es un movimiento. La plata sigue en
/// su cuenta (el saldo no cambia); [apartadoPorCuenta] dice cuánto de ese
/// saldo está reservado para que la app muestre lo libre. Al comprar se
/// crea un solo gasto y la meta deja de apartar.
library;

import 'planificacion.dart' show fechaIso;

enum EstadoMeta { activa, comprada, archivada }

EstadoMeta estadoMetaDe(String? s) => EstadoMeta.values.firstWhere(
  (e) => e.name == s,
  orElse: () => EstadoMeta.activa,
);

enum OrigenAporte { cuenta, ahorro }

class AporteMeta {
  const AporteMeta({
    required this.id,
    required this.metaId,
    required this.monto,
    required this.fecha,
    this.origen = OrigenAporte.cuenta,
    this.nota = '',
  });

  final String id;
  final String metaId;

  /// Positivo = apartas; negativo = sacas.
  final double monto;
  final DateTime fecha;
  final OrigenAporte origen;
  final String nota;

  factory AporteMeta.fromJson(Map<String, dynamic> j) => AporteMeta(
    id: j['id'] as String,
    metaId: j['meta_id'] as String,
    monto: (j['monto'] as num).toDouble(),
    fecha: DateTime.parse(j['fecha'] as String),
    origen: j['origen'] == 'ahorro' ? OrigenAporte.ahorro : OrigenAporte.cuenta,
    nota: (j['nota'] as String?) ?? '',
  );
}

class MetaCompra {
  const MetaCompra({
    required this.id,
    required this.nombre,
    required this.monto,
    required this.creadoEn,
    this.fechaMeta,
    this.cuentaId,
    this.icono = 'meta',
    this.estado = EstadoMeta.activa,
    this.logradoEn,
    this.movimientoId,
    this.nota = '',
    this.aportes = const [],
  });

  final String id;
  final String nombre;
  final double monto;
  final DateTime creadoEn;
  final DateTime? fechaMeta;
  final String? cuentaId;
  final String icono;
  final EstadoMeta estado;
  final DateTime? logradoEn;
  final String? movimientoId;
  final String nota;
  final List<AporteMeta> aportes;

  /// Lo apartado (nunca negativo), redondeado a céntimos.
  double get apartado {
    final c = aportes.fold<int>(0, (s, a) => s + (a.monto * 100).round());
    return c <= 0 ? 0 : c / 100;
  }

  double get falta {
    final f = ((monto - apartado) * 100).round();
    return f <= 0 ? 0 : f / 100;
  }

  bool get completa => apartado >= monto;
  bool get activa => estado == EstadoMeta.activa;

  factory MetaCompra.fromJson(Map<String, dynamic> j) => MetaCompra(
    id: j['id'] as String,
    nombre: j['nombre'] as String,
    monto: (j['monto'] as num).toDouble(),
    creadoEn: DateTime.parse(j['creado_en'] as String),
    fechaMeta: j['fecha_meta'] == null
        ? null
        : DateTime.parse(j['fecha_meta'] as String),
    cuentaId: j['cuenta_id'] as String?,
    icono: (j['icono'] as String?) ?? 'meta',
    estado: estadoMetaDe(j['estado'] as String?),
    logradoEn: j['logrado_en'] == null
        ? null
        : DateTime.parse(j['logrado_en'] as String),
    movimientoId: j['movimiento_id'] as String?,
    nota: (j['nota'] as String?) ?? '',
    aportes: [
      for (final a in (j['fin_meta_aportes'] as List?) ?? const [])
        AporteMeta.fromJson(a as Map<String, dynamic>),
    ]..sort((a, b) => a.fecha.compareTo(b.fecha)),
  );
}

/// Fila de `fin_metas` (pura, probada).
Map<String, dynamic> filaMeta({
  required String nombre,
  required double monto,
  DateTime? fechaMeta,
  String? cuentaId,
  String icono = 'meta',
  String nota = '',
}) => {
  'nombre': nombre.trim(),
  'monto': double.parse(monto.toStringAsFixed(2)),
  'fecha_meta': fechaMeta == null ? null : fechaIso(fechaMeta),
  'cuenta_id': cuentaId,
  'icono': icono,
  'nota': nota.trim(),
};

/// Cuánto está apartado en cada cuenta (solo metas activas). Es una reserva
/// dentro del saldo, no lo cambia: libre = saldo − apartado.
Map<String, double> apartadoPorCuenta(Iterable<MetaCompra> metas) {
  final out = <String, int>{};
  for (final m in metas) {
    final id = m.cuentaId;
    if (id == null || !m.activa) continue;
    out[id] = (out[id] ?? 0) + (m.apartado * 100).round();
  }
  return {for (final e in out.entries) e.key: e.value / 100};
}

/// Lo apartado en metas activas SIN cuenta («Ninguna en especial»). Esa
/// plata está en alguna de tus cuentas, así que se resta una sola vez del
/// total libre (las que tienen cuenta ya se restan por [apartadoPorCuenta]).
double apartadoSinCuenta(Iterable<MetaCompra> metas) {
  var c = 0;
  for (final m in metas) {
    if (m.cuentaId == null && m.activa) c += (m.apartado * 100).round();
  }
  return c / 100;
}

/// Lo más que se puede sacar de una meta (lo apartado).
double maximoParaSacar(MetaCompra m) => m.apartado;

// ── Ritmo ──────────────────────────────────────────────────────────────────

enum RitmoMeta { sinFecha, bien, atrasada, vencida, lista, comprada, archivada }

class ProgresoMeta {
  const ProgresoMeta({
    required this.fraccion,
    required this.ritmo,
    this.porSemana,
    this.porMes,
    this.diasRestantes,
    this.esperadoHoy,
  });

  /// 0..1 (tope 1).
  final double fraccion;
  final RitmoMeta ritmo;

  /// Lo que toca apartar por semana / mes para llegar a la fecha.
  final double? porSemana;
  final double? porMes;
  final int? diasRestantes;

  /// Lo que "debería" llevar hoy si apartara parejo desde que la creó.
  final double? esperadoHoy;
}

DateTime _d(DateTime f) => DateTime(f.year, f.month, f.day);
double _cent(double v) => (v * 100).ceilToDouble() / 100;

ProgresoMeta progresoMeta(MetaCompra m, DateTime hoy) {
  final fr = m.monto <= 0 ? 1.0 : (m.apartado / m.monto).clamp(0.0, 1.0);
  if (m.estado == EstadoMeta.comprada) {
    return ProgresoMeta(fraccion: 1, ritmo: RitmoMeta.comprada);
  }
  if (m.estado == EstadoMeta.archivada) {
    return ProgresoMeta(fraccion: fr, ritmo: RitmoMeta.archivada);
  }
  if (m.completa) return ProgresoMeta(fraccion: 1, ritmo: RitmoMeta.lista);
  final fin = m.fechaMeta;
  if (fin == null) return ProgresoMeta(fraccion: fr, ritmo: RitmoMeta.sinFecha);
  final h = _d(hoy);
  final f = _d(fin);
  final dias = f.difference(h).inDays;
  if (dias < 0) {
    return ProgresoMeta(fraccion: fr, ritmo: RitmoMeta.vencida, diasRestantes: dias);
  }
  final semanas = (dias / 7).ceil().clamp(1, 1 << 30);
  final meses = (dias / 30.4375).ceil().clamp(1, 1 << 30);
  final inicio = _d(m.creadoEn);
  final total = f.difference(inicio).inDays;
  final pasados = h.difference(inicio).inDays;
  final avance = total <= 0 ? 1.0 : (pasados / total).clamp(0.0, 1.0);
  final esperado = m.monto * avance;
  // 10 % de holgura: un par de días sin apartar no es "atrasado".
  final atrasada = m.apartado + 0.005 < esperado - m.monto * 0.1;
  return ProgresoMeta(
    fraccion: fr,
    ritmo: atrasada ? RitmoMeta.atrasada : RitmoMeta.bien,
    porSemana: _cent(m.falta / semanas),
    porMes: _cent(m.falta / meses),
    diasRestantes: dias,
    esperadoHoy: (esperado * 100).roundToDouble() / 100,
  );
}

// ── Avisos (lógica pura para NOTIFICACIONES) ───────────────────────────────

class AvisoMeta {
  const AvisoMeta({
    required this.clave,
    required this.titulo,
    required this.cuerpo,
    required this.ritmo,
    required this.metaId,
  });

  /// Única por meta + situación (+ semana en los de ritmo): avisar una vez.
  final String clave;
  final String titulo;
  final String cuerpo;
  final RitmoMeta ritmo;
  final String metaId;
}

/// Lunes de la semana de [f] (para la clave semanal).
DateTime lunesDe(DateTime f) {
  final d = _d(f);
  return DateTime(d.year, d.month, d.day - (d.weekday - 1));
}

const _meses = [
  'ene', 'feb', 'mar', 'abr', 'may', 'jun', 'jul', 'ago', 'sep', 'oct',
  'nov', 'dic',
];
String fechaMetaCorta(DateTime f) => '${f.day} de ${_meses[f.month - 1]}';

/// El aviso que toca hoy para esta meta, o null. «Vas bien» y «te
/// atrasaste» llevan la semana en la clave (máximo uno por semana); «ya
/// juntaste» y «se pasó la fecha», uno solo.
AvisoMeta? avisoMeta(
  MetaCompra m,
  DateTime hoy, {
  required String Function(double) soles,
}) {
  if (!m.activa) return null;
  final p = progresoMeta(m, hoy);
  final semana = fechaIso(lunesDe(hoy));
  final base = 'fin-meta-${m.id}';
  switch (p.ritmo) {
    case RitmoMeta.lista:
      return AvisoMeta(
        clave: '$base-lista',
        titulo: 'Ya juntaste para ${m.nombre}',
        cuerpo: 'Tienes ${soles(m.apartado)} apartados. Cuando lo compres, '
            'márcalo en Plata y se anota el gasto.',
        ritmo: p.ritmo,
        metaId: m.id,
      );
    case RitmoMeta.vencida:
      return AvisoMeta(
        clave: '$base-vencida',
        titulo: 'Se pasó la fecha de ${m.nombre}',
        cuerpo: 'Te faltan ${soles(m.falta)}. Ponle otra fecha o sigue '
            'juntando, a tu ritmo.',
        ritmo: p.ritmo,
        metaId: m.id,
      );
    case RitmoMeta.atrasada:
      return AvisoMeta(
        clave: '$base-atrasada-$semana',
        titulo: 'Te atrasaste con ${m.nombre}',
        cuerpo: 'Para llegar al ${fechaMetaCorta(m.fechaMeta!)} te toca '
            'apartar ${soles(p.porSemana!)} por semana.',
        ritmo: p.ritmo,
        metaId: m.id,
      );
    case RitmoMeta.bien:
      return AvisoMeta(
        clave: '$base-bien-$semana',
        titulo: 'Vas bien con ${m.nombre}',
        cuerpo: 'Llevas ${soles(m.apartado)} de ${soles(m.monto)}. Sigue con '
            '${soles(p.porSemana!)} por semana y llegas.',
        ritmo: p.ritmo,
        metaId: m.id,
      );
    case RitmoMeta.sinFecha:
    case RitmoMeta.comprada:
    case RitmoMeta.archivada:
      return null;
  }
}

/// Todos los avisos de metas de hoy: primero los que piden acción.
List<AvisoMeta> avisosMetas(
  Iterable<MetaCompra> metas,
  DateTime hoy, {
  required String Function(double) soles,
}) {
  int peso(RitmoMeta r) => switch (r) {
    RitmoMeta.lista => 0,
    RitmoMeta.atrasada => 1,
    RitmoMeta.vencida => 2,
    _ => 3,
  };
  final out = [
    for (final m in metas) ?avisoMeta(m, hoy, soles: soles),
  ]..sort((a, b) => peso(a.ritmo).compareTo(peso(b.ritmo)));
  return out;
}

/// Frase corta del ritmo, para la tarjeta.
String textoRitmo(MetaCompra m, ProgresoMeta p, String Function(double) soles) =>
    switch (p.ritmo) {
      RitmoMeta.lista => '¡Ya la juntaste! Cuando la compres, márcala.',
      RitmoMeta.comprada => 'Comprada.',
      RitmoMeta.archivada => 'La dejaste.',
      RitmoMeta.vencida => 'Se pasó la fecha. Te faltan ${soles(m.falta)}.',
      RitmoMeta.sinFecha => 'Te faltan ${soles(m.falta)}.',
      RitmoMeta.atrasada =>
        'Vas con retraso: aparta ${soles(p.porSemana!)} por semana.',
      RitmoMeta.bien =>
        'Vas bien: ${soles(p.porSemana!)} por semana o '
            '${soles(p.porMes!)} al mes.',
    };
