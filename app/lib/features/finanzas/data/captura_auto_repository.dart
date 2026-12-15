import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/captura_auto.dart';

/// Captura automática (`fin_capturas` y su config, 0081-0082). Solo Supabase.
abstract class CapturaAutoRepository {
  Future<List<Captura>> listar();
  Future<ConfigCaptura> config();
  Future<void> fijarModo(ModoCaptura modo);
  Future<void> fijarAlias(List<String> alias);
  Future<Map<String, String?>> fuentes();
  Future<void> fijarFuente(String fuente, String? cuentaId);
  Future<List<ReglaCaptura>> reglas();
  Future<void> crearRegla(String palabra, String categoriaId);
  Future<void> borrarRegla(String id);

  /// Crea el movimiento. Lo que pases corrige lo deducido.
  Future<void> guardar(
    String id, {
    String? tipo,
    String? categoriaId,
    String? cuentaId,
    String? cuentaDestinoId,
  });
  Future<void> descartar(String id);

  /// Pone categoría a un movimiento que entró sin ella. La próxima vez que
  /// llegue el mismo comercio, el trigger la toma de aquí (último uso).
  Future<void> categorizarMovimiento(
    String movimientoId, {
    required String categoriaId,
    required String categoriaTexto,
  });
}

class CapturaAutoRepositorySupabase implements CapturaAutoRepository {
  CapturaAutoRepositorySupabase(this._cliente);
  final SupabaseClient Function() _cliente;
  SupabaseClient get _db => _cliente();

  @override
  Future<List<Captura>> listar() async {
    // Lo útil de los últimos 60 días: lo pendiente, lo guardado (para "sin
    // categoría") y lo no entendido. Lo ignorado y duplicado no se muestra.
    final desde = DateTime.now().subtract(const Duration(days: 60));
    final filas = await _db
        .from('fin_capturas')
        .select()
        .inFilter('estado', ['por_revisar', 'guardado', 'no_entendido'])
        .gte('recibido_en', desde.toUtc().toIso8601String())
        .order('recibido_en', ascending: false)
        .limit(500);
    return filas.map(Captura.fromJson).toList(growable: false);
  }

  @override
  Future<ConfigCaptura> config() async {
    final f = await _db.from('fin_captura_config').select().maybeSingle();
    return f == null ? const ConfigCaptura() : ConfigCaptura.fromJson(f);
  }

  @override
  Future<void> fijarModo(ModoCaptura modo) =>
      _db.from('fin_captura_config').update({'modo': modo.name}).eq('id', true);

  @override
  Future<void> fijarAlias(List<String> alias) => _db
      .from('fin_captura_config')
      .update({
        'alias_dueno': [
          for (final a in alias)
            if (a.trim().isNotEmpty) a.trim(),
        ],
      })
      .eq('id', true);

  @override
  Future<Map<String, String?>> fuentes() async {
    final filas = await _db.from('fin_captura_fuentes').select();
    return {
      for (final f in filas) f['fuente'] as String: f['cuenta_id'] as String?,
    };
  }

  @override
  Future<void> fijarFuente(String fuente, String? cuentaId) => _db
      .from('fin_captura_fuentes')
      .upsert({'fuente': fuente, 'cuenta_id': cuentaId});

  @override
  Future<List<ReglaCaptura>> reglas() async {
    final filas = await _db
        .from('fin_captura_reglas')
        .select()
        .order('palabra');
    return filas.map(ReglaCaptura.fromJson).toList(growable: false);
  }

  @override
  Future<void> crearRegla(String palabra, String categoriaId) async {
    final p = palabra.trim().toLowerCase();
    // Una palabra, una categoría: la nueva reemplaza a la anterior.
    await _db.from('fin_captura_reglas').delete().eq('palabra', p);
    await _db.from('fin_captura_reglas').insert({
      'palabra': p,
      'categoria_id': categoriaId,
    });
  }

  @override
  Future<void> borrarRegla(String id) =>
      _db.from('fin_captura_reglas').delete().eq('id', id);

  @override
  Future<void> guardar(
    String id, {
    String? tipo,
    String? categoriaId,
    String? cuentaId,
    String? cuentaDestinoId,
  }) => _db.rpc(
    'fin_captura_guardar',
    params: {
      'p_id': id,
      'p_tipo': ?tipo,
      'p_categoria_id': ?categoriaId,
      'p_cuenta_id': ?cuentaId,
      'p_cuenta_destino_id': ?cuentaDestinoId,
    },
  );

  @override
  Future<void> descartar(String id) =>
      _db.from('fin_capturas').update({'estado': 'descartado'}).eq('id', id);

  @override
  Future<void> categorizarMovimiento(
    String movimientoId, {
    required String categoriaId,
    required String categoriaTexto,
  }) => _db
      .from('movimientos')
      .update({'categoria_id': categoriaId, 'categoria': categoriaTexto})
      .eq('id', movimientoId);
}
