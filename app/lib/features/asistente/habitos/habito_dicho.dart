/// Lo que dice de sus hábitos diarios: "ya hice mi inglés", "hoy no medito",
/// "avísame de leer a las 9", "ponme a repasar inglés". Sin IA y puro.
///
/// Los hábitos son SUYOS (salen de Metas): el verbo se conjuga del título
/// ("Leer 20 minutos" → leí, leo, lectura). Lo que no es de un hábito vuelve en
/// [LecturaHabitos.resto] y sigue su camino de siempre. Lo dudoso se pregunta.
library;

import '../../../core/comandos/fechas_es.dart' show normFecha;
import '../entender/dicho.dart' show horasDichas;
import '../entender/sueno_dicho.dart' show horasDeSueno;
import '../entender/relato.dart' show empiezaAccion;
import '../entender/ruido.dart' show quitarRuido;
import '../entender/tiempo.dart';
import '../entender/vocabulario.dart' show reEjercicio, reGasto, rePregunta;
import '../nlu/normalizar.dart' show prepararFrase;

const _claveIngles = 'ingles';

/// Un hábito suyo, con las formas en que puede nombrarlo.
class HabitoSuyo {
  HabitoSuyo({
    required this.id,
    required String titulo,
    String? clave,
    this.minima,
    this.avisoMinuto,
  }) : esIngles =
           clave == _claveIngles ||
           normFecha(titulo).trim().startsWith(_claveIngles),
       nombre = _corto(titulo) {
    final n = normFecha(nombre).trim();
    final w = esIngles ? 'ingles' : n.split(RegExp(r'\s+')).first;
    if (esIngles) {
      _sustantivo = 'ingles';
      _pasado = _presente = null;
    } else if (RegExp(r'^[a-z]{2,}[aei]r(?:me)?$').hasMatch(w)) {
      final (p, h, s) = _formas(w.replaceFirst(RegExp(r'me$'), ''));
      _pasado = p;
      _presente = h;
      _sustantivo = s;
    } else {
      _pasado = _presente = null;
      _sustantivo = RegExp.escape(n);
    }
  }

  final String id;
  final String nombre;
  final bool esIngles;

  /// Lo mínimo que cuenta en un día pesado ("5 frases").
  final String? minima;
  final int? avisoMinuto;

  /// "lei", "leo" y "leer|lectura". Los dos primeros, null si no es un verbo.
  late final String? _pasado, _presente;
  late final String _sustantivo;

  @override
  bool operator ==(Object other) => other is HabitoSuyo && other.id == id;
  @override
  int get hashCode => id.hashCode;

  static String _corto(String t) {
    final s = t
        .split(RegExp(r'[,:(]|\s\d|\s(?:todos|cada|por\s+\d|al\s+d[ií]a)\b'))
        .first
        .trim();
    return s.isEmpty ? t.trim() : s;
  }

  static (String, String, String) _formas(String inf) {
    final raiz = inf.substring(0, inf.length - 2), fin = inf.substring(inf.length - 2);
    const raras = {
      'leer': ('lei', 'leo', 'leer|lectura'),
      'hacer': ('hice', 'hago', 'hacer'),
      'ir': ('fui', 'voy', 'ir'),
      'escribir': ('escribi', 'escribo', 'escribir|escritura'),
      'meditar': ('medite', 'medito', 'meditar|meditacion'),
      'estirar': ('estire', 'estiro', 'estirar|estiramientos?'),
      'orar': ('ore', 'oro', 'orar|oracion'),
      'rezar': ('rece', 'rezo', 'rezar'),
    };
    final r = raras[inf];
    if (r != null) return r;
    if (fin != 'ar') return ('${raiz}i', '${raiz}o', inf);
    final suave = raiz.endsWith('c')
        ? '${raiz.substring(0, raiz.length - 1)}qu'
        : raiz.endsWith('g')
        ? '${raiz}u'
        : raiz.endsWith('z')
        ? '${raiz.substring(0, raiz.length - 1)}c'
        : raiz;
    return ('${suave}e', '${raiz}o', inf);
  }

  /// Gimnasio, correr, agua, dormir: esas áreas ya tienen lo suyo.
  bool get _deOtraArea => RegExp(
    r'\b(?:agua|dormir|dormirme|acostarme|correr|caminar|nadar|trotar|entrenar|gimnasio|gym|box|peso|ahorrar|gastar)\b',
  ).hasMatch(normFecha(nombre)) || !esIngles && reEjercicio.hasMatch(normFecha(nombre));
}

enum QueHabito {
  /// Ya lo hizo: se marca.
  hecho,

  /// Hoy no: no se marca nada y se dice.
  no,

  /// Cambia la hora del aviso.
  hora,

  /// Quiere ponerse con el inglés ahora.
  abrir,

  /// "Más tarde leo": no hay nada que guardar todavía.
  luego,

  /// Estaba marcado y ya confirmó que no lo hizo.
  quitar,

  /// Falta saber qué hizo o a qué hora: se pregunta.
  duda,
  dudaHora,
}

class AccionHabito {
  const AccionHabito(this.que, this.habito, {this.dia, this.minimo = false, this.minuto});
  final QueHabito que;

  /// null = no dijo cuál.
  final HabitoSuyo? habito;
  final DateTime? dia;
  final bool minimo;
  final int? minuto;

  AccionHabito con({QueHabito? que, HabitoSuyo? habito, DateTime? dia, bool? minimo, int? minuto}) =>
      AccionHabito(
        que ?? this.que,
        habito ?? this.habito,
        dia: dia ?? this.dia,
        minimo: minimo ?? this.minimo,
        minuto: minuto ?? this.minuto,
      );

  /// Dijo cuál era. "A las 9" se lee cerca de la hora que ese ya tenía.
  AccionHabito conCual(HabitoSuyo h) {
    final m = minuto;
    if (que != QueHabito.dudaHora || m == null) return con(habito: h);
    final hora = m ~/ 60 > 12 ? m ~/ 60 - 12 : m ~/ 60;
    return con(
      habito: h,
      que: QueHabito.hora,
      minuto: minutoDicho('a las $hora:${(m % 60).toString().padLeft(2, '0')}', antes: h.avisoMinuto),
    );
  }
}

class LecturaHabitos {
  const LecturaHabitos(this.acciones, this.resto);
  final List<AccionHabito> acciones;

  /// Lo que no era de un hábito, para el motor de siempre.
  final String resto;
}

RegExp _re(String s) => RegExp(s);
const _i = r'(?<![a-z0-9])';
const _f = r'(?![a-z0-9])';

/// De qué se puede hablar "de inglés" sin que sea otra cosa ("la clase de
/// inglés", "el libro de inglés" sí lo son).
const _parteDelHabito =
    'frases?|ejercicios|minutos?|minutitos?|practica|repaso|sesion|rato|ratito|aviso|avisos|hora|horario|alarma|recordatorio|rutina|dias?|minimo|habito|lo|algo|poco|toque|pagina|paginas|capitulo|capitulos|notificacion|parte|vez|hice|avisame|recuerdame|acuerdame|acordar|avises|recuerdes|acuerdes|avise|olvide|nada|ganas|tema|bloque|vida|tiempo|energia|cuerpo|fuerzas|animo|pila|paso|olvido|version|chiquita|corta|flojera|pereza|da';

final _separador = _re(
  r'\s*(?:[,;.]+|(?<![a-z0-9])(?:y|e|pero|tambien|luego|despues|ademas|aparte|encima|ah|entonces)(?![a-z0-9]))(?:\s*(?:[,;.]+|(?<![a-z0-9])(?:y|e|pero|tambien|luego|despues|ademas|ah|este|eh)(?![a-z0-9])))*\s*',
);

final _duda = _re(
  '$_i(?:creo\\s+que|olvide\\s+(?:de\\s+)?(?:marcar|anotar|registrar|apuntar)|no\\s+me\\s+acuerdo|no\\s+(?:se|estoy\\s+segur[oa])\\s+si|no\\s+estoy\\s+segur[oa]|ya\\s+fue|a\\s+medias|a\\s+la\\s+mitad|no\\s+(?:lo\\s+|la\\s+)?(?:termine|acabe|complete)|casi|quiza|quizas|tal\\s+vez|de\\s+repente|me\\s+falto|empece)$_f',
);
final _dudaNo = _re('$_i(?:creo\\s+que|me\\s+parece\\s+que)\\s+(?:hoy\\s+)?no$_f');
final _no = _re(
  '$_i(?:no|tampoco|ni)\\s+(?:(?:lo|la|le|me|hay|he|hoy|tengo|te|se|les|creo\\s+que|mas|pienso|puedo|podre|quiero|pude|voy|alcance|llegue|a|al|con|el|mi|poder|de)\\s+)*(?:hago|hice|hacer|haga|haremos|voy|pude|puedo|podre|toque|toco|tocar|llego|llegue|llegar|alcance|alcanzo|alcanza|da|dio|practico|practique|practicar|repaso|repase|estudio|estudie|cumpli|cumplir|hecho|quiero|quise|anda|ganas|tiempo|cabeza|abri|avance|va|saldra|sale|salio|medito|da\\s+(?:la\\s+vida|para)|marques|cuenta|pienso|hubo|estoy|contigo)$_f'
  '|$_i(?:se\\s+me\\s+(?:paso|olvido|fue)|(?:me\\s+)?olvide)$_f(?!\\s+(?:de\\s+)?(?:marcar|anotar|decir|contar|registrar|apuntar|avisar))'
  '|$_i(?:paso|pasare)\\s+(?:con|de|del|por)$_f|$_i(?:me\\s+)?salto$_f|$_i(?:hoy|lo)\\s+(?:lo\\s+)?dejo$_f|$_i(?:nada(?!\\s+mas)|cero|descanso|fallo|falle|zafo|se\\s+cancela|olvidate|no\\s+va)$_f',
);
final _hecho = _re(
  '$_i(?:hice|hicimos|hecho|hecha|hechos|termine|acabe|cumpli|cumplido|cumplida|practique|repase|estudie|complete|completado|completada|listo|lista|listos|listas|check|chequeado|ya\\s+esta|ya\\s+estuvo|ya\\s+quedo|avance|meti|marca(?:me|lo|la|melo)?|marcado|tacha|tachalo|logre|pude|despache|terminado|terminada|acabo\\s+de|ya\\s+toco|le\\s+di|estuve|me\\s+toco|sali\\s+de|adelante|(?:llegue|alcance)\\s+a\\s+hacer)$_f',
);
final _pideHora = _re(
  '$_i(?:avis[a-z]*|recordatorio|recuerd[a-z]*|acuerd[a-z]*|acordar(?:me)?|alarma|hora|horario|suene|sonar|suena|toque|notifi[a-z]*|pasa(?:lo|la|me|melo)?|pon(?:lo|la|me|le|melo)?|cambi[a-z]*|muev[a-z]*|corre(?:lo|la)|adelanta(?:lo|la|me)?|atrasa(?:lo|la|me)?|todos\\s+los\\s+dias|diario|cada\\s+dia|siempre)$_f',
);
final _pideCambioHora = _re(
  '$_i(?:cambi[a-z]*|muev[a-z]*|pasa(?:lo|la|me|melo)|adelanta(?:lo|la|me)?|atrasa(?:lo|la|me)?|corre(?:lo|la)|(?:el|otro|un)\\s+aviso|avis[ae]s?(?:me)?|hora|horario|recordatorio)$_f',
);
final _abre = _re(
  '$_i(?:ponme|pon|poneme|quiero|quisiera|vamos|vamonos|abre|abrelo|abreme|abrir|abrirlo|dale|empecemos|empezar|empezamos|empieza|comencemos|comenzar|hagamos|practiquemos|repasemos|estudiemos|toca|a\\s+practicar|a\\s+repasar|a\\s+hacer|hora\\s+de|arranca|arrancamos|arranquemos|sigamos|jalemos|metamosle|entra|entremos|lanza|muestrame|sacame|dame|tomame|hazme)$_f',
);
final _luego = _re(
  '$_i(?:mas\\s+(?:tarde|rato|noche)|luego|al\\s+rato|en\\s+(?:un|otro)\\s+rato|esta\\s+noche|en\\s+la\\s+(?:noche|tarde|manana)|a\\s+la\\s+noche|despues|manana|pasado|saliendo|cuando|ahorita|ahora|temprano|tempranito|el\\s+(?:lunes|martes|miercoles|jueves|viernes|sabado|domingo|finde))$_f',
);
final _futuro = _re(
  '$_i(?:hago|hare|le\\s+(?:meto|doy|entro)|voy\\s+a|me\\s+pongo|lo\\s+hago|la\\s+hago|toca)$_f',
);
final _minimo = _re(
  '$_i(?:(?:lo|el|puro|version|un)\\s+minim[oa]|version\\s+(?:chiquita|corta|chica|breve|rapida)|minimo|(?<!no )solo|solamente|apenas(?!\\s+(?:me|llegue|desperte|sali|pude))|nomas|nada\\s+mas|poquito|un\\s+poquito)$_f',
);
final _soloMinimo = _re(
  '^(?:(?:pero|fue|hice|solo|solamente|puro|fueron|la\\s+verdad|en\\s+verdad|ya|si|este|hoy|bueno|con)\\s+)*(?:lo|el|la|un)?\\s*(?:version\\s+)?minim[oa](?:\\s+(?:nomas|nada\\s+mas|ah|pues|ya|hoy|no\\s+mas))*\$',
);
final _marcaje = _re(
  '^(?:(?:se\\s+)?me\\s+)?(?:(?:olvid[eo]|paso)\\s+(?:de\\s+)?)?(?:marcar(?:lo|la)?|marca(?:lo|la|melo)|anotar(?:lo)?|anota(?:lo|melo)|apunta(?:lo)|ponlo|registralo|cuentalo)(?:\\s+(?:como\\s+)?(?:hecho|listo|ya|pues|porfa))*\$',
);
final _otroPedido = _re(
  '$_i(?:tengo\\s+que|hay\\s+que|debo|deberia|necesito|recuerdame|acuerdame|comprar|pagar|inscribirme|matricularme|buscar|ver\\s+una?)$_f',
);
final _deTodos = _re(
  '$_i(?:todos\\s+(?:mis|los)\\s+habitos|mis\\s+habitos(?:\\s+de\\s+hoy)?|(?:los|mis)\\s+habitos\\s+(?:de\\s+hoy|completos))$_f',
);

/// Lo que puede seguir a "leí" sin que hable de otra cosa ("leí el mensaje").
final _objetoAjeno = _re(
  '^\\s*(?!lo\\s+(?:que\\s+(?:hice|hago|toca)|de\\s+(?:hoy|ayer|siempre)|mio)$_f)(?:(?:como|asi|recien|ya|hoy|bien)\\s+)*(?:'
  '(?:el|los|las|al|a|lo|le|les|sobre|en\\s+(?:el\\s+(?:periodico|diario|face|grupo|chat)|internet|facebook|instagram|whatsapp|las?\\s+noticias?)|que|tu|tus|su|sus|un\\s+(?:mensaje|correo|articulo|contrato|informe|aviso|post)|una\\s+(?:noticia|carta|receta)|con)\\s+(?!libro|novela|paginas?|capitulos?|lectura|rato|minutos?|toque|hoy|las?\\s+\\d|lunes|martes|miercoles|jueves|viernes|sabado|domingo|dia|frases?|cuerpo|espalda|piernas|celular|carro|micro|combi|bus|cama|minimo|final|toque|tiro|despertar|levantarme|despertarme|llegar|volver)[a-z]+|la\\s+(?!lectura|novela|noche|manana|tarde|espalda|cama|verdad|combi)[a-z]+)',
);

String? _dowFuturo(String n) => _re('$_i(?:manana|pasado\\s+manana|hoy|(?:el\\s+|este\\s+)?(?:lunes|martes|miercoles|jueves|viernes|sabado|domingo))$_f').firstMatch(n)?[0];

const _dias = {'lunes': 1, 'martes': 2, 'miercoles': 3, 'jueves': 4, 'viernes': 5, 'sabado': 6, 'domingo': 7};

DateTime _solo(DateTime d) => DateTime.utc(d.year, d.month, d.day);

/// El día ya pasado del que habla, o null si no dijo.
DateTime? diaPasadoDicho(String n, DateTime ahora) {
  final hoy = _solo(ahora);
  if (_re('$_i(?:anteayer|antier|antes\\s+de\\s+ayer)$_f').hasMatch(n)) {
    return hoy.subtract(const Duration(days: 2));
  }
  if (_re('$_i(?:ayer|anoche)$_f').hasMatch(n)) return hoy.subtract(const Duration(days: 1));
  final d = _re('$_i(lunes|martes|miercoles|jueves|viernes|sabado|domingo)$_f').firstMatch(n)?[1];
  if (d != null) {
    final atras = (hoy.weekday - _dias[d]!) % 7;
    return hoy.subtract(Duration(days: atras == 0 ? 7 : atras));
  }
  return _re('${_i}hoy$_f').hasMatch(n) ? hoy : null;
}

/// Los minutos del día de la hora dicha. Sin "de la noche", la más cercana a
/// la que ya tenía. null si no dijo ninguna.
int? minutoDicho(String n, {int? antes}) {
  final ms = _re(
    '(?:$_i(a\\s+las?|para\\s+las?|tipo|las?)\\s+)?(?<![\\d:])(\\d{1,2})(?::(\\d{2}))?(?!\\d)(?!\\s+(?:frases?|minutos?|minutitos?|paginas?|hojas?|capitulos?|palabras?|veces|dias))\\s*(?:(am|pm)$_f|(?:de|en|por)\\s+la\\s+(manana|tarde|noche|madrugada))?',
  ).allMatches(n);
  for (final m in ms) {
    if (m[1] == null && m[3] == null && m[4] == null && m[5] == null) continue;
    final h = int.parse(m[2]!), min = int.parse(m[3] ?? '0');
    if (h > 23 || min > 59) continue;
    final f = m[4] ?? m[5] ?? _re('$_i(manana|tarde|noche|madrugada)$_f').firstMatch(n.substring(m.end))?[1];
    if (h > 12) return h * 60 + min;
    final am = (h % 12) * 60 + min, pm = am + 720;
    switch (f) {
      case 'am' || 'manana' || 'madrugada':
        return am;
      case 'noche' when h == 12:
        return min;
      case 'pm' || 'tarde' || 'noche':
        return pm;
    }
    if (antes != null) return (am - antes).abs() < (pm - antes).abs() ? am : pm;
    return h >= 5 && h < 12 && _re('$_i(?:desayun|despert|levant)').hasMatch(n) ? am : (h >= 6 && h <= 11 || h == 12 ? pm : pm);
  }
  return null;
}

/// Sin muletillas y con las horas en cifras ("6 30" → "6:30").
String _limpio(String texto) => horasDichas(
  prepararFrase(
    quitarRuido(
      horasDeSueno(texto, siempre: _pideHora.hasMatch(normFecha(texto))),
    ),
    sinonimos: false,
  ),
);

String prepararHabito(String texto) {
  var s = normFecha(texto);
  s = s.replaceAll(_re('${_i}in\\s+gles$_f'), 'ingles').replaceAll(_re('$_i(?:ingle|inglis|english|ingless)$_f'), 'ingles');
  return s;
}

class _Mencion {
  _Mencion(this.habito, this.ini, this.fin, this.forma);
  final HabitoSuyo habito;
  final int ini, fin;

  /// pasado | presente | nombre
  final String forma;
}

List<_Mencion> _menciones(String n, List<HabitoSuyo> hs) {
  final out = <_Mencion>[];
  for (final h in hs) {
    if (h._deOtraArea) continue;
    void busca(String? re, String forma) {
      if (re == null) return;
      for (final m in _re('$_i(?:$re)$_f').allMatches(n)) {
        final antes = n.substring(0, m.start);
        final despues = n.substring(m.end);
        if (forma != 'nombre') {
          // "se me estiró la chompa" y "leí el mensaje" son otra cosa.
          if (_re('${_i}se(?:\\s+(?:me|te|le|nos))?\\s+\$').hasMatch(antes)) continue;
          if (_objetoAjeno.hasMatch(despues)) continue;
        } else if (h.esIngles || h._pasado == null) {
          final de = _re('([a-z0-9]+)\\s+(?:de|del|en|para|para\\s+el)\\s+(?:(?:mi|el|la|lo)\\s+)?\$').firstMatch(antes);
          if (de != null && !_re('^(?:$_parteDelHabito|y|e|pero|aviso|que)\$').hasMatch(de[1]!)) continue;
          // "el inglés que conocí", "inglés básico": gente o cursos.
          if (_re('^\\s+(?:que\\s+(?:conoci|vino)|de\\s+la\\s+(?:oficina|u)|basico|intermedio|avanzado)').hasMatch(despues)) continue;
          if (_re('$_i(?:en|hablar|habla|hablo|clase|examen|curso|academia)\\s+\$').hasMatch(antes)) continue;
        } else if (_objetoAjeno.hasMatch(despues) || _re('^\\s+(?:todos|todas|tod[oa])\\s+(?:los|las|el|la)\\s+(?!dias)').hasMatch(despues)) {
          continue;
        }
        out.add(_Mencion(h, m.start, m.end, forma));
      }
    }

    busca(h._sustantivo, 'nombre');
    busca(h._pasado, 'pasado');
    busca(h._presente, 'presente');
  }
  return out..sort((a, b) => a.ini - b.ini);
}

/// Lo mínimo de ese hábito dicho con su cantidad: "una página", "5 frases".
bool _diceMinima(String n, HabitoSuyo h) {
  final m = _re(r'(\d+|una?)\s+([a-z]{4,})').firstMatch(normFecha(h.minima ?? ''));
  if (m == null) return false;
  final cuantos = m[1]!.startsWith('u') ? 1 : int.parse(m[1]!);
  final raiz = m[2]!.replaceFirst(RegExp(r'(?:es|s)$'), '');
  final base = raiz.length > 5 ? raiz.substring(0, raiz.length - 1) : raiz;
  for (final x in _re('$_i(\\d+|una?|dos|cinco)\\s+$base[a-z]*').allMatches(n)) {
    final v = switch (x[1]!) { 'un' || 'una' => 1, 'dos' => 2, 'cinco' => 5, final d => int.parse(d) };
    if (v <= cuantos) return true;
  }
  return false;
}

/// "leí tres páginas nada más" con mínimo de una: es más que lo mínimo.
bool _masQueMinima(String n, HabitoSuyo h) {
  final m = _re(r'(?:\d+|una?)\s+([a-z]{4,})').firstMatch(normFecha(h.minima ?? ''));
  if (m == null) return false;
  return _re('$_i\\d+\\s+${m[1]!.substring(0, 4)}[a-z]*').hasMatch(n) &&
      !_re('$_i(?:lo|el|puro)\\s+minimo$_f').hasMatch(n);
}

class _Clausula {
  _Clausula(this.ini, this.fin, this.n, this.menciones);
  final int ini, fin;
  final String n;
  final List<_Mencion> menciones;
}

/// Parte por separadores y donde empieza otra cosa; cada hábito nombrado con su
/// propio verbo abre la suya.
List<_Clausula> _clausulas(String n, List<HabitoSuyo> hs) {
  final ms = _menciones(n, hs);
  final cortes = <int>{0};
  final saltos = <(int, int)>[];
  for (final m in _separador.allMatches(n)) {
    if (m.end == m.start) continue;
    // "9 y media", "más tarde y": una hora no se parte.
    if (_re(r'\d\s*$').hasMatch(n.substring(0, m.start)) && _re(r'^(?:\d{1,2}|media|cuarto)(?![a-z0-9])').hasMatch(n.substring(m.end))) continue;
    // "más después": es cuándo.
    if (m[0]!.trim() == 'luego' && m.end == n.length) continue;
    // "el martes también medité": el día es de lo que sigue.
    if (_re('(?:^|[,.]\\s*)(?:el\\s+)?(?:hoy|ayer|anoche|anteayer|lunes|martes|miercoles|jueves|viernes|sabado|domingo)\$').hasMatch(n.substring(0, m.start))) continue;
    saltos.add((m.start, m.end));
    cortes.add(m.end);
  }
  bool dentro(int p) => saltos.any((s) => p > s.$1 && p < s.$2);
  for (final m in ms) {
    if (m.forma != 'pasado') continue;
    final antes = _re(r'(?:(?:no|ni|ya|tambien|tampoco|si|me|recien|apenas|ayer|hoy|anoche|solo|(?:el\s+)?(?:lunes|martes|miercoles|jueves|viernes|sabado|domingo))\s+)+$').firstMatch(n.substring(0, m.ini));
    final p = antes == null ? m.ini : antes.start;
    if (!dentro(p)) cortes.add(p);
  }
  // "inglés listo leer listo": el segundo hábito empieza donde se nombra.
  for (var k = 1; k < ms.length; k++) {
    final entre = n.substring(ms[k - 1].fin, ms[k].ini);
    if (ms[k].habito != ms[k - 1].habito && ms[k].forma == 'nombre' && _hecho.hasMatch(entre) && !cortes.any((c) => c > ms[k - 1].fin && c <= ms[k].ini)) {
      cortes.add(ms[k].ini);
    }
  }
  // Tras lo del hábito puede empezar otra cosa sin ninguna coma.
  for (final m in ms) {
    for (final w in _re(r'(?<=\s)[a-z]').allMatches(n)) {
      if (w.start <= m.fin || dentro(w.start) || ms.any((x) => w.start >= x.ini - 14 && w.start <= x.fin)) continue;
      final der = n.substring(w.start);
      // "medité apenas me levanté": cuándo fue, no otra cosa.
      if (_re('^(?:apenas|cuando|antes\\s+de|despues\\s+de|al)\\s').hasMatch(der)) break;
      if (_re('^(?:fue|esta|ya|nada|a)$_f').hasMatch(der)) continue;
      if (_re('$_i(?:apenas|cuando|a|al|la|lo|de|para|sin|que|antes|recien|despues|ni)\\s+\$').hasMatch(n.substring(0, w.start))) continue;
      if (reGasto.hasMatch(der) ||
          _re(r'^(?:comprar|pagar|llamar|gaste|pague|compre|recuerdame|anota|agenda|tengo|hay\s+que|me\s+(?:pagaron|debe|prestaron)|le\s+(?:preste|debo)|alarma|despiertame|dormi|me\s+(?:dormi|acoste))\s').hasMatch(der) ||
          empiezaAccion(der) && !_hecho.hasMatch(der.split(' ').take(2).join(' ')) && !_no.hasMatch(der.split(' ').take(3).join(' ')) && !_abre.hasMatch(der.split(' ').first) && !_futuro.hasMatch(der.split(' ').take(2).join(' ')) && !_re(r'^(?:me|lo|la|se)\s').hasMatch(der)) {
        cortes.add(w.start);
        break;
      }
    }
  }
  final cs = cortes.toList()..sort();
  return [
    for (final (k, a) in cs.indexed)
      () {
        final b = k + 1 < cs.length ? cs[k + 1] : n.length;
        final fin = saltos.where((s) => s.$2 == b).firstOrNull?.$1 ?? b;
        final f = fin < a ? a : fin;
        return _Clausula(a, f, n.substring(a, f).trim(), [for (final m in ms) if (m.ini >= a && m.ini < f) m]);
      }(),
  ];
}

/// null = esta parte no dice nada de un hábito.
AccionHabito? _leerParte(_Clausula c, HabitoSuyo h, String forma, DateTime ahora, {required bool sola}) {
  final n = c.n;
  if (rePregunta.hasMatch(n) && !_re('^que\\s+(?:lo|el|la|me|flojera|pereza|cansancio|fastidio)$_f').hasMatch(n) || _re('^(?:cuant[oa]s?|como|que\\s+tal|por\\s+que|cual)$_f').hasMatch(n)) return null;
  // Lo que pagó o debe por el inglés es de Plata.
  if (_re('$_i(?:soles|gaste|pague|pagar|compre|comprar|cobr[a-z]+|debo|cuota|mensualidad)$_f').hasMatch(n)) return null;
  final dia = diaPasadoDicho(n, ahora);
  final hoy = _solo(ahora);
  final minuto = minutoDicho(n, antes: h.avisoMinuto);
  final min = _diceMinima(n, h) || _minimo.hasMatch(n) && !_masQueMinima(n, h);
  // "qué flojera estirar": se queja, no pide nada.
  if (_re('^(?:(?:ay|uy|oye|ya)\\s+)*que\\s+(?:flojera|pereza|cansancio|fastidio)$_f').hasMatch(n)) {
    return AccionHabito(QueHabito.no, h, dia: hoy);
  }
  if (_dudaNo.hasMatch(n)) return AccionHabito(QueHabito.no, h, dia: dia ?? hoy);
  if (_duda.hasMatch(n) &&
      !(_no.hasMatch(n) && _re('ya\\s+fue').hasMatch(n)) &&
      (forma == 'pasado' || _hecho.hasMatch(n) || _no.hasMatch(n) || _duda.firstMatch(n)![0] != 'casi')) {
    return AccionHabito(QueHabito.duda, h, dia: dia ?? hoy, minimo: min);
  }
  final niega = _no.allMatches(n).lastOrNull;
  final negado =
      niega != null ||
      forma != 'nombre' && _re('$_i(?:no|ni|tampoco)\\s+(?:(?:lo|la|me|hoy|ya)\\s+)*(?:${h._pasado}|${h._presente})$_f').hasMatch(n) ||
      _re('$_i(?:${h._sustantivo})\\s+(?:(?:hoy|creo\\s+que|pues|ya|mejor)\\s+)*(?:no|nada)(?:\\s+(?:hoy|pues|ya))*\\s*\$').hasMatch(n) ||
      _re('^(?:hoy\\s+)?(?:no|nada|sin)\\s+(?:(?:hay|de)\\s+)?(?:${h._sustantivo})\\s*(?:hoy)?\$').hasMatch(n);
  final afirma = _hecho.allMatches(n).lastOrNull;
  // "no lo hice en la mañana, ya sí lo hice": manda lo último.
  final siHizo = _re('$_i(?:ya\\s+)?si\\s+(?:lo\\s+|la\\s+)?(?:hice|${h._pasado ?? 'hice'})$_f').hasMatch(n);
  if (negado && !siHizo) return AccionHabito(QueHabito.no, h, dia: dia ?? hoy);
  final pideHora = _pideHora.hasMatch(n) || _re('$_i(?:aviso|alarma|recordatorio)$_f').hasMatch(n);
  final unDia = _dowFuturo(n);
  final diario = _re('$_i(?:todos\\s+los\\s+dias|diario|cada\\s+dia|siempre|desde\\s+(?:hoy|manana)|de\\s+ahora\\s+en\\s+adelante)$_f').hasMatch(n);
  if (minuto != null && pideHora && forma != 'pasado') {
    // "recuérdame leer mañana a las 5" es para ese día, no su hora de siempre.
    if (unDia != null && !diario && !_re('de\\s+la\\s+manana|en\\s+la\\s+manana').hasMatch(n)) return null;
    // "ponme estudiar inglés a las 8" es una tarea; "ponme el inglés a las 8",
    // la hora del hábito.
    if (!diario && _re('$_i(?:pon|ponme|anota|anotame|apunta|apuntame|agenda|agendame)\\s+(?:estudiar|practicar|repasar|hacer)$_f').hasMatch(n)) return null;
    return AccionHabito(QueHabito.hora, h, minuto: minuto);
  }
  if (forma == 'pasado' || afirma != null && minuto == null || siHizo) {
    if (dia == null && _re('${_i}manana$_f').hasMatch(n.replaceAll(_re('(?:en|por|de|esta)\\s+(?:la\\s+)?manana'), ''))) return null;
    return AccionHabito(QueHabito.hecho, h, dia: dia ?? hoy, minimo: min);
  }
  if (minuto == null && _pideCambioHora.hasMatch(n) && (unDia == null || diario)) {
    return AccionHabito(QueHabito.dudaHora, h, minuto: _soloNumero(n, h.avisoMinuto));
  }
  if (minuto != null) return null;
  if (_re('$_i(?:pon|ponle|ponlo|ponme)$_f').hasMatch(n) && _soloNumero(n, h.avisoMinuto) != null && !_re('$_i\\d+\\s+(?:frases|minutos|paginas)').hasMatch(n)) {
    return AccionHabito(QueHabito.dudaHora, h, minuto: _soloNumero(n, h.avisoMinuto));
  }
  if (_otroPedido.hasMatch(n)) return null;
  if (h.esIngles && _abre.hasMatch(n) && !diario && !_re('$_i(?:veces|aprender|semana|mes)$_f').hasMatch(n) && _re('$_i(?:manana|mas\\s+tarde|luego|lunes|martes|miercoles|jueves|viernes|sabado|domingo|noche)$_f').firstMatch(n) == null) {
    return AccionHabito(QueHabito.abrir, h);
  }
  if ((forma == 'presente' || _futuro.hasMatch(n)) && _luego.hasMatch(n)) return AccionHabito(QueHabito.luego, h);
  // "voy a leer un rato antes de apagar la luz": lo hará, no es otra tarea.
  if (_re('^(?:(?:ya|bueno|oye|ahora|ahorita)\\s+)*voy\\s+a\\s+(?:${h._presente}|${h._sustantivo})\\s+(?:un\\s+(?:rato|ratito|toque|poco)|\\d+\\s+(?:minutos?|paginas?))$_f').hasMatch(n)) {
    return AccionHabito(QueHabito.luego, h);
  }
  final resto = n
      .replaceAll(_re('$_i(?:${h._sustantivo})$_f'), ' ')
      .replaceAll(_re('$_i(?:el|la|lo|mi|de|del|al|con|eh|este|ya|pues|oye|hoy|a|ver|mis)$_f'), ' ')
      .trim();
  if (resto.isNotEmpty && resto.replaceAll(_luego, '').trim().isEmpty) return AccionHabito(QueHabito.luego, h);
  if (min && resto.isNotEmpty && !_luego.hasMatch(n)) return AccionHabito(QueHabito.hecho, h, dia: dia ?? hoy, minimo: true);
  if (sola && resto.isEmpty) return AccionHabito(QueHabito.duda, h, dia: hoy);
  return null;
}

/// "ponle ocho al inglés": un número suelto que parece hora, por confirmar.
int? _soloNumero(String n, int? antes) {
  final m = _re('$_i(\\d{1,2})$_f').firstMatch(n);
  if (m == null) return null;
  final h = int.parse(m[1]!);
  if (h < 1 || h > 23) return null;
  return minutoDicho('a las $h', antes: antes);
}

/// Lo que dijo de sus hábitos. null = nada: que siga el camino de siempre.
LecturaHabitos? leerHabitos(String texto, DateTime ahora, List<HabitoSuyo> hs) {
  var orig = _limpio(texto);
  if (prepararHabito(orig) != normFecha(orig)) {
    orig = orig.replaceAll(RegExp(r'\bin\s+gles\b', caseSensitive: false), 'inglés').replaceAll(RegExp(r'\b(?:ingle|inglis|english|ingless)\b', caseSensitive: false), 'inglés');
  }
  // "meditar no solo estiré": son dos cosas.
  if (!_re(r'tambien|sino').hasMatch(normFecha(orig))) {
    orig = orig.replaceAllMapped(_re('(?<=[a-zñáéíóú] )no solo (?=[a-zñáéíóú]+[éí](?![a-zñáéíóú]))'), (_) => 'no,solo ');
  }
  final n = normFecha(orig);
  if (n.length != orig.length || hs.isEmpty) return null;
  final todos = _deTodos.firstMatch(n);
  if (todos != null &&
      !_re('$_i(?:1|2|3|uno|un|dos|algun|alguno|casi)\\s+(?:de\\s+)?(?:todos\\s+)?(?:mis|los)\\s+habitos').hasMatch(n) &&
      !rePregunta.hasMatch(n) && (_hecho.hasMatch(n) || _no.hasMatch(n))) {
    final menos = _re('$_i(?:menos|excepto|salvo|faltando|pero\\s+no)$_f').firstMatch(n);
    final fuera = menos == null ? const <HabitoSuyo>{} : {for (final m in _menciones(n.substring(menos.end), hs)) m.habito};
    if (menos != null && fuera.isEmpty) return const LecturaHabitos([AccionHabito(QueHabito.duda, null)], '');
    final niega = _no.hasMatch(menos == null ? n : n.substring(0, menos.start));
    final d = diaPasadoDicho(n, ahora) ?? _solo(ahora);
    return LecturaHabitos([
      for (final h in hs)
        if (!fuera.contains(h) && !h._deOtraArea) AccionHabito(niega ? QueHabito.no : QueHabito.hecho, h, dia: d, minimo: _minimo.hasMatch(n)),
    ], '');
  }
  final cs = _clausulas(n, hs);
  if (cs.every((c) => c.menciones.isEmpty)) return null;
  final suyas = List<List<AccionHabito>?>.filled(cs.length, null);
  final usadas = <int>{};
  DateTime? diaDeAntes;
  AccionHabito? previa;
  for (final (k, c) in cs.indexed) {
    if (c.menciones.isEmpty) {
      // "…pero lo mínimo nomás", "…ah me olvidé de marcarlo": sigue de lo mismo.
      if (previa != null && k > 0 && suyas[k - 1] != null) {
        // "ayer no hice inglés pero hoy sí".
        final otroDia = _re('^(hoy|ayer|anteayer|anoche)\\s+(?:ya\\s+)?(si|no)(?:\\s+(?:lo\\s+)?(?:hice|pude))?\$').firstMatch(c.n);
        if (otroDia != null) {
          suyas[k] = [
            for (final a in suyas[k - 1]!)
              AccionHabito(otroDia[2] == 'si' ? QueHabito.hecho : QueHabito.no, a.habito, dia: diaPasadoDicho(c.n, ahora)),
          ];
          usadas.add(k);
          continue;
        }
        if (_soloMinimo.hasMatch(c.n) || _diceMinima(c.n, previa.habito!) && c.n.split(' ').length <= 5) {
          suyas[k - 1] = [for (final a in suyas[k - 1]!) a.con(minimo: true)];
          usadas.add(k);
          continue;
        }
        if (_marcaje.hasMatch(c.n) || _re('^(?:ya|pues|nomas|hoy|listo|nada\\s+mas|eso|todo\\s+bien|bien|tranquilo)\$').hasMatch(c.n)) {
          usadas.add(k);
          continue;
        }
        if (_duda.hasMatch(c.n) && previa.que == QueHabito.hecho || _re('^(?:me\\s+puse|se\\s+me)').hasMatch(c.n) && _duda.hasMatch(n)) {
          suyas[k - 1] = [for (final a in suyas[k - 1]!) a.con(que: QueHabito.duda)];
          usadas.add(k);
          continue;
        }
        if (_re('^(?:(?:ya|fue|pero|hoy)\\s+)*no\\s+(?:lo|la)\\s+(?:voy|pienso|pude|hice|hago|hare|termine)$_f').hasMatch(c.n)) {
          suyas[k - 1] = [for (final a in suyas[k - 1]!) a.con(que: QueHabito.no)];
          usadas.add(k);
          continue;
        }
        if (previa.que == QueHabito.no && _re('^(?:estoy|me\\s+duele|ando|tengo\\s+(?!que$_f|\\d|un$_f|una$_f|clase|examen|cita|reunion))').hasMatch(c.n)) {
          usadas.add(k);
          continue;
        }
        if (_re('$_i(?:lo|la)\\s+hice$_f').hasMatch(c.n) && previa.que == QueHabito.duda) {
          suyas[k - 1] = [for (final a in suyas[k - 1]!) a.con(que: QueHabito.hecho)];
          usadas.add(k);
          continue;
        }
      }
      continue;
    }
    final vistos = <HabitoSuyo, String>{};
    for (final m in c.menciones) {
      if (vistos[m.habito] == null || m.forma != 'nombre') vistos[m.habito] = m.forma;
    }
    final as = <AccionHabito>[];
    for (final MapEntry(key: h, value: forma) in vistos.entries) {
      final a = _leerParte(c, h, forma, ahora, sola: cs.length == 1);
      if (a != null) as.add(a);
    }
    if (as.isEmpty) continue;
    final dice = diaPasadoDicho(c.n, ahora);
    if (dice != null) {
      diaDeAntes = dice;
    } else if (diaDeAntes != null) {
      for (final (j, a) in as.indexed) {
        if (a.dia != null) as[j] = a.con(dia: diaDeAntes);
      }
    }
    suyas[k] = as;
    usadas.add(k);
    previa = as.last;
  }
  // "inglés y leer hoy nada", "fue puro mínimo: 5 frases de inglés": lo que se
  // dice de uno vale para el que está al lado sin verbo.
  for (var vuelta = 0; vuelta < 2; vuelta++) {
    for (final (k, c) in cs.indexed) {
      if (suyas[k] != null || c.menciones.isEmpty) continue;
      if (!_re('^(?:(?:\\d+|una?|dos|tres|el|la|lo|mi|mis|de|del|al|con|hoy|ya|eh|este|por|fin|sus|frases?|minutos?|paginas?|${[for (final m in c.menciones) m.habito._sustantivo].join('|')})\\s*)+\$').hasMatch(c.n)) continue;
      final atras = k > 0 ? suyas[k - 1] : null;
      final junto = atras != null && _re(r'^\s*tambien').hasMatch(n.substring(c.fin))
          ? atras
          : (k + 1 < cs.length ? suyas[k + 1] : null) ?? atras;
      if (junto == null || !const {QueHabito.hecho, QueHabito.no}.contains(junto.first.que)) continue;
      suyas[k] = [
        for (final h in {for (final m in c.menciones) m.habito})
          AccionHabito(junto.first.que, h, dia: junto.first.dia, minimo: junto.first.que == QueHabito.hecho && (_diceMinima(c.n, h) || _minimo.hasMatch(c.n))),
      ];
      usadas.add(k);
    }
  }
  if (suyas.every((s) => s == null)) return null;
  // Lo demás, tal cual lo dijo.
  final partes = <String>[];
  for (final (k, c) in cs.indexed) {
    if (usadas.contains(k) || c.n.isEmpty) continue;
    var t = orig.substring(c.ini, c.fin).trim();
    if (_re('^(?:ya|eh|este|ah|pues|oye|bueno|si|no|y|listo|ahora|hoy|al\\s+final|al\\s+fin|por\\s+fin|la\\s+verdad)\$').hasMatch(c.n)) continue;
    // "ayer hice inglés y gasté 30": los dos fueron ayer.
    if (diaDeAntes != null && diaDeAntes != _solo(ahora) && k > 0 && usadas.contains(k - 1) && reGasto.hasMatch(c.n) && tiemposDe(c.n).every((x) => !x.dia) && _re('${_i}ayer$_f').hasMatch(n.substring(0, c.ini))) {
      t = 'ayer $t';
    }
    final sep = partes.isEmpty || k == 0
        ? ''
        : usadas.contains(k - 1)
        ? ', '
        : () {
            final s = orig.substring(cs[k - 1].fin, c.ini);
            return s.trim().isEmpty ? ' ' : (s.startsWith(' ') || s.startsWith(',') ? s : ' $s');
          }();
    partes.add('$sep$t');
  }
  // "solo leí una página pero leí": un hábito, una vez por día.
  final acciones = <AccionHabito>[];
  for (final a in [for (final s in suyas) ...?s]) {
    final i = acciones.indexWhere((x) => x.habito == a.habito && x.que == a.que && x.dia == a.dia && a.que == QueHabito.hecho);
    if (i < 0) {
      acciones.add(a);
    } else if (a.minimo) {
      acciones[i] = a;
    }
  }
  return LecturaHabitos(acciones, partes.join().trim());
}

/// Habla de un hábito sin decir cuál: "ya lo hice", "hoy no pude".
AccionHabito? habitoSinNombre(String texto, DateTime ahora) {
  final n = normFecha(prepararFrase(quitarRuido(texto), sinonimos: false)).replaceAll(RegExp(r'[.,!]'), ' ').replaceAll(RegExp(r'\s+'), ' ').trim();
  const entrada = r'^(?:(?:ya|si|bueno|listo|por\s+fin|oye|hoy|eh|ah|este|ayer|recien|al\s+fin|pues)\s+)*';
  const cola = r'(?:\s+(?:ya|pues|hoy|de\s+hoy|de\s+ayer|nomas|nada\s+mas|ah|por\s+hoy|al\s+final|no\s+mas|causa|oe|la\s+verdad|estoy\s+[a-z]+|tambien|y|lo\s+otro))*$';
  final dia = diaPasadoDicho(n, ahora) ?? _solo(ahora);
  if (_re('$entrada(?:no\\s+(?:lo\\s+)?(?:pude|llegue|alcance|cumpli|hice\\s+nada|voy\\s+a\\s+poder|me\\s+dio\\s+(?:el\\s+)?tiempo)|no\\s+lo\\s+hago|paso)$cola').hasMatch(n)) {
    return AccionHabito(QueHabito.no, null, dia: dia);
  }
  if (_re('$entrada(?:hice\\s+(?:lo\\s+minimo|el\\s+minimo)|(?:fue\\s+)?(?:puro\\s+|lo\\s+)minimo)$cola').hasMatch(n)) {
    return AccionHabito(QueHabito.hecho, null, dia: dia, minimo: true);
  }
  if (_re('$entrada(?:cumpli\\s+con\\s+(?:uno|1|2|dos)\\s+de\\s+(?:mis|los)\\s+habitos|(?:lo|la|los)\\s+(?:hice|termine|cumpli|complete)|(?:ya\\s+)?esta\\s+hecho|hecho|cumpli|ya\\s+cumpli|hice\\s+(?:los\\s+(?:2|dos|3|tres)|uno|(?:uno|1|2|dos)\\s+de\\s+(?:mis|los)\\s+habitos|mi\\s+habito|el\\s+habito|eso|ese|(?:mis|los)\\s+(?:minutos|minutitos|habitos)|lo\\s+(?:mio|de\\s+siempre|de\\s+la\\s+(?:noche|manana|tarde)|de\\s+todos\\s+los\\s+dias)|todo))$cola').hasMatch(n)) {
    return AccionHabito(QueHabito.hecho, null, dia: dia);
  }
  return null;
}

/// "cambia la hora a las 8", "ponlo mejor a las 9": falta de qué.
AccionHabito? horaSinNombre(String texto) {
  final n = normFecha(_limpio(texto)).replaceAll(RegExp(r'[.,!]'), '').trim();
  if (!_re('^(?:(?:y|no|ya|oye|mejor)\\s+)*(?:(?:cambia(?:me|le)?|mueve(?:me|le)?|pasa(?:me|le)?)\\s+(?:la\\s+hora|el\\s+(?:aviso|recordatorio|habito))|(?:ponlo|pasalo|muevelo|cambialo|avisame)(?:\\s+mejor)?)(?:\\s+(?:para|pa|a)\\s+las?\\s+[\\d:]+.*|\\s+a\\s+las?\\s+[\\d:]+.*|\\s+mas\\s+(?:temprano|tarde))?\$').hasMatch(n)) {
    return null;
  }
  return AccionHabito(QueHabito.dudaHora, null, minuto: minutoDicho(n));
}

/// Cuál de los suyos nombra, si es uno solo.
HabitoSuyo? habitoNombrado(String texto, List<HabitoSuyo> hs) {
  final n = prepararHabito(texto);
  final v = {for (final m in _menciones(n, hs)) m.habito};
  return v.length == 1 ? v.single : null;
}

/// Lo recién dicho sobre un hábito, corregido: "fue ayer", "lo mínimo nomás",
/// "no al inglés no, a leer", "mejor a las 10". [quitar] = no era nada.
({AccionHabito? accion, bool quitar})? corregirHabito(
  String texto,
  AccionHabito u,
  DateTime ahora,
  List<HabitoSuyo> hs,
) {
  final n = prepararHabito(_limpio(texto)).replaceAll(RegExp(r'[.,!]'), ' ').replaceAll(RegExp(r'\s+'), ' ').trim();
  final palabras = n.split(' ').length;
  if (palabras > 11 || rePregunta.hasMatch(n)) return null;
  final empieza = _re('^(?:no|digo|perdon|mejor|ay|uy|era|me\\s+equivoque|mentira|miento|espera|en\\s+realidad|que\\s+diga|ah|fue|al\\s+final|ya|la\\s+verdad|bueno|si|quise\\s+decir|en\\s+verdad)$_f').hasMatch(n);
  final ms = _menciones(n, hs);
  final otros = {for (final m in ms) m.habito}..remove(u.habito);
  final mismo = ms.any((m) => m.habito == u.habito);
  if (otros.length == 1 && empieza && (mismo || _re('^(?:(?:no|ay|uy|ah|perdon)\\s+)*(?:digo|perdon|era|me\\s+equivoque|quise\\s+decir|fue|miento|que\\s+diga|mejor)$_f').hasMatch(n))) {
    // "medité, no leí": lo negado es lo que ya estaba puesto.
    final h = otros.single;
    return (accion: u.con(habito: h, minuto: u.que == QueHabito.hora ? minutoDicho(n, antes: h.avisoMinuto) ?? u.minuto : null), quitar: false);
  }
  if (otros.isNotEmpty) return null;
  if (u.que == QueHabito.hora) {
    final m = minutoDicho(n, antes: u.minuto) ?? (empieza && palabras <= 5 ? _soloNumero(n, u.minuto) : null);
    if (m != null && m != u.minuto && (empieza || palabras <= 6)) return (accion: u.con(minuto: m), quitar: false);
  }
  final borra = _re('$_i(?:borra(?:lo|la)?|quita(?:lo|la)?|desmarca(?:lo|la)?|elimina(?:lo)?|sacalo)$_f').hasMatch(n);
  if (u.que == QueHabito.hecho) {
    final dias = <DateTime>{}, negados = <DateTime>{};
    for (final x in _re('$_i(no\\s+|todavia\\s+)?(?:fue\\s+|el\\s+)?(ayer|anoche|anteayer|hoy|lunes|martes|miercoles|jueves|viernes|sabado|domingo)$_f').allMatches(n)) {
      (x[1] == null ? dias : negados).add(diaPasadoDicho(x[2]!, ahora)!);
    }
    // "no fue ayer" cuando quedó hoy: fue ayer.
    if (dias.isEmpty && !negados.contains(u.dia) && !n.contains('todavia')) dias.addAll(negados);
    dias.remove(u.dia);
    if (dias.length == 1 && palabras <= 8 && !_re('$_i(?:gast|pagu|compr|tengo|hay)').hasMatch(n)) {
      return (accion: u.con(dia: dias.single), quitar: false);
    }
    if (_re('$_i(?:lo|el|puro)\\s+minimo$_f').hasMatch(n) || _diceMinima(n, u.habito!) && palabras <= 8 && (empieza || _minimo.hasMatch(n))) {
      return (accion: u.con(minimo: true), quitar: false);
    }
    if (u.minimo && _re('$_i(?:completo|completito|entero|todo|normal)$_f').hasMatch(n) && palabras <= 6) {
      return (accion: AccionHabito(u.que, u.habito, dia: u.dia), quitar: false);
    }
    if (borra ||
        _re('^(?:(?:no|ay|uy|ah|perdon|ya|bueno)\\s+)*(?:mentira|miento|no\\s+(?:lo\\s+|la\\s+)?hice|todavia\\s+no|aun\\s+no|no\\s+es\\s+(?:cierto|verdad)|falso|me\\s+equivoque|no\\s+(?:lo\\s+)?(?:marques|cuentes))').hasMatch(n) ||
        mismo && empieza && (_no.hasMatch(n) || _re('${_i}no\\s+(?:(?:lo|la|hoy|ya)\\s+)*(?:${u.habito?._pasado ?? 'hice'})$_f').hasMatch(n))) {
      return (accion: null, quitar: true);
    }
  }
  if (u.que == QueHabito.no && palabras <= 9 && _re('$_i(?:si|ya|al\\s+final)\\s+(?:(?:si|lo|la|al|final|ya)\\s+)*(?:hice|hago|pude|cumpli|termine|${u.habito?._pasado ?? 'hice'})$_f').hasMatch(n) && !_re('${_i}no\\s+(?:lo\\s+)?hice').hasMatch(n)) {
    return (accion: AccionHabito(QueHabito.hecho, u.habito, dia: u.dia, minimo: _re('minimo').hasMatch(n) || u.habito != null && _diceMinima(n, u.habito!)), quitar: false);
  }
  if (u.que == QueHabito.hora && (borra || _re('^(?:(?:no|ay|ah)\\s+)*(?:mentira|dejalo|olvidalo|me\\s+equivoque)').hasMatch(n))) {
    return (accion: null, quitar: true);
  }
  return null;
}
