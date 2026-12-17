import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../finanzas/application/registro_rapido.dart';
import '../../finanzas/domain/catalogo_finanzas.dart';
import '../../finanzas/domain/movimiento.dart';
import '../../finanzas/providers/movimientos_providers.dart';
import '../data/extraccion_recibo_repository.dart';
import '../domain/recibo_propuesto.dart';
import '../../../core/error_amable.dart';
import '../../finanzas/application/tipo_cambio.dart';

/// Fases del flujo recibo → gasto (Finanzas-2):
///
/// `inicial`: aún no se leyó nada.
/// `interpretando`: leyendo monto/fecha/comercio del texto (local).
/// `revision`: llegó la propuesta; el usuario la edita y confirma.
/// `creando`: confirmó — estamos guardando el gasto en Finanzas.
/// `creado`: el gasto quedó guardado; fin del flujo.
/// `error`: falló la interpretación; `error` trae el mensaje + reintento.
enum FaseRecibo { inicial, interpretando, revision, creando, creado, error }

@immutable
class EstadoRecibo {
  const EstadoRecibo({
    this.fase = FaseRecibo.inicial,
    this.propuesta,
    this.error,
  });

  final FaseRecibo fase;
  final ReciboPropuesto? propuesta;
  final String? error;

  EstadoRecibo copyWith({
    FaseRecibo? fase,
    Object? propuesta = _kSentinel,
    Object? error = _kSentinel,
  }) {
    return EstadoRecibo(
      fase: fase ?? this.fase,
      propuesta: identical(propuesta, _kSentinel)
          ? this.propuesta
          : propuesta as ReciboPropuesto?,
      error: identical(error, _kSentinel) ? this.error : error as String?,
    );
  }

  static const _kSentinel = Object();
}

/// Orquesta interpretar → revisar → guardar. El texto se interpreta una
/// vez en el teléfono, sin red ni IA (`leerRecibo` propone monto, fecha,
/// comercio, categoría y cuenta); la hoja de
/// revisión edita los valores localmente; al confirmar se crea UN gasto
/// con el `MovimientosRepository` de Finanzas-1 y se invalida la lista
/// para que aparezca al instante en Finanzas e Inicio.
class ExtraccionReciboController extends Notifier<EstadoRecibo> {
  @override
  EstadoRecibo build() => const EstadoRecibo();

  Future<void> interpretar(String texto) async {
    final limpio = texto.trim();
    if (limpio.isEmpty) {
      state = const EstadoRecibo(
        fase: FaseRecibo.error,
        error: 'No hay texto que leer. Escribe o captura un recibo primero.',
      );
      return;
    }
    state = const EstadoRecibo(fase: FaseRecibo.interpretando);
    try {
      final propuesta = await ref
          .read(extraccionReciboRepositoryProvider)
          .extraer(limpio);
      state = EstadoRecibo(fase: FaseRecibo.revision, propuesta: propuesta);
    } catch (e) {
      state = EstadoRecibo(
        fase: FaseRecibo.error,
        error: 'No pude leer el recibo. ${explicarError(e)}',
      );
    }
  }

  /// Guarda el movimiento en Finanzas con los valores ya revisados. El
  /// monto debe ser positivo: no inventamos cifras. La categoría va por id
  /// del catálogo si la hay; si no, el texto se busca en el catálogo (y si
  /// tampoco, queda como texto). Sin cuenta elegida, la última usada.
  Future<void> crear({
    required double monto,
    required DateTime fecha,
    String categoria = '',
    String? categoriaId,
    String? cuentaId,
    String? cuentaDestinoId,
    TipoMovimiento tipo = TipoMovimiento.gasto,
    String nota = '',
  }) async {
    if (state.fase == FaseRecibo.creando) return;
    if (monto <= 0) {
      state = state.copyWith(
        fase: FaseRecibo.revision,
        error: 'Pon un monto mayor que 0.',
      );
      return;
    }
    if (tipo.esTransferencia) {
      if (cuentaId == null || cuentaDestinoId == null) {
        state = state.copyWith(
          fase: FaseRecibo.revision,
          error: 'Elige de qué cuenta sale y a cuál entra.',
        );
        return;
      }
      if (cuentaId == cuentaDestinoId) {
        state = state.copyWith(
          fase: FaseRecibo.revision,
          error:
              'La cuenta de origen y la de destino tienen que ser distintas.',
        );
        return;
      }
      await _guardar(
        MovimientoListo(
          tipo: tipo,
          monto: double.parse(monto.toStringAsFixed(2)),
          fecha: DateTime(fecha.year, fecha.month, fecha.day),
          categoriaTexto: 'Transferencia',
          cuentaId: cuentaId,
          cuentaDestinoId: cuentaDestinoId,
          nota: nota.trim(),
        ),
      );
      return;
    }
    state = state.copyWith(fase: FaseRecibo.creando, error: null);
    final arbol = ref.read(arbolCategoriasProvider);
    final historial =
        ref.read(movimientosListProvider).valueOrNull ?? const <Movimiento>[];
    final porDefecto = tipo.esIngreso ? 'Otros ingresos' : 'Otros';
    final id =
        categoriaId ??
        (categoria.trim().isEmpty ? null : arbol.buscar(categoria, tipo)?.id) ??
        (categoria.trim().isEmpty ? arbol.buscar(porDefecto, tipo)?.id : null);
    final texto = id != null
        ? textoCategoriaPrincipal(id, arbol, porDefecto: porDefecto)
        : (categoria.trim().isEmpty ? porDefecto : categoria.trim());
    await _guardar(
      MovimientoListo(
        tipo: tipo,
        monto: double.parse(monto.toStringAsFixed(2)),
        fecha: DateTime(fecha.year, fecha.month, fecha.day),
        categoriaTexto: texto,
        categoriaId: id,
        cuentaId: cuentaId ?? ultimaCuentaUsada(historial),
        nota: nota.trim(),
      ),
    );
  }

  Future<void> _guardar(MovimientoListo listo) async {
    // Marca «creando» antes de esperar: un doble toque no guarda dos veces.
    state = state.copyWith(fase: FaseRecibo.creando, error: null);
    try {
      await guardarListo(
        ref.read(movimientosRepoProvider),
        listo,
        cuentas: ref.read(cuentasFinProvider).valueOrNull ?? const [],
        tipoCambio: ref.read(tipoCambioProvider).valor,
      );
      ref.invalidate(movimientosListProvider);
      state = state.copyWith(fase: FaseRecibo.creado);
    } catch (_) {
      state = state.copyWith(
        fase: FaseRecibo.revision,
        error: 'No pude guardarlo. Revisa tu internet e intenta otra vez.',
      );
    }
  }

  void reiniciar() => state = const EstadoRecibo();
}

/// Siempre local (sin IA ni red): reglas de boleta/factura y de Yape/Plin.
final extraccionReciboRepositoryProvider = Provider<ExtraccionReciboRepository>(
  (ref) {
    return ExtraccionReciboLocal(
      categorias: () => ref.read(categoriasFinProvider.future),
      cuentas: () => ref.read(cuentasFinProvider.future),
    );
  },
);

final extraccionReciboControllerProvider =
    NotifierProvider<ExtraccionReciboController, EstadoRecibo>(
      ExtraccionReciboController.new,
    );
