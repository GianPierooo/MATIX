import 'perfil.dart';

/// Ajuste de las metas del día cuando entrenas (plan de EJERCICIO o una
/// sesión ya registrada hoy). Puro, sin IA:
/// - kcal extra ≈ minutos × 6 kcal (9 si es box), entre 150 y 500, en
///   múltiplos de 10; van a carbos (energía para entrenar);
/// - proteína +10 % (mínimo 10 g) para recuperar;
/// - agua +500 ml.
class AjusteEntreno {
  const AjusteEntreno({
    required this.kcal,
    required this.proteina,
    this.titulo,
  });

  final int kcal;
  final int proteina;

  /// "Empuje", "Box".
  final String? titulo;

  /// "Hoy entrenas (Box): sumé 270 kcal, 12 g de proteína y 500 ml de agua a
  /// tu meta."
  String get texto =>
      'Hoy entrenas${titulo == null ? '' : ' ($titulo)'}: sumé $kcal kcal, '
      '$proteina g de proteína y 500 ml de agua a tu meta.';
}

AjusteEntreno? ajusteEntreno({
  required bool entrena,
  required MetasNutricion metas,
  int minutos = 0,
  bool intenso = false,
  String? titulo,
}) {
  if (!entrena) return null;
  final min = minutos > 0 ? minutos : 45;
  final kcal = ((min * (intenso ? 9 : 6)).clamp(150, 500) / 10).round() * 10;
  final prot = (metas.proteina * 0.1).round();
  return AjusteEntreno(
    kcal: kcal,
    proteina: prot < 10 ? 10 : prot,
    titulo: titulo,
  );
}

/// Las metas con el ajuste sumado (sin ajuste, las mismas).
MetasNutricion metasConEntreno(MetasNutricion m, AjusteEntreno? a) {
  if (a == null) return m;
  return MetasNutricion(
    kcal: m.kcal + a.kcal,
    proteina: m.proteina + a.proteina,
    carbos: m.carbos + (a.kcal / 4).round(),
    grasa: m.grasa,
    aguaMl: m.aguaMl + 500,
    mantenimiento: m.mantenimiento,
    calculada: m.calculada,
  );
}
