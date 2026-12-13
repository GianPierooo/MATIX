import '../data/metas_repository.dart';
import '../data/movimientos_repository.dart';
import '../domain/metas.dart';
import '../domain/movimiento.dart';

/// Por qué no se puede apartar/sacar [monto] (positivo = apartar, negativo =
/// sacar), o null si se puede. [libreCuenta] = saldo de la cuenta de la meta
/// menos lo ya apartado ahí (null si la meta no tiene cuenta). Vale también
/// para «me ahorré algo»: esa plata sigue en la cuenta y se reserva igual.
String? validarAporte(
  MetaCompra m,
  double monto, {
  double? libreCuenta,
  required String Function(double) soles,
}) {
  if (!m.activa) return 'Esa meta ya no está activa.';
  if (monto == 0) return 'Pon un monto mayor que 0.';
  if (monto < 0) {
    if (-monto > m.apartado + 0.001) {
      return 'Solo tienes ${soles(m.apartado)} apartados para ${m.nombre}.';
    }
    return null;
  }
  if (monto > m.falta + 0.001) {
    return 'Solo te faltan ${soles(m.falta)} para ${m.nombre}.';
  }
  if (libreCuenta != null && monto > libreCuenta + 0.001) {
    return libreCuenta <= 0
        ? 'Esa cuenta ya no tiene plata libre para apartar.'
        : 'En esa cuenta solo tienes ${soles(libreCuenta)} libres.';
  }
  return null;
}

/// La compra: UN gasto normal por lo que pagaste, desde la cuenta de la
/// meta (o la que elijas), y la meta pasa a «comprada» con ese gasto
/// enlazado. Como deja de estar activa, lo apartado se libera: el saldo
/// baja una sola vez, por el gasto. Devuelve el gasto creado.
Future<Movimiento> comprarMeta({
  required MovimientosRepository movimientos,
  required MetasRepository metas,
  required MetaCompra meta,
  required double precio,
  required DateTime fecha,
  required String categoriaTexto,
  String? categoriaId,
  String? cuentaId,
}) async {
  final gasto = await movimientos.crear(
    tipo: TipoMovimiento.gasto,
    monto: double.parse(precio.toStringAsFixed(2)),
    categoria: categoriaTexto,
    fecha: DateTime(fecha.year, fecha.month, fecha.day),
    nota: meta.nombre,
    categoriaId: categoriaId,
    cuentaId: cuentaId ?? meta.cuentaId,
    etiquetas: const ['meta'],
  );
  try {
    await metas.actualizar(meta.id, {
      'estado': EstadoMeta.comprada.name,
      'movimiento_id': gasto.id,
      'logrado_en': DateTime.now().toUtc().toIso8601String(),
    });
  } catch (_) {
    // Sin marcarla, la meta seguiría apartando Y el gasto restaría: se
    // descuadraría lo libre. Se deshace el gasto y se avisa arriba.
    try {
      await movimientos.borrar(gasto.id);
    } catch (_) {}
    rethrow;
  }
  return gasto;
}
