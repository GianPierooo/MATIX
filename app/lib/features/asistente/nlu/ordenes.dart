import '../../../core/comandos/fechas_es.dart' show normFecha;

enum AccionDicha { completar, cancelar, mover, aplazar }

/// Una orden dicha al revés o de paso ("ya pagué la luz, táchala de la
/// lista", "la clase de inglés cámbiala a las 7"), que los comandos de tareas
/// y agenda no reconocen porque esperan el verbo delante.
class OrdenDicha {
  const OrdenDicha(this.accion, this.que, {this.cuando, this.por});
  final AccionDicha accion;

  /// El nombre de la cosa, sin artículo.
  final String que;

  /// Para mover: "las 7 de la noche", "el viernes".
  final String? cuando;

  /// Para aplazar: cuánto (negativo si se adelanta).
  final Duration? por;
}

const _lo = r'(?:l[oa]s?)';
const _tacha = r'(?:saca|quita|borra|cancela|elimina|anula|tacha)';
const _corre = r'(?<v>adelanta|atrasa|retrasa|posterga|pospon|corre|aplaza)(?:me)?';
const _rato = r'(?<n>\d+|media|una?|dos|tres)\s+(?<u>hora|minuto|min)s?';
const _de = r'(?:\s+(?:de|del|como|en)\s+.*)?';

OrdenDicha? leerOrdenDicha(String frase) {
  final n = normFecha(frase)
      .replaceAll(RegExp(r'[¿?¡!.,;]'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim()
      .replaceFirst(
        RegExp(r'^(?:(?:oye|matix|porfa|porfis|por\s+favor|a\s+ver)\s+)+'),
        '',
      )
      .replaceFirst(RegExp(r'\s+(?:porfa(?:vor)?|por\s+favor|pe|pues)$'), '');
  RegExpMatch? m(String re) => RegExp(re).firstMatch(n);

  // "saca de mi lista regar las plantas, ya lo hizo mi hermana".
  var x = m(
    r'^(?:saca|quita|borra)(?:me)?\s+de\s+(?:mi|la)\s+lista\s+(.+?)(?:\s+(?:que\s+|porque\s+)?ya\s.*)?$',
  );
  if (x != null) return OrdenDicha(AccionDicha.cancelar, _nombre(x[1]!));
  // "ya no va la reunión de mañana".
  x = m(
    r'^ya\s+no\s+(?:va(?:\s+a\s+haber)?|hay|sera|es|habra|voy(?:\s+a\s+ir)?|vamos(?:\s+a\s+ir)?)\s+(?:al?\s+|a\s+)?(.+)$',
  );
  if (x != null && !RegExp('$_tacha$_lo').hasMatch(n)) {
    return OrdenDicha(AccionDicha.cancelar, _nombre(x[1]!));
  }
  // "ya quedó lo del plomero", "ya está listo el informe".
  x = m(r'^ya\s+(?:quedo|salio|esta)\s+(?:list[oa]\s+|hech[oa]\s+)?(.+)$');
  if (x != null) return OrdenDicha(AccionDicha.completar, _nombre(x[1]!));
  // "deja lo de ordenar el ropero para el próximo sábado".
  x = m('^deja(?:me)?\\s+(.+?)\\s+para\\s+(.+)\$');
  if (x != null) {
    return OrdenDicha(AccionDicha.mover, _nombre(x[1]!), cuando: x[2]!);
  }
  // "el taller ahora es a las 6, cámbiale la hora"; "el vuelo lo
  // reprogramaron para el 5 de enero, muévelo".
  x = m(
    '^(.+?)\\s+(?:ahora\\s+(?:es|sera|va)|$_lo\\s+(?:reprogramaron|cambiaron|movieron|pasaron|postergaron|adelantaron|corrieron|aplazaron))\\s+(?:para\\s+|a(?=\\s+las?\\s)\\s+|al\\s+(?=\\d|lunes|martes|miercoles|jueves|viernes|sabado|domingo))?(.+?)(?:\\s+(?:cambia|mueve|actualiza|corrige|pasa|anota)(?:$_lo|les?)(?:\\s+la\\s+(?:hora|fecha))?)?\$',
  );
  if (x != null) {
    return OrdenDicha(AccionDicha.mover, _nombre(x[1]!), cuando: x[2]!);
  }

  x = m(
    '^(?:da|dale|marca|pon|dalo|marcalo)\\s+(?:por|como)\\s+hech[oa]\\s+(.+)\$',
  );
  if (x != null) return OrdenDicha(AccionDicha.completar, _nombre(x[1]!));
  x = m(
    '^(.+?)\\s+(?:tacha|marca|completa|da|dale)$_lo?(?:\\s+por\\s+hech[oa])?$_de\$',
  );
  if (x != null)
    return OrdenDicha(AccionDicha.completar, _nombre(_sinHecho(x[1]!)));
  x = m('^(.+?)\\s+(?:saca|quita|borra|cancela|elimina|anula)$_lo$_de\$');
  if (x != null) {
    final yaNo = RegExp(
      r'^ya\s+no\s+(?:voy(?:\s+a\s+ir)?\s+(?:al?|a\s+la)|hay|va|tengo|quiero|necesito)\s+',
    ).firstMatch(x[1]!);
    if (yaNo != null)
      return OrdenDicha(
        AccionDicha.cancelar,
        _nombre(x[1]!.substring(yaNo.end)),
      );
    final hecho = _sinHecho(x[1]!);
    return OrdenDicha(
      hecho == x[1] ? AccionDicha.cancelar : AccionDicha.completar,
      _nombre(hecho),
    );
  }
  x = m(
    '^(.+?)\\s+(?:cambia|mueve|pasa|pon|reprograma|corre|actualiza)$_lo\\s+(?:para\\s+|a(?=l?\\s))?(.+)\$',
  );
  if (x != null)
    return OrdenDicha(
      AccionDicha.mover,
      _nombre(x[1]!),
      cuando: _cuando(x[2]!),
    );
  x = m(
    '^(.+?)\\s+(?:se\\s+)?(?:corrio|paso|movio|cambio|postergo|adelanto|reprogramo|aplazo)\\s+(?:para\\s+|a(?=l?\\s))?(.+?)(?:\\s+(?:actualiza|cambia|anota|corrige)$_lo)?\$',
  );
  if (x != null && n.contains(' se '))
    return OrdenDicha(
      AccionDicha.mover,
      _nombre(x[1]!),
      cuando: _cuando(x[2]!),
    );
  x = m(
    r'^(?:posterga|pospon|atrasa|aplaza|corre|retrasa)(?:me)?\s+(.+?)\s+(?:(?:por|en)\s+)?(\d+|un|una|dos|tres)\s+(dia|semana)s?(?:\s+mas)?$',
  );
  if (x != null) {
    final k =
        int.tryParse(x[2]!) ??
        const {'un': 1, 'una': 1, 'dos': 2, 'tres': 3}[x[2]]!;
    return OrdenDicha(
      AccionDicha.aplazar,
      _nombre(x[1]!),
      por: Duration(days: x[3] == 'dia' ? k : 7 * k),
    );
  }
  // "adelanta una hora la clase de baile", "atrasa la cita media hora".
  x =
      m('^$_corre\\s+$_rato\\s+(?<q>.+)\$') ??
      m('^$_corre\\s+(?<q>.+?)\\s+(?:por\\s+|en\\s+)?$_rato(?:\\s+mas)?\$');
  if (x != null) {
    final c = x.namedGroup('n')!;
    final k = c == 'media'
        ? .5
        : int.tryParse(c) ?? const {'un': 1, 'una': 1, 'dos': 2, 'tres': 3}[c]!;
    final min = (k * (x.namedGroup('u') == 'hora' ? 60 : 1)).round();
    return OrdenDicha(
      AccionDicha.aplazar,
      _nombre(x.namedGroup('q')!),
      por: Duration(
        minutes: x.namedGroup('v')!.startsWith('adelanta') ? -min : min,
      ),
    );
  }
  x = m(
    r'^(?:suspende|anula|cancela|borra|quita|elimina|saca)(?:r|me|rme)?\s+(.+)$',
  );
  if (x != null) return OrdenDicha(AccionDicha.cancelar, _nombre(x[1]!));
  // "ya llamé a la aseguradora".
  if (n.startsWith('ya ')) {
    final hecho = _sinHecho(n);
    if (hecho != n) return OrdenDicha(AccionDicha.completar, _nombre(hecho));
  }
  return null;
}

String _cuando(String s) => s.trim().replaceFirst(RegExp(r'^l\s+'), 'el ');

/// "ya pagué la luz" → "la luz": el verbo dicho en pasado no está en el
/// título ("Pagar la luz").
String _sinHecho(String s) => s.replaceFirst(
  RegExp(
    r'^(?:ya\s+)?(?:lo\s+de\s+)?(?:[a-z]+(?:gue|que|ce|ne|re|me|te|de|be|le|je|pe|ve|se)|recogi|sali|pedi|escribi|fui|hice|di|vi|cumpli|imprimi)\s+(?=(?:al?|el|la|los|las|mi|mis|con|un|una)\s)(?:al?\s+)?',
  ),
  '',
);

String _nombre(String s) => s
    .trim()
    .replaceFirst(RegExp(r'^(?:lo\s+del?\s+)'), '')
    .replaceFirst(
      RegExp(r'^(?:el\s+|mi\s+)?(?:recordatorio|pendiente)\s+del?\s+'),
      '',
    )
    .replaceFirst(RegExp(r'^(?:el|la|los|las|mi|mis)\s+'), '')
    .replaceFirst(
      RegExp(
        r'\s+(?:de\s+)?(?:hoy|manana|(?:del?\s+(?:este\s+)?)(?:lunes|martes|miercoles|jueves|viernes|sabado|domingo))$',
      ),
      '',
    )
    .trim();
