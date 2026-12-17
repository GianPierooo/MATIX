import 'package:flutter/foundation.dart';

import 'moneda.dart';
import 'movimiento.dart';

/// Catálogo de Finanzas (bloque A, inspirado en Wallet): cuentas con su
/// saldo, categorías de dos niveles y etiquetas. Todo puro y determinista.

// ── Cuentas ────────────────────────────────────────────────────────────────

enum TipoCuenta { efectivo, billetera, banco, tarjeta }

TipoCuenta tipoCuentaDe(String? s) => TipoCuenta.values.firstWhere(
  (t) => t.name == s,
  orElse: () => TipoCuenta.efectivo,
);

extension TipoCuentaX on TipoCuenta {
  String get label => switch (this) {
    TipoCuenta.efectivo => 'Efectivo',
    TipoCuenta.billetera => 'Billetera (Yape, Plin)',
    TipoCuenta.banco => 'Banco',
    TipoCuenta.tarjeta => 'Tarjeta de crédito',
  };
}

@immutable
class Cuenta {
  const Cuenta({
    required this.id,
    required this.nombre,
    this.tipo = TipoCuenta.efectivo,
    this.saldoInicial = 0,
    this.archivada = false,
    this.orden = 0,
    this.diaCierre,
    this.diaPago,
    this.lineaCredito,
    this.moneda = Moneda.pen,
  });

  final String id;
  final String nombre;
  final TipoCuenta tipo;

  /// Solo tarjetas de crédito (0083): día de cierre del estado de cuenta,
  /// día de pago y línea total. Opcionales.
  final int? diaCierre;
  final int? diaPago;
  final double? lineaCredito;

  bool get esTarjeta => tipo == TipoCuenta.tarjeta;

  /// Soles o dólares (0121). El saldo de la cuenta va en esta moneda.
  final Moneda moneda;

  /// Lo que había antes del primer movimiento registrado.
  final double saldoInicial;
  final bool archivada;
  final int orden;

  factory Cuenta.fromJson(Map<String, dynamic> j) => Cuenta(
    id: j['id'] as String,
    nombre: j['nombre'] as String? ?? '',
    tipo: tipoCuentaDe(j['tipo'] as String?),
    saldoInicial: (j['saldo_inicial'] as num?)?.toDouble() ?? 0,
    archivada: j['archivada'] as bool? ?? false,
    orden: (j['orden'] as num?)?.toInt() ?? 0,
    diaCierre: (j['dia_cierre'] as num?)?.toInt(),
    diaPago: (j['dia_pago'] as num?)?.toInt(),
    lineaCredito: (j['linea_credito'] as num?)?.toDouble(),
    moneda: monedaDe(j['moneda'] as String?),
  );
}

/// Datos del estado de cuenta de una tarjeta (0083).
typedef DatosTarjeta = ({int? diaCierre, int? diaPago, double? linea});

/// Saldo actual de cada cuenta (id → saldo): saldo inicial + ingresos −
/// gastos − transferencias que salen + transferencias que entran.
/// Los movimientos sin cuenta no afectan a ninguna. Cada saldo va en la
/// moneda de su cuenta: una cuenta en dólares suma los montos en dólares.
Map<String, double> saldosPorCuenta(
  Iterable<Cuenta> cuentas,
  Iterable<Movimiento> movimientos,
) {
  final saldos = {
    for (final c in cuentas) c.id: (c.saldoInicial * 100).round(),
  };
  final monedas = {for (final c in cuentas) c.id: c.moneda};
  void sumar(String? id, Movimiento m, int signo) {
    if (id == null || !saldos.containsKey(id)) return;
    saldos[id] = saldos[id]! + signo * (m.montoEn(monedas[id]!) * 100).round();
  }

  for (final m in movimientos) {
    switch (m.tipo) {
      case TipoMovimiento.ingreso:
        sumar(m.cuentaId, m, 1);
      case TipoMovimiento.gasto:
        sumar(m.cuentaId, m, -1);
      case TipoMovimiento.transferencia:
        sumar(m.cuentaId, m, -1);
        sumar(m.cuentaDestinoId, m, 1);
    }
  }
  return {for (final e in saldos.entries) e.key: e.value / 100};
}

/// La moneda de cada cuenta (id → moneda).
Map<String, Moneda> monedasPorCuenta(Iterable<Cuenta> cuentas) => {
  for (final c in cuentas) c.id: c.moneda,
};

// ── Categorías ─────────────────────────────────────────────────────────────

@immutable
class CategoriaFin {
  const CategoriaFin({
    required this.id,
    required this.nombre,
    required this.tipo,
    this.padreId,
    this.icono = 'otros',
    this.archivada = false,
    this.orden = 0,
  });

  final String id;
  final String nombre;

  /// Solo gasto o ingreso (las transferencias no llevan categoría).
  final TipoMovimiento tipo;

  /// `null` = categoría principal.
  final String? padreId;
  final String icono;
  final bool archivada;
  final int orden;

  bool get esPrincipal => padreId == null;

  factory CategoriaFin.fromJson(Map<String, dynamic> j) => CategoriaFin(
    id: j['id'] as String,
    nombre: j['nombre'] as String? ?? '',
    tipo: tipoMovimientoDe(j['tipo'] as String?),
    padreId: j['padre_id'] as String?,
    icono: j['icono'] as String? ?? 'otros',
    archivada: j['archivada'] as bool? ?? false,
    orden: (j['orden'] as num?)?.toInt() ?? 0,
  );
}

/// Índice de las categorías para navegar el árbol de dos niveles.
class ArbolCategorias {
  ArbolCategorias(Iterable<CategoriaFin> todas)
    : _porId = {for (final c in todas) c.id: c};

  final Map<String, CategoriaFin> _porId;

  static int _orden(CategoriaFin a, CategoriaFin b) {
    final c = a.orden.compareTo(b.orden);
    return c != 0 ? c : a.nombre.compareTo(b.nombre);
  }

  CategoriaFin? porId(String? id) => id == null ? null : _porId[id];

  /// Principales de un tipo, en su orden. Sin archivadas salvo que se pida.
  List<CategoriaFin> principales(
    TipoMovimiento tipo, {
    bool incluirArchivadas = false,
  }) =>
      _porId.values
          .where(
            (c) =>
                c.esPrincipal &&
                c.tipo == tipo &&
                (incluirArchivadas || !c.archivada),
          )
          .toList()
        ..sort(_orden);

  List<CategoriaFin> hijas(String padreId, {bool incluirArchivadas = false}) =>
      _porId.values
          .where(
            (c) => c.padreId == padreId && (incluirArchivadas || !c.archivada),
          )
          .toList()
        ..sort(_orden);

  /// La principal de una categoría (ella misma si ya es principal).
  CategoriaFin? principalDe(String? id) {
    final c = porId(id);
    if (c == null) return null;
    return c.esPrincipal ? c : porId(c.padreId);
  }

  /// "Comida · Almuerzo" para una subcategoría, "Comida" para una principal.
  String nombreCompleto(String? id) {
    final c = porId(id);
    if (c == null) return '';
    final p = c.esPrincipal ? null : porId(c.padreId);
    return p == null ? c.nombre : '${p.nombre} · ${c.nombre}';
  }

  /// Busca por nombre (sin tildes ni mayúsculas) entre las del tipo dado.
  /// Prefiere la subcategoría si el nombre coincide con una.
  CategoriaFin? buscar(String nombre, TipoMovimiento tipo) {
    final n = normalizarTexto(nombre);
    if (n.isEmpty) return null;
    CategoriaFin? principal;
    for (final c in _porId.values) {
      if (c.tipo != tipo || c.archivada) continue;
      if (normalizarTexto(c.nombre) != n) continue;
      if (!c.esPrincipal) return c;
      principal = c;
    }
    return principal;
  }
}

/// Texto del movimiento a mostrar como categoría: el nombre completo si tiene
/// `categoria_id`; si no (movimientos viejos), el texto libre.
String etiquetaCategoria(Movimiento m, ArbolCategorias arbol) {
  if (m.tipo.esTransferencia) return 'Transferencia';
  final completo = arbol.nombreCompleto(m.categoriaId);
  return completo.isNotEmpty ? completo : m.categoria;
}

/// Nombre de la categoría PRINCIPAL que se guarda en `movimientos.categoria`
/// (texto) para que los resúmenes por categoría agrupen por principal.
String textoCategoriaPrincipal(
  String? categoriaId,
  ArbolCategorias arbol, {
  String porDefecto = 'Otros',
}) {
  final p = arbol.principalDe(categoriaId);
  return p?.nombre ?? porDefecto;
}

// ── Etiquetas ──────────────────────────────────────────────────────────────

/// "#Viaje, uni  viaje" → ['viaje', 'uni']: minúsculas, sin '#', sin
/// repetidos, en el orden en que aparecen. Separa por comas o espacios.
List<String> normalizarEtiquetas(String texto) {
  final out = <String>[];
  for (final crudo in texto.split(RegExp(r'[,\s]+'))) {
    final e = crudo.replaceAll('#', '').trim().toLowerCase();
    if (e.isNotEmpty && !out.contains(e)) out.add(e);
  }
  return out;
}

/// Todas las etiquetas usadas, de la más usada a la menos (para sugerir).
List<String> etiquetasUsadas(Iterable<Movimiento> movimientos) {
  final cuenta = <String, int>{};
  for (final m in movimientos) {
    for (final e in m.etiquetas) {
      cuenta[e] = (cuenta[e] ?? 0) + 1;
    }
  }
  final out = cuenta.keys.toList()
    ..sort((a, b) {
      final c = cuenta[b]!.compareTo(cuenta[a]!);
      return c != 0 ? c : a.compareTo(b);
    });
  return out;
}

/// Minúsculas y sin tildes, para comparar nombres.
String normalizarTexto(String s) {
  const conTilde = 'áéíóúüñ';
  const sinTilde = 'aeiouun';
  final b = StringBuffer();
  for (final ch in s.trim().toLowerCase().split('')) {
    final i = conTilde.indexOf(ch);
    b.write(i >= 0 ? sinTilde[i] : ch);
  }
  return b.toString();
}
