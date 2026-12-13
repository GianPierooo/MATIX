import '../../../core/comandos/fechas_es.dart';
import 'alimento.dart';
import 'atajos.dart';
import 'metas_dia.dart';
import 'perfil.dart';
import 'registro.dart';
import 'resumen_dia.dart';

/// Ayuda para llegar a las metas, sin IA: con lo que tú comes.

/// Una idea para cubrir la proteína que falta: un alimento de los tuyos, con
/// tu porción de siempre.
class IdeaProteina {
  const IdeaProteina(this.atajo, this.proteina);
  final AtajoAlimento atajo;
  final double proteina;
}

class SugerenciaProteina {
  const SugerenciaProteina({required this.faltaG, required this.ideas});
  final int faltaG;
  final List<IdeaProteina> ideas;

  /// "Te faltan 40 g de proteína. Por ejemplo: pechuga a la plancha (1
  /// filete, 35 g) o yogur griego (1 vaso, 15 g)."
  String get texto {
    final base = 'Te faltan $faltaG g de proteína.';
    if (ideas.isEmpty) return base;
    final lista = ideas
        .map(
          (i) =>
              '${i.atajo.alimento.nombre.toLowerCase()} '
              '(${i.atajo.porcion.nombre}, ${i.proteina.round()} g)',
        )
        .join(' o ');
    return '$base Por ejemplo: $lista.';
  }
}

/// Si te faltan 15 g de proteína o más, propone hasta [maximo] alimentos de
/// tus recientes y favoritos (o, si no tienes, del catálogo con proteína
/// alta) que den al menos 8 g en tu porción, los más "proteicos por kcal"
/// primero. null si no falta o ya es de noche y queda poco.
SugerenciaProteina? sugerenciaProteina({
  required double proteinaHoy,
  required int metaProteina,
  required List<RegistroComida> historial,
  required List<Alimento> catalogo,
  required DateTime ahora,
  int maximo = 2,
}) {
  final falta = (metaProteina - proteinaHoy).round();
  if (falta < 15) return null;
  final porId = {for (final a in catalogo) a.id: a};
  final ids = <String>[
    ...recientesOrdenados(historial, ahora: ahora, limite: 30),
    for (final a in catalogo)
      if (a.favorito) a.id,
  ];
  if (ids.isEmpty) {
    ids.addAll([
      for (final a in catalogo)
        if (a.etiquetas.contains('proteina_alta')) a.id,
    ]);
  }
  final vistos = <String>{};
  final ideas = <IdeaProteina>[];
  for (final id in ids) {
    if (!vistos.add(id)) continue;
    final a = porId[id];
    if (a == null || a.kcal <= 0) continue;
    final ultima = ultimaPorcion(historial, id);
    final porcion = a.porciones.firstWhere(
      (p) => p.nombre == ultima?.porcion,
      orElse: () => a.porcionPorDefecto,
    );
    final cantidad = ultima?.cantidad ?? 1;
    final m = a.macrosPara(porcion.gramos * cantidad);
    if (m.proteina < 8) continue;
    ideas.add(IdeaProteina(AtajoAlimento(a, porcion, cantidad), m.proteina));
  }
  ideas.sort(
    (x, y) => (y.atajo.alimento.proteina / y.atajo.alimento.kcal).compareTo(
      x.atajo.alimento.proteina / x.atajo.alimento.kcal,
    ),
  );
  return SugerenciaProteina(faltaG: falta, ideas: ideas.take(maximo).toList());
}

/// Los últimos 7 días completos (sin hoy).
class ResumenSemana {
  const ResumenSemana({
    required this.diasRegistrados,
    required this.diasCumplidos,
    required this.kcalPromedio,
    required this.proteinaPromedio,
  });

  final int diasRegistrados;
  final int diasCumplidos;
  final int kcalPromedio;
  final int proteinaPromedio;

  String texto(MetasNutricion m) {
    if (diasRegistrados == 0) {
      return 'Últimos 7 días: no registraste comida. Empieza hoy, con una '
          'sola comida basta.';
    }
    return 'Últimos 7 días: cumpliste $diasCumplidos de 7. Promedio '
        '$kcalPromedio de ${m.kcal} kcal y $proteinaPromedio de '
        '${m.proteina} g de proteína'
        '${diasRegistrados < 7 ? ' (en los $diasRegistrados días que registraste)' : ''}.';
  }
}

ResumenSemana resumenSemana(
  List<RegistroComida> historial,
  MetasNutricion metas,
  DateTime hoy,
) {
  final h = soloDia(hoy);
  final porDia = <DateTime, List<RegistroComida>>{};
  for (final r in historial) {
    final d = soloDia(ahoraLima(r.comidoEn));
    final atras = h.difference(d).inDays;
    if (atras < 1 || atras > 7) continue;
    (porDia[d] ??= []).add(r);
  }
  var kcal = 0.0;
  var prot = 0.0;
  var cumplidos = 0;
  for (final e in porDia.entries) {
    final r = ResumenDia(dia: e.key, registros: e.value, agua: const []);
    kcal += r.total.kcal;
    prot += r.total.proteina;
    if (cumplimientoDia(r, metas, const {}).cumplido) cumplidos++;
  }
  final n = porDia.length;
  return ResumenSemana(
    diasRegistrados: n,
    diasCumplidos: cumplidos,
    kcalPromedio: n == 0 ? 0 : (kcal / n).round(),
    proteinaPromedio: n == 0 ? 0 : (prot / n).round(),
  );
}
