/// Lo que se va a pagar ("mañana pago 80 de internet", "cada mes pago 45 de
/// Netflix") y las metas ("quiero ahorrar 500 para marzo", "leer 12 libros
/// este año"). Solo lee: guardar es de `guardar_cosas`.
///
/// Puro. Si algo indispensable no se dijo queda en null y se pregunta.
library;

import '../../../core/comandos/fechas_ampliadas.dart'
    show FrecuenciaLeida, RecurrenciaLeida;
import '../../../core/comandos/fechas_es.dart' show normFecha;
import '../../../core/comandos/plazo_dicho.dart';
import '../../finanzas/domain/planificacion.dart' show Frecuencia;
import 'cosa.dart';
import 'tiempo.dart' show tiemposDe;

/// «iCloud» se queda como es.
String _mayus(String s) => s.isEmpty || RegExp(r'^\p{Ll}\p{Lu}', unicode: true).hasMatch(s)
    ? s
    : s[0].toUpperCase() + s.substring(1);

/// El nombre con la minúscula con que lo dijo, para ir a mitad de frase.
String nombreEnFrase(String nombre, String dicho) {
  if (nombre.isEmpty) return nombre;
  final x = '${nombre[0].toLowerCase()}${nombre.substring(1)}';
  return dicho.contains(x) ? x : nombre;
}

String _limpio(String s) => s
    .replaceAll(RegExp(r'\s+'), ' ')
    .replaceAll(RegExp(r'^[\s,.;:]+|[\s,.;:]+$'), '')
    .trim();

/// Un trozo de frase que se va recortando, con su versión sin tildes al lado.
class _Frase {
  _Frase(this.texto) : n = normFecha(texto);
  String texto;
  String n;

  bool get pareja => n.length == texto.length;

  void corta(int ini, int fin, [String por = ' ']) {
    texto = texto.replaceRange(ini, fin, por);
    n = n.replaceRange(ini, fin, por);
  }

  RegExpMatch? saca(RegExp re, [String por = ' ']) {
    final m = re.firstMatch(n);
    if (m != null) corta(m.start, m.end, por);
    return m;
  }
}

// ── Pagos ──────────────────────────────────────────────────────────────────

/// Cada cuánto se paga.
class RepitePago {
  const RepitePago(this.frecuencia, {this.cada = 1, this.dia, this.semana});
  final Frecuencia frecuencia;
  final int cada;

  /// "los 5 de cada mes".
  final int? dia;

  /// "cada viernes" (1 = lunes).
  final int? semana;

  /// "cada mes", "cada 2 semanas".
  String get dicho {
    final (uno, varios) = switch (frecuencia) {
      Frecuencia.semanal => ('semana', 'semanas'),
      Frecuencia.anual => ('año', 'años'),
      _ => ('mes', 'meses'),
    };
    return cada == 1 ? 'cada $uno' : 'cada $cada $varios';
  }
}

class PagoDicho {
  const PagoDicho({
    required this.nombre,
    this.monto,
    this.dolares = false,
    this.fecha,
    this.repite,
    this.aPersona = false,
  });

  final String nombre;
  final double? monto;
  final bool dolares;

  /// La próxima vez que toca; null si no la dijo.
  final DateTime? fecha;
  final RepitePago? repite;

  /// "le pago 50 a Luis": puede ser una deuda que ya tiene.
  final bool aPersona;
}

const _monto = r'(?:s/\.?\s*)?(\d{1,3}(?:[.,]\d{3})+|\d+)(?:[.,](\d{1,2}))?(?![\d:])(?:\s*(soles|sol|lucas|dolares|usd))?';
const _dSem = '(lunes|martes|miercoles|jueves|viernes|sabados?|domingos?)';

int? _semana(String? s) => s == null
    ? null
    : const [
            'lunes', 'martes', 'miercoles', 'jueves', 'viernes', 'sabado', //
            'domingo',
          ].indexOf(s.replaceFirst(RegExp(r'(?<=[ao])s$|(?<=domingo)s$'), '')) +
          1;

/// Saca "cada mes", "todos los 5", "mensual"... de la frase.
RepitePago? _repite(_Frase f) {
  RegExpMatch? m;
  m = f.saca(RegExp(
    r'\b(?:el|los|(?:para\s+)?(?:cada|todos\s+los))\s+(?:dias?\s+)?(\d{1,2}|primeros?|fin(?:es)?|ultimos?)(?:\s+dias?)?\s+(?:de\s+(?:cada|todos\s+los)\s+mes(?:es)?|del?\s+mes\b)',
  ));
  m ??= f.saca(RegExp(
    r'\b(?:cada|todos\s+los)\s+(?:dia\s+)?(\d{1,2}|fin(?:es)?\s+de\s+mes)(?!\s*(?:dias|semanas|meses|anos|horas))\b(?:\s+de(?:l)?\s+mes)?',
  ));
  if (m != null) {
    f.saca(RegExp(r'\b(?:cada\s+mes|todos\s+los\s+meses|mensual(?:mente|es)?|al\s+mes)\b'));
    final d = int.tryParse(m[1]!) ?? (m[1]!.startsWith('primer') ? 1 : 31);
    return d < 1 || d > 31 ? null : RepitePago(Frecuencia.mensual, dia: d);
  }
  // "debitan 35 de spotify los 15".
  m = f.saca(RegExp(r'\blos\s+(?:dias\s+)?(\d{1,2}|primeros(?:\s+dias)?)\s*$'));
  if (m != null) {
    final d = int.tryParse(m[1]!) ?? 1;
    if (d >= 1 && d <= 31) return RepitePago(Frecuencia.mensual, dia: d);
  }
  m = f.saca(RegExp('\\b(?:cada|todos\\s+los|los)\\s+$_dSem\\b'));
  if (m != null) f.saca(RegExp(r'\b(?:todas\s+las\s+semanas|cada\s+semana|semanal(?:mente)?)\b'));
  if (m != null) return RepitePago(Frecuencia.semanal, semana: _semana(m[1]));
  if (f.saca(RegExp(
        r'\b(?:(?:cada|todas\s+las)\s+quincenas?|quincenal(?:mente|es)?|cada\s+(?:15|14)\s+dias|cada\s+(?:2|dos)\s+semanas|(?:2|dos)\s+veces\s+al\s+mes)\b',
      )) !=
      null) {
    return const RepitePago(Frecuencia.semanal, cada: 2);
  }
  m = f.saca(RegExp(r'\bcada\s+(\d|dos|tres|cuatro|seis)\s+(semanas|meses|anos)\b'));
  if (m != null) {
    final k = int.tryParse(m[1]!) ?? const {'dos': 2, 'tres': 3, 'cuatro': 4, 'seis': 6}[m[1]]!;
    return RepitePago(
      switch (m[2]) {
        'semanas' => Frecuencia.semanal,
        'meses' => Frecuencia.mensual,
        _ => Frecuencia.anual,
      },
      cada: k < 1 ? 1 : k,
    );
  }
  for (final (re, r) in [
    (r'bimestral(?:mente|es)?', const RepitePago(Frecuencia.mensual, cada: 2)),
    (r'trimestral(?:mente|es)?', const RepitePago(Frecuencia.mensual, cada: 3)),
    (r'semestral(?:mente|es)?', const RepitePago(Frecuencia.mensual, cada: 6)),
    (
      r'(?:cada\s+mes|todos\s+los\s+meses|mes\s+a\s+mes|mensual(?:mente|es)?|(?:una\s+vez\s+)?(?:al|por)\s+mes)',
      const RepitePago(Frecuencia.mensual),
    ),
    (
      r'(?:cada\s+semana|todas\s+las\s+semanas|semanal(?:mente|es)?|(?:a\s+la|por)\s+semana)',
      const RepitePago(Frecuencia.semanal),
    ),
    (
      r'(?:cada\s+ano|todos\s+los\s+anos|anual(?:mente|es)?|(?:una\s+vez\s+)?al\s+ano)',
      const RepitePago(Frecuencia.anual),
    ),
  ]) {
    if (f.saca(RegExp('\\b$re\\b')) != null) return r;
  }
  return null;
}

/// Primera vez que toca a partir de [hoy]; null si solo dijo "cada mes".
DateTime? _primera(RepitePago r, DateTime hoy) {
  if (r.dia != null) return diaDePlazo('el ${r.dia}', hoy);
  if (r.semana != null) {
    return DateTime.utc(hoy.year, hoy.month, hoy.day + (r.semana! - hoy.weekday) % 7);
  }
  return null;
}

/// Verbos con los que se dice que algo se va a pagar. Los del presente ya lo
/// dicen solos; los otros ("pagar la luz") son un pendiente si no traen monto.
final _pagoPresente = RegExp(
  r'\b(?:(?:me|nos|le)\s+(?:l[oa]s?\s+)?)?(?:cargan|toca(?:\s+(?:pagar|cancelar|abonar))?|se\s+(?:me\s+)?(?:van?|pagan?)|(?:van?|pagan?)(?=\s+\d)|yapeo|pago|pagamos|pagare|cancelo|cancelare|abono|abonare|cobran|cobraran|cobra|descuentan|debitan|descontaran|debitaran)\b(?:\s+(?:la\s+cuota|el\s+recibo|el\s+pago)\s+de(?=\s))?',
);
final _pagoPorHacer = RegExp(
  r'\b(?:(?:tengo|tenemos|hay)\s+(?:que|q)\s+|debo\s+|deberia\s+|voy\s+a\s+|vamos\s+a\s+|van\s+a\s+|necesito\s+|falta\s+|me\s+van\s+a\s+)?(?:(?:me|nos|le)\s+)?(?:pagar|cancelar|abonar|yapear|plinear|cobrar(?:me|nos)|descontar(?:me)?|debitar(?:me)?)(?:le|les)?\b',
);
final _vence = RegExp(
  r'\b(?:(?:se\s+)?(?:me\s+)?(?:vencen?|vencera)|(?:me\s+)?(?:llega|viene))\b',
);

/// Ya pasó, entra plata o no habla de un pago.
final _noEsPago = RegExp(
  r'\b(?:pague|pagaron|pagado|pagaste|cancele|abone|gaste|cobre|cobro|(?:me|nos)\s+(?:pagan|paga|pagaran|depositan|deposita|transfieren|van?\s+a\s+(?:pagar|depositar|transferir|yapear|dar|devolver))|sueldo|ahorrar|ahorro|juntar|(?:tengo|hay|voy\s+a)\s+(?:(?:una?|mi|la)\s+)?(?:cita|reunion|clase|vuelo)|alarma|ayer|anoche|anteayer|pasaron|vencio|ya\s+pago|dejar\s+de|objetivo|proposito|meta|\d+\s+veces|(?:me|nos)\s+toco|se\s+cancelo|cancel(?:o|ar|are)\s+(?:(?:el|la|los|las|mi|mis|una?)\s+)?(?:reunion|cita|clase|evento|viaje|pedido|reserva|vuelo|salida|almuerzo|cena|entrenamiento|turno|alarma))\b'
  r'|^(?:crea|crear|agrega|nueva|pon(?:me)?)\s+(?:(?:una?|la|mi)\s+)?(?:nueva\s+)?tarea|^(?:anota|apunta)(?:me)?\s*:|^(?:quien|cuanto|cuando|cuantos|que\s+(?:pago|me|tengo)|donde|como|cual)\b|\?',
);

final _relleno = RegExp(
  r'^(?:[\s,]*(?:y|que|ahi|recuerdame|recordarme|acuerdame|hazme\s+acordar(?:\s+que)?|avisame|anota(?:me)?|apunta(?:me)?|agenda(?:me)?|registra|programa(?:me)?|agrega(?:me)?|pon(?:me)?|oye|matix|porfa|por\s+favor|como|un|unos|son|sera|seran|de|del|por|para|en|es|a|lo|le|les|al|me|se|hay|tengo|yo|pago\s+(?:fijo|programado)|pago|(?:un\s+)?gasto\s+fijo|soles|siempre|solo|tambien|ya|suscripcion|mensualidad|recibo|servicio)(?=[\s,]|$))+',
);
final _rellenoFin = RegExp(
  r'(?:(?:^|[\s,]+)(?:y|que|son|es|de|del|por|para|en|a|lo|le|al|me|se|como|unos|cuesta|sale|viene|esta|a\s+pagar|soles|cada|el|la|toca|mas|o\s+menos|creo|porfa|por\s+favor|fijo|siempre|recuerdame|avisame))+[\s,]*$',
);

String _nombrePago(_Frase f) {
  f.saca(RegExp(r'^[\s,]+'), '');
  f.saca(RegExp(r'\s*[,]?\s*\b(?:para\s+que|porque|si\s+no|sino|antes\s+de\s+que|cuando\s+(?:venga|llegue|termine|pase|acabe|me))(?:\s.*)?$'), '');
  f.saca(RegExp(r'\b(?:si\s+o\s+si|cae|de\s+todas\s+maneras|sin\s+falta)\b'));
  f.saca(RegExp(r'^[\s,]+'), '');
  final ini = _relleno.firstMatch(f.n);
  if (ini != null) f.corta(0, ini.end, '');
  // "el recibo de la luz" es la luz; "la cuota del celular" sí es la cuota.
  for (var i = 0; i < 2; i++) {
    final m = RegExp(
      // «los 50 de internet» sin el monto queda «los de internet».
      r'^\s*(?:(?:el|la|los|las|mi|mis|un|una)\s+)?(?:de\s+)?(?:(?:recibo|pago|mensualidad|servicio|suscripcion|plan)\s+(?:de\s+(?:la\s+|los\s+|las\s+|mi\s+)?|del\s+|a\s+))?(?:(?:el|la|los|las|mi|mis)\s+)?',
    ).firstMatch(f.n);
    if (m != null && m.end < f.n.length) f.corta(0, m.end, '');
  }
  for (var m = _rellenoFin.firstMatch(f.n); m != null; m = _rellenoFin.firstMatch(f.n)) {
    f.corta(m.start, f.n.length, '');
  }
  return _mayus(_limpio(f.texto));
}

/// "mañana pago 80 de internet". null si no es algo por pagar, o si un
/// recordatorio común lo dice mejor (sin monto, con hora, sin cuándo).
/// [previo] es el pago dicho justo antes: "… y 45 de netflix".
PagoDicho? leerPagoFuturo(String texto, DateTime ahora, {PagoDicho? previo, bool sola = false}) {
  final hoy = DateTime.utc(ahora.year, ahora.month, ahora.day);
  final f = _Frase(texto);
  if (!f.pareja || _noEsPago.hasMatch(f.n)) return null;
  f.saca(RegExp(r'\ba\s+partir\s+de\s+(?:ahora|hoy|este\s+mes|manana)\b'));
  if (tiemposDe(f.n).any((t) => t.pasado || t.partes.any((p) => p.hora && RegExp(r'\d').hasMatch(f.n.substring(p.ini, p.fin))))) {
    return null;
  }
  f.saca(RegExp(r'\b(?:en|por|a)\s+la\s+(?:manana|tarde|noche)\b'));
  final repite = _repite(f);
  final p = plazoDicho(f.texto, hoy);
  if (p != null) f.corta(p.ini, p.fin, ' , ');
  final fecha = p?.dia ?? (repite == null ? null : _primera(repite, hoy));

  double? monto;
  var dolares = false;
  // "en 3 cuotas", "2 veces": cuántas, no cuánto.
  final ms = [
    for (final x in RegExp('(?<![a-z\\d.,:/])$_monto').allMatches(f.n))
      if (x[3] != null || !RegExp(r'^\s*(?:cuotas?|partes|meses|veces|dias|semanas|anos|personas|recibos|facturas|entradas|kilos?|metros|horas|minutos)\b').hasMatch(f.n.substring(x.end))) x,
  ];
  RegExpMatch? m;
  final conMoneda = ms.where((x) => x[3] != null || x[0]!.startsWith('s/')).toList();
  if (ms.length == 1) m = ms.single;
  if (conMoneda.length == 1) m = conMoneda.single;
  if (ms.length > 1 && m == null) return null;
  if (m != null) {
    monto = double.parse('${m[1]!.replaceAll(RegExp(r'[.,]'), '')}.${m[2] ?? '0'}');
    dolares = m[3] == 'dolares' || m[3] == 'usd';
    f.corta(m.start, m.end);
    if (monto <= 0) return null;
  }

  final presente = _pagoPresente.firstMatch(f.n);
  final porHacer = _pagoPorHacer.firstMatch(f.n);
  final vence = _vence.firstMatch(f.n);
  if (presente == null && porHacer == null && vence == null) {
    // "… y 45 de netflix" después de otro pago.
    if (previo != null && monto != null && RegExp(r'^[\s,]*(?:de|por|en|del)\s+[a-z]').hasMatch(f.n)) {
      final nombre = _nombrePago(f);
      return nombre.isEmpty
          ? null
          : PagoDicho(
              nombre: nombre,
              monto: monto,
              dolares: dolares,
              fecha: fecha ?? previo.fecha,
              repite: repite ?? previo.repite,
            );
    }
    // "netflix 45 cada mes": algo, su precio y cada cuánto.
    if (monto == null || repite == null) return null;
    if (RegExp(r'\b(?:quiero|meta|correr|leer|entrenar|gano|recibo\s+de\s+sueldo|paso|transfiero|vendo|deposito|guardo|separo|aparto|comprar|debe|deben|debo|\w+[aei]r)\b').hasMatch(f.n)) {
      return null;
    }
  } else {
    // "pagar la luz el viernes" ya es un buen recordatorio: es una tarea.
    if (monto == null &&
        presente == null &&
        !(porHacer != null &&
            (repite != null || RegExp(r'\b(?:recibo|cuota|mensualidad)\b').hasMatch(f.n)))) {
      return null;
    }
    // "pagar el gimnasio 110 soles": falta el día, se pregunta.
    if (fecha == null &&
        repite == null &&
        !(sola && m != null && porHacer != null && presente == null && RegExp(r'\b(?:el|la|los|las|mi)\s+[a-z]+(?:\s+[a-z]+)?\s*[,\s]*$').hasMatch(f.n) && porHacer.start == 0)) {
      return null;
    }
    // "hoy pago la tarjeta" sin monto: sirve más como tarea de hoy.
    if (monto == null && repite == null && fecha == hoy) return null;
    // "me toca exponer", "me toca turno": sin plata de por medio.
    if (monto == null &&
        presente != null &&
        RegExp(r'\btoca\s*$|\babono\b').hasMatch(presente[0]!)) {
      return null;
    }
    // "llega mi hermana el 5": solo con monto habla de plata (ya se vio arriba).
    if (vence != null && presente == null && porHacer == null && monto == null) return null;
  }
  // "le pago 50 a Luis".
  final persona = RegExp(
    r'\b(?:(?:le|les)\s+(?:pago|cancelo|abono|pagare)|(?:pagar|cancelar|abonar)les?)\b',
  ).hasMatch(f.n);
  for (final re in [_pagoPresente, _pagoPorHacer, _vence]) {
    f.saca(re);
  }
  final nombre = _nombrePago(f);
  if (RegExp(r'^(?:lo|la|los|las|eso|ello|algo|todo|nada)?$').hasMatch(normFecha(nombre))) return null;
  return PagoDicho(
    nombre: nombre,
    monto: monto,
    dolares: dolares,
    fecha: fecha,
    repite: repite,
    aPersona: persona,
  );
}

/// "mañana pago 80 de internet y el viernes 45 de netflix": cada pago por su
/// lado. Devuelve [s] tal cual si no es eso.
List<String> partirPagos(String s) {
  final n = normFecha(s);
  if (n.length != s.length ||
      _noEsPago.hasMatch(n) ||
      _pagoPresente.firstMatch(n) == null && _pagoPorHacer.firstMatch(n) == null) {
    return [s];
  }
  final out = <String>[];
  var ini = 0;
  for (final m in RegExp(
    '(?:\\s*,\\s*(?:y\\s+)?|\\s+y\\s+)(?=(?:$plazoRe\\s+)?(?:s/\\.?\\s*)?\\d+(?:[.,]\\d+)?\\s+(?:soles\\s+)?(?:de|del|por|en)\\s+[a-z])',
  ).allMatches(n)) {
    if (!RegExp(r'\d').hasMatch(n.substring(ini, m.start))) continue;
    out.add(s.substring(ini, m.start));
    ini = m.end;
  }
  return out..add(s.substring(ini));
}

/// "el viernes vence la tarjeta" + "son 350 soles": lo segundo es su monto.
bool sigueElPago(String antes, String sigue) =>
    !RegExp(r'\d+\s*(?:soles|sol|lucas)').hasMatch(antes) &&
    !_noEsPago.hasMatch(antes) &&
    (_pagoPresente.hasMatch(antes) || _pagoPorHacer.hasMatch(antes) || _vence.hasMatch(antes)) &&
    RegExp(
      '^(?:(?:que\\s+)?(?:son|es|seria|serian|cuesta|sale|viene|vienen|cobran|me\\s+(?:cobran|sale)|esta|como|unos)\\s+)+(?:a\\s+|en\\s+|unos\\s+|como\\s+)*$_monto\$'
      '|^(?:me\\s+toca|toca|vence|cae|es|se\\s+paga)\\s+(?:(?:para|hasta)\\s+)?$plazoRe(?:\\s*,?\\s*(?:y\\s+)?(?:son|cuesta|sale|es)\\s+$_monto)?\$',
    ).hasMatch(sigue);

final _pagarSuelto = RegExp(
  '^(?:(?:que\\s+)?(?:tengo\\s+que|hay\\s+que|debo|voy\\s+a|me\\s+toca|toca|falta)\\s+)(?:pagar|cancelar)(?:l[oa]s?)?(?:\\s+(?:(?:para|hasta)\\s+)?$plazoRe)?\$',
);

/// "80 soles de gas" + "tengo que pagar el sábado": lo primero es lo que paga.
String? pagoAlReves(String antes, String sigue) {
  final n = normFecha(sigue);
  if (n.length != sigue.length || !_pagarSuelto.hasMatch(n)) return null;
  final a = RegExp('^(?:gaste\\s+)?$_monto\\s+(?:de|por|en)\\s+[a-z]').firstMatch(normFecha(antes));
  final v = RegExp(r'\b(?:pagar|cancelar)(?:l[oa]s?)?').firstMatch(n)!;
  return a == null
      ? null
      : 'tengo que pagar ${antes.replaceFirst(RegExp('^gast[eé] ', caseSensitive: false), '')}${sigue.substring(v.end)}';
}

/// Una sola frase de pago que el corte partiría de más: "cable e internet
/// 139 soles cada 3 del mes". Sin otro verbo ni otra cantidad de por medio.
bool esUnSoloPago(String s, DateTime ahora) {
  final n = normFecha(s);
  if (n.length != s.length || partirPagos(s).length > 1) return false;
  final p = leerPagoFuturo(s, ahora);
  if (p == null || p.monto == null || p.fecha == null && p.repite == null) return false;
  final nombre = normFecha(p.nombre);
  return nombre.split(' ').length <= 6 &&
      !RegExp(
        r'\d|[a-z]{2,}[aei]r(?:me|lo|la|le|se)?\b|\b(?:reunion|cita|clase|gaste|compre|luego|despues|mandar|son|es|toca|falta|quiero|debo|me|que)\b',
      ).hasMatch(nombre);
}

// ── Metas ──────────────────────────────────────────────────────────────────

enum ClaseMeta { ahorro, numerica, habito, hito }

class MetaDicha {
  const MetaDicha({
    required this.clase,
    required this.titulo,
    this.cantidad,
    this.unidad,
    this.dolares = false,
    this.limite,
    this.vecesSemana,
    this.dias = const [],
    this.duda = false,
  });

  final ClaseMeta clase;
  final String titulo;

  /// Soles a juntar, o cuántos libros.
  final double? cantidad;
  final String? unidad;
  final bool dolares;
  final DateTime? limite;
  final int? vecesSemana;
  final List<int> dias;

  /// Puede ser una meta o una tarea suelta: se pregunta con dos botones.
  final bool duda;

  MetaDicha get sinDuda => _con(false);
  MetaDicha get conDuda => _con(true);

  MetaDicha _con(bool duda) => MetaDicha(
    duda: duda,
    clase: clase,
    titulo: titulo,
    cantidad: cantidad,
    unidad: unidad,
    dolares: dolares,
    limite: limite,
    vecesSemana: vecesSemana,
    dias: dias,
  );
}

/// Lo dicho como [Cosa], o null si no es ni un pago por hacer ni una meta.
Cosa? cosaDePlataOMeta(String s, DateTime ahora, {Cosa? previa}) {
  final p = leerPagoFuturo(s, ahora, previo: previa?.pago, sola: previa == null);
  if (p != null) {
    return Cosa(
      tipo: TipoCosa.pago,
      texto: s,
      titulo: p.aPersona ? 'Pago a ${_aQuien(p.nombre)}'.replaceFirst('Pago a el ', 'Pago al ') : p.nombre,
      inicio: p.fecha,
      monto: p.monto,
      pago: p,
    );
  }
  final m = leerMeta(s, ahora);
  if (m == null || m.titulo.isEmpty) return null;
  return Cosa(
    tipo: TipoCosa.meta,
    texto: s,
    titulo: m.titulo,
    inicio: m.limite,
    monto: m.cantidad,
    meta: m,
  );
}

/// "mi meta es", "me propongo", "ponme como meta": lo dijo con todas sus
/// letras.
final reMetaDicha = RegExp(
  r'^(?:(?:oye|matix|porfa|por\s+favor|y|bueno)[,\s]+)*(?:'
  r'(?:(?:mi|una|la|otra)\s+)?(?:nueva\s+)?meta(?:\s+(?:personal|nueva|de\s+(?:este|el)\s+(?:ano|mes)|del\s+(?:ano|mes)|para\s+(?:este|el)\s+(?:proximo\s+)?(?:ano|mes)|para\s+(?:el\s+)?20\d\d))?\s*(?:es(?:\s+(?:de|que))?|seria|:|de|,)?\s+'
  r'|de\s+meta\s+(?:ponme|pon|anota|quiero)\s+|(?:tengo\s+como\s+)?(?:(?:mi|el)\s+)?(?:objetivo|proposito)(?:\s+(?:de\s+ano\s+nuevo|de\s+(?:este|el)\s+(?:ano|mes)|del\s+(?:ano|mes)))?\s*(?:es|:|de|,)?\s+'
  r'|(?:me\s+(?:propongo|propuse|he\s+propuesto|puse\s+(?:como\s+|de\s+)?meta|pongo\s+(?:como\s+|de\s+|la\s+)?meta)|tengo\s+(?:como|la|una|de)\s+meta)(?:\s+(?:de|es))?\s+'
  r'|(?:(?:crea|crear|pon|ponme|ponte|anota|anotame|apunta|apuntame|agrega|agregame|registra|guarda|guardame|quiero\s+(?:poner(?:me)?|crear))\s+)(?:(?:como|de|una|la|otra|mi)\s+)*(?:nueva\s+)?meta(?:\s+(?:de\s+ahorro|personal|nueva))?\s*(?:es|de|:|,|que\s+es)?\s+'
  r')(?=[a-z0-9])',
);

final _quiero = RegExp(
  r'^(?:(?:oye|matix|y|este\s+ano|este\s+mes|yo)[,\s]+)*(?:quiero|quisiera|me\s+gustaria|(?:a\s+ver\s+)?si(?=\s+(?:junto|ahorro|reuno))|a\s+ver\s+si|ojala|espero|planeo|pienso|necesito|deseo|busco|voy\s+a|estoy\s+queriendo)\s+(?:llegar\s+a\s+)?(?=[a-z])',
);

final _ahorro = RegExp(
  r'^(?:empezar\s+a\s+)?(?:ahorrar(?:me)?|(?:de\s+)?ahorro(?:\s+de)?|junto|reuno|tener\s+(?=(?:s/\.?\s*)?\d[\d.,]*\s*(?:soles|sol|lucas|dolares)\b)|juntar(?:me)?|reunir|guardar|llegar\s+a\s+(?:tener|ahorrar|juntar)|tener\s+ahorrados?|un\s+ahorro\s+de|separar|apartar)\b',
);
final _comprarCaro = RegExp(
  '^comprar(?:me|le)?\\s+(.+?)\\s+(?:de|que\\s+(?:cuesta|vale|esta)|a|por)\\s+$_monto',
);

/// Lo que se cumple con el tiempo, no de una sentada.
final _verboMeta = RegExp(
  r'^(?:aprender|dominar|dejar\s+de|dejar\s+(?:el|la|los|las)\s|mejorar|titularme|graduarme|certificarme|sacar(?:me)?\s+(?:mi\s+|el\s+|la\s+|un\s+)?(?:titulo|brevete|licencia|bachiller|certificacion|maestria|cinturon)|bajar(?:\s+de)?\s+(?:peso|la\s+panza)|bajar\s+a\s+\d|subir\s+(?:de\s+)?(?:peso|masa)|ganar\s+(?:masa|musculo)|tonificar|marcar\s+(?:abdomen|abdominales)|emprender|abrir\s+mi\s+(?:propi[oa]\s+)?(?:negocio|empresa|tienda)|independizarme|conseguir\s+(?:trabajo|chamba|practicas)|hablar\s+(?:mejor\s+|bien\s+)?(?:ingles|portugues|frances|italiano|quechua|aleman)|viajar|conocer|(?:correr|terminar|completar|hacer)\s+(?:una|la|mi)\s+(?:primera\s+)?(?:media\s+)?maraton|ser\s+(?:mas|mejor)|pesar|levantar\s+\d|tocar\s+(?:guitarra|piano|bateria|bajo)|terminar\s+(?:mi\s+|la\s+|el\s+)?(?:carrera|tesis|maestria|universidad|curso)|leer\s+mas|tener\s+(?:mejor|buenas?))',
);

final _numerica = RegExp(
  r'^((?:me\s+)?[a-z]+[aei]r(?:me|se)?(?:\s+de\s+peso)?)\s+(?:a\s+)?(?:unos\s+|unas\s+|al\s+menos\s+|minimo\s+|hasta\s+|por\s+lo\s+menos\s+)?(\d+(?:[.,]\d+)?)\s*(k|km|kms|kilos?|kg|[a-z]+)(?=\s|$|,)',
);

final _encargo = RegExp(
  r'^(?:me\s+)?(?:cotizar|comprar|enviar|mandar|entregar|pedir|llevar|traer|imprimir|presentar|llamar|revisar|separar|recoger|cambiar|preparar|cocinar|invitar)',
);

final _deAvance = RegExp(
  r'^(?:me\s+)?(?:llegar\s+a|alcanzar|lograr|leer|correr|bajar|subir|ver|aprender|completar|terminar|caminar|nadar|escribir|visitar|conocer|ganar|vender|perder|adelgazar|pesar|estudiar|practicar|resolver|publicar|grabar|pedalear|entrenar|meditar|tomar)',
);

const _nada = {
  'soles', 'sol', 'lucas', 'dolares', 'de', 'en', 'para', 'por', 'a', 'min', //
  'minutos', 'minuto', 'hora', 'horas', 'dias', 'dia', 'am', 'pm', 'veces', 'vez',
};

/// [explicita] cuando quien llama ya quitó el "mi meta es".
MetaDicha? leerMeta(String texto, DateTime ahora) {
  final hoy = DateTime.utc(ahora.year, ahora.month, ahora.day);
  final f = _Frase(texto);
  if (!f.pareja || f.n.contains('?')) return null;
  f.saca(RegExp(r'^\s*(?:porfa|por\s+favor|oye|matix)[,\s]+'), '');
  final dicha = f.saca(reMetaDicha, '') != null;
  if (RegExp(r'^(?:cuanto|cuando|como|que|cual|quien|donde)\s').hasMatch(f.n)) return null;
  if (!dicha &&
      RegExp(r'^(?:crea|agrega|nueva|pon)\s.*\btarea\b|^(?:anota|apunta|recuerdame|agenda|avisame)').hasMatch(f.n)) {
    return null;
  }
  // "la meta del equipo es vender": no es suya.
  if (dicha && RegExp(r'^\s*del?\s+(?!aqui|ahora)').hasMatch(f.n)) return null;
  // El plazo puede ir delante: "para marzo quiero ahorrar 500".
  final sinTiempo = plazoDicho(f.texto, hoy);
  DateTime? limite;
  if (sinTiempo != null) {
    limite = sinTiempo.dia;
    f.corta(sinTiempo.ini, sinTiempo.fin, sinTiempo.ini == 0 ? '' : ' ');
    f.saca(RegExp(r'^[\s,]+'), '');
  }
  final quiero = f.saca(_quiero, '') != null;
  f.saca(RegExp(r'^[\s,]+'), '');
  if (dicha) f.saca(RegExp(r'^(?:poder|lograr|llegar\s+a(?=\s+(?:leer|correr|hacer))|que)\s+'), '');
  final lejos = limite != null && limite.difference(hoy).inDays >= 13;
  final cerca = limite != null && limite.difference(hoy).inDays < 7;

  String titulo() => _mayus(_limpio(f.texto));

  // ── De ahorro ──
  final caro = _comprarCaro.firstMatch(f.n);
  if (caro == null) f.saca(RegExp(r'\b(?:guardad|ahorrad|juntad)[oa]s\b'));
  final a = _ahorro.firstMatch(f.n);
  if (a != null || caro != null && (dicha || quiero || lejos)) {
    final m = RegExp('(?<![a-z\\d.,:/])$_monto').firstMatch(f.n);
    // "guardar la ropa", "juntar a los amigos".
    final esPlata =
        m != null && (m[3] != null || !RegExp(r'^\s*[a-z]').hasMatch(f.n.substring(m.end)) || RegExp(r'^\s*(?:para|por|en|de|al|mensual|cada|y|a|hasta)\b').hasMatch(f.n.substring(m.end))) ||
        m == null &&
            RegExp(
              r'^(?:empezar\s+a\s+)?ahorr',
            ).hasMatch(f.n) ||
        // "juntar plata para una moto", a secas, es algo grande por hacer.
        m == null &&
            (quiero || dicha) &&
            RegExp(
              r'^(?:juntar(?:me)?|reunir)\s+(?:(?:algo\s+de|un\s+poco\s+de|mas)\s+)?(?:plata|platita|dinero)\s+para\b',
            ).hasMatch(f.n);
    // "separar 120" a secas es algo por hacer, no un ahorro.
    final suelto =
        !dicha &&
        !quiero &&
        limite == null &&
        RegExp(r'^(?:separar|apartar|guardar|reunir|juntar)\b').hasMatch(f.n) &&
        !RegExp(r'\bpara\b').hasMatch(f.n);
    if (esPlata && !suelto && !(m == null && !dicha && !quiero && !RegExp(r'\bpara\b').hasMatch(f.n))) {
      // "200 cada mes" no dice cuánto en total: se pregunta.
      final porMes = RegExp(
        r'\b(?:cada\s+(?:mes|semana|dia|quincena)|al\s+mes|mensual(?:es)?|todos\s+los\s+meses|semanal(?:es)?|por\s+(?:mes|semana)|a\s+la\s+semana)\b',
      ).hasMatch(f.n);
      double? cantidad;
      if (m != null) {
        cantidad = double.parse('${m[1]!.replaceAll(RegExp(r'[.,]'), '')}.${m[2] ?? '0'}');
      }
      String? para;
      if (caro != null && a == null) {
        para = f.texto.substring(f.n.indexOf(caro[1]!), f.n.indexOf(caro[1]!) + caro[1]!.length);
      } else {
        final x = RegExp(
          r'\bpara\s+(?:(?:poder\s+)?(?:comprar(?:me|le)?|pagar(?:me)?|tener)\s+)?(?:(?:el|la|los|las|mi|mis|un|una|unos|unas)\s+)?([a-z].*)$',
        ).firstMatch(f.n);
        if (x != null) {
          final fin = f.n.length;
          para = f.texto.substring(fin - x[1]!.length);
          // "para una laptop de 3500": el precio ya salió.
          para = para.replaceFirst(RegExp('\\s+(?:de|que\\s+(?:cuesta|vale))\\s+$_monto.*\$', caseSensitive: false), '');
        }
      }
      para = _limpio((para ?? '').replaceFirst(RegExp('[,\\s]+$_monto\\s*\$'), '').replaceFirst(RegExp(r'^(?:el|la|los|las|mi|mis|un|una|unos|unas)\s+', caseSensitive: false), ''));
      return MetaDicha(
        clase: ClaseMeta.ahorro,
        titulo: para.isEmpty ? 'Ahorro' : _mayus(para),
        cantidad: porMes ? null : cantidad,
        dolares: m != null && (m[3] == 'dolares' || m[3] == 'usd'),
        limite: limite,
      );
    }
    if (!dicha && a != null) return null;
  }

  // ── De costumbre ──
  final inf = RegExp(r'^(?:no\s+)?(?:me\s+)?[a-z]+[aei]r(?:me|se|lo|la)?(?=\s|$)').hasMatch(f.n);
  if (!dicha && !quiero && !inf && !RegExp(r'\d\s+veces\b').hasMatch(f.n)) return null;
  final v = RegExp(
    r'[,\s]*\b(\d|una|dos|tres|cuatro|cinco|seis|siete)\s*(?:veces|vez|dias)\s+(?:por|a\s+la|x|cada|en\s+la|de\s+la|semanal(?:es)?)\s*(?:semana)?(?=\s|$|,)',
  ).firstMatch(f.n);
  if (v != null) {
    final k = int.tryParse(v[1]!) ??
        const {'una': 1, 'dos': 2, 'tres': 3, 'cuatro': 4, 'cinco': 5, 'seis': 6, 'siete': 7}[v[1]]!;
    if (k >= 1 && k <= 7 && (dicha || quiero || k >= 2)) {
      f.corta(v.start, v.end);
      return MetaDicha(
        clase: ClaseMeta.habito,
        titulo: titulo(),
        vecesSemana: k,
        cantidad: k.toDouble(),
        limite: limite,
      );
    }
  }
  if (dicha || quiero) {
    final diario = f.saca(RegExp(r'[,\s]*\b(?:todos\s+los\s+dias|cada\s+dia|a\s+diario|diariamente|diari[oa]s?|al\s+dia|por\s+dia|cada\s+noche|todas\s+las\s+noches|cada\s+manana|todas\s+las\s+mananas)\b'));
    final inter = diario == null ? f.saca(RegExp(r'[,\s]*\b(?:inter\s*diario|dia\s+por\s+medio|un\s+dia\s+si\s+y\s+(?:otro|un\s+dia)\s+no)\b')) : null;
    final laboral = diario == null && inter == null
        ? f.saca(RegExp(r'[,\s]*\bde\s+lunes\s+a\s+viernes\b'))
        : null;
    if (diario != null || inter != null || laboral != null) {
      final k = diario != null ? 7 : laboral != null ? 5 : 3;
      return MetaDicha(
        clase: ClaseMeta.habito,
        titulo: titulo(),
        vecesSemana: k,
        cantidad: k.toDouble(),
        dias: laboral != null ? const [1, 2, 3, 4, 5] : const [],
        limite: limite,
      );
    }
    final ds = RegExp('\\b(?:los|cada|todos\\s+los)\\s+$_dSem(?:(?:\\s*,\\s*|\\s+y\\s+)$_dSem)*').firstMatch(f.n);
    if (ds != null) {
      final dias = {
        for (final x in RegExp(_dSem).allMatches(ds[0]!)) _semana(x[1])!,
      }.toList()..sort();
      f.corta(ds.start, ds.end);
      return MetaDicha(
        clase: ClaseMeta.habito,
        titulo: titulo(),
        vecesSemana: dias.length,
        cantidad: dias.length.toDouble(),
        dias: dias,
        limite: limite,
      );
    }
  }

  // "tomar 8 vasos de agua al día".
  if (inf && RegExp(r'\d').hasMatch(f.n) && f.saca(RegExp(r'[,\s]*\b(?:al\s+dia|por\s+dia|diari[oa]s)\s*$')) != null) {
    return MetaDicha(clase: ClaseMeta.habito, titulo: titulo(), vecesSemana: 7, cantidad: 7, limite: limite);
  }

  // ── Con número ──
  final x = _numerica.firstMatch(f.n);
  // "cotizar 3 laptops antes de fin de mes" es un encargo con plazo.
  final encargo =
      !dicha && x != null && !(quiero ? !_encargo.hasMatch(f.n) : _deAvance.hasMatch(f.n));
  if (x != null && !encargo && !_nada.contains(x[3])) {
    final porPlazo = lejos || dicha;
    if (porPlazo || quiero && !cerca) {
      final u = switch (x[3]) {
        'k' || 'km' || 'kms' => 'km',
        'kg' || 'kilo' || 'kilos' => 'kilos',
        _ => f.texto.substring(x.end - x[3]!.length, x.end),
      };
      final c = double.parse(x[2]!.replaceAll(',', '.'));
      if (c > 0) {
        return MetaDicha(
          clase: ClaseMeta.numerica,
          titulo: titulo(),
          cantidad: c,
          unidad: u,
          limite: limite,
        );
      }
    }
  }

  // "quiero leer un libro al mes".
  if (quiero && inf && RegExp(r'\b(?:un|una|\d+)\s+[a-z]+(?:\s+[a-z]+)?\s+(?:al|por|cada)\s+(?:mes|semana|ano)\s*$').hasMatch(f.n)) {
    return MetaDicha(clase: ClaseMeta.hito, titulo: titulo(), limite: limite);
  }

  // ── De sí o no ──
  if (f.n.trim().isEmpty) return null;
  if (dicha) return MetaDicha(clase: ClaseMeta.hito, titulo: titulo(), limite: limite);
  if (RegExp(r'^dejar\s+de\s+[a-z]+[aei]r\b').hasMatch(f.n)) {
    return MetaDicha(clase: ClaseMeta.hito, titulo: titulo(), limite: limite, duda: !quiero);
  }
  if (_verboMeta.hasMatch(f.n) && (quiero || lejos) && !cerca) {
    return MetaDicha(
      clase: ClaseMeta.hito,
      titulo: titulo(),
      limite: limite,
      duda: !(quiero && lejos),
    );
  }
  return null;
}

/// "Señora que me lava la ropa" → "la señora que me lava la ropa"; "Luis" y
/// "Mi primo" quedan bien.
String _aQuien(String nombre) {
  final n = normFecha(nombre);
  if (n.startsWith('mi ')) return 'mi${nombre.substring(2)}';
  final m = RegExp(
    r'^(?:(senora|dona|vecina|profesora|doctora|chica|duena|casera|nana|ninera|enfermera|costurera)|(senor|vecino|profesor|doctor|contador|chico|dueno|casero|tecnico|gasfitero|electricista|pintor|mecanico|carpintero|albanil|maestro|jardinero|taxista|cerrajero|chofer|abogado|dentista))\b',
  ).firstMatch(n);
  if (m == null) return nombre;
  return '${m[1] != null ? 'la' : 'el'} ${nombre[0].toLowerCase()}${nombre.substring(1)}';
}

/// La misma cosa con el tipo elegido a mano o aprendido.
Cosa conTipo(Cosa c, TipoCosa t, DateTime ahora) {
  if (t == c.tipo) return c;
  if (t == TipoCosa.tarea &&
      (c.tipo == TipoCosa.pago || c.tipo == TipoCosa.meta)) {
    return comoTareaDicha(c);
  }
  if (t == TipoCosa.meta && c.meta == null) {
    final m = leerMeta(c.texto, ahora) ?? leerMeta('mi meta es ${c.titulo}', ahora);
    if (m != null) {
      return c.copyWith(
        tipo: t,
        titulo: m.titulo,
        monto: m.cantidad ?? c.monto,
        meta: m.sinDuda,
      );
    }
  }
  if (t == TipoCosa.pago && c.pago == null) {
    final sin = c.titulo.replaceFirst(
      RegExp(
        r'^(?:pagar|cancelar)\s+(?:(?:el|la|los|las|mi)\s+)?',
        caseSensitive: false,
      ),
      '',
    );
    return c.copyWith(tipo: t, titulo: sin.isEmpty ? c.titulo : _mayus(sin));
  }
  return c.copyWith(tipo: t);
}

/// Un pago sin monto o una meta que él prefiere tener como tarea.
Cosa comoTareaDicha(Cosa c) {
  final p = c.pago, m = c.meta;
  final r = p?.repite;
  final n = c.monto;
  final cuanto = n == null
      ? ''
      : ' ${n == n.roundToDouble() ? n.toStringAsFixed(0) : n.toStringAsFixed(2)}'
            ' ${(p?.dolares ?? m?.dolares ?? false) ? 'dólares' : 'soles'}';
  final titulo = c.tipo == TipoCosa.pago
      ? c.titulo.startsWith(RegExp('Pago al? '))
            ? 'Pagarle$cuanto ${c.titulo.substring(5)}'
            : 'Pagar$cuanto${cuanto.isEmpty ? ' ' : ' de '}${nombreEnFrase(c.titulo, c.texto)}'
      : m?.clase == ClaseMeta.ahorro
      ? 'Ahorrar$cuanto${c.titulo == 'Ahorro' ? '' : ' para ${nombreEnFrase(c.titulo, c.texto)}'}'
      : c.titulo;
  return c.copyWith(
    tipo: TipoCosa.tarea,
    titulo: titulo,
    segura: true,
    conHora: false,
    recurrencia: r != null
        ? RecurrenciaLeida(
            switch (r.frecuencia) {
              Frecuencia.semanal => FrecuenciaLeida.semanal,
              _ => FrecuenciaLeida.mensual,
            },
            intervalo: r.frecuencia == Frecuencia.anual ? 12 * r.cada : r.cada,
            diaMes: r.frecuencia == Frecuencia.semanal
                ? null
                : r.dia ?? c.inicio?.day,
            diasSemana: r.frecuencia == Frecuencia.semanal && c.inicio != null
                ? {c.inicio!.weekday}
                : const {},
          )
        : m?.clase == ClaseMeta.habito && m!.vecesSemana == 7
        ? const RecurrenciaLeida(FrecuenciaLeida.diaria)
        : null,
  );
}

final _soloRelleno = RegExp(
  r'^(?:[\s,.]|\b(?:son|es|seria|serian|unos|unas|como|a|y|el|la|los|las|me|toca|cada|mes|dia|dias|en|total|pago|pagar|cobran|cuesta|sale|aprox|mas|o|menos|mejor|no|hasta|para|que|sean|sea|por|semana|veces|vez|quiero|juntar|ahorrar|de|creo|casi|siempre|todos|lo|soles)\b)*$',
);

/// Lo que contestó a "¿cuánto?" o "¿qué día?". null si habla de otra cosa.
Cosa? completarDicho(Cosa c, String respuesta, DateTime ahora) {
  final hoy = DateTime.utc(ahora.year, ahora.month, ahora.day);
  final f = _Frase(respuesta);
  if (!f.pareja || f.n.contains('?')) return null;
  final p = c.pago, m = c.meta;
  final esPago = c.tipo == TipoCosa.pago;
  final faltaDia = esPago && c.inicio == null;
  final faltaMonto = c.monto == null;
  DateTime? dia;
  int? ancla;
  if (faltaDia && !faltaMonto) {
    // "el 5", "los 5 de cada mes", "5".
    final x = RegExp(
      r'^\s*(?:(?:el|los|cada|todos\s+los)\s+)?(?:dias?\s+)?(\d{1,2})(?:\s+de\s+(?:cada|todos\s+los)\s+mes(?:es)?|\s+del\s+mes)?\s*$',
    ).firstMatch(f.n);
    ancla = int.tryParse(x?[1] ?? '');
    if (ancla != null) {
      dia = diaDePlazo('el $ancla', hoy);
      if (dia == null) return null;
      f.corta(0, f.n.length, '');
    }
  }
  if (dia == null) {
    final q = plazoDicho(f.texto, hoy) ?? _conPara(f.texto, hoy);
    if (q != null) {
      dia = q.dia;
      if (RegExp(r'\b(?:fin|ultimo)').hasMatch(f.n.substring(q.ini, q.fin))) ancla = 31;
      f.corta(q.ini, q.fin);
    }
  }
  double? monto;
  var dolares = p?.dolares ?? m?.dolares ?? false;
  final x = RegExp('(?<![a-z\\d.,:/])$_monto').firstMatch(f.n);
  if (x != null) {
    monto = double.parse('${x[1]!.replaceAll(RegExp(r'[.,]'), '')}.${x[2] ?? '0'}');
    if (monto <= 0) return null;
    if (x[3] != null) dolares = x[3] == 'dolares' || x[3] == 'usd';
    f.corta(x.start, x.end);
    final u = m?.unidad;
    if (u != null) f.saca(RegExp('\\b${RegExp.escape(normFecha(u))}\\b'));
  }
  if (monto == null && dia == null || !_soloRelleno.hasMatch(f.n)) return null;
  final r = p?.repite;
  return c.copyWith(
    monto: monto,
    inicio: dia,
    pago: p == null
        ? null
        : PagoDicho(
            nombre: p.nombre,
            monto: monto ?? c.monto,
            dolares: dolares,
            fecha: dia ?? c.inicio,
            repite: r?.frecuencia == Frecuencia.mensual && r!.dia == null
                ? RepitePago(r.frecuencia, cada: r.cada, dia: ancla ?? dia?.day)
                : r,
            aPersona: p.aPersona,
          ),
    meta: m == null
        ? null
        : MetaDicha(
            clase: m.clase,
            titulo: m.titulo,
            cantidad: monto ?? m.cantidad,
            unidad: m.unidad,
            dolares: dolares,
            limite: dia ?? m.limite,
            vecesSemana: m.clase == ClaseMeta.habito && monto != null
                ? monto.round().clamp(1, 7)
                : m.vecesSemana,
            dias: monto != null ? const [] : m.dias,
          ),
  );
}

/// "marzo", "fin de año" sin conector también contestan "¿para cuándo?".
PlazoDicho? _conPara(String t, DateTime hoy) {
  final q = plazoDicho('para $t', hoy);
  return q == null
      ? null
      : PlazoDicho(q.dia, q.ini < 5 ? 0 : q.ini - 5, q.fin - 5);
}
