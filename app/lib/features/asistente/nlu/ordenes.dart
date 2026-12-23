import '../../../core/comandos/fechas_es.dart' show normFecha;

enum AccionDicha { completar, cancelar, mover, aplazar }

/// Una orden dicha al revés o de paso ("ya pagué la luz, táchala de la
/// lista", "la clase de inglés cámbiala a las 7"), que los comandos de tareas
/// y agenda no reconocen porque esperan el verbo delante.
class OrdenDicha {
  const OrdenDicha(this.accion, this.que, {this.cuando, this.dias});
  final AccionDicha accion;

  /// El nombre de la cosa, sin artículo.
  final String que;

  /// Para mover: "las 7 de la noche", "el viernes".
  final String? cuando;

  /// Para aplazar: cuántos días.
  final int? dias;
}

const _lo = r'(?:l[oa]s?)';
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

  var x = m(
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
      dias: x[3] == 'dia' ? k : 7 * k,
    );
  }
  x = m(
    r'^(?:suspende|anula|cancela|borra|quita|elimina|saca)(?:r|me|rme)?\s+(.+)$',
  );
  if (x != null) return OrdenDicha(AccionDicha.cancelar, _nombre(x[1]!));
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
    .replaceFirst(RegExp(r'^(?:el|la|los|las|mi|mis)\s+'), '')
    .replaceFirst(
      RegExp(
        r'\s+(?:de\s+)?(?:hoy|manana|(?:del?\s+(?:este\s+)?)(?:lunes|martes|miercoles|jueves|viernes|sabado|domingo))$',
      ),
      '',
    )
    .trim();
