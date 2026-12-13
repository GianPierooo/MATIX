import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/tarea.dart';
import 'avisos_tareas.dart';

/// Archivo de tareas (migración `0065_tareas_archivo.sql`). Archivar NO
/// borra: marca `archivada_en` y la tarea deja de listarse en Inicio, Tareas
/// y el chat. Todo se puede deshacer con [desarchivar].
///
/// Va aparte de `TareasRepository` para no obligar a cada fake de tests a
/// implementar el archivo; solo existe la versión Supabase (el cerebro ya
/// no está).
class ArchivoTareasRepository {
  ArchivoTareasRepository(
    this._db, {
    AvisosTareas avisos = const AvisosTareasNulos(),
  }) : _avisos = avisos;
  final SupabaseClient _db;
  final AvisosTareas _avisos;

  /// Archiva las pendientes indicadas. Devuelve cuántas archivó (ignora
  /// completadas, en papelera o ya archivadas).
  Future<int> archivar(List<String> ids) async {
    if (ids.isEmpty) return 0;
    final r = await _db.rpc('archivar_tareas', params: {'p_ids': ids});
    for (final id in ids) {
      await _seguro(() => _avisos.alQuitar(id));
    }
    return (r as num?)?.toInt() ?? 0;
  }

  /// Saca del archivo las tareas indicadas (el deshacer).
  Future<int> desarchivar(List<String> ids) async {
    if (ids.isEmpty) return 0;
    final r = await _db.rpc('desarchivar_tareas', params: {'p_ids': ids});
    await _seguro(() async {
      final filas = await _db.from('tareas').select().inFilter('id', ids);
      for (final t in filas.map(Tarea.fromJson)) {
        if (!t.completada) await _avisos.alGuardar(t);
      }
    });
    return (r as num?)?.toInt() ?? 0;
  }

  /// Un hook de avisos nunca rompe el archivo.
  Future<void> _seguro(Future<void> Function() op) async {
    try {
      await op();
    } catch (_) {}
  }

  /// Las archivadas, la más reciente primero.
  Future<List<Tarea>> listar() async {
    final filas = await _db
        .from('tareas')
        .select()
        .isFilter('eliminado_en', null)
        .not('archivada_en', 'is', null)
        .order('archivada_en', ascending: false);
    return filas.map(Tarea.fromJson).toList(growable: false);
  }
}
