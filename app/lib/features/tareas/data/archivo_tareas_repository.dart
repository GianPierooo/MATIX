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
    Future<void> Function(String id)? alArchivar,
    Future<void> Function(Tarea t)? alDesarchivar,
  }) : _avisos = avisos,
       _alArchivar = alArchivar,
       _alDesarchivar = alDesarchivar;
  final SupabaseClient _db;
  final AvisosTareas _avisos;

  /// Alarmas locales (ver `TareasRepositorySupabase.alArchivar`). Si vienen,
  /// ya incluyen los hooks de [_avisos].
  final Future<void> Function(String id)? _alArchivar;
  final Future<void> Function(Tarea t)? _alDesarchivar;

  /// Archiva las pendientes indicadas. Devuelve cuántas archivó (ignora
  /// completadas, en papelera o ya archivadas).
  Future<int> archivar(List<String> ids) async {
    if (ids.isEmpty) return 0;
    final r = await _db.rpc('archivar_tareas', params: {'p_ids': ids});
    for (final id in ids) {
      final f = _alArchivar;
      await _seguro(() => f != null ? f(id) : _avisos.alQuitar(id));
    }
    return (r as num?)?.toInt() ?? 0;
  }

  /// Saca del archivo las tareas indicadas (el deshacer).
  Future<int> desarchivar(List<String> ids) async {
    if (ids.isEmpty) return 0;
    final r = await _db.rpc('desarchivar_tareas', params: {'p_ids': ids});
    await _seguro(() async {
      final filas = await _db.from('tareas').select().inFilter('id', ids);
      final f = _alDesarchivar;
      for (final t in filas.map(Tarea.fromJson)) {
        if (f != null) {
          await f(t);
        } else if (!t.completada) {
          await _avisos.alGuardar(t);
        }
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
