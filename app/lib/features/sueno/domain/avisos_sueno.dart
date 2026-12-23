/// Avisos de Sueño para Hoy y la meta de sueño para Mis metas. Puro.
library;

import '../../../core/comandos/fechas_es.dart' show ahoraLima;
import 'horario_sueno.dart';
import 'registro_sueno.dart';

/// Qué hace el botón del aviso.
enum AccionSueno {
  meVoyADormir,
  yaEstoyDespierto,

  /// Falta la hora de dormir de anoche: abre Sueño para completarla.
  completarNoche,
}

/// Un aviso de Sueño para "Lo importante hoy" (se traduce a `AvisoHoy`).
class AvisoSueno {
  const AvisoSueno({
    required this.id,
    required this.titulo,
    required this.detalle,
    required this.accion,
    required this.prioridad,
  });

  final String id;
  final String titulo;
  final String detalle;
  final AccionSueno accion;

  /// Más alto = más urgente.
  final int prioridad;

  String get textoAccion => switch (accion) {
    AccionSueno.meVoyADormir => 'Me voy a dormir',
    AccionSueno.yaEstoyDespierto => 'Ya estoy despierto',
    AccionSueno.completarNoche => 'Completar',
  };
}

/// Desde cuánto antes de la hora de dormir aparece "Hora de dormir" en Hoy,
/// y hasta cuánto después sigue (si no tocó el botón).
const Duration kVentanaNocheAntes = Duration(minutes: 60);
const Duration kVentanaNocheDespues = Duration(hours: 3);

/// Cuánto tiempo después de la alarma sigue "Ya estoy despierto".
const Duration kVentanaManana = Duration(hours: 3);

/// Cuánto tiempo después de levantarse sigue "¿A qué hora te dormiste?".
const Duration kVentanaCompletar = Duration(hours: 14);

List<AvisoSueno> avisosSueno({
  required HorarioSueno horario,
  required List<NocheSueno> noches,
  required DateTime ahora,
}) {
  final porDia = {for (final n in noches) n.noche: n};
  final out = <AvisoSueno>[];
  final hoy = _soloDia(ahoraLima(ahora));

  // Mañana: la noche de ayer terminó hace poco, sonó la alarma y no confirmó.
  final anoche = horario.nocheDe(hoy.subtract(const Duration(days: 1)));
  if (anoche.alarma &&
      !ahora.isBefore(anoche.fin) &&
      ahora.isBefore(anoche.fin.add(kVentanaManana)) &&
      porDia[anoche.diaLima]?.despertado == null) {
    out.add(
      AvisoSueno(
        id: 'sueno-despierto-${fechaIso(anoche.diaLima)}',
        titulo: 'Ya tienes que levantarte',
        detalle:
            'Sonó a las ${horaAmPm(minutoLima(anoche.fin))}. Confírmalo y '
            'cuento tus horas.',
        accion: AccionSueno.yaEstoyDespierto,
        prioridad: 90,
      ),
    );
  }

  // Mañana: confirmó que despertó pero falta a qué hora se durmió (tocó
  // "Ya estoy despierto" en la alarma, el widget o la notificación sin
  // haber tocado "Me voy a dormir"). Sin esa hora no se cuentan sus horas.
  final ayer = porDia[hoy.subtract(const Duration(days: 1))];
  final desp = ayer?.despertado;
  if (ayer != null &&
      desp != null &&
      ayer.acostado == null &&
      !ahora.isBefore(desp) &&
      ahora.difference(desp) < kVentanaCompletar) {
    out.add(
      AvisoSueno(
        id: 'sueno-completar-${fechaIso(ayer.noche)}',
        titulo: '¿A qué hora te dormiste?',
        detalle:
            'Te levantaste a las ${horaAmPm(minutoLima(desp))}. Dime a '
            'qué hora te dormiste y cuento tus horas.',
        accion: AccionSueno.completarNoche,
        prioridad: 80,
      ),
    );
  }

  // Noche: se acerca (o ya pasó) la hora de dormir y no tocó el botón.
  for (final delta in const [-1, 0]) {
    final n = horario.nocheDe(hoy.add(Duration(days: delta)));
    final desde = n.inicio.subtract(kVentanaNocheAntes);
    final hasta = n.inicio.add(kVentanaNocheDespues);
    if (ahora.isBefore(desde) || !ahora.isBefore(hasta)) continue;
    if (porDia[n.diaLima]?.acostado != null) continue;
    final h = horaAmPm(minutoLima(n.inicio));
    final falta = n.inicio.difference(ahora);
    out.add(
      AvisoSueno(
        id: 'sueno-dormir-${fechaIso(n.diaLima)}',
        titulo: 'Hora de dormir',
        detalle: falta.isNegative
            ? 'Eran las $h. Mientras antes, mejor: mañana lo sientes.'
            : 'A las $h a la cama, en ${duracionTexto(falta)}.',
        accion: AccionSueno.meVoyADormir,
        prioridad: falta.isNegative ? 70 : 60,
      ),
    );
  }
  return out;
}

DateTime _soloDia(DateTime p) => DateTime.utc(p.year, p.month, p.day);

/// Lunes (día de Lima) de la semana de [diaLima].
DateTime lunesDe(DateTime diaLima) {
  final d = _soloDia(diaLima);
  return d.subtract(Duration(days: d.weekday - 1));
}

/// Cómo va la meta "Dormir 7-8 h" esta semana (lunes a domingo, por la noche
/// que empieza cada día).
class ProgresoMetaSueno {
  const ProgresoMetaSueno({
    required this.cumplidas,
    required this.transcurridas,
    required this.racha,
  });

  /// Noches cumplidas de esta semana.
  final int cumplidas;

  /// Noches de esta semana que ya terminaron.
  final int transcurridas;
  final int racha;

  double get progreso => cumplidas / 7;

  /// Le faltan noches que ya no puede recuperar para llegar a 5 de 7.
  bool get enRiesgo => (7 - transcurridas) + cumplidas < 5;

  /// Va por debajo de 5 de 7 en lo transcurrido.
  bool get atrasada => transcurridas > 0 && cumplidas / transcurridas < 5 / 7;
}

ProgresoMetaSueno progresoMetaSueno(
  List<NocheSueno> noches,
  HorarioSueno h,
  DateTime ahora,
) {
  final hoy = _soloDia(ahoraLima(ahora));
  final lunes = lunesDe(hoy);
  var cumplidas = 0;
  var transcurridas = 0;
  final porDia = {for (final n in noches) n.noche: n};
  for (var i = 0; i < 7; i++) {
    final dia = lunes.add(Duration(days: i));
    final prog = h.nocheDe(dia);
    if (!prog.fin.isAfter(ahora)) {
      transcurridas++;
      final n = porDia[dia];
      if (n != null && nocheCumplida(n, h)) cumplidas++;
    }
  }
  return ProgresoMetaSueno(
    cumplidas: cumplidas,
    transcurridas: transcurridas,
    racha: racha(noches, h, ahora),
  );
}

/// Título de la meta, con el horario de hoy: "Dormir 7-8 h, de 10 pm a 6 am".
String tituloMetaSueno(HorarioSueno h, DateTime ahora) {
  final n = h.nocheDe(_soloDia(ahoraLima(ahora)));
  return 'Dormir 7-8 h, de ${horaAmPm(minutoLima(n.inicio))} a '
      '${horaAmPm(minutoLima(n.fin))}';
}
