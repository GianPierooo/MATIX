import '../data/movimientos_repository.dart';
import '../domain/captura_rapida.dart';
import '../domain/catalogo_finanzas.dart';
import '../domain/movimiento.dart';

/// Lo que se guarda al final: el borrador con sus huecos rellenados.
class MovimientoListo {
  const MovimientoListo({
    required this.tipo,
    required this.monto,
    required this.fecha,
    required this.categoriaTexto,
    this.categoriaId,
    this.cuentaId,
    this.cuentaDestinoId,
    this.nota = '',
    this.etiquetas = const [],
  });

  final TipoMovimiento tipo;
  final double monto;
  final DateTime fecha;
  final String categoriaTexto;
  final String? categoriaId;
  final String? cuentaId;
  final String? cuentaDestinoId;
  final String nota;
  final List<String> etiquetas;
}

/// La última cuenta usada (como Wallet: lo nuevo arranca ahí).
String? ultimaCuentaUsada(Iterable<Movimiento> movimientos) {
  for (final m in movimientos) {
    if (m.cuentaId != null) return m.cuentaId;
  }
  return null;
}

/// Rellena lo que la frase no dijo, sin inventar nada raro:
/// - cuenta: la última usada (no en transferencias);
/// - categoría: «Otros» / «Otros ingresos» si existen.
/// null si al borrador le falta algo que no se puede suponer (monto, las
/// dos cuentas de una transferencia).
MovimientoListo? completarBorrador(
  BorradorMovimiento b, {
  required ArbolCategorias arbol,
  required List<Movimiento> historial,
}) {
  if (!b.completo) return null;
  if (b.tipo.esTransferencia) {
    return MovimientoListo(
      tipo: b.tipo,
      monto: b.monto!,
      fecha: b.fecha,
      categoriaTexto: 'Transferencia',
      cuentaId: b.cuentaId,
      cuentaDestinoId: b.cuentaDestinoId,
      nota: b.nota,
      etiquetas: b.etiquetas,
    );
  }
  final categoriaId = b.categoriaId ??
      arbol.buscar(b.tipo.esIngreso ? 'Otros ingresos' : 'Otros', b.tipo)?.id;
  return MovimientoListo(
    tipo: b.tipo,
    monto: b.monto!,
    fecha: b.fecha,
    categoriaTexto: textoCategoriaPrincipal(
      categoriaId,
      arbol,
      porDefecto: b.tipo.esIngreso ? 'Otros ingresos' : 'Otros',
    ),
    categoriaId: categoriaId,
    cuentaId: b.cuentaId ?? ultimaCuentaUsada(historial),
    nota: b.nota,
    etiquetas: b.etiquetas,
  );
}

Future<Movimiento> guardarListo(MovimientosRepository repo, MovimientoListo l) =>
    repo.crear(
      tipo: l.tipo,
      monto: l.monto,
      categoria: l.categoriaTexto,
      fecha: l.fecha,
      nota: l.nota,
      categoriaId: l.categoriaId,
      cuentaId: l.cuentaId,
      cuentaDestinoId: l.cuentaDestinoId,
      etiquetas: l.etiquetas,
    );

/// Frase corta para confirmar lo guardado: «un gasto de S/ 15.00 en Comida ·
/// Almuerzo, con Yape, hoy».
String describirListo(
  MovimientoListo l, {
  required ArbolCategorias arbol,
  required List<Cuenta> cuentas,
  required DateTime hoy,
  required String Function(double) soles,
}) {
  String nombreCuenta(String? id) {
    for (final c in cuentas) {
      if (c.id == id) return c.nombre;
    }
    return '';
  }

  final b = StringBuffer();
  if (l.tipo.esTransferencia) {
    b.write('una transferencia de ${soles(l.monto)} de '
        '${nombreCuenta(l.cuentaId)} a ${nombreCuenta(l.cuentaDestinoId)}');
  } else {
    b.write(l.tipo.esIngreso ? 'un ingreso de ' : 'un gasto de ');
    b.write(soles(l.monto));
    final cat = arbol.nombreCompleto(l.categoriaId);
    b.write(' en ${cat.isNotEmpty ? cat : l.categoriaTexto}');
    final cta = nombreCuenta(l.cuentaId);
    if (cta.isNotEmpty) b.write(', con $cta');
  }
  b.write(', ${diaRelativo(l.fecha, hoy)}');
  return b.toString();
}

const _mesesCortos = [
  'ene', 'feb', 'mar', 'abr', 'may', 'jun', 'jul', 'ago', 'sep', 'oct',
  'nov', 'dic',
];

/// «hoy», «ayer», «el 3 de dic».
String diaRelativo(DateTime f, DateTime hoy) {
  final d = DateTime(f.year, f.month, f.day);
  final h = DateTime(hoy.year, hoy.month, hoy.day);
  final dif = h.difference(d).inDays;
  if (dif == 0) return 'hoy';
  if (dif == 1) return 'ayer';
  return 'el ${d.day} de ${_mesesCortos[d.month - 1]}';
}
