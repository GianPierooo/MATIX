// ignore_for_file: use_null_aware_elements

import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../api/matix_client.dart';
import '../../universidad/data/supabase_errores.dart';
import '../domain/curso.dart';
import '../domain/sesion_clase.dart';

/// Cursos y horario de clases (Universidad). Dos implementaciones detrás del
/// flag `MatixConfig.usaSupabase('universidad')` (ver
/// `docs/Guia_Repos_Supabase.md`).
abstract class CursosRepository {
  Future<List<Curso>> listar();
  Future<Curso> obtener(String id);
  Future<Curso> crear({
    required String nombre,
    String? profesor,
    String? color,
  });

  /// Edita nombre, profesor o color.
  Future<Curso> actualizar(String id, Map<String, dynamic> cambios);

  /// Borrado duro: sus evaluaciones y sesiones caen en cascada en la base.
  Future<void> borrar(String id);
  Future<List<SesionClase>> listarSesiones();
  Future<SesionClase> crearSesion({
    required String cursoId,
    required int diaSemana,
    required String horaInicio,
    required String horaFin,
    String? ubicacion,
  });
  Future<void> borrarSesion(String id);

  /// Cambia el día, las horas o el aula de una clase del horario.
  Future<SesionClase> editarSesion(
    String id, {
    required int diaSemana,
    required String horaInicio,
    required String horaFin,
    String? ubicacion,
  });

  /// Cambios de una clase editada. Pura (testeable). Ubicación vacía = la
  /// borra (null), a diferencia de [filaSesion], que la omite.
  static Map<String, dynamic> cambiosSesion({
    required int diaSemana,
    required String horaInicio,
    required String horaFin,
    String? ubicacion,
  }) => {
    'dia_semana': diaSemana,
    'hora_inicio': horaInicio,
    'hora_fin': horaFin,
    'ubicacion': (ubicacion == null || ubicacion.trim().isEmpty)
        ? null
        : ubicacion.trim(),
  };

  /// Fila de un curso nuevo. Pura (testeable).
  static Map<String, dynamic> filaCurso({
    required String nombre,
    String? profesor,
    String? color,
  }) => {
    'nombre': nombre.trim(),
    if (profesor != null && profesor.trim().isNotEmpty)
      'profesor': profesor.trim(),
    if (color != null) 'color': color,
  };

  /// Fila de una sesión de clase nueva. Pura (testeable).
  static Map<String, dynamic> filaSesion({
    required String cursoId,
    required int diaSemana,
    required String horaInicio,
    required String horaFin,
    String? ubicacion,
  }) => {
    'curso_id': cursoId,
    'dia_semana': diaSemana,
    'hora_inicio': horaInicio,
    'hora_fin': horaFin,
    if (ubicacion != null && ubicacion.trim().isNotEmpty)
      'ubicacion': ubicacion.trim(),
  };
}

/// Implementación vieja: endpoints del cerebro (FastAPI).
class CursosRepositoryCerebro implements CursosRepository {
  CursosRepositoryCerebro(this._client);
  final MatixClient _client;

  @override
  Future<List<Curso>> listar() async {
    final raw = await _client.getList('/api/v1/cursos');
    return raw
        .cast<Map<String, dynamic>>()
        .map(Curso.fromJson)
        .toList(growable: false);
  }

  @override
  Future<Curso> obtener(String id) async {
    final j = await _client.getOne('/api/v1/cursos/$id');
    return Curso.fromJson(j);
  }

  @override
  Future<Curso> crear({
    required String nombre,
    String? profesor,
    String? color,
  }) async {
    final j = await _client.post(
      '/api/v1/cursos',
      CursosRepository.filaCurso(
        nombre: nombre,
        profesor: profesor,
        color: color,
      ),
    );
    return Curso.fromJson(j);
  }

  @override
  Future<Curso> actualizar(String id, Map<String, dynamic> cambios) async =>
      Curso.fromJson(await _client.patch('/api/v1/cursos/$id', cambios));

  @override
  Future<void> borrar(String id) => _client.delete('/api/v1/cursos/$id');

  @override
  Future<List<SesionClase>> listarSesiones() async {
    final raw = await _client.getList('/api/v1/sesiones-clase');
    return raw
        .cast<Map<String, dynamic>>()
        .map(SesionClase.fromJson)
        .toList(growable: false);
  }

  @override
  Future<SesionClase> crearSesion({
    required String cursoId,
    required int diaSemana,
    required String horaInicio,
    required String horaFin,
    String? ubicacion,
  }) async {
    final j = await _client.post(
      '/api/v1/sesiones-clase',
      CursosRepository.filaSesion(
        cursoId: cursoId,
        diaSemana: diaSemana,
        horaInicio: horaInicio,
        horaFin: horaFin,
        ubicacion: ubicacion,
      ),
    );
    return SesionClase.fromJson(j);
  }

  @override
  Future<void> borrarSesion(String id) =>
      _client.delete('/api/v1/sesiones-clase/$id');

  @override
  Future<SesionClase> editarSesion(
    String id, {
    required int diaSemana,
    required String horaInicio,
    required String horaFin,
    String? ubicacion,
  }) async {
    final j = await _client.patch(
      '/api/v1/sesiones-clase/$id',
      CursosRepository.cambiosSesion(
        diaSemana: diaSemana,
        horaInicio: horaInicio,
        horaFin: horaFin,
        ubicacion: ubicacion,
      ),
    );
    return SesionClase.fromJson(j);
  }
}

/// Implementación nueva: tablas `cursos` y `sesiones_clase` de Supabase.
class CursosRepositorySupabase implements CursosRepository {
  CursosRepositorySupabase(this._db);
  final SupabaseClient _db;

  @override
  Future<List<Curso>> listar() => conErroresLegibles(() async {
    final filas = await _db
        .from('cursos')
        .select()
        .order('nombre', ascending: true);
    return filas.map(Curso.fromJson).toList(growable: false);
  });

  @override
  Future<Curso> obtener(String id) => conErroresLegibles(() async {
    final j = await _db.from('cursos').select().eq('id', id).single();
    return Curso.fromJson(j);
  });

  @override
  Future<Curso> crear({
    required String nombre,
    String? profesor,
    String? color,
  }) => conErroresLegibles(() async {
    final j = await _db
        .from('cursos')
        .insert(
          CursosRepository.filaCurso(
            nombre: nombre,
            profesor: profesor,
            color: color,
          ),
        )
        .select()
        .single();
    return Curso.fromJson(j);
  });

  @override
  Future<Curso> actualizar(String id, Map<String, dynamic> cambios) =>
      conErroresLegibles(() async {
        final j = await _db
            .from('cursos')
            .update(cambios)
            .eq('id', id)
            .select()
            .single();
        return Curso.fromJson(j);
      });

  @override
  Future<void> borrar(String id) =>
      conErroresLegibles(() async => _db.from('cursos').delete().eq('id', id));

  @override
  Future<List<SesionClase>> listarSesiones() => conErroresLegibles(() async {
    final filas = await _db
        .from('sesiones_clase')
        .select()
        .order('dia_semana', ascending: true)
        .order('hora_inicio', ascending: true);
    return filas.map(SesionClase.fromJson).toList(growable: false);
  });

  @override
  Future<SesionClase> crearSesion({
    required String cursoId,
    required int diaSemana,
    required String horaInicio,
    required String horaFin,
    String? ubicacion,
  }) => conErroresLegibles(() async {
    final j = await _db
        .from('sesiones_clase')
        .insert(
          CursosRepository.filaSesion(
            cursoId: cursoId,
            diaSemana: diaSemana,
            horaInicio: horaInicio,
            horaFin: horaFin,
            ubicacion: ubicacion,
          ),
        )
        .select()
        .single();
    return SesionClase.fromJson(j);
  });

  @override
  Future<void> borrarSesion(String id) => conErroresLegibles(
    () async => _db.from('sesiones_clase').delete().eq('id', id),
  );

  @override
  Future<SesionClase> editarSesion(
    String id, {
    required int diaSemana,
    required String horaInicio,
    required String horaFin,
    String? ubicacion,
  }) => conErroresLegibles(() async {
    final j = await _db
        .from('sesiones_clase')
        .update(
          CursosRepository.cambiosSesion(
            diaSemana: diaSemana,
            horaInicio: horaInicio,
            horaFin: horaFin,
            ubicacion: ubicacion,
          ),
        )
        .eq('id', id)
        .select()
        .single();
    return SesionClase.fromJson(j);
  });
}
