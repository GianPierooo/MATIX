import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/cierre_dia.dart';

/// Cierre del día directo a Supabase (tabla `cierres_dia`, abierta a la app
/// en `0051_acceso_anon`). Una fila por fecha: guardar hace UPSERT por fecha.
class CierresRepository {
  CierresRepository(this._db);
  final SupabaseClient Function() _db;

  static final _f = DateFormat('yyyy-MM-dd');

  Future<List<CierreDia>> listar() async {
    final raw = await _db()
        .from('cierres_dia')
        .select()
        .order('fecha', ascending: false)
        .limit(60);
    return raw.map(CierreDia.fromJson).toList(growable: false);
  }

  Future<CierreDia?> obtenerDe(DateTime fecha) async {
    final raw = await _db()
        .from('cierres_dia')
        .select()
        .eq('fecha', _f.format(fecha))
        .maybeSingle();
    return raw == null ? null : CierreDia.fromJson(raw);
  }

  Future<CierreDia> guardar({
    required DateTime fecha,
    required List<String> items,
    String? notaExtra,
  }) async {
    final j = await _db()
        .from('cierres_dia')
        .upsert({
          'fecha': _f.format(fecha),
          'items': items,
          'nota_extra': (notaExtra == null || notaExtra.isEmpty)
              ? null
              : notaExtra,
        }, onConflict: 'fecha')
        .select()
        .single();
    return CierreDia.fromJson(j);
  }

  Future<void> borrar(String id) =>
      _db().from('cierres_dia').delete().eq('id', id);
}
