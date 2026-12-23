import '../../../core/comandos/fechas_es.dart' show normFecha;

/// Maneras coloquiales de preguntar, llevadas a la que ya sabe contestar cada
/// área. Solo se usa cuando la pregunta no se entendió tal cual: así no cambia
/// nada de lo que ya funciona.
String? otraFormaDePreguntar(String frase) {
  var n = normFecha(frase)
      .replaceAll(RegExp(r'[¿?¡!.,;]'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  final antes = n;
  n = n
      .replaceFirst(_relleno, '')
      .replaceFirst(
        RegExp(r'\s+(?:porfa(?:vor)?|por\s+favor|pe|pues|causa|bro)$'),
        '',
      );
  for (final (re, f) in _formas) {
    final m = re.firstMatch(n);
    if (m != null) return f(m).trim();
  }
  return n != antes && n.isNotEmpty ? n : null;
}

final _relleno = RegExp(
  r'^(?:(?:oye|oe|a\s+ver|ya|y|matix|porfa|dime|dimelo|me\s+(?:dices|puedes\s+decir)|puedes\s+decirme|quiero\s+saber|quisiera\s+saber|necesito\s+saber|sabes|cuentame|recuerdame|avisame)\s+)+(?:si\s+)?(?=(?:que|q|cual|cuales|cuanto|cuanta|cuantos|cuantas|cuando|como|donde|quien|a\s+que|en\s+que|tengo|hay|estoy)\b)',
);

const _periodo =
    r'(?:hoy|ayer|esta\s+semana|la\s+semana|del?\s+la\s+semana|este\s+mes|el\s+mes|del\s+mes|este\s+ano|la\s+semana\s+pasada|el\s+mes\s+pasado)';

String _per(String? p) {
  final x = (p ?? '').trim();
  if (x.contains('semana'))
    return x.contains('pasada') ? 'la semana pasada' : 'esta semana';
  if (x.contains('mes'))
    return x.contains('pasado') ? 'el mes pasado' : 'este mes';
  return x.isEmpty ? 'este mes' : x;
}

final List<(RegExp, String Function(RegExpMatch))> _formas = [
  (
    RegExp(
      r'^(?:a|en)\s+que\s+(?:dia|fecha)\s+(?:estamos|vivimos)(?:\s+hoy)?$|^que\s+fecha\s+(?:es|tenemos)(?:\s+hoy)?$',
    ),
    (_) => 'qué día es hoy',
  ),
  (
    RegExp(
      r'^(?:cual|cuanto|cuantos?|que)\s+(?:es|seria|son|sale)\s+(?:el\s+)?(\d.*)$',
    ),
    (m) => 'cuánto es ${m[1]}',
  ),
  // Agenda y pendientes.
  (
    RegExp(
      r'^a\s+que\s+hora\s+(?:es|tengo|era)\s+(?:lo|eso|algo)\s+(?:de(?:l)?\s+)?(.+)$',
    ),
    (m) => 'qué tengo ${m[1]}',
  ),
  (
    RegExp(
      r'^(?:a\s+que\s+hora|cuando|que\s+dia)\s+(?:es|era|toca|tengo)\s+(?:la\s+|el\s+|mi\s+)?(.+?)\s+(?:de\s+)?(?:hoy|manana|pasado\s+manana|(?:el|del|de\s+este|este)\s+[a-z]+)$',
    ),
    (m) => 'cuándo es ${m[1]}',
  ),
  (
    RegExp(
      r'^que\s+cumpleanos\s+(?:hay|vienen|tengo|toca).*$|^(?:quien|quienes)\s+cumplen?(?:\s+anos)?.*$',
    ),
    (_) => 'cuándo es cumpleaños',
  ),
  (
    RegExp(
      r'^que\s+(?:me\s+falta|falta|me\s+queda|queda)(?:\s+por)?\s+(?:hacer|entregar|terminar|completar|presentar)\b.*?(\s+(?:para\s+)?(?:hoy|manana|esta\s+semana))?$',
    ),
    (m) =>
        'qué tareas tengo${m[1] == null ? '' : ' ${m[1]!.trim().replaceFirst('para ', '')}'}',
  ),
  (
    RegExp(
      r'^que\s+(?:hay|tengo|esta|quedo)\s+(?:de\s+)?pendientes?\s*(?:para\s+)?(.*)$',
    ),
    (m) => 'qué tareas tengo ${m[1]}',
  ),
  (
    RegExp(
      r'^(?:se\s+me\s+cruza|tengo|hay)\s+(?:alguna\s+cosa|algun\s+plan|algun\s+evento|algo)\s*(?:para\s+)?(.*)$',
    ),
    (m) => 'tengo algo ${m[1]}',
  ),
  (
    RegExp(r'^que\s+planes?\s+(?:hay|tengo|tenemos)\s*(?:para\s+)?(.*)$'),
    (m) => 'qué tengo ${m[1]}',
  ),
  // Plata.
  (
    RegExp(
      r'^(?:que|en\s+que)\s+(?:gaste|he\s+gastado|se\s+me\s+fue\s+la\s+plata)(?:\s+(' +
          _periodo +
          r'))?$',
    ),
    (m) => 'cuánto gasté ${m[1] ?? 'hoy'}',
  ),
  (
    RegExp(
      r'^cuanto\s+(?:se\s+me\s+(?:ha\s+ido|fue|va)|(?:he|llevo)\s+gastado|llevo\s+gastando|estoy\s+gastando|me\s+he\s+gastado)(?:\s+en\s+(.+?))?(?:\s+(' +
          _periodo +
          r'))?$',
    ),
    (m) => 'cuánto gasté ${m[1] == null ? '' : 'en ${m[1]} '}${_per(m[2])}',
  ),
  (
    RegExp(
      r'^como\s+(?:va|esta|anda|voy\s+con|estoy\s+de|ando\s+de)\s+(?:mi\s+|la\s+)?(?:plata|dinero|bolsillo|billetera)(?:\s+(' +
          _periodo +
          r'))?$',
    ),
    (m) => 'cuánto gasté ${_per(m[1])}',
  ),
  (
    RegExp(
      r'^(?:cuanto|cuanta\s+plata)\s+(?:(?:plata|dinero)\s+)?(?:me\s+)?queda(?:\s+de\s+(?:plata|dinero))?\s+(?:para|hasta)\s+.*$|^para\s+cuanto\s+me\s+alcanza.*$|^cuanto\s+me\s+queda\s+de\s+(?:plata|dinero)$',
    ),
    (_) => 'cuánto puedo gastar hoy',
  ),
  (
    RegExp(
      r'^(?:cuanto|cuanta\s+plata)\s+(?:(?:plata|dinero)\s+)?(?:me\s+queda|tengo|hay)(?:\s+de\s+(?:plata|dinero))?(?:\s+en\s+(?:la\s+cuenta|mis\s+cuentas|total|el\s+banco|todas?.*))?$',
    ),
    (_) => 'cuánto tengo',
  ),
  (
    RegExp(
      r'^cuanto\s+(?:debo|tengo\s+que\s+pagar|me\s+falta\s+pagar)\s+(?:de|en|a)\s+(?:la|las|mi|mis)\s+tarjetas?.*$|^que\s+(?:tengo\s+que|me\s+falta)\s+pagar.*$',
    ),
    (_) => 'qué me toca pagar',
  ),
  (
    RegExp(
      r'^cuanto\s+debo(?:\s+en\s+total)?$|^a\s+quien(?:es)?\s+(?:le\s+)?debo$',
    ),
    (_) => 'a quién le debo',
  ),
  // Cuerpo.
  (
    RegExp(
      r'^cuant[ao]s?\s+(?:vasos?\s+(?:de\s+agua\s+)?|agua\s+|calorias\s+|kcal\s+)(?:llevo|he\s+tomado|tome|voy|comi|he\s+comido)(?:\s+hoy)?$',
    ),
    (_) => 'cuánto llevo hoy',
  ),
  (
    RegExp(
      r'^cuando\s+(?:fue\s+)?(?:la\s+)?ultima\s+vez\s+que\s+(?:entrene|fui\s+al\s+(?:gym|gimnasio)|hice\s+ejercicio)$|^hace\s+cuanto\s+(?:no\s+)?(?:entreno|entrene|voy\s+al\s+gym)$',
    ),
    (_) => 'cuándo fue mi último entreno',
  ),
  (
    RegExp(
      r'^(?:he\s+dormido|estoy\s+durmiendo|dormi)\s+(?:bien|mal|suficiente)(?:\s+(?:esta\s+semana|ultimamente))?$|^cuant[ao]s?\s+(?:horas\s+)?(?:he\s+dormido|dormi|duermo).*$',
    ),
    (_) => 'cuánto dormí esta semana',
  ),
];
