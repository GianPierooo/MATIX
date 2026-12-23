/// Pagar un pago fijo: lo comparten «Ya pagué» (Plata, Hoy) y la frase
/// «pagué la luz» (VOZ / chat), para que las dos anoten lo mismo: el gasto
/// con el monto del pago fijo (o el que digas), su categoría y la fecha del
/// pago avanzada, sin contarlo dos veces. Sin Riverpod: recibe los repos.
library;

import '../data/deudas_repository.dart';
import '../data/planificacion_repository.dart';
import '../domain/catalogo_finanzas.dart';
import '../domain/movimiento.dart';
import '../domain/pagos.dart';

/// Lo que pasó al pagar.
typedef PagoFijoHecho = ({
  /// false si ese pago ya estaba registrado (otro teléfono, doble toque).
  bool registrado,
  String nombre,
  double monto,
});

/// Busca el pago fijo que nombra [texto] («pagué la luz», «ya pagué el
/// internet»): el que se puede pagar ahora y cuyo nombre aparece en la frase.
/// Si varios encajan, el más atrasado o el más próximo. null si ninguno.
PagoPrevisto? pagoFijoDeTexto(String texto, Iterable<PagoPrevisto> pagos) {
  final palabras = normalizarTexto(
    texto,
  ).split(RegExp(r'[^a-z0-9ñ]+')).where((p) => p.length >= 3).toSet();
  if (palabras.isEmpty) return null;
  final candidatos =
      [
        for (final p in pagos)
          if (p.sePuedePagar && _encaja(p.nombre, palabras)) p,
      ]..sort((a, b) {
        if (a.atrasado != b.atrasado) return a.atrasado ? -1 : 1;
        return a.fecha.compareTo(b.fecha);
      });
  return candidatos.isEmpty ? null : candidatos.first;
}

/// Todas las palabras de 3+ letras del nombre del pago están en la frase
/// («Luz del Sur» encaja con «pagué la luz» por «luz»; basta una si el
/// nombre tiene una sola palabra significativa).
bool _encaja(String nombre, Set<String> palabras) {
  const relleno = {'del', 'los', 'las', 'pago', 'mes', 'cuota'};
  final del = normalizarTexto(nombre)
      .split(RegExp(r'[^a-z0-9ñ]+'))
      .where((p) => p.length >= 3 && !relleno.contains(p))
      .toList();
  if (del.isEmpty) return false;
  return palabras.contains(del.first);
}

/// Marca pagado [p]: un programado registra su gasto (con [monto] si lo
/// dijiste, si no el del pago fijo) y avanza su fecha; una deuda recibe un
/// abono por [monto] o por todo lo que falta.
Future<PagoFijoHecho> pagarFijo({
  required PlanificacionRepository planificacion,
  required DeudasRepository deudas,
  required PagoPrevisto p,
  required ArbolCategorias arbol,
  required DateTime hoy,
  double? monto,
}) async {
  final prog = p.programado;
  if (prog != null) {
    final id = await planificacion.registrarProgramado(
      prog,
      monto: monto,
      categoriaTexto: textoCategoriaPrincipal(
        prog.categoriaId,
        arbol,
        porDefecto: prog.tipo.esIngreso ? 'Otros ingresos' : 'Otros',
      ),
    );
    return (
      registrado: id != null,
      nombre: prog.nombre,
      monto: monto ?? prog.monto,
    );
  }
  final d = p.deuda!;
  final cuanto = monto ?? d.pendiente;
  await deudas.abonar(d.id, monto: cuanto, fecha: hoy, cuentaId: d.cuentaId);
  return (registrado: true, nombre: d.persona, monto: cuanto);
}
