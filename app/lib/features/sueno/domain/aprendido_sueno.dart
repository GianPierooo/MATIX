/// La hora en que sueles acostarte, para "Lo que Matix sabe de ti". Puro.
///
/// Es solo informativa: el plan gradual la saca de tus noches registradas y
/// lo pediste tú, así que pausar u olvidar lo aprendido NO lo toca (ni la
/// rutina, ni tu objetivo, ni la alarma). Pausar Sueño la oculta; la X la
/// oculta [kOcultaTras] días.
library;

import '../../../core/aprender/memoria.dart';
import '../../../core/aprender/motor.dart';
import '../../../core/aprender/sabido.dart';
import 'ajuste_sueno.dart';
import 'horario_sueno.dart' show horaAmPm, minutoLima;

/// La hora en que sueles acostarte.
const temaAcostarse = Tema(AreaAprender.sueno, 'hora', 'acostarse');

/// Tras tocar la X, cuánto tiempo no se muestra.
const kOcultaTras = Duration(days: 30);

/// "cerca de las 11:30 pm", pero "cerca de la 1 am".
String cercaDe(int minuto) {
  final h12 = (minuto ~/ 60) % 12;
  return '${h12 == 1 ? 'cerca de la' : 'cerca de las'} ${horaAmPm(minuto)}';
}

/// Para "Lo que Matix sabe de ti": la hora típica del plan, con el porqué.
/// No se corrige a mano (sale de tus noches).
List<Sabido> sabidoSueno(AjusteSueno? plan, Memoria m, DateTime ahora) {
  if (plan == null || m.estaPausada(AreaAprender.sueno)) return const [];
  final oculta = m.olvidadoDesde(temaAcostarse);
  if (oculta != null && ahora.difference(oculta) < kOcultaTras) {
    return const [];
  }
  final tipica = minutoLima(plan.tipica);
  final meta = minutoLima(plan.metaHoy);
  return [
    Sabido(
      id: temaAcostarse.clave,
      area: AreaAprender.sueno,
      texto: 'Estos días te acuestas ${cercaDe(tipica)}',
      porque:
          'La hora del medio de tus últimas noches; con ella va tu plan '
          '(hoy, ${horaAmPm(meta)}). Quitarla de aquí no cambia el plan',
      tema: temaAcostarse,
      valor: '$tipica',
    ),
  ];
}
