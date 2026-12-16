/// Combos de box cantados durante el round (como las apps de "combo
/// callouts"): numeración estándar, el tipo de round decide cada cuánto y
/// qué tan largos. Puro y con semilla, para probarlo.
library;

import 'dart:math';

/// Numeración estándar de golpes (la de casi todo gimnasio de box).
const golpes = <int, String>{
  1: 'jab',
  2: 'cruzado',
  3: 'gancho de izquierda',
  4: 'gancho de derecha',
  5: 'uppercut de izquierda',
  6: 'uppercut de derecha',
};

/// Defensas que se intercalan desde el nivel intermedio.
const defensas = ['esquiva', 'bloquea', 'rola', 'paso atrás'];

enum TipoRound {
  tecnica('Técnica', 'Combos largos, limpios', 8),
  velocidad('Velocidad', 'Combos cortos y rápidos', 4),
  potencia('Potencia', 'Pocos golpes, con todo', 6),
  libre('Libre', 'Sin llamadas', 0);

  const TipoRound(this.etiqueta, this.detalle, this.cadaSeg);
  final String etiqueta;
  final String detalle;

  /// Cada cuántos segundos se canta un combo (0 = no canta).
  final int cadaSeg;

  static TipoRound deNombre(String? n) => TipoRound.values.firstWhere(
    (t) => t.name == n,
    orElse: () => TipoRound.tecnica,
  );
}

enum NivelCombos {
  basico('Básico'),
  intermedio('Intermedio'),
  avanzado('Avanzado');

  const NivelCombos(this.etiqueta);
  final String etiqueta;

  static NivelCombos deNombre(String? n) => NivelCombos.values.firstWhere(
    (t) => t.name == n,
    orElse: () => NivelCombos.basico,
  );
}

/// Combos de base por nivel (los que se ven en cualquier gimnasio).
const _base = <NivelCombos, List<List<Object>>>{
  NivelCombos.basico: [
    [1],
    [1, 1],
    [1, 2],
    [1, 1, 2],
    [1, 2, 3],
    [2, 3],
    [1, 2, 1],
  ],
  NivelCombos.intermedio: [
    [1, 2, 3, 2],
    [1, 6, 3, 2],
    [3, 2, 3],
    [1, 2, 'esquiva', 2],
    [1, 2, 5, 2],
    [1, 'bloquea', 2, 3],
    [5, 6, 3, 2],
  ],
  NivelCombos.avanzado: [
    [1, 2, 3, 2, 'rola', 2, 3],
    [1, 1, 2, 'esquiva', 3, 4],
    [5, 2, 3, 'paso atrás', 1, 2],
    [1, 6, 3, 'rola', 3, 2],
    [3, 4, 5, 6, 3, 2],
    [1, 2, 'bloquea', 3, 2, 5, 2],
  ],
};

class Combo {
  const Combo(this.partes);

  /// Números de golpe (int) o defensas (String).
  final List<Object> partes;

  /// "1-2-3 esquiva": lo que se lee en pantalla.
  String get numeros => partes
      .join('-')
      .replaceAll('-esquiva', ' esquiva')
      .replaceAll('-bloquea', ' bloquea')
      .replaceAll('-rola', ' rola')
      .replaceAll('-paso atrás', ' paso atrás');

  /// "Uno, dos, tres, esquiva": lo que se canta.
  String get hablado =>
      partes.map((p) => p is int ? _numero[p]! : p as String).join(', ');

  /// "jab, cruzado, gancho de izquierda": para aprender la numeración.
  String get nombres =>
      partes.map((p) => p is int ? golpes[p]! : p as String).join(', ');

  int get golpesTotales => partes.whereType<int>().length;
}

const _numero = {
  1: 'uno',
  2: 'dos',
  3: 'tres',
  4: 'cuatro',
  5: 'cinco',
  6: 'seis',
};

/// Un combo para este tipo de round y nivel. Velocidad prefiere los cortos
/// (≤ 3 golpes), potencia los de 1 a 2 golpes, técnica cualquiera del nivel
/// (y del nivel anterior, para variar).
Combo generarCombo(TipoRound tipo, NivelCombos nivel, Random rnd) {
  final pool = <List<Object>>[
    ..._base[nivel]!,
    if (nivel != NivelCombos.basico)
      ..._base[NivelCombos.values[nivel.index - 1]]!,
  ];
  bool corto(List<Object> c) => c.whereType<int>().length <= 3;
  final filtrado = switch (tipo) {
    TipoRound.velocidad => pool.where(corto).toList(),
    TipoRound.potencia =>
      _base[NivelCombos.basico]!.where((c) => c.length <= 2).toList(),
    _ => pool,
  };
  final lista = filtrado.isEmpty ? pool : filtrado;
  return Combo(lista[rnd.nextInt(lista.length)]);
}

/// Cuándo cantar dentro de un round: cada [TipoRound.cadaSeg] segundos,
/// dejando 3 s al empezar y callando en los últimos 10 (ahí se pide todo).
List<int> segundosDeLlamada(TipoRound tipo, int roundSeg, {int ultimos = 10}) {
  if (tipo.cadaSeg == 0) return const [];
  final res = <int>[];
  for (var t = 3; t < roundSeg - ultimos; t += tipo.cadaSeg) {
    res.add(t);
  }
  return res;
}
