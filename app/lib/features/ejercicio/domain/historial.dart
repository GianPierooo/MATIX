/// Historial y progreso: racha, semanas cumplidas, volumen por semana y
/// récords por ejercicio. Puro; días de Lima.
library;

import 'plan_semanal.dart';
import 'progresiones.dart';
import 'sesion.dart';
import '../../../core/formatos.dart';

/// Racha de entrenos según el plan: cuenta los días entrenados hacia atrás y
/// solo se corta cuando un día PLANIFICADO quedó sin entreno. Descansar en un
/// día libre no rompe nada. Hoy, si toca y aún no entrenó, no corta (todavía
/// está a tiempo). Sin plan, cuenta días seguidos con entreno.
int rachaEntrenos(
  Set<DateTime> diasEntrenados,
  PlanSemanal plan,
  DateTime hoyLima,
) {
  final hoy = diaDe(hoyLima);
  final dias = diasEntrenados.map(diaDe).toSet();
  if (dias.isEmpty) return 0;
  final primero = dias.reduce((a, b) => a.isBefore(b) ? a : b);
  final sinPlan = plan.vacioDeEntrenos;
  var racha = 0;
  for (
    var d = hoy;
    !d.isBefore(primero);
    d = d.subtract(const Duration(days: 1))
  ) {
    final entreno = dias.contains(d);
    if (entreno) {
      racha++;
      continue;
    }
    if (d == hoy) continue; // hoy aún está a tiempo
    if (sinPlan || plan.tocaEl(d)) break;
  }
  return racha;
}

/// Semanas seguidas (lunes a domingo) en las que entrenó al menos [meta]
/// veces. La semana en curso cuenta solo si ya la cumplió.
int semanasCumplidas(Set<DateTime> diasEntrenados, int meta, DateTime hoyLima) {
  if (meta <= 0 || diasEntrenados.isEmpty) return 0;
  final porSemana = <DateTime, int>{};
  for (final d in diasEntrenados.map(diaDe).toSet()) {
    final l = lunesDe(d);
    porSemana[l] = (porSemana[l] ?? 0) + 1;
  }
  var lunes = lunesDe(hoyLima);
  var n = 0;
  if ((porSemana[lunes] ?? 0) >= meta) n++;
  while (true) {
    lunes = lunes.subtract(const Duration(days: 7));
    if ((porSemana[lunes] ?? 0) >= meta) {
      n++;
    } else {
      break;
    }
  }
  return n;
}

/// Volumen (repeticiones totales) por semana, de la más vieja a la actual.
List<({DateTime lunes, int reps, int sesiones})> volumenSemanal(
  List<Sesion> sesiones,
  DateTime hoyLima, {
  int semanas = 8,
}) {
  final actual = lunesDe(hoyLima);
  final res = <({DateTime lunes, int reps, int sesiones})>[];
  for (var i = semanas - 1; i >= 0; i--) {
    final l = actual.subtract(Duration(days: 7 * i));
    final fin = l.add(const Duration(days: 7));
    final deSemana = sesiones.where(
      (s) => !s.dia.isBefore(l) && s.dia.isBefore(fin),
    );
    res.add((
      lunes: l,
      reps: deSemana.fold(0, (a, s) => a + s.totalReps),
      sesiones: deSemana.length,
    ));
  }
  return res;
}

/// Entrenos de la semana de [hoyLima] (lunes a hoy).
int entrenosDeLaSemana(Set<DateTime> diasEntrenados, DateTime hoyLima) {
  final l = lunesDe(hoyLima);
  return diasEntrenados
      .map(diaDe)
      .toSet()
      .where((d) => !d.isBefore(l) && !d.isAfter(diaDe(hoyLima)))
      .length;
}

/// Lo mejor de un ejercicio.
class Record {
  const Record({
    required this.ejercicio,
    this.maxReps,
    this.maxSegundos,
    this.maxLastre,
    this.mejorSesionReps,
    this.dia,
  });

  final String ejercicio;
  final int? maxReps;
  final int? maxSegundos;
  final double? maxLastre;

  /// Más repeticiones sumadas en una sola sesión.
  final int? mejorSesionReps;

  /// Cuándo se hizo el último récord.
  final DateTime? dia;

  String get texto {
    final p = <String>[];
    if (maxLastre != null && maxLastre! > 0) {
      p.add('+${_kg(maxLastre!)} kg');
    }
    if (maxReps != null && maxReps! > 0) p.add('$maxReps reps');
    if (maxSegundos != null && maxSegundos! > 0) p.add('$maxSegundos s');
    return p.join(' · ');
  }
}

String _kg(double v) => numeroMatix(v, hastaDecimales: 1);

/// Récords por ejercicio (nombre tal cual se registró).
Map<String, Record> records(List<Sesion> sesiones) {
  final res = <String, Record>{};
  final ordenadas = [...sesiones]..sort((a, b) => a.dia.compareTo(b.dia));
  for (final s in ordenadas) {
    final porEj = <String, int>{};
    for (final x in s.series) {
      porEj[x.ejercicio] = (porEj[x.ejercicio] ?? 0) + (x.reps ?? 0);
      final r = res[x.ejercicio] ?? Record(ejercicio: x.ejercicio);
      var mejora = false;
      int? maxReps = r.maxReps;
      int? maxSeg = r.maxSegundos;
      double? maxLastre = r.maxLastre;
      if ((x.reps ?? 0) > (maxReps ?? 0)) {
        maxReps = x.reps;
        mejora = true;
      }
      if ((x.segundos ?? 0) > (maxSeg ?? 0)) {
        maxSeg = x.segundos;
        mejora = true;
      }
      if ((x.lastreKg ?? 0) > (maxLastre ?? 0)) {
        maxLastre = x.lastreKg;
        mejora = true;
      }
      res[x.ejercicio] = Record(
        ejercicio: x.ejercicio,
        maxReps: maxReps,
        maxSegundos: maxSeg,
        maxLastre: maxLastre,
        mejorSesionReps: r.mejorSesionReps,
        dia: mejora ? s.dia : r.dia,
      );
    }
    for (final e in porEj.entries) {
      final r = res[e.key]!;
      if (e.value > (r.mejorSesionReps ?? 0)) {
        res[e.key] = Record(
          ejercicio: r.ejercicio,
          maxReps: r.maxReps,
          maxSegundos: r.maxSegundos,
          maxLastre: r.maxLastre,
          mejorSesionReps: e.value,
          dia: r.dia,
        );
      }
    }
  }
  return res;
}

/// Los récords que [nueva] rompe frente a lo de antes. Textos listos para el
/// resumen del entreno ("Dominada: 12 reps (antes 10)").
List<String> recordsNuevos(List<Sesion> antes, Sesion nueva) {
  final previos = records(antes);
  final res = <String>[];
  final vistos = <String>{};
  for (final x in nueva.series) {
    if (!vistos.add(x.ejercicio)) continue;
    final deEj = nueva.series.where((s) => s.ejercicio == x.ejercicio);
    final p = previos[x.ejercicio];
    final reps = deEj.map((s) => s.reps ?? 0).fold(0, (a, b) => a > b ? a : b);
    final seg = deEj
        .map((s) => s.segundos ?? 0)
        .fold(0, (a, b) => a > b ? a : b);
    final kg = deEj
        .map((s) => s.lastreKg ?? 0)
        .fold(0.0, (a, b) => a > b ? a : b);
    if (p == null) continue; // primera vez: no es récord, es estreno
    if (kg > 0 && kg > (p.maxLastre ?? 0)) {
      res.add(
        '${x.ejercicio}: +${_kg(kg)} kg (antes ${_kg(p.maxLastre ?? 0)})',
      );
    } else if (reps > 0 && reps > (p.maxReps ?? 0)) {
      res.add('${x.ejercicio}: $reps reps (antes ${p.maxReps ?? 0})');
    } else if (seg > 0 && seg > (p.maxSegundos ?? 0)) {
      res.add('${x.ejercicio}: $seg s (antes ${p.maxSegundos ?? 0})');
    }
  }
  return res;
}

/// La última vez que hizo [ejercicio]: sus series, para mostrar "la vez
/// pasada" y prellenar el contador. Vacío si nunca.
List<SerieRegistrada> ultimaVez(List<Sesion> sesiones, String ejercicio) {
  final ordenadas = [...sesiones]
    ..sort((a, b) {
      final d = b.dia.compareTo(a.dia);
      if (d != 0) return d;
      return (b.inicio ?? b.dia).compareTo(a.inicio ?? a.dia);
    });
  for (final s in ordenadas) {
    final xs = s.series
        .where((x) => x.ejercicio == ejercicio && x.conValor)
        .toList();
    if (xs.isNotEmpty) return xs;
  }
  return const [];
}

/// Cómo va una progresión en el nivel actual, para la tarjeta de Entreno.
enum EstadoProgresion { sinDatos, enCamino, casiSubes, listo, maximo }

class AvanceProgresion {
  const AvanceProgresion({
    required this.progresion,
    required this.nivel,
    required this.valor,
    required this.estado,
  });

  final Progresion progresion;
  final int nivel;

  /// 0..1: qué tan cerca está de la meta del nivel (1 = la cumplió).
  final double valor;
  final EstadoProgresion estado;

  /// Texto corto del estado ("Casi subes", "Sube a Pistol").
  String get etiqueta => switch (estado) {
    EstadoProgresion.sinDatos => 'Sin datos aún',
    EstadoProgresion.enCamino => 'En camino',
    EstadoProgresion.casiSubes => 'Casi subes',
    EstadoProgresion.listo =>
      'Sube a ${progresion.nivel(siguienteNivel(progresion, nivel) ?? nivel).nombre}',
    EstadoProgresion.maximo => 'Nivel máximo',
  };

  /// "Diamante · meta 3 × 15".
  String get detalle {
    final n = progresion.nivel(nivel);
    return '${n.nombre} · meta ${n.metaTexto}';
  }
}

/// Avance en el nivel actual según la ÚLTIMA sesión en que hizo ese nivel:
/// promedio de las mejores series contra la meta. Desde el 80 % es "Casi
/// subes"; si la cumplió, toca subir.
AvanceProgresion avanceProgresion(
  Progresion p,
  int nivel,
  List<Sesion> sesiones,
) {
  final i = nivel.clamp(0, p.ultimo);
  final n = p.nivel(i);
  final ordenadas = [...sesiones]..sort((a, b) => b.dia.compareTo(a.dia));
  List<SerieRegistrada> ultimas = const [];
  for (final s in ordenadas) {
    final xs = s.series
        .where(
          (x) => x.conValor && x.progresion == p.clave && (x.nivel ?? i) == i,
        )
        .toList();
    if (xs.isNotEmpty) {
      ultimas = xs;
      break;
    }
  }
  AvanceProgresion de(double v, EstadoProgresion e) =>
      AvanceProgresion(progresion: p, nivel: i, valor: v, estado: e);
  if (ultimas.isEmpty) {
    return de(
      0,
      siguienteNivel(p, i) == null
          ? EstadoProgresion.maximo
          : EstadoProgresion.sinDatos,
    );
  }
  final hechas = [
    for (final x in ultimas) SerieHecha(reps: x.reps, segundos: x.segundos),
  ];
  final mejores = [...hechas.map((s) => s.valor(n.tipo))]
    ..sort((a, b) => b.compareTo(a));
  var suma = 0.0;
  for (var k = 0; k < n.series; k++) {
    final v = k < mejores.length ? mejores[k] : 0;
    suma += (v / n.meta).clamp(0.0, 1.0);
  }
  final valor = suma / n.series;
  if (cumpleNivel(n, hechas)) {
    return de(
      1,
      siguienteNivel(p, i) == null
          ? EstadoProgresion.maximo
          : EstadoProgresion.listo,
    );
  }
  return de(
    valor,
    valor >= 0.8 ? EstadoProgresion.casiSubes : EstadoProgresion.enCamino,
  );
}

/// Etiqueta corta del día del plan para la semana (cabe en un cuadrito):
/// "Box", o el enfoque de la rutina ("Empuje", "Tirón", "Pierna", "Core").
String etiquetaCortaDia(DiaPlan d, String? nombreRutina, String? enfoque) {
  if (d.tipo == TipoDia.box) return 'Box';
  switch (enfoque) {
    case 'empuje':
      return 'Empuje';
    case 'tiron':
      return 'Tirón';
    case 'piernas':
      return 'Pierna';
    case 'core':
      return 'Core';
    case 'completo':
      return 'Todo';
  }
  final n = (nombreRutina ?? '').trim();
  if (n.isEmpty) return 'Entreno';
  final primera = n.split(RegExp(r'\s+')).first;
  return primera.length > 7 ? primera.substring(0, 6) : primera;
}
