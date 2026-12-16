import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/atajo.dart';

/// Atajos aprendidos, offline-first: la copia local (SharedPreferences) es la
/// que consulta el chat, al instante y sin red. Los cambios se encolan y se
/// suben a Supabase (`atajos_aprendidos`) cuando hay conexión; al sincronizar,
/// lo de Supabase manda, salvo los cambios locales aún sin subir.
class AtajosRepository {
  AtajosRepository({required AtajosRemoto remoto, AtajosAlmacen? almacen})
    : _remoto = remoto,
      _almacen = almacen ?? AtajosAlmacenPrefs();

  final AtajosRemoto _remoto;
  final AtajosAlmacen _almacen;

  static const _kAtajos = 'atajos_aprendidos_v1';
  static const _kPendientes = 'atajos_pendientes_v1';

  Map<String, Atajo>? _local;
  List<_Pendiente> _pendientes = [];
  bool _sincronizado = false;

  Future<Map<String, Atajo>> _cargar() async {
    final ya = _local;
    if (ya != null) return ya;
    final mapa = <String, Atajo>{};
    final crudo = await _almacen.leer(_kAtajos);
    if (crudo != null) {
      for (final j in (jsonDecode(crudo) as List)) {
        final a = Atajo.fromJson(Map<String, dynamic>.from(j as Map));
        mapa[a.frase] = a;
      }
    }
    final pend = await _almacen.leer(_kPendientes);
    _pendientes = pend == null
        ? []
        : [
            for (final j in (jsonDecode(pend) as List))
              _Pendiente.fromJson(Map<String, dynamic>.from(j as Map)),
          ];
    return _local = mapa;
  }

  Future<void> _persistir() async {
    await _almacen.escribir(
      _kAtajos,
      jsonEncode([for (final a in _local!.values) a.toJson()]),
    );
    await _almacen.escribir(
      _kPendientes,
      jsonEncode([for (final p in _pendientes) p.toJson()]),
    );
  }

  /// El atajo de [texto] (se normaliza aquí), o null. Solo lee la copia local;
  /// la primera vez dispara una sincronización en segundo plano.
  Future<Atajo?> buscar(String texto) async {
    final local = await _cargar();
    if (!_sincronizado) {
      _sincronizado = true;
      // ignore: unawaited_futures
      sincronizar().catchError((_) {});
    }
    return local[normalizarFrase(texto)];
  }

  /// Todos los atajos, los más usados primero. Intenta sincronizar antes; sin
  /// red devuelve la copia local.
  Future<List<Atajo>> listar() async {
    try {
      await sincronizar();
    } catch (_) {
      // Offline: seguimos con lo local.
    }
    final lista = (await _cargar()).values.toList()
      ..sort(
        (a, b) => b.usos != a.usos
            ? b.usos.compareTo(a.usos)
            : a.fraseOriginal.compareTo(b.fraseOriginal),
      );
    return lista;
  }

  /// Las escrituras y la sincronización van en fila: si una sincronización
  /// bajara la lista de Supabase mientras se guarda un atajo nuevo, lo
  /// pisaría con la foto vieja (el atajo recién aprendido se perdía).
  Future<void> _fila = Future.value();

  Future<T> _enFila<T>(Future<T> Function() accion) {
    final r = _fila.then((_) => accion());
    _fila = r.then((_) {}, onError: (_) {});
    return r;
  }

  Future<void> guardar(Atajo a) => _enFila(() => _guardar(a));

  Future<void> _guardar(Atajo a) async {
    final local = await _cargar();
    local[a.frase] = a;
    _encolar(_Pendiente.upsert(a));
    await _persistir();
    await _subirSinRomper();
  }

  /// Suma un uso (para ordenar la lista). Best-effort.
  Future<void> marcarUso(Atajo a) => _enFila(() async {
    final local = await _cargar();
    final actual = local[a.frase] ?? a;
    await _guardar(actual.conUsos(actual.usos + 1));
  });

  Future<void> borrar(String frase) => _enFila(() async {
    final local = await _cargar();
    local.remove(frase);
    _encolar(_Pendiente.borrar(frase));
    await _persistir();
    await _subirSinRomper();
  });

  /// Sube lo pendiente y baja lo de Supabase. Lanza si no hay red.
  Future<void> sincronizar() => _enFila(() async {
    await _cargar();
    await _subir();
    final remotos = await _remoto.listar();
    final mapa = {for (final a in remotos) a.frase: a};
    for (final p in _pendientes) {
      p.aplicar(mapa);
    }
    _local = mapa;
    await _persistir();
  });

  void _encolar(_Pendiente p) {
    _pendientes
      ..removeWhere((x) => x.frase == p.frase)
      ..add(p);
  }

  Future<void> _subir() async {
    while (_pendientes.isNotEmpty) {
      final p = _pendientes.first;
      if (p.atajo != null) {
        await _remoto.upsert(p.atajo!);
      } else {
        await _remoto.borrar(p.frase);
      }
      _pendientes.removeAt(0);
      await _persistir();
    }
  }

  Future<void> _subirSinRomper() async {
    try {
      await _subir();
    } catch (_) {
      // Sin red: queda en cola y se sube en la próxima sincronización.
    }
  }
}

class _Pendiente {
  _Pendiente.upsert(Atajo a) : frase = a.frase, atajo = a;
  _Pendiente.borrar(this.frase) : atajo = null;

  final String frase;

  /// null = borrar.
  final Atajo? atajo;

  void aplicar(Map<String, Atajo> mapa) {
    final a = atajo;
    if (a == null) {
      mapa.remove(frase);
    } else {
      mapa[frase] = a;
    }
  }

  factory _Pendiente.fromJson(Map<String, dynamic> j) => j['atajo'] == null
      ? _Pendiente.borrar(j['frase'] as String)
      : _Pendiente.upsert(
          Atajo.fromJson(Map<String, dynamic>.from(j['atajo'] as Map)),
        );

  Map<String, dynamic> toJson() => {'frase': frase, 'atajo': atajo?.toJson()};
}

/// Dónde viven los atajos en la nube.
abstract class AtajosRemoto {
  Future<List<Atajo>> listar();
  Future<void> upsert(Atajo a);
  Future<void> borrar(String frase);
}

class AtajosRemotoSupabase implements AtajosRemoto {
  AtajosRemotoSupabase(this._db);
  final SupabaseClient Function() _db;

  static const _tabla = 'atajos_aprendidos';

  @override
  Future<List<Atajo>> listar() async {
    final filas = await _db().from(_tabla).select().order('frase');
    return filas.map(Atajo.fromJson).toList(growable: false);
  }

  @override
  Future<void> upsert(Atajo a) =>
      _db().from(_tabla).upsert(a.toJson(), onConflict: 'frase');

  @override
  Future<void> borrar(String frase) =>
      _db().from(_tabla).delete().eq('frase', frase);
}

/// Copia local (clave → texto).
abstract class AtajosAlmacen {
  Future<String?> leer(String clave);
  Future<void> escribir(String clave, String valor);
}

class AtajosAlmacenPrefs implements AtajosAlmacen {
  @override
  Future<String?> leer(String clave) async =>
      (await SharedPreferences.getInstance()).getString(clave);

  @override
  Future<void> escribir(String clave, String valor) async =>
      (await SharedPreferences.getInstance()).setString(clave, valor);
}
