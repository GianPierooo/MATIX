import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/planificacion.dart';

/// Pagos programados y presupuestos (`fin_programados`, `fin_presupuestos`,
/// migración 0068). Solo existen en Supabase.
abstract class PlanificacionRepository {
  Future<List<Programado>> listarProgramados();
  Future<Programado> guardarProgramado(Map<String, dynamic> fila, {String? id});
  Future<void> borrarProgramado(String id);

  /// Registra el pago de [fechaEsperada] como movimiento y avanza a la
  /// siguiente fecha. Devuelve el id del movimiento, o null si ese pago ya no
  /// estaba pendiente (otro teléfono lo registró antes).
  Future<String?> registrarProgramado(
    Programado p, {
    double? monto,
    DateTime? fecha,
    String? categoriaTexto,
  });

  /// Salta el pago de su fecha actual sin registrar nada.
  Future<bool> saltarProgramado(Programado p);

  /// «¿Esto es tu luz?»: enlaza un gasto que ya existe con el pago de su
  /// fecha actual y avanza, sin crear otro movimiento (0120). false si ya no
  /// estaba pendiente o el gasto ya tenía pago.
  Future<bool> enlazarProgramado(
    Programado p,
    String movimientoId, {
    String? categoriaTexto,
  });

  Future<List<Presupuesto>> listarPresupuestos();
  Future<void> guardarPresupuesto({
    String? id,
    required String categoriaId,
    required double monto,
    bool semanal = false,
  });
  Future<void> borrarPresupuesto(String id);

  /// Tope general del mes (presupuesto sin categoría, 0071). null si no hay.
  Future<Presupuesto?> topeMes();

  /// Pone o cambia el tope general del mes; [monto] null lo quita.
  Future<void> guardarTopeMes(double? monto);
}

class PlanificacionRepositorySupabase implements PlanificacionRepository {
  PlanificacionRepositorySupabase(this._cliente);
  final SupabaseClient Function() _cliente;
  SupabaseClient get _db => _cliente();

  @override
  Future<List<Programado>> listarProgramados() async {
    final filas = await _db
        .from('fin_programados')
        .select()
        .order('activo', ascending: false)
        .order('proxima_fecha');
    return filas.map(Programado.fromJson).toList(growable: false);
  }

  @override
  Future<Programado> guardarProgramado(
    Map<String, dynamic> fila, {
    String? id,
  }) async {
    final res = id == null
        ? await _db.from('fin_programados').insert(fila).select().single()
        : await _db
              .from('fin_programados')
              .update(fila)
              .eq('id', id)
              .select()
              .single();
    return Programado.fromJson(res);
  }

  @override
  Future<void> borrarProgramado(String id) async {
    await _db.from('fin_programados').delete().eq('id', id);
  }

  @override
  Future<String?> registrarProgramado(
    Programado p, {
    double? monto,
    DateTime? fecha,
    String? categoriaTexto,
  }) async {
    final r = await _db.rpc(
      'fin_registrar_programado',
      params: {
        'p_id': p.id,
        'p_fecha_esperada': fechaIso(p.proximaFecha),
        'p_monto': ?monto,
        if (fecha != null) 'p_fecha': fechaIso(fecha),
        'p_categoria_texto': ?categoriaTexto,
      },
    );
    return r as String?;
  }

  @override
  Future<bool> saltarProgramado(Programado p) async {
    final r = await _db.rpc(
      'fin_saltar_programado',
      params: {'p_id': p.id, 'p_fecha_esperada': fechaIso(p.proximaFecha)},
    );
    return r == true;
  }

  @override
  Future<bool> enlazarProgramado(
    Programado p,
    String movimientoId, {
    String? categoriaTexto,
  }) async {
    final r = await _db.rpc(
      'fin_enlazar_programado',
      params: {
        'p_mov_id': movimientoId,
        'p_id': p.id,
        'p_fecha_esperada': fechaIso(p.proximaFecha),
        'p_categoria_texto': ?categoriaTexto,
      },
    );
    return r == true;
  }

  @override
  Future<List<Presupuesto>> listarPresupuestos() async {
    final filas = await _db
        .from('fin_presupuestos')
        .select()
        .eq('activo', true)
        .not('categoria_id', 'is', null);
    return filas.map(Presupuesto.fromJson).toList(growable: false);
  }

  @override
  Future<Presupuesto?> topeMes() async {
    final filas = await _db
        .from('fin_presupuestos')
        .select()
        .isFilter('categoria_id', null)
        .eq('periodo', 'mensual')
        .eq('activo', true)
        .limit(1);
    return filas.isEmpty ? null : Presupuesto.fromJson(filas.first);
  }

  @override
  Future<void> guardarTopeMes(double? monto) async {
    final actual = await _db
        .from('fin_presupuestos')
        .select('id')
        .isFilter('categoria_id', null)
        .eq('periodo', 'mensual')
        .limit(1);
    final id = actual.isEmpty ? null : actual.first['id'] as String;
    if (monto == null || monto <= 0) {
      if (id != null) {
        await _db.from('fin_presupuestos').delete().eq('id', id);
      }
      return;
    }
    final fila = {
      'monto': double.parse(monto.toStringAsFixed(2)),
      'activo': true,
    };
    if (id == null) {
      await _db.from('fin_presupuestos').insert({
        ...fila,
        'categoria_id': null,
        'periodo': 'mensual',
      });
    } else {
      await _db.from('fin_presupuestos').update(fila).eq('id', id);
    }
  }

  @override
  Future<void> guardarPresupuesto({
    String? id,
    required String categoriaId,
    required double monto,
    bool semanal = false,
  }) async {
    final fila = {
      'categoria_id': categoriaId,
      'monto': double.parse(monto.toStringAsFixed(2)),
      'periodo': semanal ? 'semanal' : 'mensual',
      'activo': true,
    };
    if (id == null) {
      await _db
          .from('fin_presupuestos')
          .upsert(fila, onConflict: 'categoria_id,periodo');
    } else {
      await _db.from('fin_presupuestos').update(fila).eq('id', id);
    }
  }

  @override
  Future<void> borrarPresupuesto(String id) async {
    await _db.from('fin_presupuestos').delete().eq('id', id);
  }
}

/// Modo cerebro: no hay planificación (las tablas solo viven en Supabase).
class PlanificacionRepositoryVacio implements PlanificacionRepository {
  const PlanificacionRepositoryVacio();

  Never _no() => throw UnsupportedError('Planificación solo con Supabase.');

  @override
  Future<List<Programado>> listarProgramados() async => const [];
  @override
  Future<Programado> guardarProgramado(
    Map<String, dynamic> f, {
    String? id,
  }) async => _no();
  @override
  Future<void> borrarProgramado(String id) async => _no();
  @override
  Future<String?> registrarProgramado(
    Programado p, {
    double? monto,
    DateTime? fecha,
    String? categoriaTexto,
  }) async => _no();
  @override
  Future<bool> saltarProgramado(Programado p) async => _no();
  @override
  Future<bool> enlazarProgramado(
    Programado p,
    String movimientoId, {
    String? categoriaTexto,
  }) async => _no();
  @override
  Future<List<Presupuesto>> listarPresupuestos() async => const [];
  @override
  Future<void> guardarPresupuesto({
    String? id,
    required String categoriaId,
    required double monto,
    bool semanal = false,
  }) async => _no();
  @override
  Future<void> borrarPresupuesto(String id) async => _no();
  @override
  Future<Presupuesto?> topeMes() async => null;
  @override
  Future<void> guardarTopeMes(double? monto) async => _no();
}
