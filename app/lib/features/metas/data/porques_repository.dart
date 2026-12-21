import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/motivacion.dart';

/// "Mis porqués" en Supabase (`0092_porques.sql`). Nunca loguea el texto.
class PorquesRepository {
  PorquesRepository(this._db);
  final SupabaseClient _db;

  /// Todos, en orden de creación (la rotación del día depende de este orden).
  Future<List<Porque>> listar() async {
    final filas = await _db
        .from('porques')
        .select()
        .order('creado_en')
        .order('id');
    return filas.map(Porque.fromJson).toList();
  }

  Future<Porque> crear({
    required String texto,
    TipoPorque tipo = TipoPorque.porque,
    bool sobrePlata = false,
    String? metaId,
    String? finMetaId,
  }) async {
    final fila = await _db
        .from('porques')
        .insert(
          Porque.fila(
            texto: texto,
            tipo: tipo,
            sobrePlata: sobrePlata,
            metaId: metaId,
            finMetaId: finMetaId,
          ),
        )
        .select()
        .single();
    return Porque.fromJson(fila);
  }

  Future<void> actualizar(
    String id, {
    required String texto,
    required TipoPorque tipo,
    bool sobrePlata = false,
    String? metaId,
    String? finMetaId,
  }) async {
    await _db
        .from('porques')
        .update(
          Porque.fila(
            texto: texto,
            tipo: tipo,
            sobrePlata: sobrePlata,
            metaId: metaId,
            finMetaId: finMetaId,
          ),
        )
        .eq('id', id);
  }

  Future<void> borrar(String id) async {
    await _db.from('porques').delete().eq('id', id);
  }

  /// Para "Deshacer" tras borrar: lo vuelve a crear igual (con su fecha, para
  /// no cambiar la rotación).
  Future<void> restaurar(Porque p) async {
    await _db.from('porques').insert({
      'id': p.id,
      ...Porque.fila(
        texto: p.texto,
        tipo: p.tipo,
        sobrePlata: p.sobrePlata,
        metaId: p.metaId,
        finMetaId: p.finMetaId,
      ),
      if (p.creadoEn != null) 'creado_en': p.creadoEn!.toIso8601String(),
    });
  }
}
