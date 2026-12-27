/// Lo que espera tu "Guardar". Vive fuera de las pantallas y se recuerda en
/// el teléfono: cerrar la app o cambiar de pestaña no lo pierde.
library;

import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/comandos/fechas_es.dart' show ahoraLima;
import '../../atajos/data/atajos_repository.dart';
import '../../hoy/domain/aviso_hoy.dart';
import 'compartida.dart' show repartir;
import 'confirmar.dart';
import 'cosa.dart';
import 'cosa_json.dart';
import 'guardar_cosas.dart' show DatosAreas, LectorCosas;

@immutable
class PorConfirmar {
  const PorConfirmar(
    this.original,
    this.cosas, {
    this.fuera = const {},
    this.sueltos = const [],
    this.relato = false,
  });

  /// Lo que se dijo.
  final String original;
  final List<Cosa> cosas;

  /// Las que están sin marcar: se ven, pero Guardar no las guarda.
  final Set<int> fuera;

  /// Lo que no se entendió, con sus palabras.
  final List<String> sueltos;

  /// Contó algo largo: se muestra también lo que dijo.
  final bool relato;

  List<Cosa> get marcadas => [
    for (final (i, c) in cosas.indexed)
      if (!fuera.contains(i)) c,
  ];

  PorConfirmar mas(PorConfirmar otro) {
    // Repetir la misma frase no la anota dos veces.
    final ya = {for (final c in cosas) jsonEncode(cosaAJson(c))};
    final juntas = [...cosas], sin = {...fuera};
    for (final (i, c) in otro.cosas.indexed) {
      if (ya.contains(jsonEncode(cosaAJson(c)))) continue;
      if (otro.fuera.contains(i)) sin.add(juntas.length);
      juntas.add(c);
    }
    return PorConfirmar(
      '$original. ${otro.original}',
      juntas,
      fuera: sin,
      sueltos: {...sueltos, ...otro.sueltos}.toList(),
      relato: relato || otro.relato,
    );
  }

  /// Lo mismo con otras cosas; `null` en [nuevas] saca esa.
  PorConfirmar con(List<Cosa?> nuevas) {
    final quedan = <Cosa>[], sin = <int>{};
    for (final (i, c) in nuevas.indexed) {
      if (c == null) continue;
      if (fuera.contains(i)) sin.add(quedan.length);
      quedan.add(c);
    }
    return PorConfirmar(
      original,
      quedan,
      fuera: sin,
      sueltos: sueltos,
      relato: relato,
    );
  }

  Map<String, dynamic> toJson() => {
    'original': original,
    'cosas': [for (final c in cosas) cosaAJson(c)],
    if (fuera.isNotEmpty) 'fuera': fuera.toList(),
    if (sueltos.isNotEmpty) 'sueltos': sueltos,
    if (relato) 'relato': true,
  };

  factory PorConfirmar.fromJson(Map<String, dynamic> j) => PorConfirmar(
    j['original'] as String,
    [for (final c in j['cosas'] as List) cosaDeJson(c as Map<String, dynamic>)],
    fuera: {...?(j['fuera'] as List?)?.cast<int>()},
    sueltos: [...?(j['sueltos'] as List?)?.cast<String>()],
    relato: j['relato'] == true,
  );
}

class ConfirmacionPendiente extends ChangeNotifier {
  /// Sin [almacen] solo vive en memoria.
  ConfirmacionPendiente({AtajosAlmacen? almacen}) : _almacen = almacen;

  static const _clave = 'matix_por_confirmar_v1';
  static const _claveHoja = 'matix_por_confirmar_hoja_v1';
  final AtajosAlmacen? _almacen;

  PorConfirmar? _actual;
  PorConfirmar? get actual => _actual;

  Future<void>? _cargando;

  /// Lee lo que quedó de antes, una sola vez. Lo que había en la hoja de
  /// anotar cuando el teléfono cerró la app también cuenta.
  Future<void> cargar() => _cargando ??= _cargar();

  Future<void> _cargar() async {
    final a = _almacen;
    if (a == null) return;
    for (final k in [_clave, _claveHoja]) {
      try {
        final s = await a.leer(k);
        if (s == null || s.isEmpty) continue;
        final p = PorConfirmar.fromJson(jsonDecode(s) as Map<String, dynamic>);
        if (p.cosas.isEmpty) continue;
        _actual = _actual == null ? p : p.mas(_actual!);
      } catch (_) {
        // Un guardado ilegible no puede dejar mudo al chat.
      }
    }
    await _escribir(_claveHoja, null);
    if (_actual != null) {
      await _escribir(_clave, _actual);
      notifyListeners();
    }
  }

  Future<void> _escribir(String k, PorConfirmar? p) async {
    try {
      await _almacen?.escribir(k, p == null ? '' : jsonEncode(p.toJson()));
    } catch (_) {
      // Sin poder escribir, la tarjeta sigue en pantalla.
    }
  }

  Future<void> poner(PorConfirmar? p) async {
    await cargar();
    _actual = p == null || p.cosas.isEmpty ? null : p;
    notifyListeners();
    await _escribir(_clave, _actual);
  }

  /// Se suma a lo que ya esperaba: una sola tarjeta.
  Future<void> sumar(PorConfirmar p) async {
    await cargar();
    await poner(_actual == null ? p : _actual!.mas(p));
  }

  Future<void> quitar() => poner(null);

  /// Saca solo esas [cosas] (descartadas), sin tocar lo demás que espera.
  Future<void> sacar(List<Cosa> cosas) async {
    final p = _actual;
    if (p == null) return;
    await poner(
      p.con([
        for (final c in p.cosas) cosas.any((x) => identical(x, c)) ? null : c,
      ]),
    );
  }

  /// Cambia una cosa de la tarjeta; null la saca.
  Future<void> cambiar(int i, Cosa? c) async {
    final p = _actual;
    if (p == null || i >= p.cosas.length) return;
    await poner(p.con([for (final (j, x) in p.cosas.indexed) j == i ? c : x]));
    // Si la corrigió, la quiere.
    if (c != null && p.fuera.contains(i)) await marcar(i, true);
  }

  /// Ya dijo cómo se reparte: esa cosa pasa a ser una por persona.
  Future<void> repartida(int i, List<double> partes) async {
    final p = _actual;
    if (p == null || i >= p.cosas.length || p.cosas[i].reparto == null) return;
    await cambiarPor(i, repartir(p.cosas[i], partes));
  }

  /// Cambia una cosa por varias; quedan marcadas.
  Future<void> cambiarPor(int i, List<Cosa> nuevas) async {
    final p = _actual;
    if (p == null || i >= p.cosas.length) return;
    final mas = nuevas.length - 1;
    await poner(
      PorConfirmar(
        p.original,
        [...p.cosas.take(i), ...nuevas, ...p.cosas.skip(i + 1)],
        fuera: {
          for (final k in p.fuera)
            if (k != i) k > i ? k + mas : k,
        },
        sueltos: p.sueltos,
        relato: p.relato,
      ),
    );
  }

  Future<void> marcar(int i, bool si) async {
    final p = _actual;
    if (p == null || i >= p.cosas.length) return;
    await poner(
      PorConfirmar(
        p.original,
        p.cosas,
        fuera: si ? ({...p.fuera}..remove(i)) : {...p.fuera, i},
        sueltos: p.sueltos,
        relato: p.relato,
      ),
    );
  }

  /// La app pasó a segundo plano con la hoja abierta: si el teléfono la
  /// cierra, al volver aparece en la tarjeta. null = ya no hace falta.
  Future<void> borradorHoja(PorConfirmar? p) async {
    await cargar();
    await _escribir(_claveHoja, p);
  }
}

final porConfirmarProvider = ChangeNotifierProvider<ConfirmacionPendiente>(
  (ref) => ConfirmacionPendiente(almacen: AtajosAlmacenPrefs())..cargar(),
);

/// "Confirmar pagos y deudas antes de guardar": encendido de fábrica, se
/// recuerda en el teléfono.
class ConfirmarPagos extends AsyncNotifier<bool> {
  static const _clave = 'matix_confirmar_pagos';

  @override
  Future<bool> build() async {
    try {
      return (await SharedPreferences.getInstance()).getBool(_clave) ?? true;
    } catch (_) {
      return true;
    }
  }

  Future<void> poner(bool v) async {
    state = AsyncData(v);
    try {
      await (await SharedPreferences.getInstance()).setBool(_clave, v);
    } catch (_) {}
  }
}

final confirmarPagosProvider = AsyncNotifierProvider<ConfirmarPagos, bool>(
  ConfirmarPagos.new,
);

/// En Hoy, mientras haya una tarjeta sin contestar.
final avisosPorConfirmarProvider = FutureProvider<List<AvisoHoy>>((ref) async {
  final s = ref.watch(porConfirmarProvider);
  await s.cargar();
  final p = s.actual;
  if (p == null) return const [];
  final l = LectorCosas();
  final primera = lineaDe(
    p.cosas.first,
    l.leer(p.cosas.first, const DatosAreas()),
    ahoraLima(),
  );
  return [
    AvisoHoy(
      id: 'por_confirmar',
      area: AreaAviso.plata,
      prioridad: PrioridadAviso.urgente,
      titulo: p.cosas.length == 1
          ? 'Falta que confirmes algo'
          : 'Falta que confirmes ${p.cosas.length} cosas',
      detalle:
          'Sin guardar: ${primera.que}${primera.monto == null ? '' : ', ${primera.monto}'}',
      accion: 'Revisar',
      ruta: 'por_confirmar',
      descartable: false,
      soloHoy: true,
    ),
  ];
});
