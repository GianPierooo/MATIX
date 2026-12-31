/// "Qué hago hoy": la propuesta concreta de Entreno, lista para empezar.
///
/// Parte de una salida al parque (trote y barras) y completa lo que eso no
/// trabaja: empuje, piernas y abdomen, con movilidad, día suave y descanso.
/// Cambia con lo último que hiciste, cómo te sentiste, cuánto dormiste, el
/// tiempo, el lugar y lo que tienes en tu agenda. Son reglas fijas, sin IA;
/// las fuentes están en docs/Ejercicio_Apps_Pro.md.
///
/// Puro y en hora de pared de Lima. Lo que no se sabe no se inventa: se usa
/// un valor prudente y queda dicho en [Propuesta.supuestos].
library;

import '../../sueno/domain/horario_sueno.dart' show duracionTexto;
import 'carrera.dart';
import 'entrenador.dart';
import 'plan_semanal.dart';
import 'progresiones.dart';
import 'rutina.dart';
import 'sesion.dart';

enum Pilar {
  barras('Barras'),
  empuje('Empuje'),
  piernas('Piernas'),
  abdomen('Abdomen');

  const Pilar(this.etiqueta);
  final String etiqueta;
}

enum TipoPropuesta { fuerza, trote, suave, descanso }

enum Lugar { parque, casa }

enum Solo { todo, barras, trote }

/// Lo que ajustas con un toque. Vale por hoy, salvo minutos y lugar, que la
/// app recuerda.
class AjustesHoy {
  const AjustesHoy({
    this.minutos = 30,
    this.lugar = Lugar.parque,
    this.solo = Solo.todo,
    this.cansado = false,
    this.noPuedo = false,
    this.igual = false,
  });

  /// 15, 30 o 45.
  final int minutos;
  final Lugar lugar;
  final Solo solo;
  final bool cansado;

  /// "Hoy no puedo": hoy es descanso y lo que tocaba pasa a mañana.
  final bool noPuedo;

  /// "Entrenar igual" en un día de descanso.
  final bool igual;

  AjustesHoy copyWith({
    int? minutos,
    Lugar? lugar,
    Solo? solo,
    bool? cansado,
    bool? noPuedo,
    bool? igual,
  }) => AjustesHoy(
    minutos: minutos ?? this.minutos,
    lugar: lugar ?? this.lugar,
    solo: solo ?? this.solo,
    cansado: cansado ?? this.cansado,
    noPuedo: noPuedo ?? this.noPuedo,
    igual: igual ?? this.igual,
  );
}

/// Un rato ocupado de tu agenda (pared de Lima).
typedef Ocupado = ({DateTime inicio, DateTime fin, String titulo});

/// Lo que se hizo un día, resumido para decidir.
class DiaHecho {
  const DiaHecho({
    required this.dia,
    this.pilares = const {},
    this.troteMin = 0,
    this.sensacion,
    this.fuerza = false,
    this.exigente = true,
  });

  final DateTime dia;
  final Set<Pilar> pilares;
  final int troteMin;
  final Sensacion? sensacion;
  final bool fuerza;

  /// La movilidad no cansa: no cuenta como día seguido de entreno.
  final bool exigente;
}

const tituloMovilidad = 'Movilidad';

Pilar? pilarDe(String ejercicio, String? progresion) {
  final ms = musculosDe(ejercicio, progresion);
  if (ms.isEmpty) return null;
  return switch (ms.first) {
    Musculo.espalda => Pilar.barras,
    Musculo.pecho || Musculo.hombros => Pilar.empuje,
    Musculo.piernas => Pilar.piernas,
    Musculo.core => Pilar.abdomen,
    Musculo.brazos => null,
  };
}

/// Agrupa las sesiones por día de Lima.
Map<DateTime, DiaHecho> diasHechos(List<Sesion> sesiones) {
  final res = <DateTime, DiaHecho>{};
  for (final s in sesiones) {
    final d = diaDe(s.dia);
    final antes = res[d];
    final movilidad = s.titulo == tituloMovilidad;
    final esFuerza =
        !movilidad &&
        s.tipo == TipoSesion.calistenia &&
        (s.series.isNotEmpty || s.carrera == null);
    res[d] = DiaHecho(
      dia: d,
      pilares: {
        ...?antes?.pilares,
        if (!movilidad)
          for (final x in s.series) ?pilarDe(x.ejercicio, x.progresion),
      },
      troteMin: (antes?.troteMin ?? 0) + (s.carrera?.minutos ?? 0),
      sensacion: _masDura(antes?.sensacion, s.sensacion),
      fuerza: (antes?.fuerza ?? false) || esFuerza,
      exigente: (antes?.exigente ?? false) || !movilidad,
    );
  }
  return res;
}

Sensacion? _masDura(Sensacion? a, Sensacion? b) {
  if (a == null) return b;
  if (b == null) return a;
  return a.index >= b.index ? a : b;
}

class ContextoHoy {
  const ContextoHoy({
    required this.ahora,
    this.sesiones = const [],
    this.niveles = const {},
    this.bloque,
    this.dormido,
    this.ajustes = const AjustesHoy(),
    this.ocupados = const [],
    this.horaDormir,
    this.semanaSuave = false,
    this.planActivo = false,
    this.rutinaPlan,
  });

  final DateTime ahora;
  final List<Sesion> sesiones;
  final Map<String, int> niveles;
  final int? bloque;
  final Duration? dormido;
  final AjustesHoy ajustes;
  final List<Ocupado> ocupados;

  /// Tu hora de dormir de hoy, de tu horario de sueño.
  final DateTime? horaDormir;
  final bool semanaSuave;

  /// Elegiste un plan semanal propio: manda sobre las reglas.
  final bool planActivo;
  final Rutina? rutinaPlan;
}

class Propuesta {
  const Propuesta({
    required this.tipo,
    required this.titulo,
    required this.motivo,
    this.lugar = Lugar.parque,
    this.ida = 0,
    this.vuelta = 0,
    this.ejercicios = const [],
    this.minutosFuerza = 0,
    this.supuestos = const [],
    this.cuando,
    this.rutinaId,
    this.minutosPedidos,
  });

  final TipoPropuesta tipo;
  final String titulo;

  /// Una línea: por qué esto y no otra cosa.
  final String motivo;
  final Lugar lugar;

  /// Minutos de trote antes y después de los ejercicios.
  final int ida;
  final int vuelta;
  final List<EjercicioRutina> ejercicios;
  final int minutosFuerza;

  /// Lo que no sé y asumí con prudencia.
  final List<String> supuestos;

  /// "Tienes libre hasta las 4 pm", si tu agenda dice algo útil.
  final String? cuando;
  final String? rutinaId;

  /// Los minutos usados cuando la agenda obligó a recortar.
  final int? minutosPedidos;

  int get trote => ida + vuelta;
  int get minutos => trote + minutosFuerza;
  bool get descanso => tipo == TipoPropuesta.descanso;
  bool get entrena =>
      tipo == TipoPropuesta.fuerza || tipo == TipoPropuesta.trote;
}

// ---------------------------------------------------------------------------
// Qué toca
// ---------------------------------------------------------------------------

/// Días de fuerza por semana: 3 desde el bloque 2, 2 al empezar.
int metaFuerza(int? bloque) => (bloque ?? 1) >= 2 ? 3 : 2;

/// Días por semana que se busca tocar cada grupo (OMS: 2 o más).
const metaDiasPilar = 2;

/// Días activos por semana antes de proponer descanso completo.
const _maxActivos = 5;

/// Días sin entrenar que ya cuentan como pausa.
const diasPausa = 10;

({TipoPropuesta tipo, String motivo}) decidirTipo(
  Map<DateTime, DiaHecho> hechos,
  DateTime hoy, {
  int? bloque,
}) {
  final dia = diaDe(hoy);
  DiaHecho? hace(int n) => hechos[dia.subtract(Duration(days: n))];
  final previos = hechos.values.where((d) => d.dia.isBefore(dia)).toList();
  if (previos.isEmpty) {
    return (tipo: TipoPropuesta.fuerza, motivo: '');
  }
  var seguidos = 0;
  while (hace(seguidos + 1)?.exigente ?? false) {
    seguidos++;
  }
  if (seguidos >= 3) {
    return (
      tipo: TipoPropuesta.suave,
      motivo:
          'Llevas $seguidos días seguidos: hoy mueves las articulaciones y '
          'recuperas.',
    );
  }
  final ayer = hace(1);
  if (ayer != null && ayer.exigente && ayer.sensacion == Sensacion.duro) {
    return (
      tipo: TipoPropuesta.suave,
      motivo:
          'Ayer te costó bastante: hoy va suave para llegar bien a la '
          'próxima.',
    );
  }
  final lunes = lunesDe(dia);
  final semana = previos.where((d) => !d.dia.isBefore(lunes) && d.exigente);
  final fuerza = semana.where((d) => d.fuerza).length;
  if (semana.length >= _maxActivos) {
    return (
      tipo: TipoPropuesta.descanso,
      motivo:
          'Ya entrenaste ${semana.length} días esta semana. Hoy el cuerpo '
          'asimila el trabajo.',
    );
  }
  if (ayer != null && ayer.fuerza) {
    return (
      tipo: TipoPropuesta.trote,
      motivo:
          'Ayer hiciste fuerza: hoy solo piernas sueltas, sin cargar los '
          'mismos músculos.',
    );
  }
  if (fuerza >= metaFuerza(bloque)) {
    if ((ayer?.troteMin ?? 0) > 0) {
      return (
        tipo: TipoPropuesta.descanso,
        motivo:
            'Ya cumpliste tus $fuerza días de fuerza y ayer trotaste. Hoy '
            'descansas.',
      );
    }
    return (
      tipo: TipoPropuesta.trote,
      motivo:
          'Ya cumpliste tus $fuerza días de fuerza: hoy solo un trote '
          'suave.',
    );
  }
  return (tipo: TipoPropuesta.fuerza, motivo: '');
}

// ---------------------------------------------------------------------------
// Trote
// ---------------------------------------------------------------------------

/// Primer trote registrado: corto y a ritmo de conversación.
const troteInicial = 15;

/// Hasta cuántos minutos trotar hoy: 10 % más que tu trote más largo de los
/// últimos 30 días. (La evidencia del 10 % es sobre distancia; llevarla a
/// minutos es una adaptación prudente.)
({int minutos, bool supuesto}) topeTrote(List<Sesion> sesiones, DateTime hoy) {
  final dia = diaDe(hoy);
  final desde = dia.subtract(const Duration(days: 30));
  final corridas = [
    for (final s in sesiones)
      if (s.carrera != null && !s.dia.isBefore(desde) && !s.dia.isAfter(dia)) s,
  ]..sort((a, b) => b.dia.compareTo(a.dia));
  if (corridas.isEmpty) return (minutos: troteInicial, supuesto: true);
  final ultima = corridas.first;
  final larga = corridas
      .map((s) => s.carrera!.minutos)
      .reduce((a, b) => a > b ? a : b);
  if (dia.difference(diaDe(ultima.dia)).inDays >= diasPausa) {
    return (minutos: (larga * 0.7).round().clamp(5, 60), supuesto: false);
  }
  if (ultima.sensacion == Sensacion.duro) {
    return (
      minutos: (ultima.carrera!.minutos * 0.9).floor().clamp(5, 60),
      supuesto: false,
    );
  }
  return (minutos: (larga * 11 / 10).floor().clamp(8, 60), supuesto: false);
}

// ---------------------------------------------------------------------------
// Ejercicios
// ---------------------------------------------------------------------------

/// Nivel de partida cuando aún no marcaste el tuyo.
int nivelPrudente(String clave, int? bloque) {
  final n = (bloque ?? 1) >= 2
      ? const {'flexion': 2, 'dominada': 2, 'fondo': 2, 'sentadilla': 1}[clave]
      : const {'flexion': 1}[clave];
  return n ?? 0;
}

EjercicioRutina _progresion(
  String clave,
  int series,
  Map<String, int> niveles,
  int? bloque,
) {
  final p = progresionDe(clave)!;
  var i = (niveles[clave] ?? nivelPrudente(clave, bloque)).clamp(0, p.ultimo);
  // Aquí no se propone peso extra: la variante sin lastre anterior.
  while (i > 0 && esLastrado(p, i)) {
    i--;
  }
  final n = p.nivel(i);
  return resolverEjercicio(
    EjercicioRutina(
      nombre: n.nombre,
      tipo: n.tipo,
      progresion: clave,
      series: series,
      repsMin: (n.meta * 0.6).round().clamp(1, 99),
      repsMax: n.meta,
      descansoSeg: switch (clave) {
        'dominada' || 'muscleup' || 'frontlever' => 90,
        'piernascolgado' || 'plancha' => 45,
        _ => 60,
      },
    ),
    {clave: i},
  );
}

int _segundosSerie(EjercicioRutina e) {
  final trabajo = e.tipo == TipoEjercicio.tiempo
      ? e.segundos * (e.porLado ? 2 : 1)
      : (e.porLado ? 60 : 35);
  return trabajo + e.descansoSeg;
}

int _minutosDe(List<EjercicioRutina> xs) =>
    (xs.fold<int>(0, (s, e) => s + e.series * _segundosSerie(e)) / 60).ceil();

/// Lo que menos tocaste en los últimos 7 días va primero.
List<Pilar> pilaresPorDeuda(Map<DateTime, DiaHecho> hechos, DateTime hoy) {
  final desde = diaDe(hoy).subtract(const Duration(days: 7));
  int veces(Pilar p) => hechos.values
      .where((d) => !d.dia.isBefore(desde) && d.pilares.contains(p))
      .length;
  final xs = [Pilar.empuje, Pilar.piernas, Pilar.abdomen];
  final orden = {for (final (i, p) in xs.indexed) p: i};
  return xs..sort((a, b) {
    final v = veces(a).compareTo(veces(b));
    return v != 0 ? v : orden[a]!.compareTo(orden[b]!);
  });
}

List<String> _claves({
  required int n,
  required int cuantos,
  required Lugar lugar,
  required Solo solo,
  required int? bloque,
  required List<Pilar> deuda,
}) {
  final skills = (bloque ?? 1) >= 2;
  final skill = n % 4 == 1 ? 'muscleup' : 'frontlever';
  if (lugar == Lugar.casa) {
    final empuje = skills && n.isOdd ? 'vertical' : 'flexion';
    final otro = empuje == 'vertical' ? 'flexion' : 'vertical';
    final por = {
      Pilar.empuje: empuje,
      Pilar.piernas: 'sentadilla',
      Pilar.abdomen: 'plancha',
    };
    return [
      for (final p in deuda) por[p]!,
      if (skills) otro,
    ].take(cuantos).toList();
  }
  final barras = skills && n.isOdd ? skill : 'dominada';
  final segunda = barras == 'dominada' ? skill : 'dominada';
  if (solo == Solo.barras) {
    return [
      barras,
      'fondo',
      'piernascolgado',
      if (skills) segunda,
    ].take(cuantos).toList();
  }
  final empujes = skills
      ? const ['flexion', 'fondo', 'vertical']
      : const ['flexion', 'fondo'];
  final por = {
    Pilar.empuje: empujes[n % empujes.length],
    Pilar.piernas: 'sentadilla',
    Pilar.abdomen: n.isOdd ? 'plancha' : 'piernascolgado',
  };
  // La técnica exigente va primero, con el cuerpo fresco.
  return [
    barras,
    for (final p in deuda) por[p]!,
    if (skills) segunda,
  ].take(cuantos).toList();
}

const _movilidad = <(String, String)>[
  ('Gato-camello', 'Lento, siguiendo tu respiración.'),
  (
    'Cuclillas profundas sostenidas',
    'Talones al piso; agárrate si hace falta.',
  ),
  ('Flexores de cadera, por lado', 'Glúteo apretado, sin arquear la espalda.'),
  ('Pantorrillas, por lado', 'Rodilla estirada y talón al piso.'),
  ('Apertura de pecho', 'Antebrazo en un poste o la pared, sin dolor.'),
  ('Rotación de espalda, por lado', 'Gira desde el pecho, no desde la cadera.'),
  ('Postura del niño', 'Brazos largos y hombros sueltos.'),
];

List<EjercicioRutina> movilidad(int cuantos) => [
  for (final (nombre, nota) in _movilidad.take(cuantos))
    EjercicioRutina(
      nombre: nombre,
      tipo: TipoEjercicio.tiempo,
      series: 1,
      segundos: nombre.contains('por lado') ? 60 : 45,
      descansoSeg: 10,
      nota: nota,
    ),
];

// ---------------------------------------------------------------------------
// Agenda
// ---------------------------------------------------------------------------

/// El primer rato libre de [minutos] desde [ahora] hasta [limite], dejando
/// 15 min antes y después de cada evento.
({DateTime desde, Ocupado? antes, Ocupado? despues})? ratoLibre(
  DateTime ahora,
  int minutos,
  List<Ocupado> ocupados,
  DateTime limite,
) {
  const margen = Duration(minutes: 15);
  final xs = [...ocupados]..sort((a, b) => a.inicio.compareTo(b.inicio));
  final madruga = diaDe(ahora).add(const Duration(hours: 5, minutes: 30));
  var desde = ahora.isBefore(madruga) ? madruga : ahora;
  Ocupado? antes;
  final dura = Duration(minutes: minutos);
  for (final o in xs) {
    if (!o.fin.isAfter(desde)) continue;
    if (!desde.add(dura).add(margen).isAfter(o.inicio)) {
      return (desde: desde, antes: antes, despues: o);
    }
    final sigue = o.fin.add(margen);
    if (sigue.isAfter(desde)) {
      desde = sigue;
      antes = o;
    }
  }
  if (desde.add(dura).isAfter(limite)) return null;
  return (desde: desde, antes: antes, despues: null);
}

String _hora(DateTime d) =>
    formatoHora(d.hour, d.minute).replaceFirst(':00 ', ' ');

// ---------------------------------------------------------------------------
// La propuesta
// ---------------------------------------------------------------------------

String _lista(List<String> xs) => xs.length < 2
    ? xs.join()
    : '${xs.sublist(0, xs.length - 1).join(', ')} y ${xs.last}';

Propuesta proponerHoy(ContextoHoy c) {
  final a = c.ajustes;
  final hoy = diaDe(c.ahora);
  if (a.noPuedo) {
    return const Propuesta(
      tipo: TipoPropuesta.descanso,
      titulo: 'Hoy no va',
      motivo: 'Tranquilo, no se pierde nada: lo de hoy pasa a mañana.',
    );
  }

  final limite = (c.horaDormir ?? hoy.add(const Duration(hours: 22))).subtract(
    const Duration(minutes: 90),
  );
  if (!a.igual && c.ahora.isAfter(limite)) {
    return _suave(
      a,
      'Ya es tarde para exigirte y dormir bien. Diez minutos suaves y mañana '
      'le das.',
    );
  }

  final hechos = diasHechos(c.sesiones)..remove(hoy);
  var (:tipo, :motivo) = decidirTipo(hechos, hoy, bloque: c.bloque);
  if (c.planActivo) {
    if (c.rutinaPlan != null) {
      tipo = TipoPropuesta.fuerza;
      motivo = 'Es lo que toca hoy en tu plan.';
    } else {
      tipo = TipoPropuesta.descanso;
      motivo = 'Tu plan marca descanso.';
    }
  }

  final muyPoco = c.dormido != null && c.dormido!.inMinutes < 5 * 60;
  final poco = c.dormido != null && c.dormido!.inMinutes < 6 * 60;
  // Lo que pides manda, salvo que casi no hayas dormido.
  final pedido = a.solo != Solo.todo || a.igual;
  if (a.solo == Solo.barras) tipo = TipoPropuesta.fuerza;
  if (a.solo == Solo.trote) tipo = TipoPropuesta.trote;
  if (a.solo == Solo.todo && a.igual && tipo == TipoPropuesta.descanso) {
    tipo = TipoPropuesta.fuerza;
  }
  if (a.solo == Solo.todo && a.igual && tipo == TipoPropuesta.suave) {
    tipo = TipoPropuesta.trote;
  }
  if (tipo == TipoPropuesta.descanso) {
    return Propuesta(tipo: tipo, titulo: 'Hoy descansas', motivo: motivo);
  }
  if (tipo == TipoPropuesta.suave) return _suave(a, motivo);
  if (!pedido && (muyPoco || (poco && a.cansado))) {
    return _suave(
      a,
      'Dormiste ${duracionTexto(c.dormido!)}: hoy suma más moverte suave que '
      'apretar.',
    );
  }
  if (tipo == TipoPropuesta.trote &&
      (a.cansado || a.lugar == Lugar.casa) &&
      a.solo != Solo.trote) {
    return _suave(
      a,
      a.cansado
          ? 'Hoy tocaba trote suave y estás cansado: lo cambio por movilidad.'
          : 'En casa cambio el trote por movilidad: igual recuperas.',
    );
  }

  final supuestos = <String>[
    if (c.dormido == null) 'No sé cuánto dormiste: voy con un día normal.',
  ];

  // Tu agenda: si no entra lo pedido, la versión más larga que sí entra.
  var minutos = a.minutos;
  String? cuando;
  var recorte = false;
  for (final m in {a.minutos, 30, 15}.where((m) => m <= a.minutos)) {
    final r = ratoLibre(c.ahora, m, c.ocupados, limite);
    if (r == null) continue;
    minutos = m;
    recorte = m != a.minutos;
    if (r.antes != null) {
      cuando =
          'Mejor desde las ${_hora(r.desde)}, después de '
          '${r.antes!.titulo}';
    } else if (r.despues != null) {
      cuando = 'Tienes libre hasta las ${_hora(r.despues!.inicio)}';
    }
    break;
  }

  final ligera = a.cansado || poco || c.semanaSuave;
  if (c.planActivo && c.rutinaPlan != null && a.solo == Solo.todo) {
    return _delPlan(c, minutos, ligera, supuestos, cuando);
  }

  final previos = hechos.keys.toList()..sort();
  final pausa = previos.isEmpty ? 0 : hoy.difference(previos.last).inDays;
  final tope = topeTrote([
    for (final s in c.sesiones)
      if (s.dia.isBefore(hoy)) s,
  ], hoy);
  // Cansado o con poco sueño, el trote también baja.
  final topeHoy = ligera ? (tope.minutos * 0.7).round() : tope.minutos;
  if (tipo == TipoPropuesta.trote) {
    if (tope.supuesto) {
      supuestos.add(
        'No tengo trotes tuyos: parto con $troteInicial min. Si te cansas, '
        'camina un rato.',
      );
    }
    final estira = movilidad(3);
    final mEstira = _minutosDe(estira);
    return Propuesta(
      tipo: tipo,
      titulo: 'Trote suave',
      motivo: [
        if (a.solo == Solo.trote)
          'Solo trote, como pediste'
        else if (motivo.isNotEmpty && !a.igual)
          motivo.replaceFirst(RegExp(r'\.$'), '')
        else
          'Un trote suave, que puedas conversar',
        if (recorte) 'con lo que entra en tu día',
      ].join(', ').punto,
      ida: topeHoy.clamp(5, minutos - mEstira),
      ejercicios: estira,
      minutosFuerza: mEstira,
      supuestos: supuestos,
      cuando: cuando,
      minutosPedidos: recorte ? minutos : null,
    );
  }

  // Fuerza: trote de ida, bloque y trote de vuelta.
  final conTrote = a.lugar == Lugar.parque && a.solo != Solo.barras;
  var ida = !conTrote ? 0 : (minutos <= 15 ? 4 : (minutos <= 30 ? 7 : 10));
  var vuelta = !conTrote ? 0 : (minutos <= 15 ? 0 : (minutos <= 30 ? 5 : 9));
  if (ida > topeHoy) ida = topeHoy;
  if (ida + vuelta > topeHoy) vuelta = topeHoy - ida;
  if (vuelta < 3) vuelta = 0;
  if (conTrote && tope.supuesto) {
    supuestos.add('No tengo trotes tuyos: parto corto y a ritmo de charla.');
  }

  final fuerzaPrevias = hechos.values.where((d) => d.fuerza).toList()
    ..sort((x, y) => y.dia.compareTo(x.dia));
  final n = fuerzaPrevias.length;
  final ultima = n == 0 ? null : fuerzaPrevias.first.sensacion;
  final enPausa = pausa >= diasPausa;
  const calentar = 3;
  final segundos = (minutos - ida - vuelta - calentar) * 60;
  final cuantos = (segundos / 200).floor().clamp(2, 5);
  final deuda = pilaresPorDeuda(hechos, hoy);
  final claves = _claves(
    n: n,
    cuantos: cuantos,
    lugar: a.lugar,
    solo: a.solo,
    bloque: c.bloque,
    deuda: deuda,
  );
  final maxSeries = n < 2 || enPausa || ultima == Sensacion.duro ? 2 : 4;
  final series = [for (final _ in claves) 1];
  List<EjercicioRutina> arma() => [
    for (final (i, k) in claves.indexed)
      _progresion(k, series[i], c.niveles, c.bloque),
  ];
  var sube = true;
  while (sube) {
    sube = false;
    for (var i = 0; i < series.length; i++) {
      if (series[i] >= maxSeries) continue;
      series[i]++;
      if (_minutosDe(arma()) * 60 > segundos) {
        series[i]--;
      } else {
        sube = true;
      }
    }
  }
  final facil = ultima == Sensacion.facil && !ligera && !enPausa;
  if (facil && series.first < 5) series.first++;
  final ejercicios = ligera ? versionSuave(arma()) : arma();

  if (claves.any((k) => !c.niveles.containsKey(k))) {
    supuestos.add(
      'No marcaste todos tus niveles: uso una variante prudente. Si te queda '
      'fácil, cámbiala con un toque.',
    );
  }
  if (claves.contains('fondo') &&
      a.lugar == Lugar.parque &&
      ejercicios.any((e) => e.nombre.contains('paralelas'))) {
    supuestos.add('Si no hay paralelas, cambia los fondos por flexiones.');
  }

  final suma = [
    for (final p in deuda)
      if (ejercicios.any((e) => pilarDe(e.nombre, e.progresion) == p))
        p.etiqueta.toLowerCase(),
  ];
  final String porQue;
  if (enPausa) {
    porQue =
        'Pasaron $pausa días desde tu último entreno: vuelves con pocas '
        'series.';
  } else if (poco) {
    porQue = 'Dormiste ${duracionTexto(c.dormido!)}: va la mitad de series.';
  } else if (a.cansado) {
    porQue = 'Estás cansado: va la mitad de series y sin llegar al fallo.';
  } else if (c.semanaSuave) {
    porQue = 'Es tu semana suave: va la mitad de series.';
  } else if (recorte) {
    porQue = 'Tu día está apretado: esta es la versión de $minutos minutos.';
  } else if (a.solo == Solo.barras) {
    porQue = (hechos[hoy.subtract(const Duration(days: 1))]?.fuerza ?? false)
        ? 'Solo barras, como pediste. Ayer hiciste fuerza: no llegues al fallo.'
        : 'Solo barras, como pediste, con fondos y abdomen.';
  } else if (a.igual) {
    porQue = 'Tocaba descanso: si te provoca, dale, sin llegar al fallo.';
  } else if (a.lugar == Lugar.casa) {
    porQue =
        'Sin barras: hoy ${_lista(suma)}. Las barras quedan para el '
        'parque.';
  } else if (ultima == Sensacion.duro) {
    porQue = 'La última te costó: hoy van menos series.';
  } else if (facil) {
    porQue = 'La última te salió fácil: sumo una serie al primer ejercicio.';
  } else if (n == 0) {
    porQue =
        'A tu trote y tus barras les sumo ${_lista(suma)}, que es lo que '
        'les falta.';
  } else {
    porQue =
        'Toca fuerza. Hoy pesa más ${_lista(suma.take(2).toList())}, lo '
        'que menos hiciste estos días.';
  }

  return Propuesta(
    tipo: tipo,
    titulo: a.lugar == Lugar.casa
        ? 'Fuerza en casa'
        : a.solo == Solo.barras
        ? 'Barras'
        : 'Trote y barras',
    motivo: porQue,
    lugar: a.lugar,
    ida: ida,
    vuelta: vuelta,
    ejercicios: ejercicios,
    minutosFuerza: _minutosDe(ejercicios) + calentar,
    supuestos: supuestos,
    cuando: cuando,
    minutosPedidos: recorte ? minutos : null,
  );
}

extension on String {
  String get punto => endsWith('.') ? this : '$this.';
}

Propuesta _suave(AjustesHoy a, String motivo) {
  final xs = movilidad(a.minutos <= 15 ? 5 : 7);
  return Propuesta(
    tipo: TipoPropuesta.suave,
    titulo: tituloMovilidad,
    motivo: motivo,
    lugar: a.lugar,
    ejercicios: xs,
    minutosFuerza: _minutosDe(xs),
  );
}

Propuesta _delPlan(
  ContextoHoy c,
  int minutos,
  bool ligera,
  List<String> supuestos,
  String? cuando,
) {
  final r = c.rutinaPlan!;
  var xs = [for (final e in r.ejercicios) resolverEjercicio(e, c.niveles)];
  final corta = minutos <= 15;
  if (corta) xs = versionCorta(xs);
  if (ligera) xs = versionSuave(xs);
  return Propuesta(
    tipo: TipoPropuesta.fuerza,
    titulo: r.nombre,
    motivo: ligera
        ? 'Es lo de tu plan, con la mitad de series para que recuperes.'
        : corta
        ? 'Es lo de tu plan, en versión corta.'
        : 'Es lo que toca hoy en tu plan.',
    lugar: c.ajustes.lugar,
    ejercicios: xs,
    minutosFuerza: _minutosDe(xs) + 3,
    supuestos: supuestos,
    cuando: cuando,
    rutinaId: r.id,
  );
}

// ---------------------------------------------------------------------------
// La semana
// ---------------------------------------------------------------------------

class DiaSemana {
  const DiaSemana({required this.dia, this.hecho, this.previsto});
  final DateTime dia;

  /// Lo que hiciste (null: nada registrado).
  final DiaHecho? hecho;

  /// Lo que vendría si sigues la propuesta (null en días pasados).
  final TipoPropuesta? previsto;

  String get etiqueta {
    final h = hecho;
    if (h != null) {
      if (!h.exigente) return 'Suave';
      return h.fuerza ? 'Fuerza' : 'Trote';
    }
    return switch (previsto) {
      TipoPropuesta.fuerza => 'Fuerza',
      TipoPropuesta.trote => 'Trote',
      TipoPropuesta.suave => 'Suave',
      TipoPropuesta.descanso => 'Libre',
      null => '',
    };
  }
}

/// Lunes a domingo: lo hecho y lo que vendría. Se recalcula cada día; no es
/// una promesa ni marca faltas.
List<DiaSemana> semanaMatix(
  Map<DateTime, DiaHecho> hechos,
  DateTime ahora, {
  int? bloque,
  TipoPropuesta? tipoHoy,
  PlanSemanal plan = PlanSemanal.vacio,
}) {
  final hoy = diaDe(ahora);
  final lunes = lunesDe(hoy);
  final sim = {...hechos};
  return [
    for (var i = 0; i < 7; i++)
      () {
        final d = lunes.add(Duration(days: i));
        if (hechos[d] != null) return DiaSemana(dia: d, hecho: hechos[d]);
        if (d.isBefore(hoy)) return DiaSemana(dia: d);
        final t = d == hoy && tipoHoy != null
            ? tipoHoy
            : !plan.vacioDeEntrenos
            ? (plan.tocaEl(d) ? TipoPropuesta.fuerza : TipoPropuesta.descanso)
            : decidirTipo(sim, d, bloque: bloque).tipo;
        if (t != TipoPropuesta.descanso) {
          sim[d] = DiaHecho(
            dia: d,
            fuerza: t == TipoPropuesta.fuerza,
            troteMin: t == TipoPropuesta.suave ? 0 : 10,
            exigente: t != TipoPropuesta.suave,
          );
        }
        return DiaSemana(dia: d, previsto: t);
      }(),
  ];
}

class AvanceSemana {
  const AvanceSemana({
    required this.dias,
    required this.troteMin,
    required this.metaTrote,
  });

  /// Días de esta semana en que tocaste cada grupo.
  final Map<Pilar, int> dias;
  final int troteMin;
  final int metaTrote;
}

/// Cómo vas esta semana. La meta de trote sube de a poco desde lo que
/// corriste la semana pasada, hasta 75 min.
AvanceSemana avanceSemana(Map<DateTime, DiaHecho> hechos, DateTime ahora) {
  final lunes = lunesDe(ahora);
  Iterable<DiaHecho> semana(DateTime l) => hechos.values.where(
    (d) => !d.dia.isBefore(l) && d.dia.isBefore(l.add(const Duration(days: 7))),
  );
  int trote(DateTime l) => semana(l).fold(0, (s, d) => s + d.troteMin);
  final pasada = trote(lunes.subtract(const Duration(days: 7)));
  return AvanceSemana(
    dias: {
      for (final p in Pilar.values)
        p: semana(lunes).where((d) => d.pilares.contains(p)).length,
    },
    troteMin: trote(lunes),
    metaTrote: (pasada * 11 / 10).round().clamp(30, 75),
  );
}
