/// El motor común con el que Matix aprende, SIN IA: contar, pesar lo reciente
/// y pedir confirmación. Dart puro. Guía de uso: docs/Aprender_Sin_IA.md.
///
/// La evidencia no se copia: cada área la saca de sus propias tablas (tus
/// movimientos, tus tareas) y aquí solo se cuenta. Lo único que se guarda son
/// tus decisiones (ver `memoria.dart`).
///
/// Ideas de otros, sin copiar código: contar al menos 3 iguales y mirar unos
/// 6 meses (Actual Budget, MIT) y pesar frecuencia con lo reciente (zoxide,
/// MIT; él usa escalones, aquí el peso baja de a pocos).
library;

import 'dart:math' as math;

import 'memoria.dart';

/// De qué trata lo aprendido. [siempreConfirma]: nunca se deja puesto solo,
/// por más seguro que esté.
enum AreaAprender {
  plata('Plata', siempreConfirma: true),
  tareas('Tareas'),
  agenda('Agenda'),
  comida('Comida'),
  entreno('Entreno'),
  sueno('Sueño'),
  avisos('Avisos'),
  chat('Cómo hablas');

  const AreaAprender(this.nombre, {this.siempreConfirma = false});
  final String nombre;
  final bool siempreConfirma;
}

/// Qué se aprende: el área, el dato ('categoria', 'hora') y sobre qué
/// ('wong', 'compra').
class Tema {
  const Tema(this.area, this.que, this.sobre);
  final AreaAprender area;
  final String que;
  final String sobre;

  String get clave => '${area.name}|$que|$sobre';

  @override
  bool operator ==(Object other) => other is Tema && other.clave == clave;
  @override
  int get hashCode => clave.hashCode;
}

enum Gesto {
  /// Pasó: lo hiciste así.
  hecho,

  /// Matix lo propuso y dijiste que sí.
  confirmado,

  /// Matix lo propuso y lo cambiaste o deshiciste.
  deshecho,
}

class Senal {
  const Senal(
    this.tema,
    this.valor,
    this.cuando, {
    DateTime? anotada,
    this.gesto = Gesto.hecho,
  }) : anotada = anotada ?? cuando;

  final Tema tema;
  final String valor;

  /// Cuándo pasó, en hora de pared de Lima (de aquí salen día y franja).
  final DateTime cuando;

  /// El instante en que quedó registrado: con él se compara lo olvidado.
  final DateTime anotada;
  final Gesto gesto;
}

/// El momento para el que se pregunta; lo que no importe, null.
class Momento {
  const Momento({this.diaSemana, this.franja});
  Momento.de(DateTime pared, {bool conFranja = true})
    : this(
        diaSemana: pared.weekday,
        franja: conFranja ? franjaDeHora(pared.hour) : null,
      );

  /// 1 (lunes) a 7.
  final int? diaSemana;
  final String? franja;
}

String franjaDeHora(int h) => h < 5
    ? 'noche'
    : h < 12
    ? 'mañana'
    : h < 19
    ? 'tarde'
    : 'noche';

enum NivelAprender { nada, sugiere, puesto }

/// Los números del motor. Los de fábrica sirven para casi todo.
class Regla {
  const Regla({
    this.ventana = const Duration(days: 180),
    this.mitad = 30,
    this.ultimas = 8,
    this.minSugiere = 2,
    this.minPuesto = 3,
    this.mayoria = 0.7,
    this.tolerancia,
    this.redondeo = 1,
    this.vuelta,
  });

  /// Para horas del día en minutos: dos horas a una hora o menos son "la
  /// misma", se redondea a la media hora y medianoche queda al lado de las
  /// 11 pm.
  const Regla.hora()
    : this(tolerancia: 60, redondeo: 30, vuelta: Duration.minutesPerDay);

  final Duration ventana;

  /// En cuántos días una señal pesa la mitad.
  final int mitad;
  final int ultimas;
  final int minSugiere;
  final int minPuesto;

  /// Cuánto del peso tiene que llevarse el ganador para quedar puesto.
  final double mayoria;

  /// Si no es null, los valores son enteros y estos se juntan si distan esto
  /// o menos.
  final int? tolerancia;
  final int redondeo;

  /// El valor en que el número da la vuelta (24 h).
  final int? vuelta;
}

class Conclusion {
  const Conclusion({
    required this.tema,
    required this.valor,
    required this.nivel,
    required this.confianza,
    required this.veces,
    required this.de,
    this.contexto,
    this.dichoPorTi = false,
  });

  final Tema tema;
  final String valor;
  final NivelAprender nivel;

  /// 0 a 1: cuánto del peso se llevó.
  final double confianza;
  final int veces;
  final int de;

  /// "los martes" o "en la tarde" si solo vale para ese momento.
  final String? contexto;

  /// Lo corregiste tú a mano.
  final bool dichoPorTi;

  bool get puesto => nivel == NivelAprender.puesto;

  /// El porqué, en palabras: "4 de tus últimas 5 veces".
  String get porque {
    if (dichoPorTi) return 'Me lo dijiste tú';
    final base = veces == de
        ? 'Tus últimas $de veces'
        : '$veces de tus últimas $de veces';
    return contexto == null ? base : '$base $contexto';
  }
}

const _dias = [
  'los lunes',
  'los martes',
  'los miércoles',
  'los jueves',
  'los viernes',
  'los sábados',
  'los domingos',
];

/// Lo que Matix sabe de [tema], o null si no hay nada que ofrecer (o si lo
/// pausaste u olvidaste). [evidencia] puede traer señales de otros temas.
Conclusion? concluir(
  Tema tema,
  Iterable<Senal> evidencia, {
  required Memoria memoria,
  required DateTime ahora,
  Momento? momento,
  Regla regla = const Regla(),
}) {
  if (memoria.estaPausada(tema.area)) return null;
  final olvido = memoria.olvidadoDesde(tema);
  final desde = ahora.subtract(regla.ventana);
  bool vale(Senal s) =>
      s.tema == tema &&
      s.cuando.isAfter(desde) &&
      (olvido == null || s.anotada.isAfter(olvido));

  final hechos = evidencia.where(vale).toList()
    ..sort((a, b) => b.cuando.compareTo(a.cuando));
  final gestos = memoria.senales.where(vale).toList();

  final fijo = memoria.fijado(tema);
  if (fijo != null) {
    // Lo que dijiste a mano manda, salvo que lo hayas deshecho dos veces.
    final negado = gestos
        .where(
          (g) =>
              g.gesto == Gesto.deshecho &&
              g.anotada.isAfter(fijo.desde) &&
              _iguales(g.valor, fijo.valor, regla),
        )
        .length;
    if (negado < 2) {
      return Conclusion(
        tema: tema,
        valor: fijo.valor,
        nivel: _tope(tema, NivelAprender.puesto),
        confianza: 1,
        veces: 0,
        de: 0,
        dichoPorTi: true,
      );
    }
  }

  Conclusion? contar(Iterable<Senal> s, [String? contexto]) => _contar(
    tema,
    s.take(regla.ultimas).toList(),
    gestos,
    ahora,
    regla,
    contexto,
  );

  final general = contar(hechos);
  // Si un día o una franja tiene su propia costumbre, clara y distinta, gana.
  final dia = momento?.diaSemana, franja = momento?.franja;
  for (final c in [
    if (dia != null)
      contar(hechos.where((s) => s.cuando.weekday == dia), _dias[dia - 1]),
    if (franja != null)
      contar(
        hechos.where((s) => franjaDeHora(s.cuando.hour) == franja),
        'en la $franja',
      ),
  ]) {
    if (c == null || !c.puesto) continue;
    if (general != null && _iguales(general.valor, c.valor, regla)) {
      if (general.puesto) continue;
    }
    return _conTope(c);
  }
  return general == null ? null : _conTope(general);
}

NivelAprender _tope(Tema t, NivelAprender n) =>
    t.area.siempreConfirma && n == NivelAprender.puesto
    ? NivelAprender.sugiere
    : n;

Conclusion _conTope(Conclusion c) => Conclusion(
  tema: c.tema,
  valor: c.valor,
  nivel: _tope(c.tema, c.nivel),
  confianza: c.confianza,
  veces: c.veces,
  de: c.de,
  contexto: c.contexto,
);

int _distancia(int a, int b, int? vuelta) {
  final d = (a - b).abs();
  return vuelta == null ? d : math.min(d, vuelta - d);
}

bool _iguales(String a, String b, Regla r) {
  final tol = r.tolerancia;
  if (tol == null) return a == b;
  final x = int.tryParse(a), y = int.tryParse(b);
  return x != null && y != null && _distancia(x, y, r.vuelta) <= tol;
}

Conclusion? _contar(
  Tema tema,
  List<Senal> l,
  List<Senal> gestos,
  DateTime ahora,
  Regla r,
  String? contexto,
) {
  if (l.length < r.minSugiere) return null;
  double porEdad(Senal s) {
    final dias = math.max(0, ahora.difference(s.cuando).inHours / 24);
    return math.pow(0.5, dias / r.mitad).toDouble();
  }

  // Pesa el tiempo y también el orden: si cambias de costumbre en algo de
  // todos los días, se nota en pocas veces.
  final peso = {
    for (final (i, s) in l.indexed) s: porEdad(s) * math.pow(0.8, i),
  };

  List<Senal>? mejor;
  var mejorPeso = 0.0;
  for (final c in l) {
    final grupo = [
      for (final s in l)
        if (_iguales(s.valor, c.valor, r)) s,
    ];
    final p = grupo.fold(0.0, (a, s) => a + peso[s]!);
    if (p > mejorPeso + 1e-9) {
      mejor = grupo;
      mejorPeso = p;
    }
  }
  if (mejor == null) return null;
  final total = peso.values.fold(0.0, (a, b) => a + b);
  final valor = r.tolerancia == null
      ? mejor.first.valor
      : _medio(mejor, peso, r);
  final frescura = mejor.fold(0.0, (a, s) => a + porEdad(s));

  // Lo que le dijiste a Matix sobre este valor: un sí borra los no de antes.
  final suyos = gestos.where((g) => _iguales(g.valor, valor, r)).toList()
    ..sort((a, b) => a.anotada.compareTo(b.anotada));
  final si = suyos.lastIndexWhere((g) => g.gesto == Gesto.confirmado);
  final nos = suyos
      .skip(si + 1)
      .where((g) => g.gesto == Gesto.deshecho)
      .toList();
  final despues = nos.isEmpty
      ? mejor.length
      : mejor.where((s) => s.anotada.isAfter(nos.last.anotada)).length;

  final veces = mejor.length;
  final parte = mejorPeso / total;
  final seRepuso = despues >= r.minPuesto;
  final sugiere =
      veces >= r.minSugiere &&
      parte > 0.5 &&
      frescura >= 0.5 &&
      (seRepuso || veces - 2 * nos.length >= r.minSugiere);
  if (!sugiere) return null;
  final puesto =
      (veces >= r.minPuesto || si >= 0) &&
      parte >= r.mayoria &&
      frescura >= 1 &&
      (nos.isEmpty || seRepuso);
  return Conclusion(
    tema: tema,
    valor: valor,
    nivel: puesto ? NivelAprender.puesto : NivelAprender.sugiere,
    confianza: parte,
    veces: veces,
    de: l.length,
    contexto: contexto,
  );
}

/// El valor del medio de un grupo de números, contando el peso.
String _medio(List<Senal> grupo, Map<Senal, double> peso, Regla r) {
  final base = int.parse(grupo.first.valor);
  int desvio(Senal s) {
    var d = int.parse(s.valor) - base;
    final v = r.vuelta;
    if (v != null) {
      if (d > v / 2) d -= v;
      if (d < -v / 2) d += v;
    }
    return d;
  }

  final orden = [...grupo]..sort((a, b) => desvio(a).compareTo(desvio(b)));
  final mitad = orden.fold(0.0, (a, s) => a + peso[s]!) / 2;
  var va = 0.0;
  var medio = desvio(orden.last);
  for (final s in orden) {
    va += peso[s]!;
    if (va >= mitad) {
      medio = desvio(s);
      break;
    }
  }
  var out = ((base + medio) / r.redondeo).round() * r.redondeo;
  final v = r.vuelta;
  if (v != null) out = ((out % v) + v) % v;
  return '$out';
}
