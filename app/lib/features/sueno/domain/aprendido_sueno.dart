/// Lo que Sueño aprende de ti, con el aprendizaje común (`core/aprender`,
/// docs/Aprender_Sin_IA.md): la hora en que sueles acostarte. De ella sale la
/// meta de cada noche del plan gradual. Puro.
///
/// Lo aprendido solo sugiere: nunca mueve tu objetivo ni tu alarma. Si lo
/// pausas, el plan gradual se detiene y la rutina va a tu hora guardada; si
/// lo olvidas, vuelve a contar desde las noches de después.
library;

import '../../../core/aprender/memoria.dart';
import '../../../core/aprender/motor.dart';
import '../../../core/aprender/sabido.dart';
import 'ajuste_sueno.dart';
import 'horario_sueno.dart' show horaAmPm, minutoLima;
import 'registro_sueno.dart';

/// La hora en que sueles acostarte.
const temaAcostarse = Tema(AreaAprender.sueno, 'hora', 'acostarse');

/// Las noches que valen para aprender: null si Sueño está en pausa; sin las
/// de antes de que lo olvidaras.
List<NocheSueno>? nochesParaAprender(List<NocheSueno> noches, Memoria m) {
  if (m.estaPausada(AreaAprender.sueno)) return null;
  final desde = m.olvidadoDesde(temaAcostarse);
  if (desde == null) return noches;
  return [
    for (final n in noches)
      if (n.acostado == null || n.acostado!.isAfter(desde)) n,
  ];
}

/// "cerca de las 11:30 pm", pero "cerca de la 1 am".
String cercaDe(int minuto) {
  final h12 = (minuto ~/ 60) % 12;
  return '${h12 == 1 ? 'cerca de la' : 'cerca de las'} ${horaAmPm(minuto)}';
}

/// Para "Lo que Matix sabe de ti": la hora típica del plan, con el porqué.
/// No se corrige a mano (sale de tus noches); se olvida o se pausa.
List<Sabido> sabidoSueno(AjusteSueno? plan) {
  if (plan == null) return const [];
  final tipica = minutoLima(plan.tipica);
  final meta = minutoLima(plan.metaHoy);
  return [
    Sabido(
      id: temaAcostarse.clave,
      area: AreaAprender.sueno,
      texto: 'Estos días te acuestas ${cercaDe(tipica)}',
      porque:
          'La hora del medio de tus últimas noches. Con ella armo la meta '
          'de cada noche (hoy, ${horaAmPm(meta)}); tu objetivo no cambia',
      tema: temaAcostarse,
      valor: '$tipica',
    ),
  ];
}
