import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/alimento.dart';
import '../domain/guardada.dart';
import '../domain/habito.dart';
import '../domain/perfil.dart';
import '../domain/plan.dart';
import '../domain/recomendar_comida.dart';
import '../domain/registro.dart';

/// Datos de Nutrición (docs/Nutricion.md, migración 0058).
///
/// Sección nueva del Plan sin servidor: solo existe la implementación
/// Supabase (no hubo versión en el cerebro). Patrón de
/// `docs/Guia_Repos_Supabase.md`: interfaz + implementación; las cuentas
/// (resumen del día, metas, búsqueda) viven en `domain/` y son puras.
abstract class NutricionRepository {
  /// Catálogo activo con sus porciones.
  Future<List<Alimento>> catalogo();

  Future<void> marcarFavorito(String alimentoId, bool favorito);

  /// Registros con `comido_en` en `[desde, hasta)` (instantes UTC).
  Future<List<RegistroComida>> registrosEntre(DateTime desde, DateTime hasta);

  /// Inserta una fila armada con `filaRegistroDesdeAlimento` o
  /// `filaRegistroRapido`.
  Future<RegistroComida> insertarRegistro(Map<String, dynamic> fila);

  /// Inserta varias filas en una sola sentencia (todas o ninguna).
  Future<List<RegistroComida>> insertarRegistros(
    List<Map<String, dynamic>> filas,
  );

  Future<void> borrarRegistro(String id);

  /// Borra varios registros (para "Deshacer" una copia o una guardada).
  Future<void> borrarRegistros(List<String> ids);

  /// Comidas guardadas, las más usadas primero.
  Future<List<ComidaGuardada>> guardadas();

  /// Guarda [registros] como una comida con nombre.
  Future<ComidaGuardada> crearGuardada({
    required String nombre,
    required Comida comida,
    required List<RegistroComida> registros,
  });

  Future<void> borrarGuardada(String id);

  /// Suma un uso (ordena la lista por lo que más registras).
  Future<void> sumarUsoGuardada(ComidaGuardada g);

  /// Cuántas veces aceptaste o pasaste cada comida sugerida (0126).
  Future<Map<String, Gusto>> gustos();

  /// Suma (o resta, al deshacer) a los conteos de [clave].
  Future<void> sumarGusto(
    String clave, {
    int aceptadas = 0,
    int descartadas = 0,
  });

  Future<List<RegistroAgua>> aguaEntre(DateTime desde, DateTime hasta);

  Future<RegistroAgua> agregarAgua(int ml, DateTime en);

  Future<void> borrarAgua(String id);

  /// Pesos más recientes primero.
  Future<List<RegistroPeso>> pesos({int limite = 120});

  /// Uno por día: si ya hay peso en esa fecha, lo reemplaza.
  Future<void> guardarPeso(DateTime fecha, double kg);

  Future<void> borrarPeso(DateTime fecha);

  Future<PerfilNutricion> perfil();

  Future<void> guardarPerfil(PerfilNutricion perfil);

  /// Plan de comidas (N3) entre dos días de Lima, ambos incluidos.
  Future<List<ItemPlan>> planEntre(DateTime desde, DateTime hasta);

  /// Reemplaza lo PENDIENTE del plan entre [desde] y [hasta] por [filas] (lo
  /// ya registrado con "Lo comí" se queda).
  Future<List<ItemPlan>> reemplazarPlan(
    DateTime desde,
    DateTime hasta,
    List<Map<String, dynamic>> filas,
  );

  Future<void> actualizarItemPlan(String id, Map<String, dynamic> fila);

  Future<void> borrarItemPlan(String id);

  /// Marca ítems del plan como hechos con el registro que crearon (o los
  /// desmarca con registroId null, para deshacer).
  Future<void> marcarPlan(String id, {required bool hecho, String? registroId});

  /// Devuelve a pendiente los ítems del plan que se marcaron con el registro
  /// [registroId] (antes de borrarlo: si no, el plan seguía diciendo "Lo
  /// comí" sin registro). Devuelve los ids desmarcados, para deshacer.
  Future<List<String>> desmarcarPlanDeRegistro(String registroId);

  /// Hábitos activos (migración 0086), en su orden.
  Future<List<HabitoNutri>> habitos();

  Future<HabitoNutri> crearHabito(Map<String, dynamic> fila);

  /// Lo saca de la lista (queda inactivo: sus checks no se pierden).
  Future<void> archivarHabito(String id);

  /// Checks entre dos días de Lima, ambos incluidos.
  Future<List<CheckHabito>> checksHabitos(DateTime desde, DateTime hasta);

  /// Deja [veces] para el hábito ese día (0 = sin marcar).
  Future<void> marcarHabito(String habitoId, DateTime fecha, int veces);
}

class NutricionRepositorySupabase implements NutricionRepository {
  NutricionRepositorySupabase(this._cliente);
  final SupabaseClient Function() _cliente;
  SupabaseClient get _db => _cliente();

  @override
  Future<List<Alimento>> catalogo() async {
    final filas = await _db
        .from('nutri_alimentos')
        .select('*, nutri_porciones(*)')
        .eq('activo', true)
        .order('nombre');
    return filas.map(Alimento.fromJson).toList(growable: false);
  }

  @override
  Future<void> marcarFavorito(String alimentoId, bool favorito) async {
    await _db
        .from('nutri_alimentos')
        .update({'favorito': favorito})
        .eq('id', alimentoId);
  }

  @override
  Future<List<RegistroComida>> registrosEntre(
    DateTime desde,
    DateTime hasta,
  ) async {
    final filas = await _db
        .from('nutri_registros')
        .select()
        .gte('comido_en', desde.toUtc().toIso8601String())
        .lt('comido_en', hasta.toUtc().toIso8601String())
        .order('comido_en');
    return filas.map(RegistroComida.fromJson).toList(growable: false);
  }

  @override
  Future<RegistroComida> insertarRegistro(Map<String, dynamic> fila) async {
    final r = await _db.from('nutri_registros').insert(fila).select().single();
    return RegistroComida.fromJson(r);
  }

  @override
  Future<List<RegistroComida>> insertarRegistros(
    List<Map<String, dynamic>> filas,
  ) async {
    if (filas.isEmpty) return const [];
    final r = await _db.from('nutri_registros').insert(filas).select();
    return r.map(RegistroComida.fromJson).toList(growable: false);
  }

  @override
  Future<void> borrarRegistro(String id) async {
    await _db.from('nutri_registros').delete().eq('id', id);
  }

  @override
  Future<void> borrarRegistros(List<String> ids) async {
    if (ids.isEmpty) return;
    await _db.from('nutri_registros').delete().inFilter('id', ids);
  }

  @override
  Future<List<ComidaGuardada>> guardadas() async {
    final filas = await _db
        .from('nutri_guardadas')
        .select('*, nutri_guardada_items(*)')
        .order('usos', ascending: false)
        .order('nombre');
    return filas.map(ComidaGuardada.fromJson).toList(growable: false);
  }

  @override
  Future<ComidaGuardada> crearGuardada({
    required String nombre,
    required Comida comida,
    required List<RegistroComida> registros,
  }) async {
    final g = await _db
        .from('nutri_guardadas')
        .insert({'nombre': nombre.trim(), 'comida': comida.valor})
        .select()
        .single();
    final id = g['id'] as String;
    try {
      final items = await _db
          .from('nutri_guardada_items')
          .insert(filasItemsDesdeRegistros(id, registros))
          .select();
      return ComidaGuardada.fromJson({...g, 'nutri_guardada_items': items});
    } catch (_) {
      // Sin ítems no sirve: se deshace la cabecera para no dejar basura.
      await _db.from('nutri_guardadas').delete().eq('id', id);
      rethrow;
    }
  }

  @override
  Future<void> borrarGuardada(String id) async {
    await _db.from('nutri_guardadas').delete().eq('id', id);
  }

  @override
  Future<void> sumarUsoGuardada(ComidaGuardada g) async {
    await _db
        .from('nutri_guardadas')
        .update({'usos': g.usos + 1})
        .eq('id', g.id);
  }

  @override
  Future<Map<String, Gusto>> gustos() async {
    final filas = await _db.from('nutricion_gustos').select();
    return {
      for (final f in filas)
        f['clave'] as String: Gusto(
          aceptadas: (f['aceptadas'] as num?)?.toInt() ?? 0,
          descartadas: (f['descartadas'] as num?)?.toInt() ?? 0,
        ),
    };
  }

  @override
  Future<void> sumarGusto(
    String clave, {
    int aceptadas = 0,
    int descartadas = 0,
  }) async {
    final f = await _db
        .from('nutricion_gustos')
        .select()
        .eq('clave', clave)
        .maybeSingle();
    int suma(String c, int n) =>
        (((f?[c] as num?)?.toInt() ?? 0) + n).clamp(0, 9999);
    await _db.from('nutricion_gustos').upsert({
      'clave': clave,
      'aceptadas': suma('aceptadas', aceptadas),
      'descartadas': suma('descartadas', descartadas),
      'actualizado_en': DateTime.now().toUtc().toIso8601String(),
    }, onConflict: 'clave');
  }

  @override
  Future<List<RegistroAgua>> aguaEntre(DateTime desde, DateTime hasta) async {
    final filas = await _db
        .from('nutri_agua')
        .select()
        .gte('registrado_en', desde.toUtc().toIso8601String())
        .lt('registrado_en', hasta.toUtc().toIso8601String())
        .order('registrado_en');
    return filas.map(RegistroAgua.fromJson).toList(growable: false);
  }

  @override
  Future<RegistroAgua> agregarAgua(int ml, DateTime en) async {
    final r = await _db
        .from('nutri_agua')
        .insert({'ml': ml, 'registrado_en': en.toUtc().toIso8601String()})
        .select()
        .single();
    return RegistroAgua.fromJson(r);
  }

  @override
  Future<void> borrarAgua(String id) async {
    await _db.from('nutri_agua').delete().eq('id', id);
  }

  @override
  Future<List<RegistroPeso>> pesos({int limite = 120}) async {
    final filas = await _db
        .from('nutri_peso')
        .select()
        .order('fecha', ascending: false)
        .limit(limite);
    return filas.map(RegistroPeso.fromJson).toList(growable: false);
  }

  @override
  Future<void> guardarPeso(DateTime fecha, double kg) async {
    await _db.from('nutri_peso').upsert({
      'fecha': fechaIso(fecha),
      'kg': kg,
    }, onConflict: 'fecha');
  }

  @override
  Future<void> borrarPeso(DateTime fecha) async {
    await _db.from('nutri_peso').delete().eq('fecha', fechaIso(fecha));
  }

  @override
  Future<PerfilNutricion> perfil() async {
    final fila = await _db
        .from('nutri_perfil')
        .select()
        .eq('id', 1)
        .maybeSingle();
    return fila == null
        ? const PerfilNutricion()
        : PerfilNutricion.fromJson(fila);
  }

  @override
  Future<void> guardarPerfil(PerfilNutricion perfil) async {
    await _db.from('nutri_perfil').upsert({
      'id': 1,
      ...perfil.toFila(),
    }, onConflict: 'id');
  }

  @override
  Future<List<ItemPlan>> planEntre(DateTime desde, DateTime hasta) async {
    final r = await _db
        .from('nutri_plan')
        .select()
        .gte('fecha', fechaIso(desde))
        .lte('fecha', fechaIso(hasta))
        .order('fecha')
        .order('orden');
    return [for (final j in r) ItemPlan.fromJson(j)];
  }

  @override
  Future<List<ItemPlan>> reemplazarPlan(
    DateTime desde,
    DateTime hasta,
    List<Map<String, dynamic>> filas,
  ) async {
    await _db
        .from('nutri_plan')
        .delete()
        .eq('hecho', false)
        .gte('fecha', fechaIso(desde))
        .lte('fecha', fechaIso(hasta));
    if (filas.isEmpty) return const [];
    final r = await _db.from('nutri_plan').insert(filas).select();
    return [for (final j in r) ItemPlan.fromJson(j)];
  }

  @override
  Future<void> actualizarItemPlan(String id, Map<String, dynamic> fila) async {
    await _db.from('nutri_plan').update(fila).eq('id', id);
  }

  @override
  Future<void> borrarItemPlan(String id) async {
    await _db.from('nutri_plan').delete().eq('id', id);
  }

  @override
  Future<void> marcarPlan(
    String id, {
    required bool hecho,
    String? registroId,
  }) async {
    await _db
        .from('nutri_plan')
        .update({'hecho': hecho, 'registro_id': registroId})
        .eq('id', id);
  }

  @override
  Future<List<String>> desmarcarPlanDeRegistro(String registroId) async {
    final r = await _db
        .from('nutri_plan')
        .update({'hecho': false, 'registro_id': null})
        .eq('registro_id', registroId)
        .select('id');
    return [for (final j in r) j['id'] as String];
  }

  @override
  Future<List<HabitoNutri>> habitos() async {
    final r = await _db
        .from('nutri_habitos')
        .select()
        .eq('activo', true)
        .order('orden')
        .order('creado_en');
    return [for (final j in r) HabitoNutri.fromJson(j)];
  }

  @override
  Future<HabitoNutri> crearHabito(Map<String, dynamic> fila) async {
    final r = await _db.from('nutri_habitos').insert(fila).select().single();
    return HabitoNutri.fromJson(r);
  }

  @override
  Future<void> archivarHabito(String id) async {
    await _db.from('nutri_habitos').update({'activo': false}).eq('id', id);
  }

  @override
  Future<List<CheckHabito>> checksHabitos(
    DateTime desde,
    DateTime hasta,
  ) async {
    final r = await _db
        .from('nutri_habito_checks')
        .select()
        .gte('fecha', fechaIso(desde))
        .lte('fecha', fechaIso(hasta));
    return [for (final j in r) CheckHabito.fromJson(j)];
  }

  @override
  Future<void> marcarHabito(String habitoId, DateTime fecha, int veces) async {
    if (veces <= 0) {
      await _db
          .from('nutri_habito_checks')
          .delete()
          .eq('habito_id', habitoId)
          .eq('fecha', fechaIso(fecha));
      return;
    }
    await _db.from('nutri_habito_checks').upsert({
      'habito_id': habitoId,
      'fecha': fechaIso(fecha),
      'veces': veces,
    }, onConflict: 'habito_id,fecha');
  }
}
