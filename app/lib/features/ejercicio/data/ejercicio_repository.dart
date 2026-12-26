import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/comandos/fechas_es.dart' show ahoraLima;

import '../domain/plan_semanal.dart';
import '../domain/rutina.dart';
import '../domain/sesion.dart';
import '../domain/temporizador.dart';

/// Ajustes de Entreno (fila única de `ejercicio_config`).
class ConfigEjercicio {
  const ConfigEjercicio({
    this.bloque,
    this.nivelTexto,
    this.objetivo,
    this.rounds = const ConfigRounds(),
    this.semanaSuave,
    this.planDesde,
    this.boxActivo = false,
  });
  final int? bloque;
  final String? nivelTexto;
  final String? objetivo;
  final ConfigRounds rounds;

  /// Lunes de la semana suave (descarga) elegida; null = normal (0101).
  final DateTime? semanaSuave;

  /// Día (Lima) en que se activó el plan: antes de eso nada "faltó" y la
  /// primera semana se mide en proporción (0102).
  final DateTime? planDesde;

  /// Interruptor "Entreno box" (0103). Apagado: box no aparece en Entreno,
  /// el plan, los avisos ni los textos; el historial sí lo muestra.
  final bool boxActivo;

  factory ConfigEjercicio.fromJson(Map<String, dynamic> j) => ConfigEjercicio(
    bloque: (j['bloque'] as num?)?.toInt(),
    nivelTexto: j['nivel_texto'] as String?,
    objetivo: j['objetivo'] as String?,
    rounds: ConfigRounds.fromJson(
      j['box'] is Map ? Map<String, dynamic>.from(j['box'] as Map) : null,
    ),
    semanaSuave: j['semana_suave'] == null
        ? null
        : diaDe(DateTime.parse('${j['semana_suave']}T00:00:00Z')),
    planDesde: j['plan_desde'] == null
        ? null
        : diaDe(DateTime.parse('${j['plan_desde']}T00:00:00Z')),
    boxActivo: j['box_activo'] as bool? ?? false,
  );
}

/// Datos de Entreno (migración 0100). Solo Supabase; la lógica es pura en
/// `domain/`.
abstract class EjercicioRepository {
  Future<List<Rutina>> rutinas();
  Future<Rutina> guardarRutina(Rutina r);
  Future<void> archivarRutina(String id);

  Future<PlanSemanal> plan();
  Future<void> guardarPlan(List<DiaPlan> dias);

  /// Sesiones (con sus series) con día de Lima en `[desde, hasta]`.
  Future<List<Sesion>> sesionesEntre(DateTime desde, DateTime hasta);
  Future<Sesion> guardarSesion(Sesion s);
  Future<void> borrarSesion(String id);

  Future<Map<String, int>> niveles();
  Future<void> ponerNivel(String progresion, int nivel);

  Future<ConfigEjercicio> config();
  Future<void> guardarRounds(ConfigRounds c);

  /// Activa la semana suave desde ese lunes (null: la quita).
  Future<void> ponerSemanaSuave(DateTime? lunes);

  /// Enciende o apaga "Entreno box".
  Future<void> ponerBoxActivo(bool activo);

  /// Suma un avance a la meta de METAS con esa clave (p. ej. 'box'), si
  /// existe. No falla si no está.
  Future<void> avanceMeta(String clave, DateTime diaLima, {String? nota});
}

String isoDia(DateTime d) {
  final x = diaDe(d);
  return '${x.year.toString().padLeft(4, '0')}-'
      '${x.month.toString().padLeft(2, '0')}-'
      '${x.day.toString().padLeft(2, '0')}';
}

class EjercicioRepositorySupabase implements EjercicioRepository {
  EjercicioRepositorySupabase(this._cliente);
  final SupabaseClient Function() _cliente;
  SupabaseClient get _db => _cliente();

  @override
  Future<List<Rutina>> rutinas() async {
    final filas = await _db
        .from('ejercicio_rutinas')
        .select()
        .eq('archivada', false)
        .order('orden')
        .order('creado_en');
    return filas.map(Rutina.fromJson).toList(growable: false);
  }

  @override
  Future<Rutina> guardarRutina(Rutina r) async {
    final fila = r.toFila();
    final res = r.id == null
        ? await _db.from('ejercicio_rutinas').insert(fila).select().single()
        : await _db
              .from('ejercicio_rutinas')
              .update(fila)
              .eq('id', r.id!)
              .select()
              .single();
    return Rutina.fromJson(res);
  }

  @override
  Future<void> archivarRutina(String id) async {
    // Se archiva (no se borra): el historial sigue apuntando a ella.
    await _db
        .from('ejercicio_rutinas')
        .update({'archivada': true})
        .eq('id', id);
    await _db
        .from('ejercicio_plan')
        .update({'rutina_id': null})
        .eq('rutina_id', id);
  }

  @override
  Future<PlanSemanal> plan() async {
    final filas = await _db.from('ejercicio_plan').select().order('dia');
    return PlanSemanal(filas.map(DiaPlan.fromJson).toList(growable: false));
  }

  @override
  Future<void> guardarPlan(List<DiaPlan> dias) async {
    if (dias.isEmpty) return;
    // Si el plan se activa ahora (antes no había días), cuenta desde hoy.
    final antes = await plan();
    final activa = antes.vacioDeEntrenos && dias.any((d) => d.activo);
    await _db.from('ejercicio_plan').upsert([
      for (final d in dias)
        {
          ...d.toFila(),
          'actualizado_en': DateTime.now().toUtc().toIso8601String(),
        },
    ], onConflict: 'dia');
    if (activa) {
      await _db.from('ejercicio_config').upsert({
        'id': 1,
        'plan_desde': isoDia(diaDe(ahoraLima())),
      }, onConflict: 'id');
    }
  }

  @override
  Future<List<Sesion>> sesionesEntre(DateTime desde, DateTime hasta) async {
    final filas = await _db
        .from('ejercicio_sesiones')
        .select('*, ejercicio_series(*)')
        .gte('dia', isoDia(desde))
        .lte('dia', isoDia(hasta))
        .order('dia', ascending: false)
        .order('creado_en', ascending: false);
    return filas.map(Sesion.fromJson).toList(growable: false);
  }

  @override
  Future<Sesion> guardarSesion(Sesion s) async {
    final fila = await _db
        .from('ejercicio_sesiones')
        .insert(s.toFila())
        .select()
        .single();
    final id = fila['id'] as String;
    if (s.series.isNotEmpty) {
      try {
        await _db.from('ejercicio_series').insert([
          for (final x in s.series) x.toFila(id),
        ]);
      } catch (_) {
        // Sin series a medias: si fallan, la sesión tampoco queda.
        await _db.from('ejercicio_sesiones').delete().eq('id', id);
        rethrow;
      }
    }
    return Sesion.fromJson({
      ...fila,
      'ejercicio_series': [for (final x in s.series) x.toFila(id)],
    });
  }

  @override
  Future<void> borrarSesion(String id) async {
    await _db.from('ejercicio_sesiones').delete().eq('id', id);
  }

  @override
  Future<Map<String, int>> niveles() async {
    final filas = await _db.from('ejercicio_progresiones').select();
    return {
      for (final f in filas)
        f['progresion'] as String: (f['nivel'] as num).toInt(),
    };
  }

  @override
  Future<void> ponerNivel(String progresion, int nivel) async {
    await _db.from('ejercicio_progresiones').upsert({
      'progresion': progresion,
      'nivel': nivel,
      'actualizado_en': DateTime.now().toUtc().toIso8601String(),
    }, onConflict: 'progresion');
  }

  @override
  Future<ConfigEjercicio> config() async {
    final f = await _db
        .from('ejercicio_config')
        .select()
        .eq('id', 1)
        .maybeSingle();
    return f == null ? const ConfigEjercicio() : ConfigEjercicio.fromJson(f);
  }

  @override
  Future<void> guardarRounds(ConfigRounds c) async {
    await _db.from('ejercicio_config').upsert({
      'id': 1,
      'box': c.toJson(),
      'actualizado_en': DateTime.now().toUtc().toIso8601String(),
    }, onConflict: 'id');
  }

  @override
  Future<void> ponerSemanaSuave(DateTime? lunes) async {
    await _db.from('ejercicio_config').upsert({
      'id': 1,
      'semana_suave': lunes == null ? null : isoDia(lunes),
      'actualizado_en': DateTime.now().toUtc().toIso8601String(),
    }, onConflict: 'id');
  }

  @override
  Future<void> ponerBoxActivo(bool activo) async {
    await _db.from('ejercicio_config').upsert({
      'id': 1,
      'box_activo': activo,
      'actualizado_en': DateTime.now().toUtc().toIso8601String(),
    }, onConflict: 'id');
  }

  @override
  Future<void> avanceMeta(
    String clave,
    DateTime diaLima, {
    String? nota,
  }) async {
    try {
      final m = await _db
          .from('metas')
          .select('id, estado')
          .eq('clave', clave)
          .maybeSingle();
      if (m == null || m['estado'] != 'activa') return;
      await _db.from('metas_avances').insert({
        'meta_id': m['id'],
        'fecha': isoDia(diaLima),
        'cantidad': 1,
        'nota': nota,
      });
    } catch (_) {
      // La meta es un extra: si no está o falla, la sesión ya quedó.
    }
  }
}
