import 'alimento.dart';
import 'perfil.dart';
import 'registro.dart';
import 'resumen_dia.dart';

/// Aprender a comer bien sin IA (docs/Nutricion.md, fase N3): la nota del día,
/// los tips y la guía del plato salen de reglas fijas sobre lo registrado.

/// Lo que puede fallar en un día. El orden es la prioridad de la sugerencia
/// (para ganar músculo, primero proteína y comer lo suficiente).
enum Falla {
  proteina,
  kcalBaja,
  comidaSaltada,
  verduras,
  fritos,
  agua,
  kcalAlta,
}

/// Etiquetas que suman (verde) y las que conviene limitar (naranja).
const etiquetasBuenas = {
  'proteina_alta',
  'verduras',
  'fruta',
  'integral',
  'grasa_buena',
};
const etiquetasLimitar = {'frito', 'ultraprocesado'};

class NotaDia {
  const NotaDia({required this.lineas, required this.fallas, this.sugerencia});

  /// Lo que pasó, una idea por línea ("Proteína: 90 de 126 g.").
  final List<String> lineas;
  final List<Falla> fallas;

  /// Una sola sugerencia concreta para mañana (null si todo fue bien).
  final String? sugerencia;

  bool get vacia => lineas.isEmpty;
}

/// Cuántos registros del día llevan alguna de [etiquetas] en el catálogo.
int contarEtiquetas(
  List<RegistroComida> registros,
  Map<String, Alimento> catalogo,
  Set<String> etiquetas,
) => registros.where((r) {
  final a = r.alimentoId == null ? null : catalogo[r.alimentoId];
  return a != null && a.etiquetas.any(etiquetas.contains);
}).length;

/// Las fallas de un día. [conAgua] en false cuando no se sabe el agua (el
/// historial de la semana solo trae comidas).
List<Falla> fallasDelDia(
  ResumenDia r,
  MetasNutricion m,
  Map<String, Alimento> catalogo, {
  bool conAgua = true,
}) {
  if (r.registros.isEmpty) return const [];
  final t = r.total;
  final fallas = <Falla>[];
  if (t.proteina < m.proteina * 0.9) fallas.add(Falla.proteina);
  switch (estadoKcal(t.kcal, m.kcal)) {
    case EstadoKcal.faltaMucho:
      fallas.add(Falla.kcalBaja);
    case EstadoKcal.pasado:
      fallas.add(Falla.kcalAlta);
    case EstadoKcal.enRango:
      break;
  }
  if (_saltadas(r).isNotEmpty) fallas.add(Falla.comidaSaltada);
  if (contarEtiquetas(r.registros, catalogo, const {'verduras'}) == 0) {
    fallas.add(Falla.verduras);
  }
  if (contarEtiquetas(r.registros, catalogo, etiquetasLimitar) >= 2) {
    fallas.add(Falla.fritos);
  }
  if (conAgua && r.aguaMl < m.aguaMl * 0.8) fallas.add(Falla.agua);
  fallas.sort((a, b) => a.index.compareTo(b.index));
  return fallas;
}

List<Comida> _saltadas(ResumenDia r) => [
  for (final c in const [Comida.desayuno, Comida.almuerzo, Comida.cena])
    if (r.de(c).isEmpty) c,
];

/// La nota de un día ya cerrado (o de hoy, como va hasta ahora).
NotaDia notaDelDia(
  ResumenDia r,
  MetasNutricion m,
  Map<String, Alimento> catalogo,
) {
  if (r.registros.isEmpty) {
    return const NotaDia(lineas: [], fallas: []);
  }
  final t = r.total;
  final fallas = fallasDelDia(r, m, catalogo);
  final kcal = t.kcal.round();
  final prot = t.proteina.round();
  final lineas = <String>[
    switch (estadoKcal(t.kcal, m.kcal)) {
      EstadoKcal.enRango => 'Calorías: $kcal de ${m.kcal}. Llegaste a tu meta.',
      EstadoKcal.pasado =>
        'Calorías: $kcal de ${m.kcal}. Te pasaste ${kcal - m.kcal}.',
      EstadoKcal.faltaMucho =>
        'Calorías: $kcal de ${m.kcal}. Te faltaron ${m.kcal - kcal}.',
    },
    fallas.contains(Falla.proteina)
        ? 'Proteína: $prot de ${m.proteina} g. '
              'Te faltaron ${m.proteina - prot} g.'
        : 'Proteína: $prot de ${m.proteina} g. Bien ahí.',
  ];
  final saltadas = _saltadas(r);
  if (saltadas.isNotEmpty) {
    lineas.add(
      'Sin registrar: ${saltadas.map((c) => c.etiqueta.toLowerCase()).join(', ')}.',
    );
  }
  final verduras = contarEtiquetas(r.registros, catalogo, const {'verduras'});
  final frutas = contarEtiquetas(r.registros, catalogo, const {'fruta'});
  lineas.add('Verduras: ${_veces(verduras)}. Fruta: ${_veces(frutas)}.');
  final fritos = contarEtiquetas(r.registros, catalogo, etiquetasLimitar);
  if (fritos > 0) {
    lineas.add('Fritos o ultraprocesados: ${_veces(fritos)}.');
  }
  lineas.add('Agua: ${r.aguaMl} de ${m.aguaMl} ml.');
  return NotaDia(
    lineas: lineas,
    fallas: fallas,
    sugerencia: fallas.isEmpty
        ? null
        : sugerenciaPara(fallas.first, r, m, saltadas),
  );
}

String _veces(int n) => switch (n) {
  0 => 'ninguna vez',
  1 => '1 vez',
  _ => '$n veces',
};

/// Una sugerencia concreta, con números, para la falla más importante.
String sugerenciaPara(
  Falla f,
  ResumenDia r,
  MetasNutricion m, [
  List<Comida> saltadas = const [],
]) {
  final t = r.total;
  switch (f) {
    case Falla.proteina:
      final falta = (m.proteina - t.proteina).round();
      if (falta <= 25) {
        // Un huevo de 50 g trae unos 6 g de proteína.
        final huevos = (falta / 6).ceil().clamp(1, 4);
        return 'Te faltaron $falta g de proteína: mañana suma $huevos '
            '${huevos == 1 ? 'huevo' : 'huevos'} al desayuno.';
      }
      return 'Te faltaron $falta g de proteína: mañana suma una pechuga de '
          'pollo (unos 30 g) al almuerzo y un yogur griego en el snack.';
    case Falla.kcalBaja:
      final falta = m.kcal - t.kcal.round();
      return 'Te faltaron $falta kcal para subir de peso: mañana suma un '
          'batido de avena con plátano y leche (unas 350 kcal) o un puñado '
          'de maní (unas 175 kcal) entre comidas.';
    case Falla.comidaSaltada:
      final c = saltadas.isEmpty ? Comida.desayuno : saltadas.first;
      return switch (c) {
        Comida.desayuno =>
          'No te saltes el desayuno: aunque sea pan con huevo y un plátano '
              'ya suma unas 400 kcal.',
        Comida.almuerzo =>
          'No te saltes el almuerzo: un menú con su segundo te da casi un '
              'tercio de lo que necesitas.',
        _ =>
          'No te saltes la cena: algo simple como pollo con arroz y '
              'ensalada cierra bien el día.',
      };
    case Falla.verduras:
      return 'No hubo verduras: mañana pon media porción de ensalada o '
          'verduras salteadas al lado del almuerzo.';
    case Falla.fritos:
      return 'Hubo varios fritos o ultraprocesados: mañana cambia uno por '
          'algo sancochado, al horno o a la plancha.';
    case Falla.agua:
      return 'Te faltó agua: toma un vaso con cada comida y deja una botella '
          'a la vista.';
    case Falla.kcalAlta:
      return 'Te pasaste de tu meta: de vez en cuando está bien. Mañana '
          'vuelve a tu rango sin compensar con hambre.';
  }
}

/// Un tip corto. [falla] null es un tip general.
class Tip {
  const Tip(this.texto, [this.falla]);
  final String texto;
  final Falla? falla;
}

/// La falla que más se repitió en los días con registros (null si ninguna).
Falla? fallaDeLaSemana(Iterable<List<Falla>> dias) {
  final cuenta = <Falla, int>{};
  for (final d in dias) {
    for (final f in d) {
      cuenta[f] = (cuenta[f] ?? 0) + 1;
    }
  }
  if (cuenta.isEmpty) return null;
  final orden = cuenta.keys.toList()
    ..sort((a, b) {
      final c = cuenta[b]!.compareTo(cuenta[a]!);
      return c != 0 ? c : a.index.compareTo(b.index);
    });
  return orden.first;
}

/// El tip de [dia]: de la falla de la semana si hay, si no uno general. Cambia
/// cada día y es estable durante el día.
Tip tipDelDia(DateTime dia, Falla? falla) {
  final grupo = falla == null
      ? tips.where((t) => t.falla == null).toList()
      : tips.where((t) => t.falla == falla).toList();
  final lista = grupo.isEmpty ? tips : grupo;
  final n = DateTime.utc(
    dia.year,
    dia.month,
    dia.day,
  ).difference(DateTime.utc(2026)).inDays;
  return lista[n % lista.length];
}

/// Tips curados por nosotros, en tú peruano y sin emojis. Información general
/// de alimentación, no consejo médico.
const tips = <Tip>[
  // Proteína
  Tip(
    'Pon proteína en cada comida: huevo, pollo, pescado, atún, queso o '
    'menestra.',
    Falla.proteina,
  ),
  Tip(
    'Dos huevos en el desayuno suman unos 12 g de proteína y se hacen en '
    '5 minutos.',
    Falla.proteina,
  ),
  Tip(
    'Una lata de atún en agua trae unos 25 g de proteína y no necesita '
    'cocina.',
    Falla.proteina,
  ),
  Tip(
    'El yogur griego tiene el doble de proteína que el yogur bebible.',
    Falla.proteina,
  ),
  Tip(
    'Las menestras con arroz son proteína barata: lentejas o frejoles dos '
    'veces por semana.',
    Falla.proteina,
  ),
  Tip(
    'Si entrenas, una comida con proteína en las 2 horas siguientes ayuda '
    'a recuperar.',
    Falla.proteina,
  ),
  Tip(
    'Una pechuga de pollo del tamaño de tu palma son unos 30 g de '
    'proteína.',
    Falla.proteina,
  ),
  Tip(
    'El queso fresco en el pan de la mañana suma proteína sin esfuerzo.',
    Falla.proteina,
  ),
  Tip(
    'Reparte la proteína en el día: el cuerpo la aprovecha mejor que si '
    'la comes toda en la cena.',
    Falla.proteina,
  ),
  // Comer lo suficiente
  Tip(
    'Para subir de peso no hace falta comer chatarra: suma porciones un '
    'poco más grandes de lo que ya comes.',
    Falla.kcalBaja,
  ),
  Tip(
    'Un batido de avena, plátano y leche son unas 350 kcal fáciles de '
    'tomar.',
    Falla.kcalBaja,
  ),
  Tip(
    'Un puñado de maní son unas 175 kcal: tenlo a la mano para el snack.',
    Falla.kcalBaja,
  ),
  Tip(
    'Si te llenas rápido, come 4 o 5 veces al día en vez de 2 comidas '
    'grandes.',
    Falla.kcalBaja,
  ),
  Tip(
    'La palta suma calorías buenas: un cuarto son unas 80 kcal.',
    Falla.kcalBaja,
  ),
  Tip(
    'Toma tus líquidos después de comer, no antes: así te entra más '
    'comida.',
    Falla.kcalBaja,
  ),
  Tip(
    'Una cucharada de mantequilla de maní en el pan son unas 95 kcal '
    'más.',
    Falla.kcalBaja,
  ),
  Tip(
    'Pide la porción completa de arroz en el menú: para tu meta suma.',
    Falla.kcalBaja,
  ),
  Tip(
    'Pesarte una vez por semana a la misma hora te dice si estás '
    'comiendo lo suficiente.',
    Falla.kcalBaja,
  ),
  // No saltarse comidas
  Tip(
    'Deja el desayuno listo la noche anterior: avena remojada o pan con '
    'huevo sancochado.',
    Falla.comidaSaltada,
  ),
  Tip(
    'Si no tienes hambre en la mañana, empieza con algo líquido: un '
    'batido o yogur con avena.',
    Falla.comidaSaltada,
  ),
  Tip(
    'Saltarte una comida casi nunca se compensa después: terminas el día '
    'corto de calorías.',
    Falla.comidaSaltada,
  ),
  Tip(
    'Ten un snack fijo en la mochila: plátano, maní o galletas con '
    'queso.',
    Falla.comidaSaltada,
  ),
  Tip(
    'Pon una alarma para almorzar si se te pasa la hora estudiando o '
    'trabajando.',
    Falla.comidaSaltada,
  ),
  Tip(
    'Una cena simple vale más que ninguna: pan con pollo y un vaso de '
    'leche.',
    Falla.comidaSaltada,
  ),
  // Verduras
  Tip(
    'Media porción de ensalada al lado del segundo ya cuenta como '
    'verdura.',
    Falla.verduras,
  ),
  Tip(
    'Las verduras salteadas con un poco de aceite son más fáciles de '
    'comer que crudas.',
    Falla.verduras,
  ),
  Tip(
    'El brócoli sancochado aguanta 3 días en la refri: cocina de una vez '
    'para varios días.',
    Falla.verduras,
  ),
  Tip(
    'En el menú, pide que te pongan ensalada al lado del segundo.',
    Falla.verduras,
  ),
  Tip(
    'Echa tomate y cebolla a tu pan con pollo o atún: es verdura sin '
    'pensarlo.',
    Falla.verduras,
  ),
  Tip(
    'Las verduras dan fibra y llenan poco: para subir de peso, ponlas al '
    'lado, no en lugar del arroz.',
    Falla.verduras,
  ),
  Tip(
    'Una fruta al día como mínimo: plátano, mandarina o papaya son '
    'baratas todo el año.',
    Falla.verduras,
  ),
  // Fritos y ultraprocesados
  Tip(
    'Si pides pollo a la brasa, sácale la piel y cambia la mitad de las '
    'papas por ensalada.',
    Falla.fritos,
  ),
  Tip(
    'La salchipapa es para el antojo, no para el almuerzo de todos los '
    'días.',
    Falla.fritos,
  ),
  Tip(
    'Lo sancochado, al horno o a la plancha tiene menos grasa que lo '
    'frito y llena igual.',
    Falla.fritos,
  ),
  Tip(
    'La gaseosa son calorías vacías: cámbiala por chicha morada o agua '
    'la mayoría de días.',
    Falla.fritos,
  ),
  Tip(
    'Las galletas y los chocolates no son snack de diario: cámbialos por '
    'fruta con maní.',
    Falla.fritos,
  ),
  Tip(
    'Si comes frito en el almuerzo, que la cena sea sancochada.',
    Falla.fritos,
  ),
  Tip(
    'Lee la etiqueta: si tiene muchos octógonos, mejor que sea de vez en '
    'cuando.',
    Falla.fritos,
  ),
  // Agua
  Tip(
    'Un vaso de agua al despertar es el primero de tus vasos del día.',
    Falla.agua,
  ),
  Tip('Toma un vaso de agua con cada comida y ya llevas 4.', Falla.agua),
  Tip('Si entrenas, suma 1 o 2 vasos más ese día.', Falla.agua),
  Tip(
    'Una botella a la vista en tu escritorio hace que tomes sin pensarlo.',
    Falla.agua,
  ),
  Tip(
    'La orina clara es la señal más simple de que estás bien de agua.',
    Falla.agua,
  ),
  Tip(
    'El café y el té también cuentan como líquido, pero el agua sigue '
    'siendo la base.',
    Falla.agua,
  ),
  // Pasarse
  Tip(
    'Pasarte un día no arruina nada: lo que cuenta es el promedio de la '
    'semana.',
    Falla.kcalAlta,
  ),
  Tip(
    'Si te pasas por un antojo, no te saltes la siguiente comida: vuelve '
    'a lo normal.',
    Falla.kcalAlta,
  ),
  Tip(
    'Para subir sin grasa de más, apunta a ganar entre un cuarto y medio '
    'kilo por semana.',
    Falla.kcalAlta,
  ),
  // Generales
  Tip(
    'El método del plato: mitad verduras, un cuarto proteína y un cuarto '
    'carbos. Para subir de peso, carbos un poco más.',
  ),
  Tip(
    'Registrar lo que comes es la mitad del trabajo: lo que se mide, '
    'mejora.',
  ),
  Tip('Cocinar el domingo para 3 días te salva la semana.'),
  Tip(
    'Los carbos no son el enemigo: son la gasolina para entrenar y subir '
    'de peso.',
  ),
  Tip('La avena es carbo integral barato: rinde para muchos desayunos.'),
  Tip('Come despacio: 20 minutos por comida ayudan a que te caiga mejor.'),
  Tip(
    'El menú de 10 a 15 soles suele ser una comida completa: sopa, '
    'segundo y refresco.',
  ),
  Tip('Dormir 7 u 8 horas también es parte de ganar músculo.'),
  Tip(
    'Un plan sencillo que cumples vale más que uno perfecto que '
    'abandonas.',
  ),
  Tip(
    'La quinua tiene más proteína que el arroz: alterna de vez en '
    'cuando.',
  ),
  Tip(
    'Ten siempre huevos, avena, plátanos y atún en casa: con eso armas '
    'varias comidas.',
  ),
  Tip(
    'Las grasas buenas están en la palta, el maní y el pescado: no las '
    'quites.',
  ),
  Tip('Si un día comes mal, el siguiente solo vuelve a tu plan. Sin culpa.'),
];

/// La guía del plato para la pantalla de ayuda.
const guiaDelPlato = <({String parte, String porcion, String ejemplos})>[
  (
    parte: 'Verduras',
    porcion: 'Media parte del plato (un tercio si quieres subir de peso)',
    ejemplos: 'ensalada, brócoli, verduras salteadas, tomate, zanahoria',
  ),
  (
    parte: 'Proteína',
    porcion: 'Un cuarto del plato, del tamaño de tu palma',
    ejemplos: 'pollo, pescado, carne, huevo, atún, queso, menestras',
  ),
  (
    parte: 'Carbos',
    porcion: 'Un cuarto del plato (un tercio para subir de peso)',
    ejemplos: 'arroz, papa, camote, fideos, quinua, pan, choclo',
  ),
  (
    parte: 'Grasa buena',
    porcion: 'Un poco, como acompañante',
    ejemplos: 'palta, maní, aceite de oliva',
  ),
];
