/// Cuánto de lo que se dijo quedó explicado por lo que se va a guardar.
///
/// No busca frases conocidas: cuenta. Cada monto, día, hora, verbo y palabra
/// con contenido tiene que haber ido a parar a alguna cosa. Lo que sobra, lo
/// que se contradice o lo que solo se menciona baja la confianza.
///
/// Puro.
library;

import '../../../core/comandos/fechas_es.dart' show normFecha;
import '../../finanzas/domain/deudas.dart' show detectarDeuda;
import 'cosa.dart';
import 'dicho.dart' show prepararDicho;
import 'entender.dart' show leerCuando;
import 'plata_dicha.dart' show montosDichos, porRevisar;
import 'tiempo.dart';

/// alta: se guarda, con Deshacer. media: se ve antes en la tarjeta. baja: no
/// se inventa nada; queda tal cual, por revisar.
enum Nivel { alta, media, baja }

class Confianza {
  const Confianza(this.pesos);

  /// Qué no cuadró y cuánto pesa.
  final Map<String, double> pesos;

  /// Desde aquí se muestra la tarjeta. Sale de medir la curva entre errores
  /// que nadie ve y tarjetas que molestan (docs/Asistente_Sin_IA.md, 16).
  static double tope = .6;

  double get duda => pesos.values.fold(0, (a, b) => a + b);
  bool get alta => duda < tope;

  Confianza sin(Set<String> cuales) => Confianza({
    for (final e in pesos.entries)
      if (!cuales.contains(e.key)) e.key: e.value,
  });
  Confianza peor(Confianza otra) => otra.duda > duda ? otra : this;

  @override
  String toString() =>
      'duda ${duda.toStringAsFixed(2)} ${pesos.keys.join(', ')}';
}

RegExp _w(String s) => RegExp('\\b(?:$s)\\b');

/// Verbos que dicen de qué se habla, y dónde puede acabar cada uno.
final _familias = <(String, RegExp, Set<TipoCosa>)>[
  (
    'deuda',
    _w(
      r'debemos|deve[n]?|deb[oe]n?(?!\s+(?:de\s+)?[a-z]+[aei]r(?:me|lo|la|le|se)?\b)|debia[ns]?|deudas?|prest(?:e|o|aron|ado|ada|ame)|fi(?:o|aron|ado|ada)|devolvi|devuelv\w+|se\s+l[oa]s?\s+(?:devuelvo|pago|doy)|me\s+(?:tiene|tienen|falta|faltan)\s+que\s+(?:dar|pagar|devolver)|por\s+mi\s+cuenta',
    ),
    {TipoCosa.deuda, TipoCosa.pago},
  ),
  (
    'meta',
    _w(
      r'ahorrar(?:me)?|juntar(?:me)?|(?<!\b(?:todo|vino|vienen|viene|en)\s)junt(?:o|e|ando)|guarde\s+\d+|chanchito|alcancia|mi\s+(?:meta|sueno|objetivo|reto|proposito)|me\s+propongo|proponerme',
    ),
    {TipoCosa.meta, TipoCosa.transferencia},
  ),
  (
    'sueno',
    _w(r'dormi|me\s+(?:acoste|dormi|desperte|levante)|siesta|pegue\s+el\s+ojo'),
    {TipoCosa.sueno},
  ),
  (
    'alarma',
    _w(r'despiertame|despertame|levantame|alarma|despertador'),
    {TipoCosa.alarma},
  ),
  (
    'comida',
    _w(r'comi|almorce|cene|desayune|lonche|me\s+comi'),
    {TipoCosa.comida, TipoCosa.gasto},
  ),
  (
    'agua',
    _w(r'(?:vasos?|botellas?|litros?|tazas?|ml)\s+(?:mas\s+)?de\s+agua'),
    {TipoCosa.agua, TipoCosa.gasto},
  ),
  (
    'entreno',
    _w(r'corri|entrene|nade|trote|pedalee|hice\s+(?:pecho|pierna|espalda|cardio|yoga|ejercicio|pesas)'),
    {TipoCosa.entreno},
  ),
];

/// Plata que ya se movió, en cualquier forma de contarlo.
final _salio = _w(
  r'gaste|pague|compre|acabo\s+de\s+(?:gastar|pagar|comprar)|nos\s+(?:cobro|cobraron|costo|salio)|me\s+(?:costo|costaron|cobro|cobraron|salio|salieron|clavaron|sacaron|quitaron)|se\s+me\s+(?:fue|fueron)|solte|desembolse|yapee|plinee|transferi|deposite|cancele|abone|recargue|di\s+\d+|puse\s+\d+|deje\s+\d+|gastamos|pagamos|invite|fueron\s+\d+',
);
final _entro = _w(
  r'cobre|vendi|gane|recibi|me\s+(?:adelant(?:o|aron)|abon(?:o|aron)|devolv(?:io|ieron)|reembols(?:o|aron)|pag(?:o|aron)|yape(?:o|aron)|pline(?:o|aron)|deposit(?:o|aron)|transfiri(?:o|eron)|cay(?:o|eron)|entr(?:o|aron)|lleg(?:o|aron)|di(?:o|eron)\s+\d|mand(?:o|aron)\s+\d|gire?aron)|(?:cayo|llego|entro)\s+(?:el|la|mi)\s+(?:sueldo|pago|quincena|gratificacion|grati|cts|bono)',
);

final _meDevolvio = _w(r'me\s+(?:devolv(?:io|ieron)|pag(?:o|aron)|abon(?:o|aron)|dio)');

/// Un pasado cualquiera, con su tilde.
final _otroVerbo = RegExp(r'[a-zñ]{2,}(?:ó|aron|ieron)(?![a-záéíóúñ])');

/// No pasó, no es suyo o no es seguro.
final _irreal = _w(
  r'casi|estaba[n]?\s+por\s+[a-z]+|me\s+arrepenti|creo\s+que|como\s+que|iba\s+a|iban\s+a|queria[ns]?|pensaba|pense\s+en|costaba[n]?|cuesta[n]?|esta[n]?\s+a\s+\d+|vale[n]?|valia[n]?|dice[n]?|dicen|dijo|dijeron|me\s+conto|al\s+final\s+no|no\s+(?:pague|compre|gaste|le\s+(?:di|pague|compre)|me\s+(?:cobro|cobraron|alcanzo|pago|pagaron|dio|dieron)|lo\s+compre|la\s+compre)|nunca|gratis|me\s+(?:invito|invitaron|regalo|regalaron)(?!\s+\d)|hubiera|habria|ojala|creo|parece|capaz|quizas?|tal\s+vez|supuestamente|pedia[n]?|pide[n]?|ofrec\w+|(?<!\ben\s)oferta|presupuesto|cotiz\w+|gastaria|deberia[n]?|si\s+(?:me|lo|la|junto|gano|vendo|consigo)|imaginate|como\s+si',
);
final _deTercero = RegExp(
  r'(?<!\ba\s)\b(?:mi|su|el|la)\s+(?!sueldo|pago|quincena|gratificacion|grati|cts|bono|taxi\w*|menu|almuerzo)[a-z]+\s+(?:[a-z]+\s+)?(?<!\bme\s)(?:gasto|compro|cobra|gana|gano|vendio|debe|gastaron|compraron)\b',
);
final _yaNo = _w(
  r'ya\s+no|al\s+final\s+no|se\s+(?:cancelo|suspendio|postergo|paso)|cancel(?:o|aron)|suspendieron|postergaron|no\s+(?:voy|vamos|va|hay)|iba\s+a|si\s+(?:puedo|me\s+da|hay|no)|la\s+pasaron|lo\s+pasaron',
);
final _corrige = _w(
  r'digo|perdon|miento|mejor\s+dicho|no\s+espera|(?<!\b(?:me|te|nos|la|lo)\s)espera|me\s+equivoque|o\s+sea|no\s+mejor|corrijo',
);

final _deVarios = _w(
  r'(?:somos|eramos|fuimos|ibamos|estabamos)\s+(?:los\s+)?(?:\d+|(?:[a-z]+\s+){1,4}y\s+yo)|a\s+medias|mitad|miti|(?:entre|para)\s+(?:los\s+)?\d+|partes\s+iguales|su\s+parte|por\s+cabeza|cada\s+un[oa]\s+(?:me|pone|debe)',
);
final _suyoNomas = _w(
  r'invite|invito\s+yo|cada\s+(?:uno|quien|cual)\s+(?:puso|pago|paga)\s+lo\s+su[yo]+|a\s+mitad|la\s+mitad\s+de\s+(?:precio|un)|voy\s+por\s+la\s+mitad',
);

/// Termina donde nadie termina.
final _cortada = RegExp(
  r'\b(?:y|e|o|de|del|al|a|con|para|por|en|el|la|los|las|(?<!cada )una?|que|mi|son|como|le|me|se)\s*[.,]*$',
);
final _loPide = RegExp(
  r'\b(?:recuerdame|acuerdame|avisame|tengo\s+que|hay\s+que|agendame|necesito|quiero)\b|^[a-z]+[aei]r(?:l[eoa]s?|me|se)?\b',
);

/// Cuenta algo, no nombra algo.
final _narra = _w(
  r'fui|era|eran|fue|estaba|estuve|tenia|dijo|dice|dicen|quedo|quedamos|llego|salio|sali|puse|pero|porque|entonces|asi\s+que|o\s+sea|hizo|hice|siempre|ayer|anoche',
);
final _malInicio = RegExp(
  r'^(?:y|que|pero|me|lo|los|las|de|del|no|si|se|le|les|son|es|eso|con|por|para|en|a|al|o|ya|como|ahi|ese|esa)\b(?!\s+[a-z]+[aei]r\b)',
);

const _vacias = {
  'para', 'pero', 'como', 'este', 'esta', 'esto', 'eso', 'esos', 'esas', //
  'ese', 'esa', 'que', 'con', 'por', 'los', 'las', 'una', 'uno', 'unos',
  'unas', 'del', 'sus', 'mis', 'muy', 'mas', 'sin', 'donde', 'cuando', 'porque',
  'nomas', 'pues', 'tambien', 'luego', 'despues', 'entonces', 'ahora', 'ahorita',
  'hoy', 'manana', 'ayer', 'anoche', 'noche', 'tarde', 'dia', 'dias', 'semana',
  'mes', 'meses', 'ano', 'soles', 'sol', 'lucas', 'dolares', 'tengo', 'hay',
  'voy', 'vamos', 'fue', 'fueron', 'son', 'era', 'eran', 'estan', 'todo',
  'toda', 'todos', 'todas', 'otro', 'otra', 'algo', 'mio', 'mia', 'recuerdame',
  'acuerdame', 'avisame', 'anota', 'anotame', 'apunta', 'apuntame', 'agendame',
  'agenda', 'quiero', 'quisiera', 'necesito', 'favor', 'porfa', 'matix', 'oye',
  'total', 'cada', 'media', 'cuarto', 'hora', 'horas', 'minutos', 'nos', 'les',
  'gaste', 'pague', 'compre', 'costo', 'salio', 'cobraron', 'cobro', 'cobre',
  'debo', 'debe', 'deben', 'preste', 'presto', 'devolver', 'pagar', 'pago', 'yape',
  'yapee', 'plin', 'plinee', 'vendi', 'comi', 'almorce', 'cene', 'desayune', 'tome',
  'dormi', 'corri', 'meta', 'ahorrar', 'juntar', 'comprar', 'tarea', 'pendiente',
  'alarma', 'despiertame', 'pon', 'ponme', 'ponle', 'crea', 'faltan', 'falta', 'toca',
  'digo', 'perdon', 'mejor', 'osea', 'sea', 'verdad', 'casi', 'solo', 'recien',
  'pagaron', 'yapeo', 'yapearon', 'depositaron', 'gastamos', 'fui', 'estuve', 'vez',
  'antes', 'hasta', 'desde', 'entre', 'proximo', 'proxima', 'viene', 'pasado',
  'lunes', 'martes', 'miercoles', 'jueves', 'viernes', 'sabado', 'domingo', //
};

String _raiz(String w) => w.length <= 5 ? w : w.substring(0, w.length - 2);

/// Qué parte de las palabras con contenido no se ve en nada de lo guardado.
double _sinCubrir(String n, List<Cosa> cosas) {
  final dichas = {
    for (final m in RegExp(r'[a-z]{3,}').allMatches(n))
      if (!_vacias.contains(m[0])) _raiz(m[0]!),
  };
  if (dichas.length < 2) return 0;
  final vistas = [
    for (final c in cosas) normFecha('${c.titulo} ${c.orden()?.persona ?? ''} '
        '${c.orden()?.nota ?? ''} ${c.pago?.nombre ?? ''}'),
  ].join(' ');
  // Lo que se come, toma o entrena se guarda entero.
  final enteras = [
    for (final c in cosas)
      if (const {
        TipoCosa.comida, TipoCosa.agua, TipoCosa.sueno, TipoCosa.entreno, //
        TipoCosa.apunte, TipoCosa.alarma, TipoCosa.peso,
      }.contains(c.tipo))
        normFecha(c.texto),
  ].join(' ');
  final faltan = dichas.where((w) => !vistas.contains(w) && !enteras.contains(w));
  return faltan.length / dichas.length;
}

DateTime _d(DateTime x) => DateTime.utc(x.year, x.month, x.day);

/// Los días que puede ser un tramo dicho: hacia adelante y hacia atrás.
Set<DateTime> _dias(String tramo, DateTime ahora) {
  final hoy = _d(ahora);
  if (RegExp(r'\b(?:anteayer|antier|antes de ayer)\b').hasMatch(tramo)) {
    return {hoy.subtract(const Duration(days: 2))};
  }
  if (RegExp(r'\b(?:ayer|anoche)\b').hasMatch(tramo)) {
    return {hoy.subtract(const Duration(days: 1))};
  }
  final l = leerCuando(tramo, ahora);
  return {
    if (l.dia != null) ...{
      l.dia!,
      for (var i = 1; i <= 2; i++) l.dia!.subtract(Duration(days: 7 * i)),
    },
  };
}

Set<DateTime> _diasDe(Cosa c, DateTime hoy) {
  final o = c.tipo == TipoCosa.deuda ? c.orden() : null;
  final v = o?.vence(hoy);
  return {
    if (c.dia != null) c.dia!,
    if (c.fin != null) _d(c.fin!),
    if (c.noAntes != null) _d(c.noAntes!),
    if (c.pago?.fecha != null) _d(c.pago!.fecha!),
    if (v != null) _d(v),
    if (o != null) _d(o.fecha(hoy)),
    if (c.tipo.esPasado && c.dia == null) hoy,
  };
}

bool _repite(Cosa c) =>
    c.recurrencia != null || c.pago?.repite != null || c.anual;

/// Lo que se guarda, sin preguntas ni charla.
List<Cosa> _guardables(List<Cosa> cosas) => [
  for (final c in cosas)
    if (!const {TipoCosa.pregunta, TipoCosa.orden, TipoCosa.charla}
        .contains(c.tipo))
      c,
];

Confianza confianzaDe(String original, List<Cosa> cosas, DateTime ahora) {
  final p = <String, double>{};
  final g = _guardables(cosas);
  if (g.isEmpty) return Confianza(p);
  // "anota que…": va como lo dijo.
  if (g.every((c) => c.tipo == TipoCosa.apunte)) return Confianza(p);
  // Una pregunta en medio ya se contesta: la duda es sobre lo que se guarda.
  final n = normFecha(
    prepararDicho(
      g.length == cosas.length ? original : g.map((c) => c.texto).join(', '),
      ahora,
    ),
  );
  final hoy = _d(ahora);
  void pon(String k, double v) => p[k] = (p[k] ?? 0) + v;

  if (porRevisar(original, cosas, ahora) case final q?) pon('cuadre:$q', 1);

  // "me costó como ochenta y": se cortó antes de terminar.
  if (_cortada.hasMatch(n)) pon('cortada', 1);

  // Los días y las horas que dijo.
  final hechos = {for (final c in g) ..._diasDe(c, hoy)};
  final ts = tiemposDe(n);
  for (final t in ts) {
    for (final x in t.partes) {
      final s = n.substring(x.ini, x.fin);
      // "a media mañana", "por navidad": cuándo del día, o el motivo.
      if (RegExp(r'\b(?:media|medio|por|por\s+navidad)\s*$').hasMatch(n.substring(0, x.ini))) continue;
      if (RegExp(r'^(?:(?:(?:en|por|de|a)\s+)?(?:toda\s+)?la\s+(?:misma\s+)?(?:manana|tarde|noche)|(?:ese|el)\s+mismo\s+dia)$').hasMatch(s.trim())) continue;
      if (x.hora) {
        if (!RegExp(r'\d').hasMatch(s) || RegExp(r'^(?:en|dentro|por|durante)\b').hasMatch(s)) continue;
        final i = leerCuando(s, ahora);
        final h = i.inicio;
        if (h == null) continue;
        bool es(DateTime? y) =>
            y != null &&
            y.minute == h.minute &&
            (RegExp(r'manana|tarde|noche|madrugada|[ap]m').hasMatch(s)
                ? y.hour == h.hour
                : y.hour % 12 == h.hour % 12);
        if (!g.any((c) => es(c.conHora ? c.inicio : null) || es(c.fin) || c.tipo == TipoCosa.sueno || c.tipo == TipoCosa.comida)) {
          pon('hora', 1);
        }
      } else if (leerCuando(s, ahora).recurrente) {
        if (!g.any(_repite)) pon('repite', .6);
      } else {
        final dias = _dias(s, ahora);
        if (dias.isNotEmpty && dias.intersection(hechos).isEmpty && !g.any(_repite)) {
          pon('dia', 1);
        }
      }
    }
  }
  // Dijo un solo día y no todas las cosas lo tienen.
  final conDia = [for (final t in ts) if (t.dia) t];
  if (conDia.length == 1 && g.length > 1) {
    final sin = g.where((c) => c.dia == null || c.tipo.esPasado && c.dia == hoy);
    if (sin.isNotEmpty && sin.length < g.length) pon('dia de una', .2);
  }

  final hayPlata = montosDichos(n).isNotEmpty;
  final tipos = {for (final c in g) c.tipo};
  for (final (k, re, valen) in _familias) {
    if (re.hasMatch(n) && tipos.intersection(valen).isEmpty) {
      // "devolver el libro", "ahorrar luz": sin plata es algo por hacer.
      // "me devolvió los 40 que me debía": entró plata, y al guardar se
      // descuenta de su deuda.
      if (k == 'deuda' && tipos.contains(TipoCosa.ingreso) && _meDevolvio.hasMatch(n)) continue;
      final leve = !hayPlata && (k == 'deuda' || k == 'meta');
      pon('familia $k', leve ? .3 : 1);
    }
  }
  if (hayPlata) {
    if (_salio.hasMatch(n) &&
        tipos.intersection(const {TipoCosa.gasto, TipoCosa.transferencia, TipoCosa.deuda}).isEmpty) {
      pon('salió plata', 1);
    }
    if (_entro.hasMatch(n) &&
        tipos.intersection(const {TipoCosa.ingreso, TipoCosa.transferencia, TipoCosa.deuda}).isEmpty) {
      pon('entró plata', 1);
    }
  }

  // Dos montos y ninguno quedó: preguntar "¿cuánto fue?" pierde lo demás.
  if (montosDichos(n).length > 1 &&
      g.any((c) => c.tipo == TipoCosa.gasto && c.monto == null)) {
    pon('varios montos', 1);
  }

  // Suena a cuenta de varios y se iba a guardar como un gasto entero.
  if (tipos.contains(TipoCosa.gasto) &&
      !tipos.contains(TipoCosa.deuda) &&
      _deVarios.hasMatch(n) &&
      !_suyoNomas.hasMatch(n)) {
    pon('entre varios', .8);
  }

  final unaPlata = g.where((c) => c.tipo.esPlata).length == 1;
  for (final c in g) {
    final t = normFecha(c.texto), q = normFecha(c.titulo).trim();
    final palabras = q.isEmpty ? 0 : q.split(RegExp(r'\s+')).length;
    if (c.tipo.esPlata || c.tipo == TipoCosa.deuda || c.tipo == TipoCosa.pago && !_loPide.hasMatch(t)) {
      if (_irreal.hasMatch(g.length == 1 ? n : t)) pon('solo lo menciona', .8);
      if (_deTercero.hasMatch(g.length == 1 || unaPlata ? n : t)) pon('de otro', .8);
      // Con una sola cosa se mira lo dicho: el motor pudo completar el verbo.
      if (c.tipo == TipoCosa.gasto && !_salio.hasMatch(g.length == 1 ? n : t)) {
        // "me pasó 20", "entraron 300": pasó algo, y no se sabe si es gasto.
        final dicho = (g.length == 1 ? original : c.texto).toLowerCase();
        pon('sin verbo de gasto', _otroVerbo.hasMatch(dicho) ? .6 : .2);
      }
      if (c.tipo == TipoCosa.deuda && detectarDeuda(c.texto) == null && c.deuda == null) {
        pon('deuda dudosa', 1);
      }
    } else if (c.tipo == TipoCosa.tarea || c.tipo == TipoCosa.evento) {
      if (c.noVa == null && _yaNo.hasMatch(t)) pon('ya no', .8);
      if (_malInicio.hasMatch(q)) pon('pedazo', c.conHora ? .2 : .5);
      if (_narra.hasMatch(q)) pon('cuenta', .5);
      // Plata contada que acabó siendo una tarea o una cita.
      if (montosDichos(q).isNotEmpty) pon('plata como tarea', _loPide.hasMatch(t) ? .1 : .7);
    }
    // Un gasto o lo que comió puede tener título largo; una tarea, no.
    if (palabras > 8 && (c.tipo == TipoCosa.tarea || c.tipo == TipoCosa.evento)) pon('largo', .15 * (palabras - 8));
    if (!c.segura) pon('sin clasificar', c.inicio == null ? .5 : .1);
  }
  if (_corrige.hasMatch(n)) pon('se corrigió', .3);

  final r = _sinCubrir(n, g);
  if (r > .25) pon('sin cubrir', (r - .25) * 1.2);
  return Confianza(p);
}

/// Ni corta ni larga, y leída de una vez deja dudas: mejor por partes.
bool mejorPorPartes(String original, List<Cosa> cosas, DateTime ahora) =>
    original.trim().split(RegExp(r'\s+')).length >= 14 &&
    cosas.every((c) => c.reparto == null && c.deuda == null) &&
    !confianzaDe(original, cosas, ahora).alta;

/// Tan larga que es una historia: no se adivina todo, se muestra una lista.
bool esRelato(String original) {
  return original.trim().split(RegExp(r'\s+')).length >= 25;
}

final _precio = _w(r'costaba[n]?|cuesta[n]?|vale[n]?|valia[n]?');

/// "costaba 40 pero no pagué", "mi hermano gastó 300": habla de plata, pero
/// no de la suya. Los comandos de Plata no deben anotarla.
bool soloMencionaPlata(String dicho, DateTime ahora) {
  final n = normFecha(prepararDicho(dicho, ahora));
  return RegExp(r'\d').hasMatch(n) &&
      (_salio.hasMatch(n) || montosDichos(n).isNotEmpty || _precio.hasMatch(n)) &&
      (_irreal.hasMatch(n) || _deTercero.hasMatch(n));
}

/// ¿Trae algo que valdría la pena no perder? "hola", "ya vuelvo": no.
bool traeAlgo(String dicho, DateTime ahora) {
  final n = normFecha(prepararDicho(dicho, ahora));
  if (n.trim().split(RegExp(r'\s+')).length < 4) return false;
  // Un número suelto ("la cuota de 270") casi siempre es plata o cantidad.
  return RegExp(r'\d{2,}|\bpendiente\b').hasMatch(n) ||
      montosDichos(n).isNotEmpty ||
      tiemposDe(n).any((t) => t.dia || t.hora) ||
      _salio.hasMatch(n) ||
      _entro.hasMatch(n) ||
      _loPide.hasMatch(n) ||
      _familias.any((f) => f.$2.hasMatch(n));
}
