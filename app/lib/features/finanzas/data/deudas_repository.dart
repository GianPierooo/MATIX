import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/deudas.dart';
import '../domain/planificacion.dart' show fechaIso;

/// Deudas y sus abonos (`fin_deudas`, `fin_deuda_abonos`, migración 0069).
/// Solo Supabase. El cierre de la deuda lo pone Postgres (trigger).
abstract class DeudasRepository {
  Future<List<Deuda>> listar();
  Future<Deuda> crear({
    required String persona,
    required DireccionDeuda direccion,
    required double monto,
    required DateTime fecha,
    DateTime? vence,
    String nota = '',
    String? cuentaId,
  });
  Future<void> actualizar(String id, Map<String, dynamic> cambios);
  Future<void> borrar(String id);
  Future<void> abonar(
    String deudaId, {
    required double monto,
    required DateTime fecha,
    String? cuentaId,
    String nota = '',
  });
  Future<void> borrarAbono(String id);
}

/// Fila de `fin_deudas` (pura, probada).
Map<String, dynamic> filaDeuda({
  required String persona,
  required DireccionDeuda direccion,
  required double monto,
  required DateTime fecha,
  DateTime? vence,
  String nota = '',
  String? cuentaId,
}) => {
  'persona': persona.trim(),
  'direccion': direccion.api,
  'monto': double.parse(monto.toStringAsFixed(2)),
  'fecha': fechaIso(fecha),
  'vence': vence == null ? null : fechaIso(vence),
  'nota': nota.trim(),
  'cuenta_id': cuentaId,
};

class DeudasRepositorySupabase implements DeudasRepository {
  DeudasRepositorySupabase(this._cliente);
  final SupabaseClient Function() _cliente;
  SupabaseClient get _db => _cliente();

  @override
  Future<List<Deuda>> listar() async {
    final filas = await _db
        .from('fin_deudas')
        .select('*, fin_deuda_abonos(*)')
        .order('cerrada')
        .order('fecha', ascending: false);
    return filas.map(Deuda.fromJson).toList(growable: false);
  }

  @override
  Future<Deuda> crear({
    required String persona,
    required DireccionDeuda direccion,
    required double monto,
    required DateTime fecha,
    DateTime? vence,
    String nota = '',
    String? cuentaId,
  }) async {
    final r = await _db
        .from('fin_deudas')
        .insert(filaDeuda(
          persona: persona,
          direccion: direccion,
          monto: monto,
          fecha: fecha,
          vence: vence,
          nota: nota,
          cuentaId: cuentaId,
        ))
        .select('*, fin_deuda_abonos(*)')
        .single();
    return Deuda.fromJson(r);
  }

  @override
  Future<void> actualizar(String id, Map<String, dynamic> cambios) async {
    await _db.from('fin_deudas').update(cambios).eq('id', id);
  }

  @override
  Future<void> borrar(String id) async {
    await _db.from('fin_deudas').delete().eq('id', id);
  }

  @override
  Future<void> abonar(
    String deudaId, {
    required double monto,
    required DateTime fecha,
    String? cuentaId,
    String nota = '',
  }) async {
    await _db.from('fin_deuda_abonos').insert({
      'deuda_id': deudaId,
      'monto': double.parse(monto.toStringAsFixed(2)),
      'fecha': fechaIso(fecha),
      'cuenta_id': cuentaId,
      'nota': nota.trim(),
    });
  }

  @override
  Future<void> borrarAbono(String id) async {
    await _db.from('fin_deuda_abonos').delete().eq('id', id);
  }
}

class DeudasRepositoryVacio implements DeudasRepository {
  const DeudasRepositoryVacio();
  Never _no() => throw UnsupportedError('Deudas solo con Supabase.');
  @override
  Future<List<Deuda>> listar() async => const [];
  @override
  Future<Deuda> crear({
    required String persona,
    required DireccionDeuda direccion,
    required double monto,
    required DateTime fecha,
    DateTime? vence,
    String nota = '',
    String? cuentaId,
  }) async => _no();
  @override
  Future<void> actualizar(String id, Map<String, dynamic> c) async => _no();
  @override
  Future<void> borrar(String id) async => _no();
  @override
  Future<void> abonar(
    String deudaId, {
    required double monto,
    required DateTime fecha,
    String? cuentaId,
    String nota = '',
  }) async => _no();
  @override
  Future<void> borrarAbono(String id) async => _no();
}
