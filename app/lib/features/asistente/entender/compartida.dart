/// Plata entre varios: "Luis y Ana me deben 100", "entre Ana y yo le debemos
/// 200 a Luis", "pagué 90 de la cena, somos tres".
///
/// En la base cada persona es una deuda. Si dijo cómo se reparte, sale una por
/// persona; si no lo dijo, sale una sola cosa con [Reparto], que no se puede
/// guardar hasta que lo diga. Nunca se inventa.
///
/// Puro.
library;

import '../../../core/comandos/fechas_es.dart' show normFecha;
import '../../finanzas/domain/deudas.dart';
import 'cosa.dart';
import 'dicho.dart' show prepararDicho;
import 'relato.dart' show empiezaAccion;
import 'tiempo.dart';

part 'devueltos.dart';
part 'sinonimos_deuda.dart';

/// Lo compartido que se encontró y lo que había alrededor.
class Compartida {
  const Compartida(this.antes, this.cosas, this.despues);
  final String antes;
  final List<Cosa> cosas;
  final String despues;
}

/// Nombres de pila, para saber si "ana luis" son dos personas sin la coma.
const _depila = {
  'ana', 'luis', 'rosa', 'bruno', 'diego', 'lucia', 'pilar', 'marco', 'julio', //
  'renzo', 'beto', 'angel', 'victor', 'cesar', 'carmen', 'rocio', 'jose',
  'julia', 'maria', 'juan', 'carlos', 'pedro', 'jorge', 'miguel', 'karla',
  'carla', 'rodrigo', 'paolo', 'andres', 'andrea', 'sofia', 'camila', 'daniel',
  'daniela', 'fabian', 'fabiola', 'gabriel', 'gabriela', 'hugo', 'ivan', 'javier',
  'kevin', 'laura', 'mario', 'marta', 'martin', 'mateo', 'monica', 'nadia',
  'noelia', 'oscar', 'pablo', 'patricia', 'paola', 'raul', 'ricardo', 'roberto',
  'sandra', 'sergio', 'silvia', 'sonia', 'susana', 'tania', 'tomas', 'valeria',
  'veronica', 'walter', 'ximena', 'yolanda', 'alberto', 'alejandro', 'alonso',
  'arturo', 'bryan', 'cecilia', 'claudia', 'cristian', 'eduardo', 'elena',
  'enrique', 'ernesto', 'felipe', 'fernando', 'fernanda', 'francisco', 'gustavo',
  'hernan', 'ines', 'jaime', 'joaquin', 'katia', 'leonardo', 'lorena', 'manuel',
  'marcos', 'mariana', 'milagros', 'nicolas', 'omar', 'rafael', 'renato', 'ruben',
  'sebastian', 'teresa', 'vanessa', 'wilmer', 'gisela', 'jimena', 'valentina',
  'gloria', 'gladys', 'norma', 'nelly', 'nora', 'olga', 'irma', 'edith', 'yeni',
  'jenny', 'yesenia', 'yessica', 'jessica', 'karina', 'karen', 'katherine',
  'kelly', 'leslie', 'liliana', 'liz', 'lourdes', 'lidia', 'luisa', 'magaly',
  'margarita', 'maritza', 'mirtha', 'miriam', 'nancy', 'natalia', 'pamela',
  'rebeca', 'roxana', 'ruth', 'sara', 'silvana', 'stephanie', 'tatiana',
  'viviana', 'wendy', 'yaneth', 'zoila', 'abel', 'abigail', 'adrian', 'aldo',
  'alex', 'alvaro', 'armando', 'augusto', 'benjamin', 'cristina', 'dante',
  'david', 'edgar', 'edwin', 'efrain', 'elvis', 'emilio', 'erick', 'esteban',
  'brenda', 'dayana', 'kiara', 'noemi', 'evaristo', 'adriano',
  'fabricio', 'federico', 'franco', 'freddy', 'german', 'gino', 'guillermo',
  'henry', 'hector', 'ignacio', 'isabel', 'ismael', 'israel', 'jesus', 'jhon',
  'joel', 'johana', 'jonathan', 'josue', 'julian', 'leonel', 'lorenzo', 'luciana',
  'marcela', 'marcelo', 'mauricio', 'maximo', 'micaela', 'moises', 'nestor',
  'orlando', 'percy', 'piero', 'ramiro', 'ramon', 'raquel', 'richard', 'rodolfo',
  'romina', 'ronald', 'samuel', 'santiago', 'saul', 'segundo', 'teofilo', 'ursula',
  'vicente', 'wilfredo', 'william', 'wilson', 'yahaira', 'zulema', 'nico',
  'rolando', 'chelo', 'lucho', 'pepe', 'pancho', 'toño', 'lalo', 'coco', 'memo', 'nando', 'kike',
};
const _compuestos = {
  'jose luis', 'luis miguel', 'ana maria', 'juan carlos', 'juan jose', //
  'jose carlos', 'jose maria', 'maria jose', 'luis alberto', 'carlos alberto',
  'miguel angel', 'luis enrique', 'jorge luis', 'maria elena', 'ana lucia',
  'juan pablo', 'juan diego', 'jose antonio', 'jose manuel', 'maria teresa',
  'rosa maria', 'maria ines', 'ana paola', 'juan manuel', 'luis fernando',
  'carlos eduardo', 'maria fernanda', 'jose miguel', 'victor hugo', 'jose angel',
  'marco antonio', 'ana sofia', 'maria laura', 'juan miguel', 'ana cecilia',
};
const _nombresComunes = {
  'lucas', //
  'ana', 'luis', 'rosa', 'bruno', 'diego', 'lucia', 'flor', 'luz', 'pilar', //
  'cruz', 'marco', 'milagros', 'julio', 'renzo', 'beto', 'angel', 'sol',
  'victor', 'cesar', 'mercedes', 'paz', 'carmen', 'rocio', 'jose', 'julia',
};

/// No empiezan ni son un nombre.
final _noNombre = RegExp(
  r'^(?:nos|y|e|o|u|a|al|de|del|en|con|por|para|que|si|no|ni|ya|me|te|se|le|les|lo|la|los|las|el|un|una|unos|unas|mi|mis|su|sus|yo|entre|tambien|luego|despues|aparte|encima|ademas|pero|porque|como|cuando|donde|todavia|aun|hoy|ayer|anoche|manana|pasado|lunes|martes|miercoles|jueves|viernes|sabado|domingo|soles|sol|lucas|dolares|total|nada|todo|todos|todas|cada|uno|dos|tres|cuatro|cinco|somos|eramos|fuimos|debo|debe|deben|debemos|debia|debian|tengo|tenemos|hay|voy|quiero|necesito|pago|llamo|llevo|compro|recuerdame|anota|apunta|agenda|ponme|gracias|entonces|bueno|igual|mitad|medias|partes|solo|ahora|ahorita|desde|hasta|siempre|nunca|mas|menos|cual|cuanto|quien|eso|esto|ese|esa|esta|este|son|es|era|fue|van|va|falta|faltan|toca|tocan|reunion|cita|dentista|taxi|almuerzo|cena|luz|agua|internet|pan|leche)$',
);
final _verbo = RegExp(
  r'^[a-z]{2,}(?:aron|ieron|aste|iste|amos|emos|imos|ando|iendo|arme|erme|irme|arlo|arle|arla)$',
);
final _infinitivo = RegExp(r'^[a-z]{2,}(?:ar|er|ir)(?:l[aeo]s?|me|se)?$');
const _conAr = {
  'omar', 'oscar', 'edgar', 'cesar', 'pilar', 'javier', 'walter', 'wilmer', //
  'elmer', 'ester', 'esther', 'roger', 'alexander', 'xavier', 'vladimir',
  'elvir', 'jennifer', 'gaspar', 'baltazar', 'nair', 'jair', 'ivar', 'peter',
};
const _parentesco =
    r'(?:herman|prim|ti|abuel|cunad|vecin|amig|soci|jef|suegr|ahijad|sobrin|compadr|comadr|patron|colega|roommate|enamorad|novi|espos|mama|papa|hij|nuer|yern|companer|pata|causa|casera|casero|profe|senor|don|dona|padrin|madrin|flac[oa]|gord[oa]|chat[oa]|chin[oa]|zamb[oa]|negr[oa]|colorad[oa])';

typedef _Quien = ({String nombre, int fin});
typedef _Lista = ({List<String> nombres, bool yo, int fin});

/// Una persona desde [i]: "Ana", "mi primo Renzo", "la vecina", "don Julio".
_Quien? _persona(String s, String n, int i) {
  final r = n.substring(i);
  final p = RegExp(
    '^(?:(?:(?:mi|mis|su|sus|el|la|los|las|un|una)\\s+)?$_parentesco[a-z]*(?:\\s+[a-z]+)?|[a-z]+(?:\\s+[a-z]+)?)(?![a-z0-9])',
  ).firstMatch(r);
  if (p == null) return null;
  final ws = p[0]!.split(RegExp(r'\s+'));
  bool nombre(String w, int en) {
    if ((_nombresComunes.contains(w) || _depila.contains(w)) && w != 'luz' && w != 'sol') return true;
    if (_infinitivo.hasMatch(w) && !_conAr.contains(w)) return false;
    if (empiezaAccion(n.substring(en))) return false;
    if (w.length < 2 || _noNombre.hasMatch(w) || _verbo.hasMatch(w)) return false;
    // "gasté", "comí", "llamó": con esa tilde al final es un verbo.
    final propia = s.substring(en, en + w.length);
    return !RegExp(r'[éíó]$').hasMatch(propia) ||
        const {'jose', 'rene', 'noe', 'andre', 'salome', 'zoe'}.contains(w);
  }

  int en(int k) {
    var x = i;
    for (var j = 0; j < k; j++) {
      x = n.indexOf(ws[j + 1], x + ws[j].length);
    }
    return x;
  }

  _Quien hasta(int k) {
    final fin = en(k) + ws[k].length;
    return (nombre: s.substring(i, fin).trim(), fin: fin);
  }

  final art = RegExp(r'^(?:mi|mis|su|sus|el|la|los|las|un|una)$').hasMatch(ws.first);
  final base = art ? 1 : 0;
  if (base >= ws.length) return null;
  final familiar = RegExp('^$_parentesco').hasMatch(ws[base]) &&
      !RegExp(r'^(?:prime|tie|patro[^n]|hijo?l)').hasMatch(ws[base]);
  if (art && !familiar) return null;
  if (!familiar && !nombre(ws[base], en(base))) return null;
  final k = base + 1;
  // "ana luis y yo" son dos; "jose luis", uno.
  if (k < ws.length &&
      !art &&
      _depila.contains(ws[base]) &&
      _depila.contains(ws[k]) &&
      !_compuestos.contains('${ws[base]} ${ws[k]}')) {
    return hasta(base);
  }
  // El apellido, o el nombre del primo.
  if (k < ws.length &&
      !tiemposDe(n).any((t) => en(k) >= t.ini && en(k) < t.fin) &&
      nombre(ws[k], en(k))) {
    return hasta(k);
  }
  return hasta(base);
}

/// "Luis y Ana", "Luis, Ana y mi primo", "Ana y yo", "a Luis y a Ana".
_Lista? _lista(String s, String n, int i, {String prep = ''}) {
  final nombres = <String>[];
  var yo = false, fin = i;
  final pre = prep.isEmpty ? null : RegExp('^(?:$prep)\\s+');
  var j = i;
  while (true) {
    final p = pre?.firstMatch(n.substring(j));
    if (p != null) j += p.end;
    final esYo = RegExp(r'^(?:yo|mi(?=\s*(?:$|[,.]|y\s|le|les|nos)))(?![a-z])').firstMatch(n.substring(j));
    if (esYo != null) {
      if (yo) break;
      yo = true;
      fin = j + esYo.end;
    } else {
      final q = _persona(s, n, j);
      if (q == null) break;
      nombres.add(_nombre(q.nombre));
      fin = q.fin;
    }
    final sep = RegExp(r'^(?:\s*,\s*(?:y\s+)?|\s+(?:y|e)\s+)').firstMatch(n.substring(fin)) ??
        // "ana luis y yo", sin la coma.
        (nombres.isNotEmpty &&
                _depila.contains(normFecha(nombres.last).split(' ').last) &&
                _depila.contains(RegExp(r'^\s+([a-z]+)').firstMatch(n.substring(fin))?[1])
            ? RegExp(r'^\s+').firstMatch(n.substring(fin))
            // "kiara su hermano y el flaco".
            : nombres.isEmpty ? null : RegExp('^\\s+(?=(?:su|mi)\\s+$_parentesco)').firstMatch(n.substring(fin)));
    if (sep == null) break;
    j = fin + sep.end;
  }
  return nombres.isEmpty || nombres.length + (yo ? 1 : 0) < 2
      ? null
      : (nombres: nombres, yo: yo, fin: fin);
}

String _nombre(String s) {
  final ws = s.split(RegExp(r'\s+'));
  final comun = RegExp(
    '^(?:mi|mis|su|sus|el|la|los|las|un|una)\$',
    caseSensitive: false,
  ).hasMatch(ws.first);
  return [
    for (final (k, w) in ws.indexed)
      if (w == 'y' || w == 'e')
        w
      else if (k == 0 ||
              !RegExp('^$_parentesco').hasMatch(normFecha(w)) && (!comun || k > 1))
           '${w[0].toUpperCase()}${w.substring(1)}'
      else
        w,
  ].join(' ');
}

const _cuanto =
    r'(?:(?:como|unos|los|un\s+total\s+de|en\s+total)\s+)?(?:s/\.?\s*)?(\d[\d.,]*\d|\d)(?!\d|:)(?:\s+(?:soles|sol|lucas|dolares|dolar|usd)(?![a-z]))?(?:\s+en\s+total)?';
const _porQue = r'(?:\s+(?:del?|por|para)\s+((?!cada|partes)[a-z][a-z ]*?))?';

double? _valor(String s) {
  var t = s.replaceAll(RegExp(r',(?=\d{3}(?!\d))'), '');
  if (RegExp(r'^\d{1,3}\.\d{3}$').hasMatch(t)) t = t.replaceAll('.', '');
  return double.tryParse(t.replaceAll(',', '.'));
}

final _iguales = RegExp(
  r'(?<![a-z])(?:a\s+medias|mitad\s*(?:y|,|-)?\s*mitad|miti(?:\s*(?:y\s*)?miti)?|(?:la\s+)?mitad\s+(?:de\s+)?cada\s+(?:uno|una|quien)|(?:cada\s+(?:uno|una)|yo)\s+(?:pone\s+|debe\s+|me\s+debe\s+|pago\s+|pongo\s+|debo\s+)?la\s+mitad|la\s+mitad|mitad(?=\s+y\s|\s*$)|(?:a|en|por)\s+partes\s+iguales|partes\s+iguales|por\s+igual|(?:a\s+)?(?:todos\s+)?lo\s+mismo\s+cada\s+uno|50\s*(?:/|y)\s*50|dividido\s+(?:por\s+)?igual|(?:l[oa]s?\s+)?(?:dividimos|partimos|repartimos)\s+entre\s+(?:los\s+)?\d{1,2})(?![a-z])',
);
final _cadaUno = RegExp(
  '(?<![a-z])(?:(?<!(?:somos|eramos|fuimos|ibamos|estabamos|entre|los|para)\\s+)(?:de\\s+a\\s+|a\\s+)?$_cuanto\\s+(?:a\\s+)?(?:cada\\s+(?:uno|una|quien)|c/u|por\\s+(?:cabeza|persona))'
  '|(?:a\\s+)?cada\\s+(?:uno|una|quien)\\s+(?:(?:me|le|les|nos)\\s+)?(?:(?:debe[n]?|pone|puso|toca[n]?|toco|tocaron|son|sale[n]?|paga|con|de|a|tiene\\s+que\\s+(?:poner|pagar|darme))\\s+)?$_cuanto)(?![a-z0-9])',
);
final _miParte = RegExp(
  '(?<![a-z])(?:(?:a\\s+mi\\s+)?me\\s+(?:toca[n]?|toco|tocaron|corresponde[n]?)|mi\\s+parte\\s+(?:es(?:\\s+de)?|son)|yo\\s+(?:le\\s+|les\\s+)?(?:pongo|puse|debo|pago))\\s+$_cuanto',
);

/// Lo que dijo del reparto. [partes] van en el orden de las personas; con
/// [Reparto.conmigo] y sin nombres, una sola: lo suyo.
List<double>? repartoDicho(String dicho, Reparto r) {
  final n = normFecha(dicho).trim();
  final k = r.personas.length;
  final mi = _miParte.firstMatch(n);
  if (mi != null && r.conmigo && (!r.pagado || k < 2)) {
    final v = _valor(mi[1]!);
    if (v == null || v > r.total) return null;
    return r.pagado ? r.quitando(v) : [v];
  }
  // "Luis 60 y Ana 40": cada quien lo suyo.
  if (k > 1 && (r.pagado || !r.conmigo)) {
    final vs = <double>[];
    for (final p in r.personas) {
      final corto = clavePersona(p).split(' ').last;
      final m = RegExp(
        '(?<![a-z])${RegExp.escape(corto)}\\s+(?:me\\s+debe\\s+|debe\\s+|pone\\s+|con\\s+|son\\s+)?$_cuanto',
      ).firstMatch(n) ??
          RegExp('$_cuanto\\s+(?:a\\s+|de\\s+)?${RegExp.escape(corto)}(?![a-z])').firstMatch(n);
      final v = m == null ? null : _valor(m[1]!);
      if (v != null) vs.add(v);
    }
    final suma = vs.fold<double>(0, (a, b) => a + b);
    final mio = [
      for (final x in _miParte.allMatches(n))
        if (_valor(x[1]!) case final v? when v != r.total) v,
    ].firstOrNull;
    if (vs.length == k &&
        (r.cadaCual && (mio == null ? suma <= r.total : (suma + mio - r.total).abs() < .02) ||
            (suma - r.total).abs() < .02)) {
      return vs;
    }
  }
  final c = _cadaUno.firstMatch(n);
  if (c != null) {
    final v = _valor(c[1] ?? c[2]!);
    return v == null ? null : r.cada(v);
  }
  if (_iguales.hasMatch(n) || RegExp(r'(?<![a-z])mitad\s+yo\b').hasMatch(n)) {
    return r.iguales;
  }
  return null;
}

/// La respuesta a "¿cómo se reparte?": lo de [repartoDicho] y lo que solo se
/// entiende porque se preguntó.
List<double>? respuestaReparto(String dicho, Reparto r) {
  final d = repartoDicho(dicho, r);
  if (d != null) return d;
  final n = normFecha(dicho).trim();
  if (r.pagado &&
      RegExp(r'^(?:nadie(?:\s+me\s+debe)?|solo\s+(?:el\s+)?gasto|yo\s+invite|(?:los\s+)?invite(?:\s+yo)?)$').hasMatch(n)) {
    return [for (final _ in r.personas) 0, if (r.personas.isEmpty) 0];
  }
  if (r.conmigo && !r.pagado && RegExp(r'^(?:(?:yo\s+)?(?:debo\s+)?todo|lo\s+debo\s+(?:todo\s+)?yo|yo)$').hasMatch(n)) {
    return [r.total];
  }
  if (RegExp(r'^(?:igual(?:es)?|entre\s+(?:los\s+)?(?:dos|tres|todos|\d+))$').hasMatch(n)) {
    return r.iguales;
  }
  final v = RegExp('^(?:son\\s+|es\\s+)?$_cuanto\$').firstMatch(n);
  final x = v == null ? null : _valor(v[1]!);
  if (x == null) return null;
  if (r.conmigo && !r.pagado) return x <= r.total ? [x] : null;
  // "estábamos varios": lo que le deben entre todos.
  if (r.pagado && r.entre == null && r.personas.isEmpty) return x <= r.total ? [x] : null;
  // Solo si es una de las dos lecturas que se ofrecieron.
  return r.opciones.any((o) => (o.partes.first - x).abs() < .02) ? r.cada(x) : null;
}

/// "Luis y Ana" contestando quiénes.
List<String> nombresDichos(String dicho, DateTime ahora) {
  final s = prepararDicho(dicho, ahora)
      .replaceFirst(RegExp(r'^(?:son|fueron|era|es|con)\s+', caseSensitive: false), '')
      .replaceFirst(RegExp(r'[.\s]+$'), '');
  final n = normFecha(s);
  if (n.length != s.length) return const [];
  final l = _lista(s, n, 0, prep: 'a|con');
  if (l != null) return l.fin == n.length ? l.nombres : const [];
  final p = _persona(s, n, 0);
  return p != null && p.fin == n.length ? [_nombre(p.nombre)] : const [];
}

/// Las cosas que salen al saber cuánto le toca a cada quien.
List<Cosa> repartir(Cosa c, List<double> partes) {
  final r = c.reparto!;
  final us = r.dolares ? ' dólares' : '';
  Cosa deuda(String quien, double v) {
    if (r.abono) {
      final t = r.debo
          ? 'le devolví ${_num(v)}$us a $quien'
          : '$quien me devolvió ${_num(v)}$us';
      return Cosa(
        // Si no tenía la deuda anotada, lo que entró igual es plata.
        tipo: r.debo ? TipoCosa.deuda : TipoCosa.ingreso,
        texto: r.dia == null ? t : '$t el ${_fechaDicha(r.dia!)}',
        titulo: t,
        monto: v,
        inicio: r.dia == null ? null : DateTime.utc(
          int.parse(r.dia!.substring(0, 4)),
          int.parse(r.dia!.substring(5, 7)),
          int.parse(r.dia!.substring(8, 10)),
        ),
      );
    }
    final de = r.debo
        ? 'le debo ${_num(v)}$us a $quien'
        : '${quien.isEmpty ? '' : '$quien '}me debe ${_num(v)}$us';
    return Cosa(
      tipo: TipoCosa.deuda,
      texto: de,
      titulo: de,
      monto: v,
      deuda: OrdenDeuda(
        AccionDeuda.prestamo,
        r.debo ? DireccionDeuda.debo : DireccionDeuda.meDeben,
        quien,
        r.dolares ? enSoles(v) : v,
        nota: r.dolares ? notaEnDolares(v, r.nota) : r.nota,
        dolares: r.dolares ? v : null,
        dia: r.dia,
        plazo: r.plazo,
      ),
    );
  }

  if (r.conmigo && !r.pagado) return [deuda(r.acreedor, partes.single)];
  final suman = partes.fold<double>(0, (a, b) => a + b);
  // "y Ana me debe la mitad" siempre se guardó con el gasto entero.
  final mio = _cent(r.entero ? r.total : r.total - suman);
  return [
    if (r.pagado && r.gasto != null && mio > .005)
      // Con el monto suyo, no el de la cuenta entera.
      r.gasto!.copyWith(
        monto: mio,
        titulo: r.nota.isEmpty
            ? null
            : '${r.nota[0].toUpperCase()}${r.nota.substring(1)}',
        texto: 'gasté ${_num(mio)}$us${r.nota.isEmpty ? '' : ' en ${r.nota}'}',
      ),
    for (final (k, p) in r.personas.indexed)
      if (partes[k] > 0) deuda(p, partes[k]),
    // Sin nombres, una por cada quien para poder decir quién es.
    if (r.personas.isEmpty && suman > 0)
      if (r.entre case final e? when e > 2 && e < 7)
        for (var k = 1; k < e; k++) deuda('', _cent(suman / (e - 1)))
      else
        deuda('', suman),
  ];
}

double _cent(double v) => (v * 100).round() / 100;
String _num(double v) =>
    v == v.roundToDouble() ? '${v.round()}' : v.toStringAsFixed(2);

/// "¿Cuánto le toca a cada uno?", con lo que se puede contestar de un toque.
String preguntaReparto(Reparto r, {bool opciones = true}) {
  final t = r.dinero(r.total);
  final ops = r.opciones.map((o) => o.etiqueta).toList();
  final o = !opciones || ops.isEmpty ? '' : ' Puede ser: ${ops.join(', o ')}.';
  if (r.abono) return 'Los $t, ¿son entre todos o de cada uno?$o';
  if (r.pagado) return 'De los $t, ¿cuánto te deben los demás?$o';
  if (r.conmigo) return 'De los $t, ¿cuánto te toca a ti?$o';
  return 'Los $t, ¿son entre todos o de cada uno?$o';
}

/// Tras esto un nombre no es quien debe: "80 del partido y Rocío me debe".
final _noSujeto = RegExp(
  r'^(?:de|del|a|al|en|con|por|para|el|la|los|las|un|una|su|mi)$',
);

final _negocio = RegExp(
  r'^(?:comercial|bodega|tienda|empresa|ferreteria|restaurante?|libreria|botica|farmacia|panaderia|estudio|distribuidora|inversiones|polleria|taller|clinica|colegio|grupo|constructora|imprenta|agencia|bazar|minimarket|salon|cafe|cafeteria|multiservicios|transportes|importaciones|creaciones|confecciones)$',
);

/// "Comercial Luis y Ana" es uno solo.
bool esNegocio(String persona) =>
    _negocio.hasMatch(normFecha(persona).split(' ').first);

final _meDeben = RegExp(
  r'^\s+(?:(?:ya|todavia|aun|tambien|entre\s+(?:los\s+)?(?:dos|tres|\d+))\s+)*me\s+(?:de[bv]en?|adeudan?|(?:quedaron|estan|andan)\s+debiendo|tienen\s+que\s+(?:dar|pagar|devolver)|pidieron(?:\s+prestad[oa]s?)?|sacaron\s+fiado)\s+(?:cada\s+(?:uno|una)\s+)?',
);
final _mePrestaron = RegExp(
  r'^\s+(?:(?:ya|tambien)\s+)*me\s+(?:prestaron|fiaron|dieron\s+prestad[oa]s?)\s+(?:cada\s+(?:uno|una)\s+)?',
);
final _debemos = RegExp(
  r'^\s*,?\s*(?:(?:todavia|aun)\s+)?(?:(?:le|les)\s+)?(?:debemos|quedamos\s+debiendo|estamos\s+debiendo|adeudamos|tenemos\s+que\s+(?:pagar|devolver)(?:le|les))\s+',
);
final _preste = RegExp(
  r'^(?:(?:le|les)\s+)?(?:preste|fie|(?:di|he)\s+prestad[oa]s?)\s+',
);
final _debo = RegExp(
  r'^(?:(?:le|les)\s+)?(?:debo|adeudo|(?:quede|estoy)\s+debiendo)\s+',
);
const _hastaMonto =
    r'(?:(?!(?:y|pero|luego|despues|me|le|les|que|entre|con(?!\s+(?:mi\s+tarjeta|la\s+tarjeta|yape|plin))|somos|mitad)\s)[a-z/]+\s+){0,7}?(?=(?:s/\s*)?\d)';
final _pague = RegExp(
  '^(?:(?:yo|ya|la|lo)\\s+)*(?:pague|puse|gaste|cancele|yapee|pline[eo]|compre|pedi|saque|llene|cubri|adelante|hice\\s+las\\s+compras|acabo\\s+de\\s+pagar)\\s+(?:yo\\s+)?$_hastaMonto',
);
final _meDevolvieron = RegExp(
  r'^\s+(?:ya\s+)?me\s+(?:devolvieron|pagaron|abonaron|cancelaron|yapearon)\s+(?:cada\s+(?:uno|una)\s+)?',
);
final _lesDevolvi = RegExp(
  r'^(?:(?:le|les)\s+(?:ya\s+)?(?:devolvi|pague|abone|cancele|yapee)|devolvi)\s+',
);
final _varios = RegExp(
  r'(?<![a-z])(?:(?:(?:despues|luego|ahi)\s+)?vemos\s+cuanto\s+(?:toca|es|sale)(?:\s+a\s+cada\s+(?:uno|quien))?|(?:me\s+)?falta\s+cobrarl?es|nadie\s+(?:me\s+)?(?:saco\s+la\s+billetera|pago|ha\s+pagado|puso\s+(?:nada|un\s+sol))|(?:estabamos|eramos|fuimos|ibamos|somos)\s+varios(?:\s+de\s+(?:la|el|los)\s+[a-z]+)?(?:\s+(?:falta|faltan)\s+que\s+me\s+(?:den|paguen|pasen|yapeen|devuelvan)(?:\s+(?:lo\s+suyo|su\s+parte))?)?|(?:todavia\s+|aun\s+)?(?:falta|faltan)\s+que\s+(?:todos\s+|los\s+demas\s+)?me\s+(?:den|paguen|pasen|yapeen|devuelvan)\s+(?:lo\s+suyo|su\s+parte))(?![a-z])',
);
final _tocan = RegExp(r'(?<![a-z])me\s+toca[n]?(?![a-z])');
final _enDolares = RegExp(r'\d\s*(?:dolares|dolar|usd)(?![a-z])');
final _aMedias = RegExp(r'(?<![a-z])(?:a\s+medias|miti\s*miti|mitad\s*(?:y|,|-)?\s*mitad)(?![a-z])');
final _laCuenta = RegExp(
  '^(?:(?:la|el|los|las)\\s+[a-z]+(?:\\s+(?:de|del|a|al|en|para)\\s+(?:la\\s+|el\\s+)?[a-z]+){0,2}\\s+(?:salio|fue|costo|costaron|salieron|fueron|vino|llego|son|es)\\s+(?:en\\s+)?'
  '|(?:(?:la|el|un|una|los|las)\\s+)?(?:almuerzo|cena|desayuno|lonche|taxi|pizza|pollo|chifa|hotel|cine|entradas?|torta|cerveza|chelas?|tragos|regalo|cuenta|delivery)\\s+$_hastaMonto'
  '|(?:partimos|dividimos|repartimos|pagamos|compramos|pedimos|alquilamos)\\s+$_hastaMonto)',
);
final _yoPague = RegExp(
  r'(?<![a-z])(?:(?:pague|puse|cancele)\s+yo|yo\s+(?:l[ao]s?\s+)?(?:pague|puse|cancele)(?:\s+todo)?|(?:pague|puse)\s+(?:todo|la\s+cuenta)|ya\s+l[ao]s?\s+(?:pague|cancele)|l[ao]s?\s+(?:pague|cancele)(?=\s+y\s))(?![a-z])',
);
final _dividimos = RegExp(
  r'(?:[\s,]+(?:y\s+)?(?:l[ao]s?\s+)?(?:dividimos|partimos|repartimos|ibamos|era|fue))+\s*$',
);
final _somos = RegExp(
  r'(?<![a-z0-9])(?:(?:somos|eramos|fuimos|estabamos|ibamos|comimos)\s+(\d{1,2})(?!\s+(?:soles|de\s+la|horas))(?:\s+personas)?(?:\s+en\s+(?:el|la)\s+(?:carro|auto|taxi|mesa))?|(?:entre|para)\s+(?:los\s+|las\s+|nosotros\s+)?(\d{1,2})(?!\d|\s+(?:soles|dias|horas|meses))(?:\s+personas)?)',
);
final _cadaQuienLoSuyo = RegExp(
  r'(?<![a-z])(?:cada\s+(?:uno|una|quien|cual)\s+(?:puso|pago|pone|paga|pagamos|pusimos)\s+(?:lo\s+su[yo]+|su\s+parte|lo\s+de)|(?:yo\s+)?(?:los\s+|las\s+|les\s+)?invit[eo]|(?:yo\s+)?invito\s+yo|me\s+invit|(?:ya\s+)?(?:todos\s+)?(?:me\s+)?(?:pagaron|devolvieron|yapearon)|a\s+mi\s+me\s+tocaron|nadie\s+me\s+debe|estamos\s+a\s+mano|quedamos\s+a\s+mano)',
);

/// Lo primero compartido que haya en [texto]; null si no hay.
Compartida? leerCompartida(
  String texto,
  DateTime ahora, {
  required Cosa? Function(String) gastoDe,
  required DateTime? Function(String) diaDe,
}) {
  final s = _enOrden(prepararDicho(texto, ahora));
  final n = normFecha(s);
  if (n.length != s.length || !RegExp(r'\d').hasMatch(n)) return null;
  final tiempos = tiemposDe(n);
  final hoy = DateTime.utc(ahora.year, ahora.month, ahora.day);

  Compartida? arma(int ini, int fin, Reparto r0, {int? desde}) {
    // Lo que sigue y es de esto mismo: el reparto, para qué fue, para cuándo.
    var hasta = fin;
    while (true) {
      final cola = n.substring(hasta);
      final m = RegExp(r'^[\s,]*(?:y\s+)?').firstMatch(cola)!;
      final i = hasta + m.end;
      final r = n.substring(i);
      final t = tiempos.where((t) => t.ini == i && t.dia).firstOrNull;
      if (t != null && !RegExp(r'\by\s*$').hasMatch(m[0]!)) {
        // "me deben 100 mañana llamo": ese día ya es de otra cosa.
        final sigue = n.substring(t.fin).trimLeft();
        if (sigue.isEmpty || RegExp(r'^[,.]|^(?:y|a|cada|entre|mitad|por|la|en)\b').hasMatch(sigue) ||
            RegExp(r'^(?:para|hasta|antes)\b').hasMatch(n.substring(t.ini))) {
          hasta = t.fin;
          continue;
        }
      }
      Match? x;
      for (final re in [_iguales, _cadaUno, _miParte, _somos]) {
        final y = re.firstMatch(r);
        if (y != null && y.start == 0) x = y;
      }
      x ??= RegExp(r'^(?:a\s+)?cada\s+(?:uno|una|quien)(?![a-z])').firstMatch(r);
      x ??= RegExp(r'^(?:entre|de)\s+(?:los\s+|las\s+)?(?:dos|tres|cuatro|todos|todas|ambos)(?![a-z])|^(?:en\s+)?total(?![a-z])').firstMatch(r);
      x ??= RegExp(
        r'^(?:(?:quedaron|quedo|quedamos)\s+en\s+(?:pagarme|darme|devolverme|pagarle|darle|devolverle)(?:l[oa]s?)?|(?:todavia\s+|aun\s+)?(?:falta|faltan)\s+que\s+me\s+paguen|(?:todavia|aun)\s+no\s+me\s+pagan?|(?:(?:es\s+)?suya\s+)?(?:y\s+)?me\s+l[oa]s?\s+(?:da|dan|pagan?|devuelven?))(?![a-z])',
      ).firstMatch(r);
      // "Luis 60 y Ana 40".
      if (x == null && r0.personas.length > 1) {
        final uno = [
          for (final p in r0.personas) RegExp.escape(clavePersona(p).split(' ').last),
        ].join('|');
        x = RegExp('^(?:(?:a|de)\\s+)?(?:$uno)\\s+(?:me\\s+debe\\s+|debe\\s+|pone\\s+)?$_cuanto(?![a-z0-9])|^$_cuanto\\s+(?:a\\s+|de\\s+)?(?:$uno)(?![a-z])')
            .firstMatch(r);
      }
      // "por el taxi", "de la cena": hasta la coma o la "y".
      if (x == null && r0.nota.isEmpty && m[0]!.trim().isEmpty) {
        x = RegExp(r'^(?:del?|por|para)\s+(?!cada|partes)(?:(?:el|la|los|las|un|una|lo\s+del?)\s+)?[a-z]+(?:\s+de(?:l|\s+la)?\s+[a-z]+)?(?=\s*$|\s*[,.]|\s+(?:y|entre|a|cada|mitad|pero|para|el|la|quedaron|quedo)\s|\s+(?:' + (r0.personas.isEmpty ? '-' : r0.personas.map((p) => RegExp.escape(clavePersona(p).split(' ').last)).join('|')) + r')\s+\d)').firstMatch(r);
        if (x != null) {
          if (tiempos.any((t) => i >= t.ini && i < t.fin)) break;
          r0 = r0.con(nota: s.substring(i, i + x.end).replaceFirst(RegExp(r'^\S+\s+'), ''));
        }
      }
      if (x == null || x.end == 0) break;
      hasta = i + x.end;
    }
    final d0 = desde ?? ini;
    final tramo = s.substring(d0, hasta);
    DateTime? dia;
    for (final t in tiempos) {
      if (t.ini >= d0 && t.fin <= hasta && t.dia) dia = diaDe(s.substring(t.ini, t.fin)) ?? dia;
    }
    final r = r0.con(
      dolares: _enDolares.hasMatch(n.substring(ini, hasta)),
      // "a medias con Ana" sin decir más es entre dos.
      entre: r0.entre == null && r0.conmigo && _aMedias.hasMatch(n.substring(ini, hasta)) ? 2 : null,
      dia: dia != null && dia.isBefore(hoy) ? dia.toIso8601String().substring(0, 10) : null,
      vence: dia != null && dia.isAfter(hoy) ? dia : null,
    );
    final partes = repartoDicho(n.substring(ini, hasta), r);
    final quien = r.personas.length < 2
        ? r.personas.join()
        : '${r.personas.take(r.personas.length - 1).join(', ')} y ${r.personas.last}'
              .replaceAllMapped(
                RegExp(r'(, | y )(Mi|Su|La|El) '),
                (m) => '${m[1]}${m[2]!.toLowerCase()} ',
              );
    final c = Cosa(
      tipo: TipoCosa.deuda,
      texto: tramo.trim(),
      titulo: tramo.trim(),
      reparto: r,
      deuda: OrdenDeuda(
        r.abono ? AccionDeuda.abono : AccionDeuda.prestamo,
        r.debo ? DireccionDeuda.debo : DireccionDeuda.meDeben,
        r.conmigo && r.debo ? r.acreedor : quien,
        null,
        nota: r.nota,
        dia: r.dia,
        plazo: r.plazo,
      ),
    );
    String limpio(String x) => x
        .replaceFirst(RegExp(r'^\s*(?:anota(?:me)?|apunta(?:me)?|registra|pon(?:me)?)(?:\s+que)?\s*$', caseSensitive: false), '')
        .replaceFirst(RegExp(r'^[\s,.;]+(?:y\s+)?|^\s*y\s+', caseSensitive: false), '')
        .replaceFirst(RegExp(r'(?:[\s,.;]+|\s+(?:y|e|entre))+$', caseSensitive: false), '')
        .trim();
    return Compartida(
      limpio(s.substring(0, d0)),
      partes == null ? [c] : repartir(c, partes),
      limpio(s.substring(hasta)),
    );
  }

  Match? monto(int i) {
    final m = RegExp('^$_cuanto$_porQue').firstMatch(n.substring(i));
    if (m == null || RegExp(r'^\s*(?:kilos?|cajas?|panes)').hasMatch(n.substring(i + m.end))) return null;
    return (_valor(m[1]!) ?? 0) > 0 ? RegExp('^$_cuanto').firstMatch(n.substring(i)) : null;
  }

  for (final w in RegExp(r'(?<![a-z0-9])[a-z]').allMatches(n)) {
    final i = w.start;
    if (tiempos.any((t) => i > t.ini && i < t.fin)) continue;
    final r = n.substring(i);
    // El día va delante: "ayer pagué 90...".
    final previo = tiempos.where((t) => t.dia && n.substring(t.fin > i ? i : t.fin, i).trim().isEmpty && t.fin <= i).firstOrNull;

    final entre = RegExp(r'^(?:entre|con)\s+').firstMatch(r);
    final l = _lista(s, n, i + (entre?.end ?? 0));
    if (l != null) {
      final antes = RegExp(r'([a-z]+)\s+$').firstMatch(n.substring(0, i))?[1] ?? '';
      if (_negocio.hasMatch(antes) || _negocio.hasMatch(normFecha(l.nombres.first).split(' ').first)) {
        // "Comercial Luis y Ana me debe 100": es un negocio, uno solo.
        var ini = _negocio.hasMatch(antes) ? n.lastIndexOf(antes, i) : i;
        final art = RegExp(r'(?:^|\s)(la|el)\s+$').firstMatch(n.substring(0, ini));
        if (art != null) ini = n.lastIndexOf(art[1]!, ini);
        final v = RegExp(r'^\s+me\s+(debe|fio|presto|dio\s+fiado)\s+').firstMatch(n.substring(l.fin));
        final m = v == null ? null : monto(l.fin + v.end);
        if (m == null) continue;
        final fin = l.fin + v!.end + m.end;
        final quien = _nombre(s.substring(art == null ? ini : ini + 3, l.fin));
        return Compartida(
          s.substring(0, ini).trim(),
          [
            Cosa(
              tipo: TipoCosa.deuda,
              texto: s.substring(ini, fin),
              titulo: s.substring(ini, fin),
              monto: _valor(m[1]!),
              deuda: OrdenDeuda(
                AccionDeuda.prestamo,
                v[1] == 'debe' ? DireccionDeuda.meDeben : DireccionDeuda.debo,
                quien,
                _valor(m[1]!),
              ),
            ),
          ],
          s.substring(fin).replaceFirst(RegExp(r'^[\s,.;]+(?:y\s+)?'), '').trim(),
        );
      }
      // "80 del partido y Rocío me debe 25": eso va con lo de antes.
      if (_noSujeto.hasMatch(antes)) {
        continue;
      }
      final resto = n.substring(l.fin);
      if (!l.yo) {
        for (final (re, debo) in [(_meDeben, false), (_mePrestaron, true), (_meDevolvieron, false)]) {
          final v = re.firstMatch(resto);
          final m = v == null ? null : monto(l.fin + v.end);
          if (m == null) continue;
          return arma(
            i,
            // "me deben 50 cada uno": el "cada uno" también cuenta.
            l.fin + v!.end + m.end,
            Reparto(total: _valor(m[1]!)!, personas: l.nombres, debo: debo, abono: re == _meDevolvieron, entre: l.nombres.length),
            desde: previo?.ini,
          );
        }
      }
      if (l.yo && entre == null) {
        // "Fabián y yo compramos una torta de 70, yo pagué".
        final en = l.fin + RegExp(r'^\s*').firstMatch(resto)!.end;
        final p = _laCuenta.hasMatch(n.substring(en))
            ? _cuentaPagada(s, n, en, ahora, gastoDe, null, con: l.nombres)
            : null;
        if (p != null) return arma(i, p.fin, p.reparto, desde: previo?.ini);
      }
      if (l.yo || entre != null) {
        // "le debemos a la profesora 270 de los libros".
        final da = RegExp(r'^\s*,?\s*(?:(?:le|les)\s+)?debemos(?=\s+(?:a|al)\s)').firstMatch(resto);
        if (da != null) {
          final x = _aQuien(s, n, l.fin + da.end);
          final en = x.fin + RegExp(r'^\s*').firstMatch(n.substring(x.fin))!.end;
          final m = x.nombre.isEmpty ? null : monto(en);
          if (m != null) {
            return arma(
              i,
              en + m.end,
              Reparto(
                total: _valor(m[1]!)!,
                personas: l.nombres,
                debo: true,
                conmigo: true,
                acreedor: x.nombre,
                nota: x.nota,
                entre: l.nombres.length + 1,
              ),
              desde: previo?.ini,
            );
          }
        }
        final v = _debemos.firstMatch(resto);
        final m = v == null ? null : monto(l.fin + v.end);
        if (m != null) {
          final x = _aQuien(s, n, l.fin + v!.end + m.end);
          // "a Luis Ana y yo le debemos 200".
          return arma(
            i,
            x.fin,
            Reparto(
              total: _valor(m[1]!)!,
              personas: l.nombres,
              debo: true,
              conmigo: true,
              acreedor: x.nombre,
              nota: x.nota,
              entre: l.nombres.length + 1,
            ),
            desde: previo?.ini,
          );
        }
      }
    }
    if (entre != null) continue;

    // "me deben 100 Luis y Ana", "me deben Luis y Ana 100".
    for (final (re, debo) in [
      (RegExp(r'^me\s+deben\s+'), false),
      (RegExp(r'^me\s+(?:prestaron|fiaron)\s+'), true),
    ]) {
      final md = re.firstMatch(r);
      if (md == null) continue;
      final m = monto(i + md.end);
      final li = m != null
          ? _lista(s, n, i + md.end + m.end + (RegExp(r'^\s*,?\s*(?:entre\s+)?').firstMatch(n.substring(i + md.end + m.end))!.end))
          : _lista(s, n, i + md.end);
      if (li != null && !li.yo) {
        final m2 = m ?? monto(li.fin + (RegExp(r'^\s*').firstMatch(n.substring(li.fin))!.end));
        if (m2 != null) {
          final fin = m != null
              ? li.fin
              : li.fin + RegExp(r'^\s*').firstMatch(n.substring(li.fin))!.end + m2.end;
          return arma(
            i,
            fin,
            Reparto(total: _valor(m2[1]!)!, personas: li.nombres, debo: debo, entre: li.nombres.length),
            desde: previo?.ini,
          );
        }
      }
    }

    // "le presté 100 a Luis y Ana", "le debo 80 a Luis y a Ana".
    for (final (re, debo) in [(_preste, false), (_debo, true), (_lesDevolvi, true)]) {
      final v = re.firstMatch(r);
      if (v == null) continue;
      final m = monto(i + v.end);
      final ini = m == null ? i + v.end : i + v.end + m.end;
      final nota = m == null ? null : RegExp(r'^\s+(?:del?|por|para)\s+([a-z ]+?)(?=\s+a\s)').firstMatch(n.substring(ini));
      final cada = m == null ? null : RegExp(r'^\s+(?:a\s+)?cada\s+(?:uno|una)(?=\s+a\s)').firstMatch(n.substring(ini));
      final a = RegExp(r'^\s*(?:a|al)\s+').firstMatch(n.substring(ini + (nota?.end ?? cada?.end ?? 0)));
      if (a == null) continue;
      final en = ini + (nota?.end ?? cada?.end ?? 0) + a.end;
      final li = _lista(s, n, en, prep: 'a|al');
      if (li == null || li.yo) continue;
      final cola = n.substring(li.fin);
      // "le presté 100 a Luis y Ana me debe 50", "a Luis y 50 a Ana".
      if (RegExp(r'^\s+(?:ya\s+)?(?:me|le|les|se|nos|no|quiere|va|viene|tiene|dice|dijo)(?![a-z])').hasMatch(cola)) continue;
      final m2 = m ?? monto(li.fin + RegExp(r'^\s*').firstMatch(cola)!.end);
      if (m2 == null || m != null && RegExp(r'^\s+(?:s/\s*)?\d').hasMatch(cola)) continue;
      return arma(
        i,
        m != null ? li.fin : li.fin + RegExp(r'^\s*').firstMatch(cola)!.end + m2.end,
        Reparto(
          total: _valor(m2[1]!)!,
          personas: li.nombres,
          debo: debo,
          abono: re == _lesDevolvi,
          entre: li.nombres.length,
          nota: nota?[1] ?? '',
        ),
        desde: previo?.ini,
      );
    }

    // "le debemos 200 a Luis (Ana y yo)".
    final dc = _debo.firstMatch(r) ?? _debemos.firstMatch(r);
    if (dc != null) {
      // "le debemos con mi hermana 150 a la señora", "debo 200 con Ana al banco".
      final m0 = monto(i + dc.end);
      final x0 = i + dc.end + (m0?.end ?? 0);
      final c = RegExp(r'^\s*con\s+').firstMatch(n.substring(x0));
      final li = c == null ? null : _lista(s, n, x0 + c.end);
      final p = c == null || li != null ? null : _persona(s, n, x0 + c.end);
      final f = li?.fin ?? p?.fin;
      if (f != null) {
        final e = RegExp(r'^\s*').firstMatch(n.substring(f))!.end;
        final m = m0 ?? monto(f + e);
        final x = m == null ? null : _aQuien(s, n, m0 != null ? f : f + e + m.end);
        if (x != null && x.nombre.isNotEmpty) {
          final quienes = li?.nombres ?? [_nombre(p!.nombre)];
          return arma(
            i,
            x.fin,
            Reparto(
              total: _valor(m![1]!)!,
              personas: quienes,
              debo: true,
              conmigo: true,
              acreedor: x.nombre,
              nota: x.nota,
              entre: quienes.length + 1,
            ),
            desde: previo?.ini,
          );
        }
      }
    }
    final dn = RegExp(
      '^(?:(?:le|les)\\s+)?debo\\s+$_cuanto\\s+(?:a|al)\\s+((?:la\\s+|el\\s+)?${_negocio.pattern.substring(1, _negocio.pattern.length - 1)}(?:\\s+(?!del?\\s|por\\s|para\\s|y\\s)[a-z]+)?\\s+y\\s+(?!yo\\s)[a-z]+)',
    ).firstMatch(r);
    if (dn != null && !empiezaAccion(r.substring(dn.end - RegExp(r'[a-z]+$').firstMatch(dn[0]!)![0]!.length))) {
      final a = i + dn.end - dn[2]!.length;
      final v = _valor(dn[1]!)!;
      return Compartida(
        s.substring(0, i).trim(),
        [
          Cosa(
            tipo: TipoCosa.deuda,
            texto: s.substring(i, i + dn.end),
            titulo: s.substring(i, i + dn.end),
            monto: v,
            deuda: OrdenDeuda(AccionDeuda.prestamo, DireccionDeuda.debo, _nombre(s.substring(a, i + dn.end)), v),
          ),
        ],
        s.substring(i + dn.end).replaceFirst(RegExp(r'^[\s,.;]+(?:y\s+)?'), '').trim(),
      );
    }
    final dm = _debemos.firstMatch(r);
    if (dm != null) {
      final m = monto(i + dm.end);
      if (m != null) {
        final x = _aQuien(s, n, i + dm.end + m.end);
        if (x.nombre.isNotEmpty) {
          var fin = x.fin;
          int? cuantos;
          final e = RegExp(r'^[\s,]*(?:entre\s+|con\s+)?').firstMatch(n.substring(fin))!;
          final li = _lista(s, n, fin + e.end);
          if (li != null && (li.yo || e[0]!.contains('entre'))) {
            cuantos = li.nombres.length + 1;
            fin = li.fin;
          } else if (e[0]!.contains('con')) {
            final p = _persona(s, n, fin + e.end);
            if (p != null) {
              cuantos = 2;
              fin = p.fin;
            }
          } else {
            final so = _somos.firstMatch(n.substring(fin));
            if (so != null && so.start < 4) cuantos = int.parse(so[1] ?? so[2]!);
          }
          // "a medias con Fiorella le debemos", "mis compañeros y yo le debemos".
          var de = i;
          final c = RegExp(r'(?:a\s+medias\s+)?con\s+([a-z][a-z ]*?)\s*,?\s*$').firstMatch(n.substring(0, i));
          final cp = c == null ? null : _persona(s, n, c.start + c[0]!.indexOf(c[1]!, c[0]!.indexOf('con ') + 3));
          if (c != null && cp != null && n.substring(cp.fin, i).trim().replaceAll(',', '').isEmpty) {
            cuantos ??= 2;
            de = c.start;
          }
          final g = RegExp(r'(?:mis|los|las|unos)\s+[a-z]+(?:\s+[a-z]+){0,3}\s+y\s+yo\s*,?\s*$').firstMatch(n.substring(0, i));
          if (g != null) de = g.start;
          return arma(
            de,
            fin,
            Reparto(
              total: _valor(m[1]!)!,
              debo: true,
              conmigo: true,
              acreedor: x.nombre,
              nota: x.nota,
              entre: cuantos,
            ),
            desde: previo?.ini,
          );
        }
      }
    }

    // "X nos prestó 200": lo debemos varios.
    final np = _persona(s, n, i);
    if (np != null && (i == 0 || !_negocio.hasMatch(normFecha(np.nombre)))) {
      final v = RegExp(r'^\s+nos\s+(?:presto|fio)\s+').firstMatch(n.substring(np.fin));
      final m = v == null ? null : monto(np.fin + v.end);
      if (m != null) {
        var fin = np.fin + v!.end + m.end;
        int? cuantos;
        final e = RegExp(r'^\s+a\s+').firstMatch(n.substring(fin));
        final li = e == null ? null : _lista(s, n, fin + e.end, prep: 'a');
        if (li != null && li.yo) {
          cuantos = li.nombres.length + 1;
          fin = li.fin;
        }
        return arma(
          i,
          fin,
          Reparto(
            total: _valor(m[1]!)!,
            debo: true,
            conmigo: true,
            acreedor: _nombre(np.nombre),
            entre: cuantos,
          ),
          desde: previo?.ini,
        );
      }
    }

    final p = _cuentaPagada(s, n, i, ahora, gastoDe, previo?.ini);
    if (p != null) return arma(p.ini, p.fin, p.reparto, desde: previo?.ini);
  }
  return null;
}

/// "a Luis", "a la señora Rosa por la torta", desde [i].
({String nombre, String nota, int fin}) _aQuien(String s, String n, int i) {
  final m = RegExp(
    r'^(?:\s+(?:del?|por|para)\s+([a-z ]+?))?\s+(?:a|al)\s+',
  ).firstMatch(n.substring(i));
  if (m == null) return (nombre: '', nota: '', fin: i);
  // "al dueño de la cancha": es quien es, no para qué fue.
  final en = i + m.end;
  final cargo = RegExp(
    r'^(?:(el|la|los|las)\s+)?[a-z]+\s+de(?:l|\s+la)?\s+[a-z]+',
  ).firstMatch(n.substring(en));
  final al = RegExp(r'\sal\s+$').hasMatch(m[0]!);
  if (cargo != null && (al || cargo[1] != null)) {
    final quien = s.substring(en, en + cargo.end);
    return (
      nombre: al ? 'El $quien' : '${quien[0].toUpperCase()}${quien.substring(1)}',
      nota: m[1] ?? '',
      fin: en + cargo.end,
    );
  }
  final p = _persona(s, n, i + m.end) ??
      () {
        final x = RegExp(r'^(?:(?:el|la|los|las)\s+)?[a-z]+(?:\s+de(?:l|\s+la)?\s+[a-z]+)?').firstMatch(n.substring(i + m.end));
        return x == null || _verbo.hasMatch(x[0]!)
            ? null
            : (nombre: s.substring(i + m.end, i + m.end + x.end), fin: i + m.end + x.end);
      }();
  if (p == null) return (nombre: '', nota: '', fin: i);
  // "a Luis Ana y yo": Ana ya es de los que deben.
  final ws = p.nombre.split(' ');
  if (ws.length == 2 &&
      RegExp(r'^\s+y\s+yo(?![a-z])').hasMatch(n.substring(p.fin)) &&
      !RegExp('^$_parentesco').hasMatch(normFecha(ws.first))) {
    return (nombre: _nombre(ws.first), nota: m[1] ?? '', fin: i + m.end + ws.first.length);
  }
  return (nombre: _nombre(p.nombre), nota: m[1] ?? '', fin: p.fin);
}

/// Qué fue: "la cuenta del chifa", "la cena", "la gasolina".
String? _paraQue(String n, String s) {
  final m = RegExp(
    r'(?:^|\s)(?:pague|puse|gaste|cancele|yapee|pline[eo]|compre|pedi|llene|saque|cubri|adelante|hice|partimos|dividimos|repartimos|pagamos|compramos|pedimos|alquilamos)\s+(?:yo\s+)?(?:(?:l[oa]s\s+)?(?:s/\s*)?\d[\d.,]*\s*(?:soles\s+)?(?:del?|en|por|para)\s+)?((?!soles|l[oa]s\s+\d|l[oa]s$)[a-z][a-z ]*?)(?=\s+(?:a|por|de|en|que|costo|salio|fue|era)\s+(?:s/\s*)?\d|\s+(?:s/\s*)?\d|\s*$|\s*,)',
  ).firstMatch(n) ??
      RegExp(r'^((?:el|la|los|las)\s+[a-z ]+?)\s+(?:salio|fue|costo|costaron|salieron|fueron|vino|llego)(?![a-z])').firstMatch(n);
  if (m == null) return null;
  final a = m.start + m[0]!.indexOf(m[1]!, m[0]!.length > m[1]!.length ? m[0]!.lastIndexOf(m[1]!) : 0);
  final t = s.substring(a, a + m[1]!.length).trim();
  return RegExp(r'^(?:yo|todo|de|del|en|los|las|un|una)$').hasMatch(normFecha(t)) ? null : t;
}

/// Pagó él una cuenta de varios.
({int ini, int fin, Reparto reparto})? _cuentaPagada(
  String s,
  String n,
  int i,
  DateTime ahora,
  Cosa? Function(String) gastoDe,
  int? desde, {
  List<String> con = const [],
}) {
  final r = n.substring(i);
  final v = _pague.firstMatch(r);
  final cuenta = v == null ? _laCuenta.firstMatch(r) : null;
  final verbo = v ?? cuenta;
  if (verbo == null) return null;
  final m = RegExp('^$_cuanto').firstMatch(n.substring(i + verbo.end));
  final total = m == null ? null : _valor(m[1]!);
  if (m == null || total == null || total < 2) return null;
  final fm = i + verbo.end + m.end;
  // Hasta el siguiente monto suelto o quince palabras.
  final cola = RegExp(r'^(?:[\s,]*[^\s,]+){0,20}').firstMatch(n.substring(fm))![0]!;
  if (_cadaQuienLoSuyo.hasMatch(cola) ||
      _cadaQuienLoSuyo.hasMatch(n.substring(0, i)) ||
      cuenta != null && !_yoPague.hasMatch(cola)) {
    return null;
  }
  int? entre = con.isEmpty ? null : con.length + 1;
  var nombres = con;
  var fin = -1, corte = cola.length;
  void marca(int a, int b) {
    if (a < corte) corte = a;
    if (b > fin) fin = b;
  }

  if (cuenta != null) {
    final y = _yoPague.firstMatch(cola)!;
    marca(y.start, y.end);
  }
  // "éramos Tatiana, Joel y yo".
  final er = RegExp(r'(?<![a-z])(?:somos|eramos|fuimos|ibamos|estabamos)\s+').firstMatch(cola);
  final quienes = er == null ? null : _lista(s, n, fm + er.end);
  if (quienes != null && quienes.yo) {
    nombres = quienes.nombres;
    entre = nombres.length + 1;
    marca(er!.start, quienes.fin - fm);
  }
  // "mitad yo, mitad Leonardo".
  final mm = RegExp(r'(?<![a-z])(?:la\s+)?mitad\s+yo\s*,?\s*(?:y\s+)?(?:la\s+)?(?:otra\s+)?mitad\s+').firstMatch(cola);
  final otra = mm == null ? null : _persona(s, n, fm + mm.end);
  if (otra != null) {
    nombres = [_nombre(otra.nombre)];
    entre = 2;
    marca(mm!.start, otra.fin - fm);
  }
  final so = _somos.firstMatch(cola);
  if (so != null) {
    entre = int.parse(so[1] ?? so[2]!);
    marca(so.start, so.end);
  }
  for (final e in RegExp(r'(?<![a-z])(entre|con)\s+').allMatches(cola)) {
    final li = _lista(s, n, fm + e.end, prep: 'con');
    if (li != null && (e[1] == 'con' || li.yo)) {
      nombres = li.nombres;
      entre ??= nombres.length + 1;
      marca(e.start, li.fin - fm);
      break;
    }
    final p = e[1] == 'con' ? _persona(s, n, fm + e.end) : null;
    if (p != null) {
      nombres = [_nombre(p.nombre)];
      entre ??= 2;
      marca(e.start, p.fin - fm);
      break;
    }
  }
  // "y Ana me debe la mitad", "Ana y Luis me deben su parte".
  final md = RegExp(r'\s+me\s+(?:deben?|tienen?\s+que\s+(?:dar|pagar|devolver)|falta[n]?\s+pagar)\s+(?:(la\s+mitad)|(?:su|la|sus)\s+partes?|cada\s+uno|lo\s+suyo)').firstMatch(cola);
  var suParte = false;
  if (md != null) {
    for (final w in RegExp(r'(?<![a-z])[a-z]').allMatches(cola.substring(0, md.start))) {
      if (_noSujeto.hasMatch(RegExp(r'([a-z]+)\s+$').firstMatch(cola.substring(0, w.start))?[1] ?? '')) continue;
      final li = _lista(s, n, fm + w.start), p = li == null ? _persona(s, n, fm + w.start) : null;
      if ((li?.fin ?? p?.fin) == fm + md.start) {
        nombres = li?.nombres ?? [_nombre(p!.nombre)];
        entre ??= nombres.length + 1;
        marca(w.start, md.end);
        suParte = true;
        break;
      }
    }
  }
  // "Lidia me debe 70 y Efraín 50, a mí me tocan 80".
  var cadaCual = false;
  if (nombres.isEmpty) {
    for (final w in RegExp(r'(?<![a-z])[a-z]').allMatches(cola)) {
      if (_noSujeto.hasMatch(RegExp(r'([a-z]+)\s+$').firstMatch(cola.substring(0, w.start))?[1] ?? '')) continue;
      final quienes = <String>[];
      var j = fm + w.start, f = -1;
      while (true) {
        final p = _persona(s, n, j);
        final v = p == null
            ? null
            : RegExp('^\\s+${quienes.isEmpty ? '' : '(?:'}me\\s+(?:debe|tiene\\s+que\\s+(?:dar|pagar|devolver))\\s+${quienes.isEmpty ? '' : ')?'}$_cuanto')
                  .firstMatch(n.substring(p.fin));
        if (v == null) break;
        quienes.add(_nombre(p!.nombre));
        f = p.fin + v.end;
        final y = RegExp(r'^(?:\s*,\s*(?:y\s+)?|\s+y\s+)').firstMatch(n.substring(f));
        if (y == null) break;
        j = f + y.end;
      }
      if (quienes.length > 1 || quienes.isNotEmpty && _miParte.hasMatch(cola)) {
        nombres = quienes;
        entre ??= quienes.length + 1;
        cadaCual = true;
        marca(w.start, f - fm);
        break;
      }
    }
  }
  final varios = _varios.firstMatch(cola);
  if (varios != null) marca(varios.start, varios.end);
  // "Rosa va a medias conmigo".
  if (nombres.isEmpty) {
    for (final m in RegExp(r'\s+va\s+(?:a\s+medias|mitad)(?:\s+conmigo)?(?![a-z])').allMatches(cola)) {
      for (final w in RegExp(r'(?<![a-z])[a-z]').allMatches(cola.substring(0, m.start))) {
        final p = _persona(s, n, fm + w.start);
        if (p == null || p.fin != fm + m.start) continue;
        nombres = [_nombre(p.nombre)];
        entre ??= 2;
        marca(w.start, m.end);
        break;
      }
    }
  }
  final comoSe = [
    _iguales.firstMatch(cola),
    _cadaUno.firstMatch(cola),
    _miParte.firstMatch(cola),
  ].nonNulls.toList();
  // "con Ana y Luis" a secas solo dice con quién fue.
  if (so == null && quienes == null && otra == null && con.isEmpty && !suParte && !cadaCual && varios == null && comoSe.isEmpty && !RegExp(r'(?<![a-z])entre\s').hasMatch(cola)) return null;
  if (entre == null && nombres.isEmpty && varios == null || (entre ?? 2) < 2) return null;
  for (final x in comoSe) {
    marca(x.start, x.end);
  }
  final base0 = s.substring(desde ?? i, fm + corte).replaceFirst(RegExp(r'(?:[\s,.;]+|\s+(?:y|e|pero|que|nosotros))+$'), '');
  final dv = _dividimos.firstMatch(normFecha(base0));
  final base = dv == null ? base0 : base0.substring(0, dv.start);
  final para = _paraQue(n.substring(i, fm), s.substring(i, fm)) ??
      _paraQue(normFecha(base), base) ??
      '';
  final g = gastoDe(base) ??
      gastoDe('gasté ${m[1]}${_enDolares.hasMatch(m[0]!) ? ' dólares' : ''}${para.isEmpty ? '' : ' en $para'}');
  if (g == null) return null;
  return (
    ini: i,
    fin: fm + fin,
    reparto: Reparto(
      cadaCual: cadaCual,
      entero: suParte && md?[1] != null && so == null || cadaCual && !_tocan.hasMatch(cola),
      total: total,
      personas: nombres,
      conmigo: true,
      pagado: true,
      entre: entre,
      gasto: g,
      nota: para,
    ),
  );
}
