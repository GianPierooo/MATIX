/// "Es al revés, ella me debe a mí", "no, yo le debo a él": quién le debe a
/// quién, dicho para corregir lo recién anotado. Solo cuando TODA la frase es
/// eso; si trae otra cosa u otro nombre, no es una corrección. Puro.
library;

import '../../../core/comandos/fechas_es.dart' show normFecha;
import '../../finanzas/domain/deudas.dart';
import 'cosa.dart';
import 'dicho.dart' show prepararDicho;

/// Lo que dijo de una deuda (o de "eso", si no la nombra).
class LadoDicho {
  const LadoDicho({this.cual, this.lado, this.alReves = false, this.monto, this.solo = false, this.niega = false});

  /// Su lugar entre las personas que ya hay; null = no la nombró.
  final int? cual;

  /// Quién debe; null = solo dijo "al revés".
  final DireccionDeuda? lado;
  final bool alReves;
  final double? monto;

  /// Lo dijo sin "no", "perdón" ni "al revés": pudo ser solo un comentario.
  final bool solo;

  /// "No me debe", sin decir cómo es.
  final bool niega;
}

const _yaDicho = r'(?:(?:ell[ao]s?|el|es[ea]|p\d+)(?![a-z0-9]))';
const _aAlguien = '(?:\\s+(?:al?\\s+)?$_yaDicho)?';
const _aMi = r'(?:\s+(?:a\s+)?(?:mi|yo))?';
const _cuanto = r'(?:\s+(?:son\s+|eran\s+)?(?:los\s+|esos\s+)?(\d+(?:\.\d{1,2})?)(?:\s+(?:soles|sol|lucas))?)?';
const _plata = r'(?:\s+(?:la\s+|esa\s+)?(?:plata|dinero))?';

final _entrada = RegExp(
  r'^(?:(?:no|nono|nel|nop|ay|ah|uy|oye|oe|matix|espera|perdon|disculpa|mentira|miento|digo|eh|este|pucha|bueno|ya|pero|pues|pe|ps|si|mmm*|hmm*|creo|bien|asi|en\s+lo\s+de|lo\s+de|la\s+plata|ademas|la\s+cosa|la\s+que\s+esta\s+mal(?:\s+es)?|esperate|asi\s+como|como\s+te\s+(?:dije|decia)|como\s+dije|mas\s+bien|osea|o\s+sea|sino|que|es|era|fue|seria|esta|estaba|eso|esa|deuda|lo|todo|y|mejor\s+dicho|en\s+(?:realidad|verdad)|la\s+verdad|al\s+contrario|'
  r'me\s+equivoque|te\s+equivocaste|te\s+confundiste|me\s+confundi|(?:me\s+)?(?:lo\s+)?entendiste(?:\s+mal)?|(?:lo\s+)?(?:anotaste|pusiste|apuntaste|guardaste)(?:\s+mal)?|(?:lo\s+)?dije\s+mal|esta\s+mal|mal|'
  r'quise\s+decir|asi\s+no(?:\s+(?:es|era))?|nada\s+que\s+ver|corrige(?:lo)?|cambia(?:lo|la)?|voltea(?:lo|la)?|corrijo)(?![a-z0-9])\s*)+',
);
final _corrige = RegExp(
  r'(?<![a-z])(?:no|nono|nel|nop|perdon|disculpa|mentira|miento|digo|mas\s+bien|sino|mejor\s+dicho|en\s+(?:realidad|verdad)|al\s+contrario|equivoque|equivocaste|confundiste|confundi|entendiste|mal|quise\s+decir|corrige(?:lo)?|cambia(?:lo|la)?|voltea(?:lo|la)?|corrijo|era|nada\s+que\s+ver)(?![a-z])',
);
final _alReves = RegExp(
  r'(?<![a-z])(?:(?:todo\s+)?(?:al|alreves|a\s+l)\s*(?:reves|rebes)|alreves|al\s+contrario|viceversa|a\s+la\s+inversa|voltead[oa]|invertid[oa]|cruzad[oa]|voltea(?:lo|la)?|(?:en|para)\s+el\s+otro\s+sentido|(?:para|pal?)\s+el\s+otro\s+lado)(?![a-z])',
);

/// Cada forma de decir un lado. El grupo 1, si hay, es el monto.
final _formas = <(RegExp, DireccionDeuda)>[
  for (final (s, d) in [
    // Yo debo.
    ('(?:(?:soy\\s+)?yo\\s+)?(?:(?:soy\\s+)?(?:el|la)\\s+que\\s+)?(?:yo\\s+)?(?:le|les|se\\s+lo|se\\s+los)?\\s*(?:debo|adeudo|estoy\\s+debiendo)$_plata$_cuanto(?:\\s+yo)?$_aAlguien$_cuanto(?:\\s+yo)?', DireccionDeuda.debo),
    ('al?\\s+$_yaDicho\\s+(?:yo\\s+)?(?:le|les)\\s+debo$_cuanto(?:\\s+yo)?', DireccionDeuda.debo),
    ('(?:yo\\s+)?(?:le|les)\\s+(?:tengo|tendria)\\s+que\\s+(?:pagar|devolver)$_cuanto$_aAlguien', DireccionDeuda.debo),
    ('(?:yo\\s+)?tengo\\s+que\\s+(?:pagar|devolver)(?:le|les|sel[oa]s?)$_cuanto$_aAlguien', DireccionDeuda.debo),
    ('(?:$_yaDicho\\s+)?(?:(?:fue\\s+)?(?:el|la|quien)\\s+(?:que\\s+)?)?(?:a\\s+mi\\s+)?me\\s+(?:(?:lo|la|los|las)\\s+)?(?:presto|prestaron|fio|fiaron)$_plata$_cuanto(?:\\s+$_yaDicho)?$_aMi', DireccionDeuda.debo),
    ('(?:yo\\s+)?(?:soy\\s+)?(?:(?:el|la)\\s+)?(?:que\\s+|quien\\s+)?(?:le\\s+)?(?:debe|deudor|deudora)\\s+(?:soy|es)\\s+yo', DireccionDeuda.debo),
    ('(?:yo\\s+)?soy\\s+(?:yo\\s+)?(?:el|la|quien)\\s*(?:que\\s+)?(?:debe|le\\s+debe)$_cuanto$_aAlguien', DireccionDeuda.debo),
    ('(?:yo\\s+)?(?:soy\\s+yo\\s+)?(?:(?:el|la)\\s+que|quien)\\s+(?:le|les)\\s+(?:tiene|tengo)\\s+que\\s+(?:pagar|devolver)$_cuanto$_aAlguien', DireccionDeuda.debo),
    ('(?:yo\\s+)?(?:me\\s+)?(?:quede|quedo|estoy|estaba)\\s+debiendo(?:le|les)?$_cuanto$_aAlguien', DireccionDeuda.debo),
    // Me deben.
    ('(?:$_yaDicho\\s+)?(?:quedo|quedaron|esta|estan)\\s+debiendome$_cuanto$_aMi', DireccionDeuda.meDeben),
    ('(?:$_yaDicho\\s+)?(?:(?:es|son)\\s+)?(?:$_yaDicho\\s+)?(?:(?:el|la|los|las)\\s+que\\s+|quien\\s+)?(?:a\\s+mi\\s+)?me\\s+(?:(?:lo|la|los|las)\\s+)?(?:deben?|adeudan?|(?:esta|estan)\\s+debiendo)$_plata$_cuanto(?:\\s+$_yaDicho)?$_aMi$_cuanto(?:\\s+$_yaDicho)?', DireccionDeuda.meDeben),
    ('(?:$_yaDicho\\s+)?me\\s+tienen?\\s+que\\s+(?:pagar|devolver)$_cuanto$_aMi', DireccionDeuda.meDeben),
    ('(?:$_yaDicho\\s+)?tienen?\\s+que\\s+(?:pagarme|devolverme|pagarmel[oa]s?|devolvermel[oa]s?)$_cuanto$_aMi', DireccionDeuda.meDeben),
    ('(?:(?:fui\\s+)?yo\\s+)?(?:(?:fui\\s+)?(?:yo\\s+)?(?:el|la|quien)\\s+(?:que\\s+)?)?(?:le|les|se\\s+l[oa]s?)\\s+(?:preste|fie|he\\s+prestado|habia\\s+prestado)$_plata$_cuanto(?:\\s+yo)?$_aAlguien$_cuanto', DireccionDeuda.meDeben),
    ('al?\\s+$_yaDicho\\s+(?:yo\\s+)?(?:le|les)\\s+preste$_cuanto(?:\\s+yo)?', DireccionDeuda.meDeben),
    ('(?:yo\\s+)?(?:fui|soy)\\s+(?:yo\\s+)?(?:el|la|quien)\\s*(?:que\\s+)?(?:le|les|se\\s+l[oa]s?)\\s+prest[eo]$_plata$_cuanto$_aAlguien', DireccionDeuda.meDeben),
    ('$_yaDicho\\s+(?:es|son)\\s+(?:el|la|los|las|quien)\\s*(?:que\\s+)?(?:me\\s+)?deben?$_cuanto$_aMi', DireccionDeuda.meDeben),
    ('(?:(?:el|la)\\s+que|quien)\\s+(?:me\\s+)?debe(?:\\s+a\\s+mi)?\\s+es\\s+$_yaDicho', DireccionDeuda.meDeben),
  ])
    (RegExp('^$s'), d),
];
final _entreMedio = RegExp(
  r'^(?:\s*(?:(?:no\s+)?(?:es\s+)?que\s+(?:yo\s+|el\s+|ella\s+)?(?:le|les|me)\s+deban?|(?:fue|es|era)\s+(?:el|ella)(?!\s+(?:que|quien))|la\s+deuda|(?:es\s+)?de\s+(?:el|ella)|mia|suya|bien|como\s+(?:estaba|dije)|y|no|sino|que|porque|pues|pe|ps|ya|eh|osea|o\s+sea|perdon|digo|es|era|fue|si|a\s+mi|yo\s+a\s+(?:el|ella)|ella\s+a\s+mi|el\s+a\s+mi|(?:el|ella|p\d+)\s+a\s+mi|yo\s+al?\s+p\d+|mejor|asi|asi\s+es|en\s+realidad|en\s+verdad|la\s+verdad|al\s+final|nomas|causa|oe|porfa|por\s+favor|gracias|corrige(?:lo)?|cambialo|cambiala|arreglalo|me\s+equivoque|te\s+equivocaste|te\s+confundiste|lo\s+dije\s+mal|lo\s+de|con|la\s+de|lo\s+del?|ah|ay|esta|mal|esta\s+mal|eso|esa|deuda|todo|hazlo|ponlo|pon|al)(?![a-z0-9]))+',
);

/// [personas]: a quiénes nombra lo recién anotado. null = no es eso.
List<LadoDicho>? leerLados(String texto, List<String> personas) {
  var n = ' ${normFecha(texto).replaceAll(RegExp(r'[.,;:!¡¿?«»"]+(?!\d)'), ' ')} ';
  if (RegExp(r'[¿?]').hasMatch(texto) || n.trim().split(RegExp(r'\s+')).length > 22) return null;
  // "y además Pedro me debe 20": otra cosa.
  if (n.contains(' ademas ') && !_alReves.hasMatch(n)) return null;
  if (RegExp(r'\s(?:tambien|aparte|otros?|encima|cuanto|cuanta)\s').hasMatch(n)) return null;
  if (RegExp(r'^ (?:y )?quien(?:es)? me deben?(?!.* (?:es|son) )').hasMatch(n)) return null;
  for (final (i, p) in personas.indexed) {
    final k = RegExp.escape(clavePersona(p));
    if (k.isEmpty) continue;
    n = n.replaceAll(RegExp('\\s(?:(?:mi|mis|la|el|los|las|don|dona)\\s+)?$k(?=\\s)'), ' p$i');
    // "mi hermano mayor" o "Juan Pérez", dicho más corto.
    final uno = clavePersona(p).split(' ').where((w) => w.length > 2 && !const {'don', 'dona', 'del'}.contains(w)).firstOrNull;
    if (uno != null) n = n.replaceAll(RegExp('\\s(?:(?:mi|mis|la|el|los|las|don|dona)\\s+)?${RegExp.escape(uno)}(?=\\s)'), ' p$i');
  }
  n = n.replaceAll(RegExp(r'\s+'), ' ').trim().replaceAllMapped(RegExp(r'(?<= )al (?=p\d)'), (_) => 'a ');
  final reves = _alReves.hasMatch(n);
  n = n.replaceAll(_alReves, ' ').replaceAll(RegExp(r'\s+'), ' ').trim();
  // "No soy yo el que debe, es ella": quien debe es la otra persona.
  n = n.replaceAllMapped(
    RegExp(r'(?<![a-z])no\s+soy\s+yo\s+(?:el\s+que|la\s+que|quien)\s+(?:le\s+)?debe\s+(?:sino\s+|es\s+)+(?:que\s+)?(ella|el|p\d+)(?![a-z0-9])'),
    (m) => 'no ${m[1]} me debe',
  );
  // "Ella no me debe, yo le debo": lo negado sobra si después dice cómo es.
  n = n.replaceAllMapped(
    RegExp(r'(?:(?<![a-z0-9])(?:yo|el|ella|(p\d+))\s+)?(?<![a-z])no\s+(?:me\s+deben?|(?:yo\s+)?les?\s+debo)(?:\s+nada)?(?:\s+(?:a\s+mi|al?\s+(?:el|ella|p\d+)))?(?:\s+(?:ella|el)(?=\s+yo\s))?(?=\s.*(?<![a-z])(?:debo|debe|preste|presto)(?![a-z]))'),
    (m) => m[1] == null ? 'no' : '${m[1]} no',
  );
  final niega = RegExp(
    r'(?<![a-z])no\s+(?:es\s+que\s+)?(?:yo\s+|el\s+|ella\s+|p\d+\s+)?((?:me\s+deb[ea]n?|(?:yo\s+)?(?:le|les)\s+deb[oa])(?:\s+(?:nada|a\s+mi|a\s+(?:el|ella|p\d+)|p\d+|ella|el))*)(?=\s|$)',
  ).allMatches(n).toList();
  final corrige = reves || _corrige.hasMatch(n);
  final out = <LadoDicho>[];
  int? suelto;
  double? antes;
  while (n.isNotEmpty) {
    n = n.trim();
    if (n.isEmpty) break;
    RegExpMatch? m;
    DireccionDeuda? lado;
    for (final (re, d) in _formas) {
      final x = re.firstMatch(n);
      if (x == null || x.end == 0) continue;
      if (x.end < n.length && n[x.end] != ' ') continue;
      if (m == null || x.end > m.end) {
        m = x;
        lado = d;
      }
    }
    if (m != null) {
      final quien = RegExp(r'p(\d+)').firstMatch(m[0]!);
      final monto = [for (var i = 1; i <= m.groupCount; i++) m[i]].nonNulls.firstOrNull;
      out.add(
        LadoDicho(
          cual: quien == null ? suelto : int.parse(quien[1]!),
          lado: lado,
          alReves: reves,
          monto: monto == null ? antes : double.parse(monto),
          solo: !corrige,
        ),
      );
      suelto = null;
      n = n.substring(m.end);
      continue;
    }
    // "ella a mí", "yo a él": con "al revés" o "no" se entiende.
    final corto = out.isNotEmpty
        ? null
        : RegExp(r'^(?:(yo)\s+al?\s+(?:el|ella|p(\d+))|(?:el|ella|p(\d+))\s+a\s+mi)(?![a-z0-9])').firstMatch(n);
    if (corto != null) {
      final q = corto[2] ?? corto[3];
      out.add(LadoDicho(
        cual: q == null ? suelto : int.parse(q),
        lado: corto[1] != null ? DireccionDeuda.debo : DireccionDeuda.meDeben,
        alReves: reves,
        solo: !corrige,
      ));
      suelto = null;
      n = n.substring(corto.end);
      continue;
    }
    // "no, era 150 y ella me debe a mí".
    final era = RegExp(r'^(?:(?:no|ay|ah|perdon)\s+)*(?:eran?|son|fueron)\s+(\d+(?:\.\d{1,2})?)(?:\s+(?:soles|sol|lucas))?\s+y(?=\s)').firstMatch(n);
    if (era != null && out.isEmpty) {
      antes = double.parse(era[1]!);
      n = n.substring(era.end);
      continue;
    }
    // "…y eran 90".
    final son = RegExp(r'^(?:y\s+)?(?:eran?|son|fueron)\s+(\d+(?:\.\d{1,2})?)(?:\s+(?:soles|sol|lucas))?(?![a-z0-9.])').firstMatch(n);
    if (son != null && out.isNotEmpty) {
      final u = out.removeLast();
      out.add(LadoDicho(cual: u.cual, lado: u.lado, alReves: u.alReves, monto: double.parse(son[1]!), solo: u.solo));
      n = n.substring(son.end);
      continue;
    }
    // "lo de Hugo es al revés".
    final e = _entrada.firstMatch(n)?.end ?? 0, k = _entreMedio.firstMatch(n)?.end ?? 0;
    final fin = e > k ? e : k;
    final p = fin > 0 ? null : RegExp(r'^(?:(?:a|con|de)\s+)?p(\d+)(?![a-z0-9])').firstMatch(n);
    if (p != null) {
      suelto = int.parse(p[1]!);
      n = n.substring(p.end);
      continue;
    }
    if (fin == 0) return null;
    n = n.substring(fin);
  }
  if (out.isEmpty) return reves ? [LadoDicho(cual: suelto, alReves: true)] : null;
  // "no es que me deba, yo le debo": lo negado no cuenta si dice cómo es.
  if (niega.isNotEmpty && out.length == niega.length && out.length == 1) {
    final u = out.single;
    return [LadoDicho(cual: u.cual, lado: u.lado, alReves: u.alReves, monto: u.monto, niega: true)];
  }
  // Dicho dos veces: vale lo último de cada quien.
  final ultimos = <int?, LadoDicho>{for (final x in out) x.cual: x};
  if (ultimos.length == 2 && ultimos.containsKey(null)) {
    // "no me debe Hugo, yo le debo": los dos hablan del mismo.
    final quien = ultimos.keys.nonNulls.single, u = out.last;
    return [LadoDicho(cual: quien, lado: u.lado, alReves: reves, monto: u.monto, solo: u.solo)];
  }
  return ultimos.values.toList();
}

DireccionDeuda elOtroLado(DireccionDeuda d) =>
    d == DireccionDeuda.debo ? DireccionDeuda.meDeben : DireccionDeuda.debo;

/// La misma deuda del otro lado (y con otro monto, si lo dijo).
Cosa voltear(Cosa c, OrdenDeuda o, DateTime hoy, {DireccionDeuda? lado, double? monto}) {
  final d = o.corregida(
    direccion: lado ?? elOtroLado(o.direccion!),
    persona: o.persona,
    monto: monto ?? o.monto,
    vence: o.vence(hoy),
    desde: o.dia == null ? null : o.fecha(hoy),
  );
  final t = d.monto == null ? c.texto : d.conPersona(d.persona, hoy);
  return c.copyWith(texto: t, titulo: '${t[0].toUpperCase()}${t.substring(1)}', monto: d.monto, deuda: d);
}

final _empiezaCorreccion = RegExp(
  r'(?<=[\s,.])(?:no|nono|perdon|digo|mentira|miento|ay|ah|uy|espera|esperate|que\s+digo|es|era|esta|pucha|me\s+equivoque|mejor\s+dicho|en\s+realidad|al\s+(?:reves|contrario)|pero|bueno)(?=[\s,])',
);

/// "Rosa me debe 40, no, al revés, yo le debo a ella", todo en una frase.
Cosa? deudaVolteada(String dicho, DateTime ahora) {
  final n = normFecha(dicho);
  if (n.length != dicho.length || !RegExp(r'\b(?:reves|contrario|deb[eo]n?|prest[eo]|fi[eo])\b').hasMatch(n)) return null;
  final hoy = DateTime.utc(ahora.year, ahora.month, ahora.day);
  for (final m in _empiezaCorreccion.allMatches(n)) {
    final cabeza = dicho.substring(0, m.start).replaceAll(RegExp(r'[\s,.]+$'), '');
    if (!RegExp(r'\b(?:deb|prest|fi[aeo])').hasMatch(normFecha(cabeza))) continue;
    final texto = prepararDicho(cabeza, ahora);
    final o = detectarDeuda(texto);
    if (o == null || o.accion != AccionDeuda.prestamo || o.persona.isEmpty || o.monto == null) continue;
    final ls = leerLados(prepararDicho(dicho.substring(m.start), ahora), [o.persona]);
    if (ls == null || ls.length != 1 || ls.single.solo) continue;
    final l = ls.single, lado = l.lado;
    // "Rosa me debe 40, no me debe": no dice cómo es.
    if (l.niega && lado == o.direccion) return null;
    final c = Cosa(tipo: TipoCosa.deuda, texto: texto, titulo: texto, monto: o.monto);
    return voltear(c, o, hoy, lado: lado, monto: l.monto);
  }
  return null;
}
