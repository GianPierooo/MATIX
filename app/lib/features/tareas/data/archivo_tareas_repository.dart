import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/tarea.dart';

/// Archivo de tareas (migración `0065_tareas_archivo.sql`). Archivar NO
/// borra: marca `archivada_en` y la tarea deja de listarse en Inicio, Tareas
/// y el chat. Todo se puede deshacer con [desarchivar].
///
/// Va aparte de `TareasRepository` para no obligar a cada fake de tests a
/// implementar el archivo; solo existe la versión Supabase (el cerebro ya
/// no está).
class ArchivoTareasRepository {
  ArchivoTareasRepository(this._db);
  final SupabaseClient _db;

  /// Archiva las pendientes indicadas. Devuelve cuántas archivó (ignora
  /// completadas, en papelera o ya archivadas).
  Future<int> archivar(List<String> ids) async {
    if (ids.isEmpty) return 0;
    final r = await _db.rpc('archivar_tareas', params: {'p_ids': ids});
    return (r as num?)?.toInt() ?? 0;
  }

  /// Saca del archivo las tareas indicadas (el deshacer).
  Future<int> desarchivar(List<String> ids) async {
    if (ids.isEmpty) return 0;
    final r = await _db.rpc('desarchivar_tareas', params: {'p_ids': ids});
    return (r as num?)?.toInt() ?? 0;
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
