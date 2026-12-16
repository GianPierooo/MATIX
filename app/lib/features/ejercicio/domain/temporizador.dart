/// Temporizadores de Entreno: descanso entre series y rounds de box.
///
/// Se calculan contra el reloj (instante de inicio + duración), no con un
/// contador que se va restando: así siguen exactos con la pantalla apagada o
/// la app en segundo plano, y los avisos se programan como notificaciones
/// locales en los instantes que devuelve [campanasRounds] / el fin del
/// descanso. Puro.
library;

/// Estado del descanso entre series.
class Descanso {
  const Descanso({required this.inicio, required this.duracion});

  final DateTime inicio;
  final Duration duracion;

  DateTime get fin => inicio.add(duracion);

  Duration restante(DateTime ahora) {
    final r = fin.difference(ahora);
    return r.isNegative ? Duration.zero : r;
  }

  bool terminado(DateTime ahora) => !ahora.isBefore(fin);

  /// 0 al empezar, 1 al terminar (para el anillo).
  double progreso(DateTime ahora) {
    if (duracion.inMilliseconds <= 0) return 1;
    final p = ahora.difference(inicio).inMilliseconds / duracion.inMilliseconds;
    return p.clamp(0.0, 1.0);
  }

  /// Suma (o resta) segundos al descanso, sin bajar de "ya".
  Descanso ajustar(DateTime ahora, int segundos) {
    final nueva = duracion + Duration(seconds: segundos);
    final minimo = ahora.difference(inicio);
    return Descanso(inicio: inicio, duracion: nueva < minimo ? minimo : nueva);
  }
}

/// "1:30", "0:05".
String mmss(Duration d) {
  final s = d.inSeconds < 0 ? 0 : d.inSeconds;
  return '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';
}

/// Configuración del temporizador de rounds de box.
class ConfigRounds {
  const ConfigRounds({
    this.roundSeg = 180,
    this.descansoSeg = 60,
    this.rounds = 6,
    this.preparacionSeg = 10,
    this.avisoFinalSeg = 10,
    this.llamadas = 'tecnica',
    this.nivelCombos = 'basico',
  });

  /// Tipo de round para los combos cantados (`TipoRound` en combos.dart).
  final String llamadas;

  /// Nivel de los combos (`NivelCombos`).
  final String nivelCombos;

  final int roundSeg;
  final int descansoSeg;
  final int rounds;

  /// Cuenta regresiva antes del primer round.
  final int preparacionSeg;

  /// Aviso de "últimos N segundos" del round.
  final int avisoFinalSeg;

  Duration get total => Duration(
    seconds:
        preparacionSeg +
        rounds * roundSeg +
        (rounds - 1).clamp(0, 999) * descansoSeg,
  );

  factory ConfigRounds.fromJson(Map<String, dynamic>? j) => j == null
      ? const ConfigRounds()
      : ConfigRounds(
          roundSeg: (j['round_seg'] as num?)?.toInt() ?? 180,
          descansoSeg: (j['descanso_seg'] as num?)?.toInt() ?? 60,
          rounds: (j['rounds'] as num?)?.toInt() ?? 6,
          llamadas: j['llamadas'] as String? ?? 'tecnica',
          nivelCombos: j['nivel_combos'] as String? ?? 'basico',
        );

  Map<String, dynamic> toJson() => {
    'round_seg': roundSeg,
    'descanso_seg': descansoSeg,
    'rounds': rounds,
    'llamadas': llamadas,
    'nivel_combos': nivelCombos,
  };

  ConfigRounds copyWith({
    int? roundSeg,
    int? descansoSeg,
    int? rounds,
    String? llamadas,
    String? nivelCombos,
  }) => ConfigRounds(
    roundSeg: roundSeg ?? this.roundSeg,
    descansoSeg: descansoSeg ?? this.descansoSeg,
    rounds: rounds ?? this.rounds,
    preparacionSeg: preparacionSeg,
    avisoFinalSeg: avisoFinalSeg,
    llamadas: llamadas ?? this.llamadas,
    nivelCombos: nivelCombos ?? this.nivelCombos,
  );
}

enum FaseRound { preparacion, round, descanso, terminado }

class EstadoRounds {
  const EstadoRounds({
    required this.fase,
    required this.round,
    required this.restante,
    required this.duracionFase,
  });

  final FaseRound fase;

  /// Round en curso (1..N). En descanso: el que viene. Terminado: N.
  final int round;
  final Duration restante;
  final Duration duracionFase;

  /// Últimos segundos del round (para ponerlo en rojo y avisar).
  bool ultimos(int seg) => fase == FaseRound.round && restante.inSeconds < seg;

  double get progreso => duracionFase.inMilliseconds <= 0
      ? 1
      : (1 - restante.inMilliseconds / duracionFase.inMilliseconds).clamp(
          0.0,
          1.0,
        );
}

/// Dónde va el temporizador de rounds [transcurrido] después de empezar
/// (las pausas se restan antes de llamar).
EstadoRounds estadoRounds(ConfigRounds c, Duration transcurrido) {
  var t = transcurrido.inMilliseconds;
  if (t < 0) t = 0;
  final prep = c.preparacionSeg * 1000;
  if (t < prep) {
    return EstadoRounds(
      fase: FaseRound.preparacion,
      round: 1,
      restante: Duration(milliseconds: prep - t),
      duracionFase: Duration(milliseconds: prep),
    );
  }
  t -= prep;
  final r = c.roundSeg * 1000;
  final d = c.descansoSeg * 1000;
  for (var i = 1; i <= c.rounds; i++) {
    if (t < r) {
      return EstadoRounds(
        fase: FaseRound.round,
        round: i,
        restante: Duration(milliseconds: r - t),
        duracionFase: Duration(milliseconds: r),
      );
    }
    t -= r;
    if (i == c.rounds) break;
    if (t < d) {
      return EstadoRounds(
        fase: FaseRound.descanso,
        round: i + 1,
        restante: Duration(milliseconds: d - t),
        duracionFase: Duration(milliseconds: d),
      );
    }
    t -= d;
  }
  return EstadoRounds(
    fase: FaseRound.terminado,
    round: c.rounds,
    restante: Duration.zero,
    duracionFase: Duration.zero,
  );
}

/// Rounds completos hechos [transcurrido] después de empezar.
int roundsHechos(ConfigRounds c, Duration transcurrido) {
  final e = estadoRounds(c, transcurrido);
  return switch (e.fase) {
    FaseRound.preparacion => 0,
    FaseRound.round => e.round - 1,
    FaseRound.descanso => e.round - 1,
    FaseRound.terminado => c.rounds,
  };
}

enum TipoCampana { inicioRound, ultimosSegundos, finRound, finTodo }

class Campana {
  const Campana(this.cuando, this.tipo, this.round);
  final DateTime cuando;
  final TipoCampana tipo;
  final int round;

  String get titulo => switch (tipo) {
    TipoCampana.inicioRound => 'Round $round',
    TipoCampana.ultimosSegundos => 'Últimos 10 segundos',
    TipoCampana.finRound => 'Fin del round $round',
    TipoCampana.finTodo => 'Terminaste',
  };

  String get cuerpo => switch (tipo) {
    TipoCampana.inicioRound => 'A darle.',
    TipoCampana.ultimosSegundos => 'Cierra fuerte el round $round.',
    TipoCampana.finRound => 'Descansa, respira.',
    TipoCampana.finTodo => 'Buen trabajo, ya quedó la sesión de box.',
  };
}

/// Todos los avisos de una sesión de rounds que empieza en [inicio]: inicio
/// de cada round, últimos segundos, fin de cada round y fin de todo. El fin
/// del último round es "fin de todo" (no se repite).
List<Campana> campanasRounds(ConfigRounds c, DateTime inicio) {
  final res = <Campana>[];
  var t = inicio.add(Duration(seconds: c.preparacionSeg));
  for (var i = 1; i <= c.rounds; i++) {
    res.add(Campana(t, TipoCampana.inicioRound, i));
    final fin = t.add(Duration(seconds: c.roundSeg));
    if (c.avisoFinalSeg > 0 && c.roundSeg > c.avisoFinalSeg) {
      res.add(
        Campana(
          fin.subtract(Duration(seconds: c.avisoFinalSeg)),
          TipoCampana.ultimosSegundos,
          i,
        ),
      );
    }
    res.add(
      Campana(
        fin,
        i == c.rounds ? TipoCampana.finTodo : TipoCampana.finRound,
        i,
      ),
    );
    t = fin.add(Duration(seconds: c.descansoSeg));
  }
  return res;
}
