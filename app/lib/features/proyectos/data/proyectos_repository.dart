// ignore_for_file: use_null_aware_elements

import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../api/matix_client.dart';
import '../../universidad/data/supabase_errores.dart';
import '../domain/avance.dart';
import '../domain/proyecto.dart';

/// Proyectos. El tope de 3 activos, la prioridad única, la coherencia de la
/// acción siguiente y `inactivo_desde` / `ultima_actividad_en` viven en la
/// BASE (trigger de `0054_proyectos_reglas.sql`); el repo solo traduce
/// JSON ↔ entity y propaga los conflictos como `MatixApiException(409)`.
/// Flag: `MatixConfig.usaSupabase('proyectos')`.
abstract class ProyectosRepository {
  Future<List<Proyecto>> listar();
  Future<Proyecto> obtener(String id);

  /// Descomposición (árbol) del proyecto: fases → pasos, para el detalle.
  Future<List<NodoArbol>> arbol(String id);
  Future<Proyecto> crear({
    required String nombre,
    String? descripcion,
    EstadoProyecto estado = EstadoProyecto.activo,
    int? prioridad,
    String? lineaMeta,
    String? tareaSiguienteId,
    String? color,
  });
  Future<Proyecto> actualizar(String id, Map<String, dynamic> cambios);
  Future<Proyecto> cambiarEstado(String id, EstadoProyecto nuevo) =>
      actualizar(id, {'estado': nuevo.toJson()});
  Future<void> borrar(String id);

  // ── Árbol editable (0066). Solo existe con Supabase. ──────────────────
  /// Aplica una plantilla después de lo que ya haya. Devuelve nodos creados.
  Future<int> aplicarPlantilla(
    String proyectoId,
    List<Map<String, dynamic>> fases,
  ) => throw _soloSupabase;

  /// Agrega una fase (`parentId` null) o un paso al final.
  Future<void> agregarNodo(
    String proyectoId,
    String? parentId,
    String titulo,
  ) => throw _soloSupabase;

  Future<void> editarNodo(String nodoId, Map<String, dynamic> cambios) =>
      throw _soloSupabase;

  /// Sube (-1) o baja (+1) un nodo entre sus hermanos.
  Future<void> moverNodo(String nodoId, int delta) => throw _soloSupabase;

  /// Borra un nodo (una fase arrastra sus pasos).
  Future<void> borrarNodo(String nodoId) => throw _soloSupabase;

  /// Reparte la prioridad 1, 2, 3... entre los activos en el orden dado, en
  /// una sola transacción (RPC `proyectos_ordenar`, 0076).
  Future<void> ordenar(List<String> ids) => throw _soloSupabase;

  static final _soloSupabase = MatixApiException(
    501,
    'Editar el plan necesita la base nueva.',
  );

  /// Fila de un proyecto nuevo. Pura (testeable).
  static Map<String, dynamic> filaProyecto({
    required String nombre,
    String? descripcion,
    EstadoProyecto estado = EstadoProyecto.activo,
    int? prioridad,
    String? lineaMeta,
    String? tareaSiguienteId,
    String? color,
  }) => {
    'nombre': nombre,
    'estado': estado.toJson(),
    if (descripcion != null && descripcion.isNotEmpty)
      'descripcion': descripcion,
    if (prioridad != null) 'prioridad': prioridad,
    if (lineaMeta != null && lineaMeta.isNotEmpty) 'linea_meta': lineaMeta,
    if (tareaSiguienteId != null) 'tarea_siguiente_id': tareaSiguienteId,
    if (color != null) 'color': color,
  };
}

/// Implementación vieja: endpoints del cerebro (FastAPI).
class ProyectosRepositoryCerebro extends ProyectosRepository {
  ProyectosRepositoryCerebro(this._client);
  final MatixClient _client;

  @override
  Future<List<Proyecto>> listar() async {
    final raw = await _client.getList('/api/v1/proyectos');
    return raw
        .cast<Map<String, dynamic>>()
        .map(Proyecto.fromJson)
        .toList(growable: false);
  }

  @override
  Future<Proyecto> obtener(String id) async {
    final j = await _client.getOne('/api/v1/proyectos/$id');
    return Proyecto.fromJson(j);
  }

  @override
  Future<List<NodoArbol>> arbol(String id) async {
    final j = await _client.getOne('/api/v1/proyectos/$id/arbol');
    return (j['nodos'] as List? ?? const [])
        .cast<Map<String, dynamic>>()
        .map(NodoArbol.fromJson)
        .toList(growable: false);
  }

  @override
  Future<Proyecto> crear({
    required String nombre,
    String? descripcion,
    EstadoProyecto estado = EstadoProyecto.activo,
    int? prioridad,
    String? lineaMeta,
    String? tareaSiguienteId,
    String? color,
  }) async {
    final body = ProyectosRepository.filaProyecto(
      nombre: nombre,
      descripcion: descripcion,
      estado: estado,
      prioridad: prioridad,
      lineaMeta: lineaMeta,
      tareaSiguienteId: tareaSiguienteId,
      color: color,
    );
    final j = await _client.post('/api/v1/proyectos', body);
    return Proyecto.fromJson(j);
  }

  @override
  Future<Proyecto> actualizar(String id, Map<String, dynamic> cambios) async {
    final j = await _client.patch('/api/v1/proyectos/$id', cambios);
    return Proyecto.fromJson(j);
  }

  @override
  Future<void> borrar(String id) => _client.delete('/api/v1/proyectos/$id');
}

/// Implementación nueva: tablas `proyectos` y `arbol_nodos` de Supabase. El %
/// de avance se calcula en Dart desde el árbol (`domain/avance.dart`).
class ProyectosRepositorySupabase extends ProyectosRepository {
  ProyectosRepositorySupabase(this._db);
  final SupabaseClient _db;

  Future<Map<String, int?>> _avances(List<String> ids) async {
    if (ids.isEmpty) return const {};
    try {
      final nodos = await _db
          .from('arbol_nodos')
          .select('id, proyecto_id, parent_id, estado, tamano, orden')
          .inFilter('proyecto_id', ids);
      return avancePorProyecto(ids, nodos);
    } catch (_) {
      // Best-effort: sin % la barra simplemente no aparece.
      return const {};
    }
  }

  Future<List<Proyecto>> _conAvance(List<Map<String, dynamic>> filas) async {
    final avances = await _avances([for (final f in filas) f['id'] as String]);
    return [
      for (final f in filas)
        Proyecto.fromJson({...f, 'avance': avances[f['id']]}),
    ];
  }

  @override
  Future<List<Proyecto>> listar() => conErroresLegibles(() async {
    // Activos primero por prioridad (1, 2, 3), luego creación reciente.
    final filas = await _db
        .from('proyectos')
        .select()
        .order('prioridad', ascending: true, nullsFirst: false)
        .order('creado_en', ascending: false);
    return _conAvance(filas);
  });

  @override
  Future<Proyecto> obtener(String id) => conErroresLegibles(() async {
    final j = await _db.from('proyectos').select().eq('id', id).single();
    return (await _conAvance([j])).single;
  });

  @override
  Future<List<NodoArbol>> arbol(String id) => conErroresLegibles(() async {
    final filas = await _db
        .from('arbol_nodos')
        .select()
        .eq('proyecto_id', id)
        .order('orden', ascending: true);
    return filas.map(NodoArbol.fromJson).toList(growable: false);
  });

  @override
  Future<Proyecto> crear({
    required String nombre,
    String? descripcion,
    EstadoProyecto estado = EstadoProyecto.activo,
    int? prioridad,
    String? lineaMeta,
    String? tareaSiguienteId,
    String? color,
  }) => conErroresLegibles(() async {
    final j = await _db
        .from('proyectos')
        .insert(
          ProyectosRepository.filaProyecto(
            nombre: nombre,
            descripcion: descripcion,
            estado: estado,
            prioridad: prioridad,
            lineaMeta: lineaMeta,
            tareaSiguienteId: tareaSiguienteId,
            color: color,
          ),
        )
        .select()
        .single();
    return Proyecto.fromJson(j);
  });

  @override
  Future<Proyecto> actualizar(String id, Map<String, dynamic> cambios) =>
      conErroresLegibles(() async {
        final j = await _db
            .from('proyectos')
            .update(cambios)
            .eq('id', id)
            .select()
            .single();
        return (await _conAvance([j])).single;
      });

  @override
  Future<void> borrar(String id) => conErroresLegibles(
    () async => _db.from('proyectos').delete().eq('id', id),
  );

  @override
  Future<void> ordenar(List<String> ids) => conErroresLegibles(
    () async => _db.rpc('proyectos_ordenar', params: {'p_ids': ids}),
  );

  @override
  Future<int> aplicarPlantilla(
    String proyectoId,
    List<Map<String, dynamic>> fases,
  ) => conErroresLegibles(() async {
    final n = await _db.rpc(
      'arbol_aplicar_plantilla',
      params: {'p_proyecto': proyectoId, 'p_fases': fases},
    );
    return (n as num?)?.toInt() ?? 0;
  });

  @override
  Future<void> agregarNodo(
    String proyectoId,
    String? parentId,
    String titulo,
  ) => conErroresLegibles(
    () async => _db.rpc(
      'arbol_agregar_nodo',
      params: {
        'p_proyecto': proyectoId,
        'p_parent': parentId,
        'p_titulo': titulo,
      },
    ),
  );

  @override
  Future<void> editarNodo(String nodoId, Map<String, dynamic> cambios) =>
      conErroresLegibles(
        () async => _db.from('arbol_nodos').update(cambios).eq('id', nodoId),
      );

  @override
  Future<void> moverNodo(String nodoId, int delta) => conErroresLegibles(
    () async => _db.rpc(
      'arbol_mover_nodo',
      params: {'p_nodo': nodoId, 'p_delta': delta},
    ),
  );

  @override
  Future<void> borrarNodo(String nodoId) => conErroresLegibles(
    () async => _db.from('arbol_nodos').delete().eq('id', nodoId),
  );
}
