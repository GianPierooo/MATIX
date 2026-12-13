import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/meta.dart';

/// Metas generales en Supabase (`0090_metas.sql`). Sin cerebro: solo existe
/// la versión Supabase.
class MetasGeneralesRepository {
  MetasGeneralesRepository(this._db);
  final SupabaseClient _db;

  /// Todas las metas que no están archivadas, con sus avances y pasos.
  Future<List<MetaCompleta>> listar() async {
    final filas = await _db
        .from('metas')
        .select('*, metas_avances(*), metas_pasos(*)')
        .neq('estado', 'archivada')
        .order('orden')
        .order('creado_en');
    return filas.map(completaDesdeFila).toList();
  }

  Future<MetaCompleta> obtener(String id) async {
    final fila = await _db
        .from('metas')
        .select('*, metas_avances(*), metas_pasos(*)')
        .eq('id', id)
        .single();
    return completaDesdeFila(fila);
  }

  /// Fila con relaciones embebidas → [MetaCompleta]. Pura (testeable).
  static MetaCompleta completaDesdeFila(Map<String, dynamic> j) {
    final avances =
        ((j['metas_avances'] as List?) ?? const [])
            .cast<Map<String, dynamic>>()
            .map(AvanceMeta.fromJson)
            .toList()
          ..sort((a, b) => a.fecha.compareTo(b.fecha));
    final pasos =
        ((j['metas_pasos'] as List?) ?? const [])
            .cast<Map<String, dynamic>>()
            .map(PasoMeta.fromJson)
            .toList()
          ..sort((a, b) => a.orden.compareTo(b.orden));
    return MetaCompleta(Meta.fromJson(j), avances, pasos);
  }

  Future<String> crear(Map<String, dynamic> fila) async {
    final r = await _db.from('metas').insert(fila).select('id').single();
    return r['id'] as String;
  }

  Future<void> actualizar(String id, Map<String, dynamic> cambios) =>
      _db.from('metas').update(cambios).eq('id', id);

  Future<void> cambiarEstado(String id, EstadoGuardado e) => actualizar(id, {
    'estado': e.name,
    'cumplida_en': e == EstadoGuardado.cumplida
        ? DateTime.now().toUtc().toIso8601String()
        : null,
  });

  /// Borra la meta y, en cascada, sus avances y pasos.
  Future<void> borrar(String id) => _db.from('metas').delete().eq('id', id);

  // ── avances ──────────────────────────────────────────────────────────
  Future<String> registrarAvance(
    String metaId, {
    required DateTime dia,
    double cantidad = 1,
    String? nota,
  }) async {
    final r = await _db
        .from('metas_avances')
        .insert({
          'meta_id': metaId,
          'fecha': diaIso(dia),
          'cantidad': cantidad,
          if (nota != null && nota.trim().isNotEmpty) 'nota': nota.trim(),
        })
        .select('id')
        .single();
    return r['id'] as String;
  }

  Future<void> borrarAvance(String id) =>
      _db.from('metas_avances').delete().eq('id', id);

  // ── pasos ────────────────────────────────────────────────────────────
  Future<void> agregarPaso(String metaId, String titulo, int orden) => _db
      .from('metas_pasos')
      .insert({'meta_id': metaId, 'titulo': titulo.trim(), 'orden': orden});

  Future<void> marcarPaso(String pasoId, {required bool hecho}) => _db
      .from('metas_pasos')
      .update({
        'hecho': hecho,
        'hecho_en': hecho ? DateTime.now().toUtc().toIso8601String() : null,
      })
      .eq('id', pasoId);

  Future<void> enlazarTarea(String pasoId, String? tareaId) =>
      _db.from('metas_pasos').update({'tarea_id': tareaId}).eq('id', pasoId);

  Future<void> borrarPaso(String pasoId) =>
      _db.from('metas_pasos').delete().eq('id', pasoId);
}
