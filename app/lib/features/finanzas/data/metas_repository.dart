import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/metas.dart';
import '../domain/planificacion.dart' show fechaIso;

/// Metas de compra y sus aportes (`fin_metas`, `fin_meta_aportes`, 0080).
/// Solo Supabase. Apartar no crea movimientos (ver `domain/metas.dart`).
abstract class MetasRepository {
  Future<List<MetaCompra>> listar();
  Future<MetaCompra> crear(Map<String, dynamic> fila);
  Future<void> actualizar(String id, Map<String, dynamic> cambios);
  Future<void> borrar(String id);
  Future<void> aportar(
    String metaId, {
    required double monto,
    required DateTime fecha,
    OrigenAporte origen = OrigenAporte.cuenta,
    String nota = '',
  });
  Future<void> borrarAporte(String id);
}

/// Fila de un aporte (pura, probada). [monto] negativo = sacar.
Map<String, dynamic> filaAporte(
  String metaId, {
  required double monto,
  required DateTime fecha,
  OrigenAporte origen = OrigenAporte.cuenta,
  String nota = '',
}) => {
  'meta_id': metaId,
  'monto': double.parse(monto.toStringAsFixed(2)),
  'fecha': fechaIso(fecha),
  'origen': origen.name,
  'nota': nota.trim(),
};

class MetasRepositorySupabase implements MetasRepository {
  MetasRepositorySupabase(this._cliente);
  final SupabaseClient Function() _cliente;
  SupabaseClient get _db => _cliente();

  static const _sel = '*, fin_meta_aportes(*)';

  @override
  Future<List<MetaCompra>> listar() async {
    final filas = await _db
        .from('fin_metas')
        .select(_sel)
        .order('estado')
        .order('creado_en', ascending: false);
    return filas.map(MetaCompra.fromJson).toList(growable: false);
  }

  @override
  Future<MetaCompra> crear(Map<String, dynamic> fila) async {
    final r = await _db.from('fin_metas').insert(fila).select(_sel).single();
    return MetaCompra.fromJson(r);
  }

  @override
  Future<void> actualizar(String id, Map<String, dynamic> cambios) async {
    await _db.from('fin_metas').update(cambios).eq('id', id);
  }

  @override
  Future<void> borrar(String id) async {
    await _db.from('fin_metas').delete().eq('id', id);
  }

  @override
  Future<void> aportar(
    String metaId, {
    required double monto,
    required DateTime fecha,
    OrigenAporte origen = OrigenAporte.cuenta,
    String nota = '',
  }) async {
    await _db.from('fin_meta_aportes').insert(filaAporte(metaId,
        monto: monto, fecha: fecha, origen: origen, nota: nota));
  }

  @override
  Future<void> borrarAporte(String id) async {
    await _db.from('fin_meta_aportes').delete().eq('id', id);
  }
}

/// Modo cerebro: sin metas.
class MetasRepositoryVacio implements MetasRepository {
  const MetasRepositoryVacio();
  Never _no() => throw UnsupportedError('Metas solo funciona con Supabase.');

  @override
  Future<List<MetaCompra>> listar() async => const [];
  @override
  Future<MetaCompra> crear(Map<String, dynamic> fila) async => _no();
  @override
  Future<void> actualizar(String id, Map<String, dynamic> c) async => _no();
  @override
  Future<void> borrar(String id) async => _no();
  @override
  Future<void> aportar(
    String metaId, {
    required double monto,
    required DateTime fecha,
    OrigenAporte origen = OrigenAporte.cuenta,
    String nota = '',
  }) async => _no();
  @override
  Future<void> borrarAporte(String id) async => _no();
}
