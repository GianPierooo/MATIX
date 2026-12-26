/// Reconoce DÓNDE hay un día o una hora dentro de una frase, sin calcular la
/// fecha (eso lo hace `fechas_ampliadas`). Sirve para no partir la frase en
/// medio de "lunes, miércoles y viernes de 3 a 5" y para saber qué trozo trae
/// su propio día. Trabaja sobre texto de `normFecha` (sin tildes, mismo
/// largo). Puro.
library;

class TramoTiempo {
  const TramoTiempo(
    this.ini,
    this.fin, {
    required this.dia,
    required this.hora,
    required this.pasado,
    this.partes = const [],
  });

  /// Cada pedazo por separado: "el lunes" y "a las 5".
  final List<({int ini, int fin, bool hora})> partes;
  final int ini;
  final int fin;
  final bool dia;
  final bool hora;

  /// "ayer", "anoche", "el lunes pasado".
  final bool pasado;
}

const _d = r'(?:lunes|martes|miercoles|jueves|viernes|sabados?|domingos?)';
const _mes =
    r'(?:enero|febrero|marzo|abril|mayo|junio|julio|agosto|septiembre|'
    r'setiembre|octubre|noviembre|diciembre)';
const _h = r'\d{1,2}(?::\d{2})?(?:\s?[ap]m)?';

/// "para febrero", "en marzo", "a fines de enero", "el próximo mes": un mes
/// sin día. Vale por su último día (ver `mesDicho`).
const mesSuelto =
    '(?:(?:para|en|hasta|durante|antes\\s+de|todo)\\s+(?:el\\s+mes\\s+de\\s+)?$_mes(?!\\s+\\d|\\s+pasado)'
    '|(?:(?:para|en|hasta|antes\\s+de)\\s+)?(?:a\\s+)?(?:fin(?:es)?|final(?:es)?|mediados|inicios?|principios?|comienzos?)\\s+(?:de\\s+)?$_mes(?!\\s+\\d|\\s+pasado)'
    '|(?:(?:para|en|hasta|durante)\\s+)?(?:este\\s+mes|(?:el\\s+)?(?:proximo|otro)\\s+mes|el\\s+mes\\s+que\\s+viene)'
    '|(?:(?:para|hasta)\\s+)?(?:a\\s+)?(?:fin(?:es)?|finales)\\s+de\\s+ano)';

const _franja = r'(?:\s+de\s+la\s+(?:manana|tarde|noche|madrugada))?';
const _n = r'(?:\d{1,3}|un|una|dos|tres|media)';

final _pasado = RegExp(
  '(?:para\\s+|de\\s+)?(?:ayer|anteayer|antier|antes\\s+de\\s+ayer|anoche)(?:\\s+en\\s+la\\s+noche)?\\b|hace\\s+$_n\\s+(?:dias?|semanas?)\\b'
  '|(?:el\\s+)?$_d\\s+pasado\\b',
);

/// "antes del 22", "hasta el viernes", "para el lunes".
const _previo =
    r'(?:para\s+|(?:hasta|antes\s+de|a\s+partir\s+de|desde)\s+(?=el\s|la\s|fin|manana|pasado|las?\s)|antes\s+d(?=el\s))?';

/// "del 10 al 14 de enero", "del viernes al domingo".
final reRangoDias = RegExp(
  '(?:del|desde\\s+el)\\s+(?:(?:$_d\\s+)?(\\d{1,2})(?:\\s+de\\s+($_mes))?|($_d))\\s+(?:al|hasta\\s+el)\\s+'
  '(?:(?:$_d\\s+)?(\\d{1,2})(?:\\s+de\\s+($_mes))?|($_d))(?![a-z0-9]|:|\\s?[ap]m)',
);

final _dia = RegExp(
  '${reRangoDias.pattern}|$mesSuelto|$_previo(?:'
  '(?:el\\s+)?(?:dia\\s+)?\\d{1,2}\\s+de\\s+cada\\s+mes|'
  // Repetidos y listas de días.
  '(?:a\\s+|al\\s+|el\\s+)?(?:fin|final|ultimo\\s+dia)\\s+de\\s+(?:cada\\s+mes|todos\\s+los\\s+meses)|quincenal(?:mente)?|'
  '(?:todos\\s+los|todas\\s+las|cada)\\s+(?:fin(?:es)?\\s+de\\s+(?:mes|semana)|findes?|quincenas?|ultimos?\\s+dias?\\s+del?\\s+mes|dias?|semanas?|mes(?:es)?|mananas?|tardes?|noches?|'
  '\\d{1,2}\\s+(?:dias|semanas|meses)|\\d{1,2}(?:\\s+de\\s+cada\\s+mes|\\s+del\\s+mes)?|'
  '$_d(?:(?:\\s*,\\s*|\\s+y\\s+|\\s+)(?:los\\s+)?$_d)*)'
  '|de\\s+lunes\\s+a\\s+(?:viernes|sabado|domingo)|entre\\s+semana|diario|a\\s+diario'
  '|(?:los\\s+|el\\s+)?$_d(?:(?:\\s*,\\s*|\\s+y\\s+|\\s+)(?:los\\s+)?$_d)+'
  '|los\\s+$_d'
  // Relativos.
  '|(?:ese|el)\\s+mismo\\s+dia|hoy|pasado\\s+manana|manana'
  '|(?:en|dentro\\s+de)\\s+$_n\\s+(?:dias?|semanas?|mes(?:es)?)'
  '|(?:a\\s+|el\\s+|este\\s+)?(?:proximo\\s+)?(?:finde|fin\\s+de\\s+semana|fin\\s+de\\s+mes|fines\\s+de\\s+mes)(?:\\s+que\\s+viene)?'
  '|(?:esta|(?:la\\s+)?proxima|(?:la\\s+)?siguiente)\\s+semana|(?:la\\s+)?semana\\s+que\\s+viene'
  // Con fecha.
  '|(?:(?:el|este|al)\\s+)?(?:proximo\\s+|siguiente\\s+)?$_d(?:\\s+\\d{1,2}(?:\\s+de\\s+$_mes)?(?!\\s?[ap]m|:|\\s+(?:de\\s+la|soles)))?'
  '|(?:(?:el|al|dia)\\s+)?(?:dia\\s+)?\\d{1,2}\\s+de\\s+$_mes(?:\\s+del?\\s+20\\d\\d)?'
  '|(?:el|al)\\s+(?:dia\\s+)?\\d{1,2}(?!\\s?(?:[ap]m|soles|sol|%)|[:.]\\d)'
  ')(?![a-z0-9])',
);

final _hora = RegExp(
  '$_previo(?:'
  '(?:de|desde)\\s+(?:las?\\s+)?$_h\\s+(?:a|hasta)\\s+(?:las?\\s+)?$_h$_franja'
  '|entre\\s+(?:las?\\s+)?$_h\\s+y\\s+(?:las?\\s+)?$_h$_franja'
  '|(?:a|desde|hasta)\\s+las?\\s+$_h$_franja|(?<=antes\\s+de\\s+)las?\\s+$_h$_franja'
  '|\\d{1,2}(?::\\d{2})?\\s?[ap]m'
  '|\\d{1,2}(?::\\d{2})?\\s+de\\s+la\\s+(?:manana|tarde|noche|madrugada)'
  '|\\d{1,2}:\\d{2}'
  '|(?:al\\s+|a\\s+)?mediodia'
  '|(?:en|por)\\s+la\\s+(?:manana|tarde|noche|madrugada)|esta\\s+(?:tarde|noche|manana)'
  '|(?:en|dentro\\s+de)\\s+(?:media\\s+hora|$_n\\s+(?:horas?|minutos?|min))(?:\\s+y\\s+media)?'
  '|(?:por|durante)\\s+(?:media\\s+hora|$_n\\s+(?:horas?|minutos?|min))(?:\\s+y\\s+media)?'
  '|(?<!(?:llegar|dormir|acostarme|levantarme|despertarme|salir)\\s+)(?:bien\\s+|muy\\s+)?temprano|a\\s+primera\\s+hora'
  ')(?![a-z0-9])',
);

/// El tramo de tiempo que empieza justo al inicio de [norm] (junta día y
/// hora seguidos: "el viernes a las 4pm"), o null.
TramoTiempo? tiempoAl(String norm, [int desde = 0]) {
  var i = desde;
  var dia = false, hora = false, pasado = false;
  var fin = desde;
  final partes = <({int ini, int fin, bool hora})>[];
  while (true) {
    while (i < norm.length && norm[i] == ' ') {
      i++;
    }
    final p = pasado || dia ? null : _pasado.matchAsPrefix(norm, i);
    final d = p != null || dia ? null : _dia.matchAsPrefix(norm, i);
    final h = _hora.matchAsPrefix(norm, i);
    // "mañana" y "en la mañana" no se pisan: gana el más largo.
    Match? m = p ?? d;
    var esHora = false;
    if (h != null && (m == null || h.end > m.end)) {
      m = h;
      esHora = true;
    }
    if (m == null || m.end == i) break;
    if (esHora) {
      hora = true;
    } else {
      dia = true;
      pasado = p != null;
    }
    partes.add((ini: i, fin: m.end, hora: esHora));
    fin = i = m.end;
  }
  return dia || hora
      ? TramoTiempo(
          desde,
          fin,
          dia: dia,
          hora: hora,
          pasado: pasado,
          partes: partes,
        )
      : null;
}

/// Todos los tramos de tiempo de [norm], en orden.
List<TramoTiempo> tiemposDe(String norm) {
  final out = <TramoTiempo>[];
  var i = 0;
  while (i < norm.length) {
    final borde = i == 0 || !RegExp(r'[a-z0-9]').hasMatch(norm[i - 1]);
    final t = borde && norm[i] != ' ' ? tiempoAl(norm, i) : null;
    if (t != null) {
      out.add(t);
      i = t.fin;
    } else {
      i++;
    }
  }
  return out;
}
