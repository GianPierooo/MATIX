/// El plan de "dormir más temprano" (Sueño, `ajusteSueno`) aplicado a los
/// avisos: mientras la meta de esta noche es más tarde que tu hora guardada,
/// el silencio de sueño empieza en la meta (antes estás despierto y lo que
/// cae entre las dos horas debe sonar) y la rutina de la noche se arma para
/// la meta. Puro.
library;

import '../../../core/notificaciones/plan_avisos.dart' show FranjaSueno;
import '../../sueno/domain/ajuste_sueno.dart';
import '../../sueno/domain/horario_sueno.dart';

/// [franjas] con la noche del plan empezando en su meta (si es más tarde que
/// la hora guardada y antes de despertar). Lo demás, igual.
List<FranjaSueno> franjasConMeta(List<FranjaSueno> franjas, AjusteSueno? a) {
  if (a == null || !a.metaHoy.isAfter(a.objetivo)) return franjas;
  return [
    for (final f in franjas)
      f.inicio == a.objetivo && a.metaHoy.isBefore(f.fin)
          ? (inicio: a.metaHoy, fin: f.fin)
          : f,
  ];
}

/// La noche con la hora de dormir de la meta (para armar la rutina: "En una
/// hora a dormir" y "Hora de ir a la cama" según la meta y no las 10 pm).
NocheProgramada nocheConMeta(NocheProgramada n, AjusteSueno? a) {
  if (a == null ||
      n.inicio != a.objetivo ||
      !a.metaHoy.isAfter(n.inicio) ||
      !a.metaHoy.isBefore(n.fin)) {
    return n;
  }
  return NocheProgramada(
    diaLima: n.diaLima,
    inicio: a.metaHoy,
    fin: n.fin,
    alarma: n.alarma,
  );
}
