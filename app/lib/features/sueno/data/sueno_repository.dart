import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/horario_sueno.dart';
import '../domain/registro_sueno.dart';

/// Datos de Sueño en Supabase (migración 0105).
class SuenoRepository {
  SuenoRepository(this._db);

  final SupabaseClient _db;

  Future<HorarioSueno> horario() async {
    final filas = await _db.from('sueno_horario').select();
    return HorarioSueno.desdeFilas(List<Map<String, dynamic>>.from(filas));
  }

  Future<void> guardarHorario(HorarioSueno h) async {
    await _db
        .from('sueno_horario')
        .upsert(h.aFilas(), onConflict: 'dia_semana');
  }

  /// Noches desde [desde] (día de Lima), la más nueva primero.
  Future<List<NocheSueno>> noches({required DateTime desde}) async {
    final filas = await _db
        .from('sueno_registros')
        .select()
        .gte('noche', fechaIso(desde))
        .order('noche', ascending: false);
    return [
      for (final f in List<Map<String, dynamic>>.from(filas))
        NocheSueno.desdeFila(f),
    ];
  }

  Future<NocheSueno?> noche(DateTime noche) async {
    final f = await _db
        .from('sueno_registros')
        .select()
        .eq('noche', fechaIso(noche))
        .maybeSingle();
    return f == null ? null : NocheSueno.desdeFila(f);
  }

  /// Crea o reemplaza la noche (única por fecha).
  Future<void> guardar(NocheSueno n) async {
    await _db.from('sueno_registros').upsert(n.aFila(), onConflict: 'noche');
  }

  Future<void> borrar(DateTime noche) async {
    await _db.from('sueno_registros').delete().eq('noche', fechaIso(noche));
  }
}
