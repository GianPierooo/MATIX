import 'dart:convert';
import 'dart:math';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../../atajos/data/atajos_repository.dart'
    show AtajosAlmacen, AtajosAlmacenPrefs;
import 'asunto.dart';
import 'habitos.dart';

/// Dónde se cuentan los hábitos: primero en el teléfono, y a Supabase cuando
/// hay red. Un fallo aquí nunca frena guardar una tarea.
class HabitosRepository {
  HabitosRepository({
    required HabitosRemoto remoto,
    AtajosAlmacen? almacen,
    DateTime Function()? reloj,
  }) : _remoto = remoto,
       _almacen = almacen ?? AtajosAlmacenPrefs(),
       _reloj = reloj ?? DateTime.now;

  final HabitosRemoto _remoto;
  final AtajosAlmacen _almacen;
  final DateTime Function() _reloj;

  static const _kFilas = 'habitos_v1';
  static const _kSubir = 'habitos_subir_v1';
  static const _kBorrar = 'habitos_borrar_v1';

  Map<String, Habito>? _filas;
  Set<String> _subir = {};
  Set<String> _borrar = {};
  bool _bajado = false;
  Future<void> _fila = Future.value();

  Future<T> _enFila<T>(Future<T> Function() f) {
    final r = _fila.then((_) => f());
    _fila = r.then((_) {}, onError: (_) {});
    return r;
  }

  Future<Map<String, Habito>> _cargar() async {
    final ya = _filas;
    if (ya != null) return ya;
    List<dynamic> leer(String? s) =>
        s == null ? const [] : jsonDecode(s) as List;
    try {
      _subir = leer(await _almacen.leer(_kSubir)).cast<String>().toSet();
      _borrar = leer(await _almacen.leer(_kBorrar)).cast<String>().toSet();
      return _filas = {
        for (final j in leer(await _almacen.leer(_kFilas)))
          (j as Map)['id'] as String: Habito.fromJson(
            Map<String, dynamic>.from(j),
          ),
      };
    } catch (_) {
      return _filas = {};
    }
  }

  Future<void> _persistir() async {
    final corte = _reloj().toUtc().subtract(Habitos.ventana);
    _filas!.removeWhere(
      (id, f) => f.creado.isBefore(corte) && !_subir.contains(id),
    );
    await _almacen.escribir(
      _kFilas,
      jsonEncode([for (final f in _filas!.values) f.toJson()]),
    );
    await _almacen.escribir(_kSubir, jsonEncode(_subir.toList()));
    await _almacen.escribir(_kBorrar, jsonEncode(_borrar.toList()));
  }

  Future<void> anotar(
    Asunto asunto,
    String que,
    String como, {
    String? valor,
    String? tareaId,
  }) => _enFila(() async {
    final m = await _cargar();
    final f = Habito(
      id: _uuid(),
      asunto: asunto,
      que: que,
      como: como,
      valor: valor,
      tareaId: tareaId,
      creado: _reloj().toUtc(),
    );
    m[f.id] = f;
    _subir.add(f.id);
    await _persistir();
    _sincronizarSuave();
  });

  Future<void> olvidar(Iterable<Habito> filas) => _enFila(() async {
    final m = await _cargar();
    for (final f in filas) {
      m.remove(f.id);
      // Lo que nunca subió no hay que borrarlo allá.
      if (!_subir.remove(f.id)) _borrar.add(f.id);
    }
    await _persistir();
    _sincronizarSuave();
  });

  Future<void> olvidarTodo() async =>
      olvidar((await _enFila(_cargar)).values.toList());

  /// Lo contado hasta ahora (la primera vez baja lo de la nube en segundo
  /// plano).
  Future<List<Habito>> listar() async {
    final m = await _enFila(_cargar);
    if (!_bajado) {
      _bajado = true;
      _sincronizarSuave();
    }
    return m.values.toList();
  }

  void _sincronizarSuave() {
    // ignore: unawaited_futures
    sincronizar().catchError((_) {});
  }

  Future<void> sincronizar() => _enFila(() async {
    final m = await _cargar();
    if (_subir.isNotEmpty) {
      final van = _subir.toList();
      await _remoto.subir([
        for (final id in van)
          if (m[id] != null) m[id]!,
      ]);
      _subir.removeAll(van);
    }
    if (_borrar.isNotEmpty) {
      final van = _borrar.toList();
      await _remoto.borrar(van);
      _borrar.removeAll(van);
    }
    final desde = _reloj().toUtc().subtract(Habitos.ventana);
    final remotas = await _remoto.listar(desde);
    _filas = {for (final f in remotas) f.id: f};
    await _persistir();
  });

  static String _uuid() {
    final r = Random.secure();
    final b = List.generate(16, (_) => r.nextInt(256));
    b[6] = b[6] & 0x0f | 0x40;
    b[8] = b[8] & 0x3f | 0x80;
    final h = b.map((x) => x.toRadixString(16).padLeft(2, '0')).join();
    return '${h.substring(0, 8)}-${h.substring(8, 12)}-${h.substring(12, 16)}-${h.substring(16, 20)}-${h.substring(20)}';
  }
}

abstract class HabitosRemoto {
  Future<List<Habito>> listar(DateTime desde);
  Future<void> subir(List<Habito> filas);
  Future<void> borrar(List<String> ids);
}

class HabitosRemotoSupabase implements HabitosRemoto {
  HabitosRemotoSupabase(this._db);
  final SupabaseClient Function() _db;
  static const _tabla = 'asistente_habitos';

  @override
  Future<List<Habito>> listar(DateTime desde) async {
    final l = await _db()
        .from(_tabla)
        .select('id, asunto, que, como, valor, tarea_id, creado_en')
        .gte('creado_en', desde.toIso8601String())
        .order('creado_en', ascending: false)
        .limit(1000);
    return l.map(Habito.fromJson).toList();
  }

  @override
  Future<void> subir(List<Habito> filas) async {
    if (filas.isEmpty) return;
    await _db().from(_tabla).upsert([for (final f in filas) f.toJson()]);
  }

  @override
  Future<void> borrar(List<String> ids) =>
      _db().from(_tabla).delete().inFilter('id', ids);
}
