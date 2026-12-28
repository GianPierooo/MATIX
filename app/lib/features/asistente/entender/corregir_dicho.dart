/// "Eh no el viernes no el sábado", "no no sí eran 8", "cuarenta y cinco
/// perdón": una corrección dicha a la carrera, pasada a la forma corta que ya
/// entienden el chat, la charla y la tarjeta ("no, mejor el sábado", "no, eran 8").
/// Solo cuando TODA la frase es la corrección de un dato. Puro.
library;

import '../../../core/comandos/fechas_es.dart' show normFecha;
import '../nlu/normalizar.dart' show prepararFrase;
import 'dicho.dart' show horasDichas;
import 'ruido.dart' show quitarRuido;
import 'sueno_dicho.dart' show horasDeSueno;

const _suave = r'eh|em|este|ay|uy|ah|oye|oe|ya|si|bueno|y|pucha|que|pues|espera|o\s+sea|horror';
const _fuerte =
    r'no|nono|perdon|mentira|miento|digo|mejor|eran?|fue|fueron|son|es|en\s+realidad|me\s+equivoque|corrijo|quise\s+decir|ponl[oa]|cambial[oa]|que\s+sea|mejor\s+dicho|al\s+final';
const _dow = r'lunes|martes|miercoles|jueves|viernes|sabado|domingo';
const _mes =
    r'enero|febrero|marzo|abril|mayo|junio|julio|agosto|setiembre|septiembre|octubre|noviembre|diciembre';
const _franja = r'(?:\s?[ap]m|\s+de\s+la\s+(?:manana|tarde|noche|madrugada))';
const _hora =
    '(?:(?:a|para|desde)\\s+las?\\s+\\d{1,2}(?::\\d{2})?$_franja?|\\d{1,2}:\\d{2}$_franja?|\\d{1,2}$_franja)';
const _dia =
    '(?:(?:para\\s+)?(?:el\\s+|este\\s+)?(?:$_dow)|(?:para\\s+)?(?:pasado\\s+)?manana|hoy|ayer|anteayer|(?:para\\s+)?el\\s+\\d{1,2}(?:\\s+de\\s+(?:$_mes))?)';
const _monto = r'(?:s/\s*)?\d+(?:[.,]\d{1,2})?(?:\s*(?:soles|sol|lucas|dolares))?';
const _dato = '(?:$_dia\\s+$_hora|$_hora\\s+$_dia|$_hora|$_dia|$_monto)';

final _entrada = RegExp('^(?:(?:$_fuerte|$_suave)(?![a-z0-9])[\\s,.]*)+');
final _hayFuerte = RegExp('(?<![a-z])(?:$_fuerte)(?![a-z])');
final _cola = RegExp(
  r'(?:[\s,.]+(?:perdon|mejor|mentira|digo|nomas|no\s+mas|pues|ah|porfa|por\s+favor|esta\s+bien|y\s+punto|y\s+ya|me\s+equivoque))+[\s.]*$',
);
final _soloUno = RegExp('^($_dato)\$');
final _unoNoOtro = RegExp('^($_dato)[\\s,]+(?:(?:y\\s+)?no|sino|digo|perdon|mejor)[\\s,]+(?:(?:eran?|fue|son|es)\\s+)?($_dato)\$');
final _borra = RegExp(
  '^(?:(?:$_fuerte|$_suave)(?![a-z0-9])[\\s,.]*)*(?:borra|quita|elimina|cancela|saca)(?:me)?(?:lo|la|(?:lo|la)?\\s+(?:eso|es[ae]\\s+[a-z]+))(?:[\\s,]+(?:ya\\s+no.*|mejor|porfa|por\\s+favor|nomas|era\\s+broma))?[\\s.]*\$',
);

/// Lo que se quiso cambiar, o null si la frase no es solo eso. [antes] es lo
/// último que dijo y quedó anotado.
String? aclararCorreccion(String mensaje, String? antes) {
  final crudo = normFecha(mensaje).trim();
  if (crudo.split(RegExp(r'\s+')).length > 13) return null;
  if (antes != null && _borra.hasMatch(crudo) && !RegExp(r'^(?:borra|quita|elimina|cancela|saca)(?:lo|la)$').hasMatch(crudo)) {
    return 'borra eso';
  }
  final conHoras = antes != null && RegExp(r'alarma|desp[ie]+rt|levant|dorm|acost').hasMatch(normFecha(antes));
  final s = horasDichas(prepararFrase(quitarRuido(conHoras ? horasDeSueno(mensaje) : mensaje), sinonimos: false)).trim();
  var n = normFecha(s).replaceAll(RegExp(r'\s+'), ' ');
  final entrada = _entrada.firstMatch(n)?[0] ?? '';
  final fuerte = _hayFuerte.hasMatch(entrada);
  n = n.substring(entrada.length).trim();
  final cola = _cola.firstMatch(n)?[0] ?? '';
  n = n.substring(0, n.length - cola.length).replaceAll(RegExp(r'[,.]+$'), '').trim();
  // "350 fueron 350": lo dijo dos veces.
  final doble = RegExp('^($_dato)[\\s,]+(?:(?:eran?|fue|fueron|son|es)\\s+)?\\1\$').firstMatch(n);
  if (doble != null) n = doble[1]!;
  final dos = _unoNoOtro.firstMatch(n);
  final String dato;
  if (dos != null) {
    final a = dos[1]!, b = dos[2]!;
    if (a == b) return null;
    final previo = normFecha(antes ?? '');
    final tenia = _esta(a, previo), tieneB = _esta(b, previo);
    dato = tenia && !tieneB
        ? b
        : tieneB && !tenia
        ? a
        : entrada.contains('no')
        ? b
        : a;
  } else {
    final uno = _soloUno.firstMatch(n);
    if (uno == null || !fuerte && cola.isEmpty && !_cola.hasMatch(crudo)) return null;
    dato = uno[1]!;
  }
  if (RegExp('^$_monto\$').hasMatch(dato)) {
    final h = int.tryParse(dato);
    if (conHoras && h != null && h <= 23) return 'no, mejor a las $h';
    return 'no, eran $dato';
  }
  final d = dato.replaceFirst(RegExp(r'^para\s+'), '');
  if (RegExp(r'^(?:ayer|anteayer)$').hasMatch(d)) return 'no, fue $d';
  if (RegExp(r'^\d').hasMatch(d)) return 'no, mejor a las $d';
  return 'no, mejor ${d.replaceFirstMapped(RegExp('^(?:este\\s+)?($_dow)'), (m) => 'el ${m[1]}')}'
      .replaceAll('sabado', 'sábado')
      .replaceAll('miercoles', 'miércoles')
      .replaceAll('manana', 'mañana');
}

/// ¿Ese dato ya estaba en lo que dijo? Mira el número o el día.
bool _esta(String dato, String previo) {
  final clave = RegExp('\\d+(?::\\d\\d)?|$_dow|manana|hoy|ayer').firstMatch(dato)?[0];
  return clave != null && RegExp('(?<![\\d:])${RegExp.escape(clave)}(?![\\d:])').hasMatch(previo);
}
