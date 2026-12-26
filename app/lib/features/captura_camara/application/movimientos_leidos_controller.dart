import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/comandos/fechas_es.dart' show ahoraLima;
import '../../finanzas/application/registro_rapido.dart';
import '../../finanzas/application/tipo_cambio.dart';
import '../../finanzas/domain/captura_rapida.dart' show categoriaDeTexto;
import '../../finanzas/domain/catalogo_finanzas.dart';
import '../../finanzas/domain/movimiento.dart';
import '../../finanzas/providers/movimientos_providers.dart';
import '../domain/estado_cuenta.dart';

/// Una fila de la tabla: lo leído y si va marcada para guardarse.
@immutable
class FilaMovimiento {
  const FilaMovimiento(this.leido, {required this.marcada});
  final MovimientoLeido leido;
  final bool marcada;
  FilaMovimiento copyWith({MovimientoLeido? leido, bool? marcada}) =>
      FilaMovimiento(leido ?? this.leido, marcada: marcada ?? this.marcada);
}

enum FaseMovimientos { revision, guardando, guardado }

@immutable
class EstadoMovimientos {
  const EstadoMovimientos({
    this.filas = const [],
    this.fase = FaseMovimientos.revision,
    this.guardados = 0,
    this.error,
  });

  final List<FilaMovimiento> filas;
  final FaseMovimientos fase;

  /// Cuántos se guardaron (avance mientras guarda y total al terminar).
  final int guardados;
  final String? error;

  int get marcadas => filas.where((f) => f.marcada).length;
  int get repetidas => filas.where((f) => f.leido.yaRegistrado).length;
}

/// Lo leído de [texto] como filas, con las que ya están registradas
/// desmarcadas (se ven, pero no se guardan salvo que él las marque).
List<FilaMovimiento> filasDeTexto(
  String texto,
  DateTime hoy,
  List<Movimiento> existentes,
) => [
  for (final l in marcarRegistrados(movimientosDeTexto(texto, hoy), existentes))
    FilaMovimiento(l, marcada: !l.yaRegistrado),
];

/// La fila lista para guardar: categoría por la descripción (como la
/// captura rápida) o «Otros» / «Otros ingresos»; la cuenta, la última usada.
MovimientoListo listoDeLeido(
  MovimientoLeido l, {
  required ArbolCategorias arbol,
  required List<Movimiento> historial,
}) {
  final tipo = l.esIngreso ? TipoMovimiento.ingreso : TipoMovimiento.gasto;
  final porDefecto = l.esIngreso ? 'Otros ingresos' : 'Otros';
  final cat =
      categoriaDeTexto(l.descripcion, arbol, tipo) ??
      arbol.buscar(porDefecto, tipo);
  return MovimientoListo(
    tipo: tipo,
    monto: double.parse(l.monto.toStringAsFixed(2)),
    fecha: DateTime(l.fecha.year, l.fecha.month, l.fecha.day),
    categoriaTexto: cat != null
        ? textoCategoriaPrincipal(cat.id, arbol, porDefecto: porDefecto)
        : porDefecto,
    categoriaId: cat?.id,
    cuentaId: ultimaCuentaUsada(historial),
    nota: l.descripcion,
    moneda: l.moneda,
  );
}

/// Tabla revisable de un estado de cuenta: marcar, quitar, cambiar gasto
/// por ingreso y guardar solo lo marcado, cuando él lo confirma.
class MovimientosLeidosController
    extends AutoDisposeFamilyNotifier<EstadoMovimientos, String> {
  @override
  EstadoMovimientos build(String texto) {
    final existentes =
        ref.read(movimientosListProvider).valueOrNull ?? const <Movimiento>[];
    return EstadoMovimientos(
      filas: filasDeTexto(texto, ahoraLima(DateTime.now()), existentes),
    );
  }

  void alternar(int i) => _cambiar(i, (f) => f.copyWith(marcada: !f.marcada));

  void quitar(int i) {
    if (i < 0 || i >= state.filas.length) return;
    state = EstadoMovimientos(filas: [...state.filas]..removeAt(i));
  }

  void cambiarSigno(int i) => _cambiar(
    i,
    (f) => f.copyWith(leido: f.leido.copyWith(esIngreso: !f.leido.esIngreso)),
  );

  void marcarTodas(bool marcar) {
    state = EstadoMovimientos(
      filas: [for (final f in state.filas) f.copyWith(marcada: marcar)],
    );
  }

  void _cambiar(int i, FilaMovimiento Function(FilaMovimiento) f) {
    if (state.fase != FaseMovimientos.revision) return;
    if (i < 0 || i >= state.filas.length) return;
    final filas = [...state.filas];
    filas[i] = f(filas[i]);
    state = EstadoMovimientos(filas: filas);
  }

  /// Guarda lo marcado, uno por uno. Si algo falla a la mitad, lo guardado
  /// se quita de la tabla (no se duplica al reintentar) y se avisa.
  Future<void> guardar() async {
    if (state.fase != FaseMovimientos.revision || state.marcadas == 0) return;
    final arbol = ref.read(arbolCategoriasProvider);
    final historial =
        ref.read(movimientosListProvider).valueOrNull ?? const <Movimiento>[];
    final cuentas = ref.read(cuentasFinProvider).valueOrNull ?? const [];
    final tc = ref.read(tipoCambioProvider).valor;
    final repo = ref.read(movimientosRepoProvider);
    var filas = [...state.filas];
    var hechos = 0;
    state = EstadoMovimientos(filas: filas, fase: FaseMovimientos.guardando);
    try {
      for (var i = 0; i < filas.length;) {
        if (!filas[i].marcada) {
          i++;
          continue;
        }
        await guardarListo(
          repo,
          listoDeLeido(filas[i].leido, arbol: arbol, historial: historial),
          cuentas: cuentas,
          tipoCambio: tc,
        );
        filas = [...filas]..removeAt(i);
        hechos++;
        state = EstadoMovimientos(
          filas: filas,
          fase: FaseMovimientos.guardando,
          guardados: hechos,
        );
      }
      ref.invalidate(movimientosListProvider);
      state = EstadoMovimientos(
        filas: filas,
        fase: FaseMovimientos.guardado,
        guardados: hechos,
      );
    } catch (_) {
      if (hechos > 0) ref.invalidate(movimientosListProvider);
      state = EstadoMovimientos(
        filas: filas,
        guardados: hechos,
        error: hechos == 0
            ? 'No pude guardarlos. Revisa tu internet e inténtalo otra vez.'
            : 'Guardé $hechos y se cortó. Los que faltan siguen aquí: '
                  'revisa tu internet e inténtalo otra vez.',
      );
    }
  }
}

final movimientosLeidosProvider = NotifierProvider.autoDispose
    .family<MovimientosLeidosController, EstadoMovimientos, String>(
      MovimientosLeidosController.new,
    );
