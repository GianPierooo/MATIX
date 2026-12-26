/// Matix en Hoy: cómo está y qué te dice, según la hora y tu día. PURO.
///
/// Sin IA: frases armadas con tus datos (tareas, lo atrasado y lo que toca
/// ahora). La primera frase es la principal; al tocar a Matix rotan.
library;

import '../../tareas/domain/tarea.dart';
import 'hoy.dart';

/// Lo que siente Matix. Decide la pose, la animación y el tono.
enum AnimoMatix {
  /// De mañana: saluda.
  saluda,

  /// De día, con cosas por hacer y nada atrasado.
  atento,

  /// Hay algo de esta semana que se pasó.
  preocupado,

  /// Cerraste todo lo de hoy.
  celebra,

  /// Hora de dormir (22:00 a 5:59 en Lima).
  duerme,
}

class EstadoMatixHoy {
  const EstadoMatixHoy({required this.animo, required this.frases});

  final AnimoMatix animo;

  /// Nunca vacía. La primera es la que se ve al entrar.
  final List<String> frases;
}

String _cuantas(int n, String uno, String varios) =>
    n == 1 ? '1 $uno' : '$n $varios';

/// Corta un título largo para que la frase quepa en dos líneas.
String _corto(String s, [int max = 38]) {
  final t = s.trim();
  return t.length <= max ? t : '${t.substring(0, max - 1).trimRight()}…';
}

EstadoMatixHoy estadoMatixHoy({
  required DateTime ahora,
  required List<Tarea> pendientesHoy,
  required int hechasHoy,
  required Atrasadas atrasadas,
  Siguiente? siguiente,
}) {
  final quedan = pendientesHoy.length;
  final frases = <String>[];

  void sobreLoQueToca() {
    // Lo que toca va primero solo si es pronto (3 h); si no, primero
    // cuántas cosas hay.
    String? toca;
    var pronto = false;
    if (siguiente != null) {
      final cuando = siguiente.cuanto(ahora);
      pronto =
          cuando == 'ahora' ||
          siguiente.inicio.difference(ahora) <= const Duration(hours: 3);
      toca = cuando == 'ahora'
          ? 'Ahora toca: ${_corto(siguiente.titulo)}.'
          : '${_corto(siguiente.titulo)}, $cuando.';
    }
    if (toca != null && pronto) frases.add(toca);
    if (quedan > 0) {
      frases.add(
        hechasHoy > 0
            ? 'Llevas $hechasHoy de ${quedan + hechasHoy} de hoy. Vamos por la que sigue.'
            : 'Hoy tienes ${_cuantas(quedan, 'cosa', 'cosas')}. Empieza por la más corta.',
      );
    }
    if (toca != null && !pronto) frases.add(toca);
  }

  if (esHoraDeDormir(ahora)) {
    frases.add(
      hechasHoy > 0
          ? 'Hoy cerraste ${_cuantas(hechasHoy, 'cosa', 'cosas')}. Ya descansa, mañana seguimos.'
          : 'Ya es hora de descansar. Mañana seguimos.',
    );
    if (quedan > 0) {
      frases.add(
        'Quedaron ${_cuantas(quedan, 'pendiente', 'pendientes')}; mañana las vemos con calma.',
      );
    }
    frases.add('Deja el celular un rato. Dormir bien también cuenta.');
    return EstadoMatixHoy(animo: AnimoMatix.duerme, frases: frases);
  }

  if (quedan == 0 && hechasHoy > 0) {
    frases.add(
      hechasHoy == 1
          ? 'Cerraste lo de hoy. Te ganaste un respiro.'
          : 'Cerraste las $hechasHoy de hoy. Te ganaste un respiro.',
    );
    sobreLoQueToca();
    frases.add('Si se te ocurre algo más, anótalo abajo.');
    return EstadoMatixHoy(animo: AnimoMatix.celebra, frases: frases);
  }

  if (atrasadas.semana.isNotEmpty) {
    final n = atrasadas.semana.length;
    final ultima = atrasadas.semana.last.titulo;
    frases.add(
      n == 1
          ? 'Se te pasó: ${_corto(ultima)}. Muévela a hoy o suéltala.'
          : 'Se te pasaron $n esta semana. La última: ${_corto(ultima)}.',
    );
    sobreLoQueToca();
    return EstadoMatixHoy(animo: AnimoMatix.preocupado, frases: frases);
  }

  sobreLoQueToca();
  if (frases.isEmpty) {
    frases.add('Día libre por ahora. Si algo se te ocurre, anótalo abajo.');
  }
  final manana = tramoDe(ahora) == TramoDia.manana;
  return EstadoMatixHoy(
    animo: manana ? AnimoMatix.saluda : AnimoMatix.atento,
    frases: frases,
  );
}
