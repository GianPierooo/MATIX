// Mantenemos `if (x != null) 'k': x` por claridad — la sintaxis
// null-aware `?'k': x` (Dart 3.7+) hace lo mismo pero menos legible
// en este patrón de "construcción de payload sin nulls".
// ignore_for_file: use_null_aware_elements

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../api/matix_client.dart';
import '../../../core/notif_id.dart';
import '../../../core/notificaciones/plan_avisos.dart'
    show TareaAviso, idPospuesto, solicitudRecordatorioTarea;
import '../../../core/notificaciones_service.dart';
import '../../nudges/domain/nudges.dart' show kMaxNudges;
import '../domain/tarea.dart';
import 'avisos_tareas.dart';

/// Acceso a las tareas y subtareas del hub (Plan_Sin_Servidor, Fase 1.2).
///
/// Dos implementaciones detrás del flag `MatixConfig.usaSupabase('tareas')`:
/// [TareasRepositorySupabase] (por defecto: directo a Supabase, sin cerebro)
/// y [TareasRepositoryCerebro] (la de siempre, por la API del cerebro). La UI
/// solo conoce esta interfaz.
///
/// Las invariantes (repetición al completar, sync del árbol del proyecto y
/// del set del día, papelera) viven en Postgres (`0053_tareas_rpc.sql`), no
/// aquí: valen igual para cualquier cliente.
abstract class TareasRepository {
  Future<List<Tarea>> listar();

  /// Tareas en la papelera (`eliminado_en` no nulo).
  Future<List<Tarea>> listarPapelera();

  Future<Tarea> obtener(String id);

  Future<Tarea> crear({
    required String titulo,
    String? nota,
    DateTime? venceEn,
    Prioridad prioridad = Prioridad.media,
    String? categoriaId,
    String? cursoId,
    String? proyectoId,
    Repeticion? repeticion,
    int? repeticionDia,
    DateTime? recordarEn,
  });

  /// Cambia los campos de [cambios] (JSON de la tabla). Si incluye
  /// `completada`, la base aplica la repetición y el sync.
  Future<Tarea> actualizar(String id, Map<String, dynamic> cambios);

  Future<Tarea> marcarCompletada(String id, {required bool completada});

  /// Borrado SUAVE: manda la tarea a la papelera.
  Future<void> borrar(String id);

  /// Saca una tarea de la papelera.
  Future<Tarea> restaurar(String id);

  /// Destruye la tarea (solo si está en la papelera). Solo al vaciarla.
  Future<void> borrarPermanente(String id);

  Future<List<Subtarea>> listarSubtareasDe(String tareaId);

  Future<Subtarea> crearSubtarea({
    required String tareaId,
    required String titulo,
    int orden = 0,
  });

  Future<Subtarea> actualizarSubtarea(String id, Map<String, dynamic> cambios);

  Future<void> borrarSubtarea(String id);
}

/// Fila para insertar una tarea nueva (sin nulos). La comparten el cerebro
/// (cuerpo del POST) y Supabase (insert).
Map<String, dynamic> filaNuevaTarea({
  required String titulo,
  String? nota,
  DateTime? venceEn,
  Prioridad prioridad = Prioridad.media,
  String? categoriaId,
  String? cursoId,
  String? proyectoId,
  Repeticion? repeticion,
  int? repeticionDia,
  DateTime? recordarEn,
}) => <String, dynamic>{
  'titulo': titulo,
  'prioridad': prioridad.toJson(),
  if (nota != null && nota.isNotEmpty) 'nota': nota,
  if (venceEn != null) 'vence_en': venceEn.toUtc().toIso8601String(),
  if (categoriaId != null) 'categoria_id': categoriaId,
  if (cursoId != null) 'curso_id': cursoId,
  if (proyectoId != null) 'proyecto_id': proyectoId,
  if (repeticion != null) 'repeticion': repeticion.toJson(),
  // El día del mes en Lima, para que un mes corto no se lo quite (0123).
  if (repeticion == Repeticion.mensual && venceEn != null)
    'repeticion_dia':
        repeticionDia ??
        venceEn.toUtc().subtract(const Duration(hours: 5)).day,
  if (recordarEn != null) 'recordar_en': recordarEn.toUtc().toIso8601String(),
};

/// Recordatorio LOCAL de cada tarea (sin servidor): al crear, editar o
/// restaurar se programa en el teléfono; al completar o borrar se cancela
/// (con su pospuesto). El sincronizador de avisos rehace todo al abrir la
/// app; esto es para que el cambio valga al instante. Común a las dos
/// implementaciones.
mixin _LimpiezaNotif {
  NotificacionesService get _notif;

  Future<void> _reprogramarRecordatorio(Tarea t) async {
    await _notifSeguro(() async {
      final s = t.eliminadoEn == null
          ? solicitudRecordatorioTarea(
              TareaAviso(
                id: t.id,
                titulo: t.titulo,
                venceEn: t.venceEn,
                recordarEn: t.recordarEn,
                completada: t.completada,
              ),
              DateTime.now(),
            )
          : null;
      if (s == null) {
        await _notif.cancelar(notifIdDe(t.id));
        return;
      }
      await _notif.registrar(s);
    });
  }

  /// Corre un efecto de notificaciones sin dejar que su error escale: el
  /// flujo que llamó (crear/editar/aplicar plan) debe completarse igual.
  Future<void> _notifSeguro(Future<void> Function() op) async {
    try {
      await op();
    } catch (e) {
      debugPrint('Notif (tareas): efecto ignorado por error: $e');
    }
  }

  /// Los nudges de urgencia también llegan por push; aquí solo se cancelan
  /// los locales viejos al crear/editar/restaurar.
  Future<void> _reprogramarNudges(Tarea t) async {
    await _notifSeguro(() => _cancelarNudges(t.id));
  }

  Future<void> _cancelarNudges(String tareaId) async {
    for (var i = 0; i < kMaxNudges; i++) {
      await _notif.cancelar(notifIdDeNudge(tareaId, i));
    }
  }

  Future<void> _olvidarAlarmas(String id) => _notifSeguro(() async {
    await _notif.cancelar(notifIdDe(id));
    await _notif.cancelar(idPospuesto(notifIdDe(id)));
    await _cancelarNudges(id);
  });
}

/// Wrapper sobre `MatixClient` para las rutas `/api/v1/tareas` y
/// `/api/v1/subtareas`. Convierte JSON ↔ entities.
///
/// Además, mantiene sincronizadas las notificaciones locales con el
/// campo `recordar_en` de cada tarea: programa al crear, cancela al
/// borrar/completar, reprograma al editar. El `id` de notificación
/// se deriva del uuid de la tarea (ver `notif_id.dart`), así es
/// estable entre runs sin necesidad de persistir nada.
class TareasRepositoryCerebro with _LimpiezaNotif implements TareasRepository {
  TareasRepositoryCerebro(this._client, this._notif);
  final MatixClient _client;
  @override
  final NotificacionesService _notif;

  // ─── Tareas ───────────────────────────────────────────────────────────

  @override
  Future<List<Tarea>> listar() async {
    final raw = await _client.getList('/api/v1/tareas');
    return raw
        .cast<Map<String, dynamic>>()
        .map(Tarea.fromJson)
        .toList(growable: false);
  }

  /// Lista las tareas eliminadas (papelera). El cerebro filtra del
  /// lado servidor con `?papelera=true`, así no traemos toda la
  /// tabla al cliente.
  @override
  Future<List<Tarea>> listarPapelera() async {
    final raw = await _client.getList('/api/v1/tareas?papelera=true');
    return raw
        .cast<Map<String, dynamic>>()
        .map(Tarea.fromJson)
        .toList(growable: false);
  }

  @override
  Future<Tarea> obtener(String id) async {
    final j = await _client.getOne('/api/v1/tareas/$id');
    return Tarea.fromJson(j);
  }

  @override
  Future<Tarea> crear({
    required String titulo,
    String? nota,
    DateTime? venceEn,
    Prioridad prioridad = Prioridad.media,
    String? categoriaId,
    String? cursoId,
    String? proyectoId,
    Repeticion? repeticion,
    int? repeticionDia,
    DateTime? recordarEn,
  }) async {
    final body = filaNuevaTarea(
      titulo: titulo,
      nota: nota,
      venceEn: venceEn,
      prioridad: prioridad,
      categoriaId: categoriaId,
      cursoId: cursoId,
      proyectoId: proyectoId,
      repeticion: repeticion,
      repeticionDia: repeticionDia,
      recordarEn: recordarEn,
    );
    final j = await _client.post('/api/v1/tareas', body);
    final t = Tarea.fromJson(j);
    await _reprogramarRecordatorio(t);
    await _reprogramarNudges(t);
    return t;
  }

  @override
  Future<Tarea> actualizar(String id, Map<String, dynamic> cambios) async {
    final j = await _client.patch('/api/v1/tareas/$id', cambios);
    final t = Tarea.fromJson(j);
    await _reprogramarRecordatorio(t);
    await _reprogramarNudges(t);
    return t;
  }

  @override
  Future<Tarea> marcarCompletada(String id, {required bool completada}) async {
    return actualizar(id, {
      'completada': completada,
      'completada_en': completada
          ? DateTime.now().toUtc().toIso8601String()
          : null,
    });
  }

  @override
  Future<void> borrar(String id) async {
    // DELETE en el cerebro es SOFT desde Capa 2 Paso 5: la fila se
    // marca con `eliminado_en` pero no se destruye. La notificación
    // local sí la cancelamos — una tarea en papelera no debería
    // dispararla.
    await _client.delete('/api/v1/tareas/$id');
    await _olvidarAlarmas(id);
  }

  /// Saca una tarea de la papelera. Devuelve la tarea restaurada
  /// para que el caller reprograme su recordatorio si tenía uno.
  @override
  Future<Tarea> restaurar(String id) async {
    final j = await _client.post('/api/v1/tareas/$id/restaurar', const {});
    final t = Tarea.fromJson(j);
    await _reprogramarRecordatorio(t);
    await _reprogramarNudges(t);
    return t;
  }

  /// Destruye la tarea permanentemente. Solo se llama al "vaciar
  /// papelera" en la UI — nunca como deshacer un borrado.
  @override
  Future<void> borrarPermanente(String id) async {
    await _client.delete('/api/v1/tareas/$id/permanente');
    // notif ya cancelada en `borrar`, pero por si acaso:
    await _olvidarAlarmas(id);
  }

  // ─── Subtareas ───────────────────────────────────────────────────────

  /// Subtareas de una tarea concreta. El filtro se aplica en el
  /// cerebro vía query param — el cliente NO baja toda la tabla.
  @override
  Future<List<Subtarea>> listarSubtareasDe(String tareaId) async {
    final raw = await _client.getList('/api/v1/subtareas?tarea_id=$tareaId');
    return raw
        .cast<Map<String, dynamic>>()
        .map(Subtarea.fromJson)
        .toList(growable: false);
  }

  @override
  Future<Subtarea> crearSubtarea({
    required String tareaId,
    required String titulo,
    int orden = 0,
  }) async {
    final j = await _client.post('/api/v1/subtareas', {
      'tarea_id': tareaId,
      'titulo': titulo,
      'orden': orden,
    });
    return Subtarea.fromJson(j);
  }

  @override
  Future<Subtarea> actualizarSubtarea(
    String id,
    Map<String, dynamic> cambios,
  ) async {
    final j = await _client.patch('/api/v1/subtareas/$id', cambios);
    return Subtarea.fromJson(j);
  }

  @override
  Future<void> borrarSubtarea(String id) async {
    await _client.delete('/api/v1/subtareas/$id');
  }
}

/// Tareas directo a Supabase (sin cerebro). Las operaciones con efectos
/// (completar, reabrir, papelera) van por las RPC atómicas de
/// `0053_tareas_rpc.sql`; el resto es CRUD plano sobre `tareas`/`subtareas`.
class TareasRepositorySupabase with _LimpiezaNotif implements TareasRepository {
  TareasRepositorySupabase(
    this._db,
    this._notif, {
    AvisosTareas avisos = const AvisosTareasNulos(),
  }) : _avisos = avisos;
  final SupabaseClient _db;

  /// Hooks para NOTIFICACIONES (ver `avisos_tareas.dart`).
  final AvisosTareas _avisos;
  Future<void> _guardada(Tarea t) => _notifSeguro(() => _avisos.alGuardar(t));
  Future<void> _quitada(String id) => _notifSeguro(() => _avisos.alQuitar(id));
  @override
  final NotificacionesService _notif;

  /// Para el archivo: archivar apaga las alarmas locales de la tarea (si
  /// no, el recordatorio de algo archivado seguía sonando) y desarchivar
  /// las vuelve a programar. Nunca lanzan.
  Future<void> alArchivar(String id) async {
    await _olvidarAlarmas(id);
    await _quitada(id);
  }

  Future<void> alDesarchivar(Tarea t) async {
    if (t.completada) return;
    await _reprogramarRecordatorio(t);
    await _guardada(t);
  }

  static const _tabla = 'tareas';
  static const _tablaSub = 'subtareas';

  @override
  Future<List<Tarea>> listar() async {
    final filas = await _db
        .from(_tabla)
        .select()
        .isFilter('eliminado_en', null)
        // Las archivadas (0065) no se listan: viven en el archivo.
        .isFilter('archivada_en', null)
        .order('creada_en', ascending: false);
    return filas.map(Tarea.fromJson).toList(growable: false);
  }

  @override
  Future<List<Tarea>> listarPapelera() async {
    final filas = await _db
        .from(_tabla)
        .select()
        .not('eliminado_en', 'is', null)
        .order('creada_en', ascending: false);
    return filas.map(Tarea.fromJson).toList(growable: false);
  }

  @override
  Future<Tarea> obtener(String id) async {
    final fila = await _db.from(_tabla).select().eq('id', id).single();
    return Tarea.fromJson(fila);
  }

  @override
  Future<Tarea> crear({
    required String titulo,
    String? nota,
    DateTime? venceEn,
    Prioridad prioridad = Prioridad.media,
    String? categoriaId,
    String? cursoId,
    String? proyectoId,
    Repeticion? repeticion,
    int? repeticionDia,
    DateTime? recordarEn,
  }) async {
    final fila = await _db
        .from(_tabla)
        .insert(
          filaNuevaTarea(
            titulo: titulo,
            nota: nota,
            venceEn: venceEn,
            prioridad: prioridad,
            categoriaId: categoriaId,
            cursoId: cursoId,
            proyectoId: proyectoId,
            repeticion: repeticion,
            repeticionDia: repeticionDia,
            recordarEn: recordarEn,
          ),
        )
        .select()
        .single();
    final t = Tarea.fromJson(fila);
    await _reprogramarRecordatorio(t);
    await _reprogramarNudges(t);
    await _guardada(t);
    return t;
  }

  @override
  Future<Tarea> actualizar(String id, Map<String, dynamic> cambios) async {
    // Un UPDATE plano basta: si cambia `completada`, el trigger de la base
    // aplica la repetición y el sync del árbol y del set del día.
    final fila = await _db
        .from(_tabla)
        .update(cambios)
        .eq('id', id)
        .select()
        .single();
    final t = Tarea.fromJson(fila);
    await _reprogramarRecordatorio(t);
    await _reprogramarNudges(t);
    await _guardada(t);
    return t;
  }

  @override
  Future<Tarea> marcarCompletada(String id, {required bool completada}) async {
    final r = await _db.rpc(
      completada ? 'completar_tarea' : 'reabrir_tarea',
      params: {'p_id': id},
    );
    final t = tareaDeRpc(r);
    if (completada) {
      await _olvidarAlarmas(id);
      await _quitada(id);
    } else {
      await _reprogramarRecordatorio(t);
      await _reprogramarNudges(t);
      await _guardada(t);
    }
    return t;
  }

  @override
  Future<void> borrar(String id) async {
    await _db.rpc('eliminar_tarea', params: {'p_id': id});
    await _olvidarAlarmas(id);
    await _quitada(id);
  }

  @override
  Future<Tarea> restaurar(String id) async {
    final t = tareaDeRpc(
      await _db.rpc('restaurar_tarea', params: {'p_id': id}),
    );
    await _reprogramarRecordatorio(t);
    await _reprogramarNudges(t);
    await _guardada(t);
    return t;
  }

  @override
  Future<void> borrarPermanente(String id) async {
    final borrada = await _db.rpc(
      'borrar_tarea_permanente',
      params: {'p_id': id},
    );
    await _olvidarAlarmas(id);
    await _quitada(id);
    if (borrada != true) {
      throw StateError('Esa tarea ya no está en la papelera.');
    }
  }

  @override
  Future<List<Subtarea>> listarSubtareasDe(String tareaId) async {
    final filas = await _db
        .from(_tablaSub)
        .select()
        .eq('tarea_id', tareaId)
        .order('orden');
    return filas.map(Subtarea.fromJson).toList(growable: false);
  }

  @override
  Future<Subtarea> crearSubtarea({
    required String tareaId,
    required String titulo,
    int orden = 0,
  }) async {
    final fila = await _db
        .from(_tablaSub)
        .insert({'tarea_id': tareaId, 'titulo': titulo, 'orden': orden})
        .select()
        .single();
    return Subtarea.fromJson(fila);
  }

  @override
  Future<Subtarea> actualizarSubtarea(
    String id,
    Map<String, dynamic> cambios,
  ) async {
    final fila = await _db
        .from(_tablaSub)
        .update(cambios)
        .eq('id', id)
        .select()
        .single();
    return Subtarea.fromJson(fila);
  }

  @override
  Future<void> borrarSubtarea(String id) async {
    await _db.from(_tablaSub).delete().eq('id', id);
  }
}

/// Saca la tarea de la respuesta de una RPC de `0053` (`{"tarea": {...}}`).
Tarea tareaDeRpc(dynamic respuesta) {
  final m = respuesta as Map<String, dynamic>;
  return Tarea.fromJson((m['tarea'] as Map).cast<String, dynamic>());
}
