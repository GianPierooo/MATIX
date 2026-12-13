import 'alimento.dart';
import 'guardada.dart';
import 'registro.dart';
import 'resumen_dia.dart';

/// Atajos de un toque para la comida que toca ("más dinámico y simple"):
/// repetir lo de ayer, tus comidas guardadas y lo que más comes a esta hora.
/// Un toque registra con la última porción que usaste y ofrece Deshacer.
/// Determinista, sin IA.
sealed class Atajo {
  const Atajo();

  /// Texto corto del chip.
  String get titulo;
  double get kcal;
}

/// "Lo mismo que ayer" en esta comida.
class AtajoRepetirAyer extends Atajo {
  const AtajoRepetirAyer(this.registros);
  final List<RegistroComida> registros;

  @override
  String get titulo => 'Lo de ayer';

  @override
  double get kcal => registros.fold(0, (s, r) => s + r.macros.kcal);
}

/// Una comida guardada ("Mi desayuno de siempre").
class AtajoGuardada extends Atajo {
  const AtajoGuardada(this.guardada);
  final ComidaGuardada guardada;

  @override
  String get titulo => guardada.nombre;

  @override
  double get kcal => guardada.total.kcal;
}

/// Un alimento con la porción y cantidad que sueles usar.
class AtajoAlimento extends Atajo {
  const AtajoAlimento(this.alimento, this.porcion, this.cantidad);
  final Alimento alimento;
  final Porcion porcion;
  final double cantidad;

  @override
  String get titulo => alimento.nombre;

  @override
  double get kcal => alimento.macrosPara(porcion.gramos * cantidad).kcal;
}

/// Los atajos para [comida], en este orden y sin repetir:
/// 1. "Lo de ayer", si ayer comiste algo en esa comida y hoy aún no.
/// 2. Hasta 2 comidas guardadas de esa comida, las más usadas primero.
/// 3. Lo que más comes a esta hora (recientes), luego tus favoritos.
List<Atajo> atajosRapidos({
  required Comida comida,
  required List<RegistroComida> hoyEnComida,
  required List<RegistroComida> ayerEnComida,
  required List<ComidaGuardada> guardadas,
  required List<Alimento> catalogo,
  required List<RegistroComida> historial,
  required DateTime ahora,
  int maximo = 6,
}) {
  final out = <Atajo>[];
  if (hoyEnComida.isEmpty && ayerEnComida.isNotEmpty) {
    out.add(AtajoRepetirAyer(ayerEnComida));
  }
  final suyas = guardadas.where((g) => g.comida == comida).toList()
    ..sort((a, b) => b.usos.compareTo(a.usos));
  out.addAll(suyas.take(2).map(AtajoGuardada.new));

  final porId = {for (final a in catalogo) a.id: a};
  final yaHoy = {for (final r in hoyEnComida) r.alimentoId};
  final ids = <String>[
    ...recientesOrdenados(historial, ahora: ahora),
    for (final a in catalogo)
      if (a.favorito) a.id,
  ];
  final vistos = <String>{};
  for (final id in ids) {
    if (out.length >= maximo) break;
    if (!vistos.add(id) || yaHoy.contains(id)) continue;
    final a = porId[id];
    if (a == null) continue;
    final ultima = ultimaPorcion(historial, id);
    final porcion = a.porciones.firstWhere(
      (p) => p.nombre == ultima?.porcion,
      orElse: () => a.porcionPorDefecto,
    );
    out.add(AtajoAlimento(a, porcion, ultima?.cantidad ?? 1));
  }
  return out.take(maximo).toList();
}
