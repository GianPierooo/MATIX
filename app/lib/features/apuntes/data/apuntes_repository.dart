// ignore_for_file: use_null_aware_elements

import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../api/matix_client.dart';
import '../../universidad/data/supabase_errores.dart';
import '../domain/apunte.dart';

/// Apuntes con etiquetas, papelera y reflote. Dos implementaciones detrás del
/// flag `MatixConfig.usaSupabase('apuntes')`.
abstract class ApuntesRepository {
  Future<List<Apunte>> listar();
  Future<List<Apunte>> listarPapelera();
  Future<Apunte> obtener(String id);
  Future<Apunte> crear({
    required String titulo,
    String contenido = '',
    String? cursoId,
    String? proyectoId,
    List<String> etiquetas = const [],
  });
  Future<Apunte> actualizar(String id, Map<String, dynamic> cambios);

  /// Reflote (Capa 7): archiva el apunte para que deje de reflotarse en
  /// Inicio. No lo borra — sigue en la lista de Apuntes.
  Future<Apunte> archivar(String id);

  /// Reflote (Capa 7): marca el apunte como tocado para que salga del
  /// reflote (vuelve a dormirse y reflotará tras ~14 días sin actividad).
  Future<Apunte> retomar(String id);

  /// Soft delete (Capa 2 Paso 5): manda a la papelera.
  Future<void> borrar(String id);
  Future<Apunte> restaurar(String id);
  Future<void> borrarPermanente(String id);

  /// Fila de un apunte nuevo. Pura (testeable): limpia etiquetas vacías y
  /// repetidas.
  static Map<String, dynamic> filaApunte({
    required String titulo,
    String contenido = '',
    String? cursoId,
    String? proyectoId,
    List<String> etiquetas = const [],
  }) => {
    'titulo': titulo,
    'contenido': contenido,
    'etiquetas': normalizarEtiquetas(etiquetas),
    if (cursoId != null) 'curso_id': cursoId,
    if (proyectoId != null) 'proyecto_id': proyectoId,
  };

  /// Etiquetas sin espacios sobrantes, sin vacías y sin repetidas (respeta el
  /// orden de la primera aparición). Pura.
  static List<String> normalizarEtiquetas(List<String> etiquetas) {
    final vistas = <String>{};
    final out = <String>[];
    for (final e in etiquetas) {
      final t = e.trim();
      if (t.isEmpty || !vistas.add(t.toLowerCase())) continue;
      out.add(t);
    }
    return out;
  }
}

/// Implementación vieja: endpoints del cerebro (FastAPI).
class ApuntesRepositoryCerebro implements ApuntesRepository {
  ApuntesRepositoryCerebro(this._client);
  final MatixClient _client;

  List<Apunte> _lista(List<dynamic> raw) => raw
      .cast<Map<String, dynamic>>()
      .map(Apunte.fromJson)
      .toList(growable: false);

  @override
  Future<List<Apunte>> listar() async =>
      _lista(await _client.getList('/api/v1/apuntes'));

  @override
  Future<List<Apunte>> listarPapelera() async =>
      _lista(await _client.getList('/api/v1/apuntes?papelera=true'));

  @override
  Future<Apunte> obtener(String id) async =>
      Apunte.fromJson(await _client.getOne('/api/v1/apuntes/$id'));

  @override
  Future<Apunte> crear({
    required String titulo,
    String contenido = '',
    String? cursoId,
    String? proyectoId,
    List<String> etiquetas = const [],
  }) async {
    final j = await _client.post(
      '/api/v1/apuntes',
      ApuntesRepository.filaApunte(
        titulo: titulo,
        contenido: contenido,
        cursoId: cursoId,
        proyectoId: proyectoId,
        etiquetas: etiquetas,
      ),
    );
    return Apunte.fromJson(j);
  }

  @override
  Future<Apunte> actualizar(String id, Map<String, dynamic> cambios) async =>
      Apunte.fromJson(await _client.patch('/api/v1/apuntes/$id', cambios));

  @override
  Future<Apunte> archivar(String id) async => Apunte.fromJson(
    await _client.post('/api/v1/apuntes/$id/archivar', const {}),
  );

  @override
  Future<Apunte> retomar(String id) async => Apunte.fromJson(
    await _client.post('/api/v1/apuntes/$id/retomar', const {}),
  );

  @override
  Future<void> borrar(String id) => _client.delete('/api/v1/apuntes/$id');

  @override
  Future<Apunte> restaurar(String id) async => Apunte.fromJson(
    await _client.post('/api/v1/apuntes/$id/restaurar', const {}),
  );

  @override
  Future<void> borrarPermanente(String id) =>
      _client.delete('/api/v1/apuntes/$id/permanente');
}

/// Implementación nueva: tabla `apuntes` de Supabase. La papelera es
/// `eliminado_en`; archivar es `archivado_en`; retomar toca `actualizado_en`
/// (el trigger `tocar_actualizado` lo pone en `now()` en cualquier UPDATE).
class ApuntesRepositorySupabase implements ApuntesRepository {
  ApuntesRepositorySupabase(this._db);
  final SupabaseClient _db;

  static String _ahora() => DateTime.now().toUtc().toIso8601String();

  Future<List<Apunte>> _listar({required bool papelera}) =>
      conErroresLegibles(() async {
        final base = _db.from('apuntes').select();
        final filtrada = papelera
            ? base.not('eliminado_en', 'is', null)
            : base.isFilter('eliminado_en', null);
        final filas = await filtrada.order('actualizado_en', ascending: false);
        return filas.map(Apunte.fromJson).toList(growable: false);
      });

  Future<Apunte> _patch(String id, Map<String, dynamic> cambios) =>
      conErroresLegibles(() async {
        final j = await _db
            .from('apuntes')
            .update(cambios)
            .eq('id', id)
            .select()
            .single();
        return Apunte.fromJson(j);
      });

  @override
  Future<List<Apunte>> listar() => _listar(papelera: false);

  @override
  Future<List<Apunte>> listarPapelera() => _listar(papelera: true);

  @override
  Future<Apunte> obtener(String id) => conErroresLegibles(() async {
    final j = await _db.from('apuntes').select().eq('id', id).single();
    return Apunte.fromJson(j);
  });

  @override
  Future<Apunte> crear({
    required String titulo,
    String contenido = '',
    String? cursoId,
    String? proyectoId,
    List<String> etiquetas = const [],
  }) => conErroresLegibles(() async {
    final j = await _db
        .from('apuntes')
        .insert(
          ApuntesRepository.filaApunte(
            titulo: titulo,
            contenido: contenido,
            cursoId: cursoId,
            proyectoId: proyectoId,
            etiquetas: etiquetas,
          ),
        )
        .select()
        .single();
    return Apunte.fromJson(j);
  });

  @override
  Future<Apunte> actualizar(String id, Map<String, dynamic> cambios) {
    final limpio = Map<String, dynamic>.of(cambios);
    final et = limpio['etiquetas'];
    if (et is List) {
      limpio['etiquetas'] = ApuntesRepository.normalizarEtiquetas(
        et.cast<String>(),
      );
    }
    return _patch(id, limpio);
  }

  @override
  Future<Apunte> archivar(String id) => _patch(id, {'archivado_en': _ahora()});

  @override
  Future<Apunte> retomar(String id) => _patch(id, {'actualizado_en': _ahora()});

  @override
  Future<void> borrar(String id) async {
    await _patch(id, {'eliminado_en': _ahora()});
  }

  @override
  Future<Apunte> restaurar(String id) => _patch(id, {'eliminado_en': null});

  @override
  Future<void> borrarPermanente(String id) => conErroresLegibles(
    // Solo lo que sigue en la papelera (ver eventos_repository).
    () async => _db
        .from('apuntes')
        .delete()
        .eq('id', id)
        .not('eliminado_en', 'is', null),
  );
}
