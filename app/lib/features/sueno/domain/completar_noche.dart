/// Noches con la hora de levantarse pero sin la de dormir: cuáles faltan y
/// qué horas proponer para completarlas en un toque. PURO.
///
/// Nunca se inventa la hora: estas son solo opciones; cuenta la que él toque.
library;

import 'estimar_dormido.dart';
import 'horario_sueno.dart';
import 'registro_sueno.dart';

/// Una hora para tocar: "11:00 pm · tu horario".
class OpcionHoraDormir {
  const OpcionHoraDormir({required this.en, required this.origen});

  final DateTime en;

  /// De dónde sale: "tu horario", "lo de costumbre", "por tu teléfono".
  final String origen;
}

/// Noches que tienen la hora de levantarse pero no la de dormir, la más
/// nueva primero, sin las que dijo que no recuerda ([omitidas], fechas ISO).
List<NocheSueno> nochesSinHoraDeDormir(
  List<NocheSueno> noches, {
  Set<String> omitidas = const {},
}) {
  final l = [
    for (final n in noches)
      if (n.despertado != null &&
          n.acostado == null &&
          !omitidas.contains(fechaIso(n.noche)))
        n,
  ]..sort((a, b) => b.noche.compareTo(a.noche));
  return l;
}

/// Cuántas horas antes de levantarse como mucho pudo dormirse.
const Duration kNocheMasLarga = Duration(hours: 16);

/// Lo mínimo que tuvo que dormir para que la hora tenga sentido.
const Duration kNocheMasCorta = Duration(hours: 1);

/// Mínimo de noches con hora de dormir para proponer "lo de costumbre".
const int kMinCostumbre = 3;

/// ¿[en] sirve como hora de dormir de [n]? Entre 16 h y 1 h antes de
/// levantarse.
bool horaDormirValida(NocheSueno n, DateTime en) {
  final d = n.despertado;
  if (d == null) return false;
  final antes = d.difference(en);
  return antes >= kNocheMasCorta && antes <= kNocheMasLarga;
}

/// Hasta 3 horas para tocar, en orden: la de su horario, la de costumbre (la
/// mediana de sus noches con hora) y la estimada por el uso del teléfono. Sin
/// repetidas (a menos de 15 min de otra) y solo las que caben en la noche.
List<OpcionHoraDormir> opcionesHoraDormir({
  required NocheSueno noche,
  required HorarioSueno horario,
  required List<NocheSueno> noches,
  DateTime? porTelefono,
}) {
  final candidatas = <OpcionHoraDormir>[
    OpcionHoraDormir(
      en: horario.nocheDe(noche.noche).inicio,
      origen: 'tu horario',
    ),
  ];
  final costumbre = minutoDeCostumbre(noches, sin: noche.noche);
  if (costumbre != null) {
    candidatas.add(
      OpcionHoraDormir(
        en: instanteDeNoche(noche.noche, costumbre),
        origen: 'lo de costumbre',
      ),
    );
  }
  if (porTelefono != null) {
    candidatas.add(
      OpcionHoraDormir(en: porTelefono, origen: 'por tu teléfono'),
    );
  }
  final out = <OpcionHoraDormir>[];
  for (final c in candidatas) {
    if (!horaDormirValida(noche, c.en)) continue;
    final repetida = out.any(
      (o) => o.en.difference(c.en).abs() < const Duration(minutes: 15),
    );
    if (!repetida) out.add(c);
  }
  return out;
}

/// La hora en que suele acostarse (minuto del día en Lima), mediana de las
/// noches con hora; null si tiene menos de [kMinCostumbre]. Las horas de
/// madrugada cuentan después de medianoche (1:00 am va después de 11 pm).
int? minutoDeCostumbre(List<NocheSueno> noches, {DateTime? sin}) {
  final ms = <int>[
    for (final n in noches)
      if (n.acostado != null && n.noche != sin)
        _desdeMediodia(minutoLima(n.acostado!)),
  ]..sort();
  if (ms.length < kMinCostumbre) return null;
  final m = ms[ms.length ~/ 2];
  // Redondeado a 5 min, de vuelta a minuto del día.
  final r = ((m + 2) ~/ 5) * 5;
  return (r + 12 * 60) % (24 * 60);
}

/// Minutos desde el mediodía (0 = 12:00 pm, 720 = 12:00 am).
int _desdeMediodia(int minutoDia) => (minutoDia - 12 * 60) % (24 * 60);

/// Un rato sin tocar el teléfono a partir de este largo ya es el sueño de la
/// noche (no una pausa).
const Duration kHuecoNoche = Duration(hours: 3);

/// Sin la hora de acostarse: a qué hora se durmió según el teléfono. Busca el
/// hueco sin uso más largo de la noche (al menos [kHuecoNoche]) antes de
/// levantarse; se durmió [kLatenciaSueno] después del último uso antes de
/// ese hueco, redondeado a 5 min. Null si no hay un hueco así o si no hay
/// uso antes de él (no se sabe cuándo empezó).
DateTime? estimarDormidoSinAcostarse({
  required DateTime despertado,
  required List<UsoTelefono> usos,
}) {
  final desde = despertado.subtract(kNocheMasLarga);
  final l = [
    for (final u in usos)
      if (u.fin.isAfter(desde) && u.inicio.isBefore(despertado)) u,
  ]..sort((a, b) => a.inicio.compareTo(b.inicio));
  if (l.isEmpty) return null;
  DateTime? mejorFin;
  var mejor = Duration.zero;
  var fin = l.first.fin;
  for (var i = 1; i <= l.length; i++) {
    final sigue = i < l.length ? l[i].inicio : despertado;
    final hueco = sigue.difference(fin);
    if (hueco > mejor) {
      mejor = hueco;
      mejorFin = fin;
    }
    if (i < l.length && l[i].fin.isAfter(fin)) fin = l[i].fin;
  }
  if (mejorFin == null || mejor < kHuecoNoche) return null;
  final t = mejorFin.add(kLatenciaSueno);
  const paso = 5 * 60 * 1000;
  final ms = t.millisecondsSinceEpoch;
  return DateTime.fromMillisecondsSinceEpoch(
    ((ms + paso - 1) ~/ paso) * paso,
    isUtc: true,
  );
}
