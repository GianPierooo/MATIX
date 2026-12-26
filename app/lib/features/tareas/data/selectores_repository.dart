import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/selectores.dart';

/// Carga las listas que alimentan los dropdowns de "Nueva Tarea":
/// categorías, cursos y proyectos. Dos implementaciones detrás del flag de
/// la sección `tareas` (ver `TareasRepository`).
abstract class SelectoresRepository {
  Future<List<CategoriaRef>> categorias();
  Future<List<CursoRef>> cursos();
  Future<List<ProyectoRef>> proyectos();
}

/// Mismo orden que el cerebro: categorías y cursos por nombre; proyectos por
/// prioridad (nulos al final) y luego los más nuevos.
class SelectoresRepositorySupabase implements SelectoresRepository {
  SelectoresRepositorySupabase(this._db);
  final SupabaseClient _db;

  @override
  Future<List<CategoriaRef>> categorias() async {
    final filas = await _db
        .from('categorias')
        .select('id, nombre, color')
        .order('nombre');
    return filas.map(CategoriaRef.fromJson).toList(growable: false);
  }

  @override
  Future<List<CursoRef>> cursos() async {
    final filas = await _db
        .from('cursos')
        .select('id, nombre, color')
        .order('nombre');
    return filas.map(CursoRef.fromJson).toList(growable: false);
  }

  @override
  Future<List<ProyectoRef>> proyectos() async {
    final filas = await _db
        .from('proyectos')
        .select('id, nombre, estado, color')
        .order('prioridad', nullsFirst: false)
        .order('creado_en', ascending: false);
    return filas.map(ProyectoRef.fromJson).toList(growable: false);
  }
}
