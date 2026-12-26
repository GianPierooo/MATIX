// ignore_for_file: use_null_aware_elements

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/notif_id.dart';
import '../../../core/notificaciones_service.dart';
import '../../universidad/data/supabase_errores.dart';
import '../domain/evaluacion.dart';

/// Evaluaciones (entregas, exámenes, calificaciones), en Supabase. Al guardar
/// se reprograma el recordatorio local.
abstract class EvaluacionesRepository {
  EvaluacionesRepository(this._notif);
  final NotificacionesService _notif;

  Future<List<Evaluacion>> listar();
  Future<Map<String, dynamic>> _insertar(Map<String, dynamic> fila);
  Future<Map<String, dynamic>> _patch(String id, Map<String, dynamic> cambios);
  Future<void> _borrar(String id);

  /// Fila de una evaluación nueva. Pura (testeable).
  static Map<String, dynamic> filaEvaluacion({
    required String cursoId,
    required String titulo,
    required TipoEvaluacion tipo,
    required DateTime fecha,
    String? descripcion,
    double? peso,
    double? notaMaxima,
    DateTime? recordarEn,
  }) => {
    'curso_id': cursoId,
    'titulo': titulo,
    'tipo': tipo.toJson(),
    'fecha': fecha.toUtc().toIso8601String(),
    if (descripcion != null && descripcion.isNotEmpty)
      'descripcion': descripcion,
    if (peso != null) 'peso': peso,
    if (notaMaxima != null) 'nota_maxima': notaMaxima,
    if (recordarEn != null) 'recordar_en': recordarEn.toUtc().toIso8601String(),
  };

  Future<Evaluacion> crear({
    required String cursoId,
    required String titulo,
    required TipoEvaluacion tipo,
    required DateTime fecha,
    String? descripcion,
    double? peso,
    double? notaMaxima,
    DateTime? recordarEn,
  }) async {
    final j = await _insertar(
      filaEvaluacion(
        cursoId: cursoId,
        titulo: titulo,
        tipo: tipo,
        fecha: fecha,
        descripcion: descripcion,
        peso: peso,
        notaMaxima: notaMaxima,
        recordarEn: recordarEn,
      ),
    );
    final ev = Evaluacion.fromJson(j);
    await _reprogramarRecordatorio(ev);
    return ev;
  }

  Future<Evaluacion> actualizar(String id, Map<String, dynamic> cambios) async {
    final j = await _patch(id, cambios);
    final ev = Evaluacion.fromJson(j);
    await _reprogramarRecordatorio(ev);
    return ev;
  }

  Future<void> borrar(String id) async {
    await _borrar(id);
    await _notifSeguro(() => _notif.cancelar(notifIdDe(id)));
  }

  /// Las notificaciones son efecto secundario: si el plugin falla, la
  /// evaluación se guarda igual.
  Future<void> _reprogramarRecordatorio(Evaluacion ev) async {
    await _notifSeguro(() async {
      final nid = notifIdDe(ev.id);
      await _notif.cancelar(nid);
      final r = ev.recordarEn;
      if (r == null) return;
      if (ev.tieneNota) return; // ya pasó y se calificó
      await _notif.pedirPermisos();
      await _notif.programar(
        id: nid,
        titulo: ev.titulo,
        cuerpo: '${ev.tipo.label} próxima',
        cuando: r.toLocal(),
      );
    });
  }

  Future<void> _notifSeguro(Future<void> Function() op) async {
    try {
      await op();
    } catch (e) {
      debugPrint('Notif (evaluaciones): efecto ignorado por error: $e');
    }
  }
}

/// Implementación nueva: tabla `evaluaciones` de Supabase.
class EvaluacionesRepositorySupabase extends EvaluacionesRepository {
  EvaluacionesRepositorySupabase(this._db, NotificacionesService notif)
    : super(notif);
  final SupabaseClient _db;

  @override
  Future<List<Evaluacion>> listar() => conErroresLegibles(() async {
    final filas = await _db
        .from('evaluaciones')
        .select()
        .order('fecha', ascending: true);
    return filas.map(Evaluacion.fromJson).toList(growable: false);
  });

  @override
  Future<Map<String, dynamic>> _insertar(Map<String, dynamic> fila) =>
      conErroresLegibles(
        () => _db.from('evaluaciones').insert(fila).select().single(),
      );

  @override
  Future<Map<String, dynamic>> _patch(
    String id,
    Map<String, dynamic> cambios,
  ) => conErroresLegibles(
    () =>
        _db.from('evaluaciones').update(cambios).eq('id', id).select().single(),
  );

  @override
  Future<void> _borrar(String id) => conErroresLegibles(
    () async => _db.from('evaluaciones').delete().eq('id', id),
  );
}
