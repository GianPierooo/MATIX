/// Cómo se dice la plata al hablar, y la red de seguridad antes de guardarla.
///
/// [aclararPlata] completa lo que se sobreentiende ("le presté 20 a Ana y 30 a
/// Luis") para que cada cosa se lea sola. [porRevisar] busca señales de que
/// algo no cuadra: un monto o un día que nadie usó, un tiempo verbal al revés.
/// Si hay una, se muestra lo entendido antes de guardar.
///
/// Puro.
library;

import '../../../core/comandos/fechas_es.dart' show normFecha;
import '../../../core/comandos/plazo_dicho.dart';
import '../../finanzas/domain/deudas.dart' show AccionDeuda, detectarDeuda;
import 'cosa.dart';
import 'dicho.dart' show prepararDicho;
import 'tiempo.dart' show tiemposDe;

const _num =
    r'(?:s/\.?\s*)?\d+(?:[.,]\d+)*(?![\d:]|\s*(?:am|pm|a\s+m|p\s+m)\b)(?:\s*(?:soles|sol|lucas|dolares|usd))?';
const _y = r'(?:\s*,\s*(?:y\s+)?|\s+y\s+)(?:(?:tambien|otros?|ademas)\s+)*';

/// Lo que se paga y no se compra: con su precio y su día es un pago.
const _recibo =
    r'(?:alquiler|renta|internet|luz|agua|gas|cable|telefono|celular|matricula|pension|colegio|universidad|instituto|academia|seguro|soat|cuota|tarjeta|mantenimiento|arbitrios|predial|netflix|spotify|hbo|max|disney|youtube|icloud|gimnasio|gym|mensualidad|membresia|recibo|prestamo|hipoteca|credito|impuestos?|sunat|hosting|dominio|suscripcion|plan|nido|guarderia|multa|papeleta|letra|cochera|recibos)';

const _acabo = {
  'pagar': 'pagué', 'gastar': 'gasté', 'yapear': 'yapeé', 'plinear': 'plineé', //
  'comprar': 'compré', 'cancelar': 'pagué', 'abonar': 'aboné',
  'cobrar': 'cobré', 'recibir': 'recibí', 'vender': 'vendí',
  'prestar': 'presté', 'devolver': 'devolví', 'transferir': 'transferí',
};

/// Un texto con su versión sin tildes, siempre del mismo largo.
class _T {
  _T(this.t) : n = normFecha(t);
  String t;
  String n;
  bool get ok => t.length == n.length;
  bool hay(String re) => RegExp(re).hasMatch(n);
  void pon(int ini, int fin, String por) {
    t = t.replaceRange(ini, fin, por);
    n = normFecha(t);
  }

  /// Reemplaza la primera vez; [por] recibe el match y saca trozos de [t].
  bool cambia(String re, String Function(RegExpMatch m, String Function(int) g) por) {
    final m = RegExp(re).firstMatch(n);
    if (m == null) return false;
    String g(int i) {
      final x = m[i];
      if (x == null) return '';
      final k = n.indexOf(x, m.start);
      return t.substring(k, k + x.length);
    }

    pon(m.start, m.end, por(m, g));
    return ok;
  }
}

String aclararPlata(String dicho) {
  final f = _T(dicho);
  // "a Fiorella le debo plata de la parrillada": falta cuánto.
  if (f.ok && !f.hay(r'\d|\?|^(?:quien|cuanto|a\s+quien)')) {
    f.cambia(r'^a\s+((?:(?:el|la|mi|don|dona)\s+)?[a-z]+(?:\s+[a-z]+)?)\s+le\s+debo\s+(?:plata|dinero|algo)\b.*$', (m, g) => 'le debo a ${g(1)}');
    f.cambia(r'^le\s+debo\s+(?:plata|dinero|algo)\s+a\s+((?:(?:el|la|mi|don|dona)\s+)?[a-z]+)\b.*$', (m, g) => 'le debo a ${g(1)}');
    f.cambia(r'^((?:(?:el|la|mi|don|dona)\s+)?[a-z]+)\s+me\s+debe\s+(?:plata|dinero)\b.*$', (m, g) => '${g(1)} me debe');
    _esMiMeta(f);
    return f.ok ? f.t : dicho;
  }
  if (!f.ok || !f.hay(r'\d')) return dicho;
  _verbos(f);
  if (f.ok) _deudas(f);
  if (f.ok) _metas(f);
  if (f.ok) _sobreentendido(f);
  if (f.ok) _recibos(f);
  return f.ok ? f.t.replaceAll(RegExp(r'\s+'), ' ').trim() : dicho;
}

void _verbos(_T f) {
  // "almorcé menú de 12 soles": comió y gastó.
  f.cambia(r'^((?:hoy\s+|ayer\s+)?(?:almorce|desayune|cene|comi)\s+[^\d]+?)\s+(?:de|a|por)\s+(\d+(?:[.,]\d{1,2})?)\s+soles$', (m, g) => '${g(1)} y gasté ${g(2)} soles en comida');
  // Mandarle plata a alguien es pagarle; a una cuenta propia, no.
  const quien = r'(?:al|a\s+(?:la|mi|mis|don|dona)\s+(?!cuenta|ahorro|tarjeta|billetera)[a-z]+|a\s+(?:mi\s+)?[a-z]+$)';
  f.cambia('^((?:$plazoRe\\s+)?)(?:le\\s+)?(?:deposito|transfiero|giro)\\s+(?=$_num\\s+$quien)', (m, g) => '${g(1)}le pago ');
  f.cambia('\\b(?:depositar|transferir|girar)le(?=\\s+(?:(?:a|al)\\s+[^\\d]+\\s)?$_num(?:\\s|\$))', (m, g) => 'pagarle');
  // Darle plata a quien trabaja para él es pagarle.
  f.cambia('\\bdarle(?=\\s+$_num\\s+(?:al|a\\s+la)\\s+(?:pintor|gasfitero|electricista|carpintero|albanil|maestro|mecanico|tecnico|jardinero|caser[oa]|profesora?|profe|contador|abogad[oa]|nana|ninera|enfermera|costurera|chofer|cerrajero)\\b)', (m, g) => 'pagarle');
  f.cambia(r'\bquede\s+en\s+(?=pagar)', (m, g) => 'tengo que ');
  // "el dentista me cobra 180 el miércoles": hay que pagarle.
  if (f.hay('$plazoRe') || f.hay(r'\bmanana\b')) {
    f.cambia('^(?:(el|la|mi)\\s+)?(?!no\\b|si\\b|que\\b|cuanto\\b)([a-z]+)\\s+me\\s+cobran?\\s+($_num)(?!\\s*%)', (m, g) => 'tengo que pagar ${g(3)} ${m[1] == 'el' ? 'al' : m[1] == null ? 'a' : 'a ${m[1]}'} ${g(2)}');
  }
  // "150 dólares no no soles": lo último es la moneda.
  f.cambia('($_num)\\s+dolares\\s+(?:no\\s+)+(?:eran?\\s+|son\\s+)?soles\\b', (m, g) => '${g(1)} soles');
  f.cambia('($_num)\\s+soles\\s+(?:no\\s+)+(?:eran?\\s+|son\\s+)?dolares\\b', (m, g) => '${g(1)} dólares');
  // "pagar el uniforme que son 110", "pagar la pensión, que son 350".
  f.cambia('\\b(pag(?:ar|o))\\s+((?:el|la|los|las|mi)\\s+[^\\d]+?)\\s*,?\\s+que\\s+(?:son|es|esta|cuesta)\\s+(?:en\\s+)?($_num)(?=\\s*(?:soles)?\\s*\$)', (m, g) => '${g(1)} ${g(3)} soles de ${g(2)}');
  // Juntar plata, dicho de otras formas.
  f.cambia(r'\b(?:tengo|hay)\s+que\s+(?:ir\s+)?(?:ahorrar|juntar|guardar)(?:\s+unos)?(?=\s+\d)', (m, g) => 'quiero ahorrar');
  f.cambia(r'\bvoy\s+a\s+ver\s+si\s+(?:junto|ahorro)(?=\s+\d)', (m, g) => 'quiero ahorrar');
  f.cambia(r'\bme\s+van?\s+a\s+(?:cobrar|descontar|debitar|cargar)(?=\s)', (m, g) => 'me cobran');
  f.cambia('\\b(les?)\\s+regale(?=\\s+$_num)', (m, g) => '${g(1)} di');
  f.cambia(
    '\\bacabo\\s+de\\s+(${_acabo.keys.join('|')})(l[aeo]s?)?(?=\\s)',
    (m, g) => '${m[2] == null ? '' : m[2]!.endsWith('s') ? 'les ' : 'le '}${_acabo[m[1]]}',
  );
  // "ya cancelé la cuota 350": pagar. "Cancelé la reunión" no lleva monto.
  if (f.hay('(?:^|\\s)$_num') && !f.hay(r'\bcancele\s+(?:(?:el|la|los|las|mi)\s+)?(?:reunion|cita|clase|evento|viaje|pedido|reserva|vuelo)')) {
    f.cambia(r'^((?:(?:hoy|ayer|anoche|anteayer|ya|y)\s+)*)(?:ya\s+)?cancele(?=\s)', (m, g) => '${g(1)}pagué');
  }
}

final _hayDeuda =
    r'\b(?:debo|deben?|adeudo|adeudan?|preste|presto|prestaron|fie|fio|fiaron|debiendo|deuda)\b';

void _deudas(_T f) {
  // "quedé debiéndole 12 al bodeguero".
  f.cambia(r'\b(quede|estoy)\s+debiendole(?=\s)', (m, g) => 'le debo');
  // "Juanca todavía no me paga los 40 que le presté".
  f.cambia(
    '^((?:(?:el|la|mi|don|dona)\\s+)?[a-z]+(?:\\s+(?!todavia|aun|no\\b)[a-z]+){0,2})\\s+(?:(?:todavia|aun|sigue\\s+sin)\\s+)?(?:no\\s+)?me\\s+(?:paga|devuelve|ha\\s+pagado|ha\\s+devuelto)\\s+(?:los\\s+|esos\\s+)?($_num)\\s+que\\s+(?:le\\s+preste|me\\s+debe)\\s*\$',
    (m, g) => '${g(1)} me debe ${g(2)}',
  );
  const quien = r'((?:(?:el|la|mi|don|dona)\s+)?(?!ya\b|todavia\b|aun\b|no\b|que\b|y\b)[a-z]+(?:\s+(?!ya\b|todavia\b|aun\b|no\b|que\b|y\b|me\b)[a-z]+)?)';
  // "le saqué fiado 38 a la señora Julia".
  f.cambia('\\b(?:le\\s+)?(?:saque|pedi|compre|lleve)\\s+(?:al\\s+)?fiado\\s+(?=$_num)', (m, g) => 'le debo ');
  f.cambia(r'\bando\s+debiendole(?=\s)', (m, g) => 'le debo');
  f.cambia(r'\by\s+a\s+mi\s+(?=(?:(?:el|la)\s+)?[a-z]+\s+me\s+debe)', (m, g) => 'y ');
  // "Fiorella puso por mí la entrada, son 160".
  f.cambia('^$quien\\s+(?:puso|pago)\\s+por\\s+mi\\s+([^\\d]+?)\\s*,?\\s+(?:(?:son|fueron|eran)\\s+)?($_num)', (m, g) => 'le debo ${g(3)} a ${g(1)}');
  // "el tío me sacó 100 prestados".
  f.cambia('^$quien\\s+me\\s+saco\\s+($_num)\\s+(?:prestad|fiad)[oa]s?', (m, g) => '${g(1)} me debe ${g(2)}');
  // "Maribel me tiene que dar 14", "Wilmer me sacó de un apuro con 200".
  f.cambia('$quien\\s+me\\s+tiene\\s+que\\s+(?:dar|pagar|devolver)(?=\\s+$_num)', (m, g) => '${g(1)} me debe');
  f.cambia('^$quien\\s+me\\s+(?:saco\\s+de\\s+un\\s+apuro|salvo|apoyo|ayudo)\\s+con\\s+(?=$_num)', (m, g) => '${g(1)} me prestó ');
  // "a mi causa Jhonatan le solté 100", "el de la bodega me fio arroz, son 22".
  f.cambia('\\ble\\s+(?:solte|avance|adelante)(?=\\s+$_num)', (m, g) => 'le presté');
  f.cambia('^((?:(?:el|la)\\s+)?(?:senora?\\s+)?(?:de\\s+la\\s+)?[a-z]+)\\s+me\\s+fio\\s+[^\\d]+?\\s*(?:son|fueron|eran)\\s+($_num)', (m, g) => 'le debo ${g(2)} a ${g(1)}');
  // "le pedí 50 prestados a Nico", "me presté 50 de Ana".
  f.cambia('\\ble\\s+pedi\\s+(?:prestad[oa]s?\\s+)?($_num)(?:\\s+prestad[oa]s?)?(?=\\s+a(?:l)?\\s)', (m, g) => m[0]!.contains('prestad') ? 'le debo ${g(1)}' : f.t.substring(m.start, m.end));
  f.cambia('\\bme\\s+preste\\s+($_num)\\s+(?:de|del|con)\\s+(?=[a-z])', (m, g) => 'le debo ${g(1)} a ');
  // "Jorge se llevó 100 prestados".
  f.cambia('^$quien\\s+se\\s+llevo\\s+($_num)\\s+(?:prestad|fiad)[oa]s?', (m, g) => '${g(1)} me debe ${g(2)}');
  f.cambia('\\bme\\s+hizo\\s+el\\s+favor\\s+de\\s+prestarme(?=\\s)', (m, g) => 'me prestó');
  // "le adelanté 200 a mi hermano, me los devuelve en enero".
  if (f.hay(r'\bme\s+l[oa]s?\s+(?:devuelve|paga|va\s+a\s+(?:devolver|pagar))\b')) {
    f.cambia('\\ble\\s+(?:adelante|di|deje|pase|yapee)(?=\\s+$_num)', (m, g) => 'le presté');
  }
  // "Omar me pidió prestado 250 y se los di".
  f.cambia(
    '^(?:este\\s+|esta\\s+)?$quien\\s+me\\s+pidio\\s+(?:prestad[oa]s?\\s+)?($_num)(?:\\s+prestad[oa]s?)?(?:\\s+y\\s+(?:se\\s+l[oa]s?|le)\\s+(?:di|preste|yapee|pase))?(?=\\s*\$|\\s+(?:para|hasta|ayer|anoche|hoy|dice|y\\s+(?:dice|dijo|me|quedo))\\b)',
    (m, g) => m[0]!.contains('prestad') || m[0]!.contains('preste') ? 'le presté ${g(2)} a ${g(1)}' : f.t.substring(m.start, m.end),
  );
  // "Gustavo todavía no me devuelve los 45 del taxi".
  f.cambia(
    '^$quien\\s+(?:(?:todavia|aun)\\s+)?no\\s+me\\s+(?:paga|devuelve|ha\\s+pagado|ha\\s+devuelto|cancela)\\s+(?:todavia\\s+|aun\\s+)?(?:los\\s+|las\\s+|mis\\s+)?($_num)(?=\\s*\$|\\s+del?\\s)',
    (m, g) => '${g(1)} me debe ${g(2)}',
  );
  // "Kiara me tiene que pagar 130": me debe. Un jefe o un cliente, no.
  if (!f.hay(r'\b(?:jef[ea]|clientes?|empresa|trabajo|chamba|sueldo|oficina)\b')) {
    f.cambia(
      '^(?:(?:yo\\s+)?(?:puse|pague|compre|invite)\\s+[^\\d]*?\\s+y\\s+)?$quien\\s+me\\s+(?:tiene|tienen)\\s+que\\s+(?:pagar|devolver|dar)\\s+(?=$_num)',
      (m, g) => '${g(1)} me debe ',
    );
  }
  // "estamos a mano menos 25 que me debe Dayana".
  f.cambia(
    '^.*\\ba\\s+mano\\b[^\\d]*?($_num)\\s+que\\s+me\\s+deben?\\s+([a-z]+(?:\\s+[a-z]+)?)\\s*\$',
    (m, g) => '${g(2)} me debe ${g(1)}',
  );
  // "deuda con Martín, 1800, hasta junio".
  f.cambia(
    '^(?:(?:anota|apunta|registra|agrega)(?:me)?\\s*(?:ahi\\s*)?,?\\s*)?(?:tengo\\s+)?(?:una\\s+)?deuda\\s+con\\s+((?:(?:el|la|mi|don|dona)\\s+)?[a-z]+(?:\\s+(?!de\\b)[a-z]+)?)\\s*,?\\s+(?:de\\s+|son\\s+)?($_num)\\s*,?',
    (m, g) => 'le debo ${g(2)} a ${g(1)}',
  );
  // "le devolví 20 a Ana de los 60 que le debía": lo que cuenta es el 20.
  f.cambia('((?:devolvi|devolvio|pague|pago|abone|abono|yapee|yapeo)\\b.*?$_num.*?)\\s+de\\s+(?:los|las|esos)\\s+$_num\\s+que\\s+(?:le|me)\\s+debia\\s*\$', (m, g) => '${g(1)} de lo que ${m[0]!.contains('me debia') ? 'me' : 'le'} debía');
  // "puse yo la pizza 72 y Ana me debe la mitad".
  final mitad = RegExp('^(?:yo\\s+)?(?:puse|pague|compre|gaste)\\s+(?:yo\\s+)?(?:(?:en|el|la|los|las|un|una)\\s+)*([^\\d]+?)\\s*,?\\s+(?:(?:de|a|por|en)\\s+)?($_num)\\s*,?\\s+y\\s+((?:(?:el|la|mi)\\s+)?[a-z]+)\\s+me\\s+debe\\s+la\\s+mitad\\s*\$').firstMatch(f.n);
  if (mitad != null) {
    final total = double.tryParse(RegExp(r'\d+(?:\.\d+)?').firstMatch(mitad[2]!)![0]!);
    if (total != null) {
      final parte = (total / 2).toStringAsFixed(2).replaceFirst(RegExp(r'\.00$'), '');
      f.pon(mitad.start, mitad.end, 'pagué ${mitad[2]} en ${mitad[1]} y ${mitad[3]} me debe $parte de ${mitad[1]}');
    }
  }
  if (!f.hay(_hayDeuda)) return;
  // "me debe la mitad de la cena, 62.50, dice que me paga el viernes".
  f.cambia(
    '\\b(me\\s+debe|le\\s+debo\\s+a\\s+[a-z]+)\\s+((?:la|el|los|las|su|lo)\\s+[^\\d,]+?)\\s*,?\\s+(?:son\\s+)?($_num)(?=\\s*,|\\s*\$|\\s+(?:dice|para|hasta)\\b)',
    (m, g) => '${g(1)} ${g(3)} de ${g(2)}',
  );
  f.cambia(
    '\\s*,?\\s+(?:y\\s+|pero\\s+)?(?:(?:dice|dijo|quedo|prometio)\\s+(?:que\\s+|en\\s+)?)?(?:me|se)\\s+l[oa]s?\\s+(?:da|paga|devuelve|yapea|pago|devuelvo|doy)\\s+(?:(?:para|hasta|en)\\s+)?(?=$plazoRe)',
    (m, g) => ' para ',
  );
  // "le debo 750 a mi cuñado, quiero pagarle antes del 10".
  f.cambia(
    '\\s*,?\\s+(?:y\\s+)?(?:se\\s+)?(?:quiero|tengo\\s+que|voy\\s+a|debo|hay\\s+que|quede\\s+en|prometi)\\s+(?:pagar|devolver|dar|cancelar)(?:l[eoa]s?|sel[oa]s?)?\\s+((?:(?:para|hasta|en|a|antes\\s+del?)\\s+)?(?:$plazoRe))(?=\\s*\$)',
    (m, g) => RegExp(r'^(?:para|hasta|antes)').hasMatch(normFecha(g(1))) ? ' ${g(1)}' : ' para ${g(1).replaceFirst(RegExp(r'^(?:en|a)\s+(?!\d|un|dos|tres|cuatro|cinco|seis)', caseSensitive: false), '')}',
  );
  f.cambia(
    '\\s*,?\\s+(?:y\\s+)?se\\s+l[oa]s?\\s+tengo\\s+que\\s+(?:dar|pagar|devolver)\\s+(?=$plazoRe)',
    (m, g) => ' para ',
  );
  f.cambia('\\s*,\\s*(?=(?:dice|dijo|quedo|prometio)\\s+(?:que|en)\\b)', (m, g) => ' ');
  // Desde cuándo debe no cambia cuánto ni a quién.
  f.cambia(
    r'\s+desde\s+(?:hace\s+[a-z0-9]+\s+[a-z]+|ayer|anteayer|antes|hace\s+rato|la\s+(?:otra\s+)?semana\s+pasada|la\s+otra\s+semana|el\s+(?:otro\s+dia|[a-z]+(?:\s+pasado)?)|[a-z]+(?=\s*$))',
    (m, g) => '',
  );
  // "quedamos para fin de mes", "acordamos que el lunes".
  f.cambia(
    '[,\\s]+(?:y\\s+)?(?:quedamos|quedo|quedaron|acordamos)\\s+(?:(?:en|que|para|hasta|pagarle|pagarme|pagar)\\s+)*(?=$plazoRe)',
    (m, g) => ' para ',
  );
}

const _quiero = r'(?:quiero|quisiera|necesito|me\s+gustaria|voy\s+a|planeo|pienso|espero|tengo\s+que|hay\s+que)';
const _juntar = r'(?:juntar(?:me)?|ahorrar(?:me)?|reunir)';

/// "aprobar todos los cursos es mi meta".
void _esMiMeta(_T f) {
  f.cambia(r'^como\s+(?:meta|proposito|objetivo)\s*,?\s+(?:(?:quiero|me\s+propongo|tengo)\s+)?(?=[a-z]+[aei]r)', (m, g) => 'mi meta es ');
  f.cambia(
    r'^([a-z]+[aei]r\s.+?)\s*,?\s+es\s+mi\s+(?:meta|objetivo|proposito)(?:\s+(?:de|para)\s+(este\s+ano))?\s*$',
    (m, g) => 'mi meta es ${g(1)}${m[2] == null ? '' : ' para ${g(2)}'}',
  );
}

void _metas(_T f) {
  _esMiMeta(f);
  f.cambia('^(?:vamos\\s+a|queremos)\\s+(?=$_juntar\\s+$_num)', (m, g) => 'quiero ');
  // "quiero tener 3000 para julio".
  f.cambia('^((?:(?:este\\s+ano|para\\s+$plazoRe)\\s+)?$_quiero\\s+)tener\\s+(?=$_num(?:\\s+(?:para|en|a)\\s|\\s*\$))', (m, g) => '${g(1)}ahorrar ');
  // "objetivo del próximo año: conseguir 30 clientes": el plazo, al final.
  f.cambia(
    '^(?:mi\\s+|el\\s+)?(?:meta|objetivo|proposito)\\s+(?:del?|para)\\s+($plazoRe)\\s*(?:[:,]\\s*|\\s+es\\s+|\\s+)(?=[a-z])(.+)\$',
    (m, g) => 'mi meta es ${g(2)} para ${g(1)}',
  );
  f.cambia(r'\s*,?\s+(?:quiero|para)\s+que\s+se\s+me\s+haga\s+(?:un\s+)?habito\s*$', (m, g) => '');
  // "un chanchito de 600 para los regalos", "tener guardados 1500".
  f.cambia('^(?:$_quiero\\s+)?(?:(?:hacer|armar|tener)(?:me)?\\s+)?un\\s+(?:chanchito|cochinito|ahorro|guardadito)\\s+de\\s+(?=$_num)', (m, g) => 'quiero ahorrar ');
  f.cambia('\\b(?:tener|llegar\\s+a\\s+tener)\\s+(?:guardad|ahorrad|juntad)[oa]s?\\s+(?:unos\\s+)?(?=$_num)', (m, g) => 'ahorrar ');
  f.cambia('\\bllegar\\s+a\\s+($_num)\\s+en\\s+(?:mi\\s+cuenta|mis\\s+ahorros|mi\\s+alcancia|el\\s+banco|la\\s+cuenta)', (m, g) => 'ahorrar ${g(1)}');
  // "chanchito para la tele, 1900", "ir separando plata para la boda, son 15000".
  f.cambia(
    '^(?:(?:hay\\s+que|quiero|voy\\s+a|tengo\\s+que|necesito)\\s+)?(?:ir\\s+)?(?:(?:un\\s+)?(?:chanchito|cochinito|alcancia|fondo|ahorros?)|(?:separ|junt|ahorr|guard)(?:ando|ar)(?:\\s+(?:plata|dinero|platita))?)\\s+para\\s+([^\\d]+?)\\s*,?\\s+(?:(?:son|cuesta|vale|de|unos|necesito|seran)\\s+)*($_num)(?=\\s*\$|\\s*,|\\s+(?:para|a|en|hasta|antes)\\b)',
    (m, g) => 'quiero ahorrar ${g(2)} para ${g(1)}',
  );
  // "armar un fondo de emergencia de 6000 soles".
  f.cambia(
    '^(?:$_quiero\\s+)?(?:(?:armar|hacer|tener|crear|juntar)(?:me)?\\s+)?un\\s+((?:fondo|colchon|guardadito)(?:\\s+[a-z]+){0,3}?)\\s+de\\s+($_num)',
    (m, g) => 'quiero ahorrar ${g(2)} para ${g(1)}',
  );
  // "llegar a 2500 para la maestría".
  f.cambia('\\b(?:llegar|completar)\\s+a\\s+($_num)\\s+(?=para\\s+(?:el|la|los|las|mi|un|una)\\s+(?!$plazoRe))', (m, g) => 'ahorrar ${g(1)} ');
  // "estoy juntando para una moto, quiero llegar a 5000".
  f.cambia(
    '^(?:estoy|ando)\\s+(?:juntando|ahorrando)\\s+para\\s+([^\\d,]+?)[,\\s]+(?:(?:y\\s+|que\\s+)?(?:$_quiero\\s+)?(?:llegar\\s+a|juntar|necesito|son|cuesta|sale|vale|esta|me\\s+faltan?))\\s+(?:(?:como|unos|a|en)\\s+)*($_num)',
    (m, g) => 'quiero ahorrar ${g(2)} para ${g(1)}',
  );
  f.cambia('^(?:estoy|ando)\\s+(?:juntando|ahorrando)\\s+(?=$_num)', (m, g) => 'quiero ahorrar ');
  // "tener 2000 ahorrados".
  f.cambia('\\b(?:tener|llegar\\s+a|llegar\\s+a\\s+tener)\\s+($_num)\\s+(?:ahorrad|juntad)[oa]s\\b', (m, g) => 'ahorrar ${g(1)}');
  // "llegar a 1000 soles".
  if (f.hay('\\b(?:$_quiero|meta|objetivo|proposito|propongo)\\b')) {
    f.cambia(
      r'\bllegar\s+a\s+((?:s/\.?\s*\d[\d.,]*|\d[\d.,]*\s*(?:soles|lucas|dolares)))(?=\s|$)',
      (m, g) => 'ahorrar ${g(1)}',
    );
  }
  if (!f.hay('\\b$_juntar\\b')) return;
  // "para la boda quiero juntar 600".
  final p = RegExp('^(?:oye\\s+|y\\s+)?para\\s+(.+?)[,\\s]+($_quiero\\s+$_juntar\\s+$_num)').firstMatch(f.n);
  if (p != null && !RegExp('^(?:$plazoRe)\$').hasMatch(p[1]!) && !RegExp(r'\d').hasMatch(p[1]!)) {
    f.cambia('^(?:oye\\s+|y\\s+)?para\\s+(.+?)[,\\s]+($_quiero\\s+$_juntar\\s+$_num)', (m, g) => '${g(2)} para ${g(1)}');
  }
  // "…, la boda es en abril".
  f.cambia(
    '(?:\\s*,\\s*|\\s+)(?:y\\s+|que\\s+)?(?:(?:el|la|eso)\\s+)?(?:(?!para\\b|en\\b)[a-z]+\\s+)?(?:es|cae|sera|viajo|viajamos)\\s+(?:(?:en|para|el)\\s+)?($plazoRe)\\s*\$',
    (m, g) => ' para ${g(1)}',
  );
}

/// Palabras con las que empieza otra cosa, no un nombre.
const _otraCosa =
    r'(?:[a-z]+[aei]r(?:me|le|lo|la|les|los|las)?|gaste|pague|compre|tengo|hay|quiero|voy|me|le|les|yo|ya|el\s+\d|que|para|de|del|en|por|con|a|al|son|es|no)';

void _sobreentendido(_T f) {
  void mete(String re, String Function(RegExpMatch) donde) {
    for (var i = 0; i < 4; i++) {
      final m = RegExp(re).firstMatch(f.n);
      if (m == null) return;
      f.t = donde(m);
      f.n = normFecha(f.t);
      if (!f.ok) return;
    }
  }

  // "le presté 20 a Ana y 30 a Luis", "le debo a Ana 20 y a Luis 30".
  for (final (re, verbo) in const [
    (r'preste', 'le presté'),
    (r'fie', 'le fié'),
    (r'debo', 'le debo'),
  ]) {
    if (!f.hay('\\b$re\\b')) continue;
    mete(
      '(\\b$re\\s+(?:(?!\\b(?:$re|gaste|pague)\\b).)*?\\d(?:(?!\\b(?:$re|gaste|pague)\\b).)*?)$_y(?=$_num\\s+(?:a|al)\\s+(?:(?:la|mi|don|dona|el)\\s+)?[a-z]|(?:a|al)\\s+(?:(?:la|mi|don|dona|el)\\s+)?[a-z]+(?:\\s+[a-z]+){0,2}\\s+$_num(?:\\s|,|\$))',
      (m) => '${f.t.substring(0, m.start + m[1]!.length)} y $verbo ${f.t.substring(m.end)}',
    );
  }
  // "Ana me debe 20 y Luis 30".
  final otro = RegExp(r'\b(me\s+(?:deben?|presto|fio))\s').firstMatch(f.n);
  if (otro != null) {
    mete(
      '(\\bme\\s+(?:deben?|presto|fio)\\s+$_num(?:(?!\\bme\\b).)*?)$_y((?!$_otraCosa\\b)(?:(?:la|el|mi|don|dona)\\s+)?[a-z]+(?:\\s+(?!me\\b)[a-z]+){0,2})\\s+(?=$_num\\s*(?:\$|,|y\\s|del?\\s|por\\s|para\\s))',
      (m) {
        final k = f.n.indexOf(m[2]!, m.start + m[1]!.length);
        return '${f.t.substring(0, m.start + m[1]!.length)} y ${f.t.substring(k, k + m[2]!.length)} ${otro[1]} ${f.t.substring(m.end)}';
      },
    );
    // "me debe 20 Ana y 30 Luis".
    mete(
      '(^(?:[a-z]+\\s+){0,2}?me\\s+(?:deben?|presto|fio)\\s+$_num\\s+(?!$_otraCosa\\b)[a-z]+(?:\\s+[a-z]+)?)$_y(?=$_num\\s+(?!$_otraCosa\\b|soles)[a-z]+(?:\\s+[a-z]+)?\\s*(?:\$|,|y\\s))',
      (m) => '${f.t.substring(0, m.start + m[1]!.length)} y ${otro[1]} ${f.t.substring(m.end)}',
    );
  }
  // "anoche pagué 40 en la pizza y 10 de taxi": el día vale para las dos.
  final gasto = RegExp('^((?:(?:anoche|ayer|anteayer)\\s+))?(?:gaste|pague)\\s+$_num').firstMatch(f.n);
  if (gasto != null && gasto[1] != null) {
    mete(
      '(^(?:anoche|ayer|anteayer)\\s+(?:gaste|pague)\\s+$_num(?:(?!\\b(?:gaste|pague)\\b).|\\banoche\\s+gaste\\b)*?)$_y(?=$_num\\s+(?:de|del|en|por)\\s)',
      (m) => '${f.t.substring(0, m.start + m[1]!.length)} y ${gasto[1]!.trim()} gasté ${f.t.substring(m.end)}',
    );
  }
  // "el 3 pago el agua 40 y el 8 la luz 90".
  if (f.hay('\\b(?:pago|pagar|toca|vencen?)\\b.*?\\d') && !f.hay(r'\b(?:pague|gaste|me\s+pag)')) {
    mete(
      '(\\b(?:pago|pagar|toca|vencen?)\\b(?:(?!\\by\\s+[a-z]+[aei]r\\b).)*?\\d(?:(?!\\by\\s+[a-z]+[aei]r\\b).)*?)$_y((?:$plazoRe\\s+)?)(?=(?:(?:el|la|los|las|mi)\\s+)?$_recibo\\b(?:\\s+(?:de|del|la|el|mi|[a-z]+)){0,3}\\s*,?\\s+$_num)(?!pago)',
      (m) {
        final corte = m.end - m[2]!.length;
        return '${f.t.substring(0, m.start + m[1]!.length)} y ${f.t.substring(corte, m.end)}pago ${f.t.substring(m.end)}';
      },
    );
  }
  // "juntar 1500 para una bici y 700 para navidad".
  mete(
    '(\\b$_juntar\\s+$_num\\s+para\\s+(?:(?!\\b$_juntar\\b).)*?)$_y(?=$_num\\s+para\\s)',
    (m) => '${f.t.substring(0, m.start + m[1]!.length)} y quiero juntar ${f.t.substring(m.end)}',
  );
}

/// "matrícula 480 hasta el 10 de enero", "alquiler 900 el primero y el
/// internet 79 el 7": sin verbo, pero con qué, cuánto y cuándo.
void _recibos(_T f) {
  // "cae la cuota del préstamo, 415", "sale 39.90 del plan del celular".
  f.cambia('\\b(?:cae|se\\s+viene)\\s+(?=(?:(?:el|la|mi)\\s+)?$_recibo\\b[^\\d]*$_num)', (m, g) => 'vence ');
  f.cambia('\\bsale\\s+(?=$_num\\s+del?\\s+(?:(?:la|mi)\\s+)?$_recibo\\b)', (m, g) => 'pago ');
  // "falta 40 del agua para el viernes", "el agua vino 45".
  f.cambia('\\bfaltan?\\s+(?=$_num\\s+(?:del?|para)\\s+(?:(?:el|la|mi)\\s+)?$_recibo\\b)', (m, g) => 'falta pagar ');
  f.cambia('(\\b$_recibo)\\s+(?:me\\s+)?(?:vino|llego)\\s+(?:en\\s+|con\\s+|de\\s+|por\\s+)?(?=$_num)', (m, g) => '${g(1)} ');
  // "la renta son 850 y la pago los primeros".
  f.cambia('^((?:(?:el|la|mi)\\s+)?$_recibo(?:\\s+del?\\s+[a-z]+(?:\\s+[a-z]+)?)?)\\s+(?:es|son|cuesta|sale)\\s+(?:de\\s+)?($_num)\\s*,?\\s+(?:y\\s+)?(?:l[oa]s?|se)\\s+pag[oa]\\s+', (m, g) => 'pago ${g(1)} ${g(2)} ');
  // "completar los 2400 del alquiler".
  f.cambia('\\b(?:completar|cubrir|reunir)\\s+(?:los\\s+|las\\s+)?(?=$_num\\s+(?:del?\\s+(?:la\\s+|los\\s+|las\\s+|mi\\s+)?)$_recibo\\b)', (m, g) => 'pagar ');
  // "luz 95 y agua 38 vencen el martes".
  f.cambia(
    '^((?:(?:el|la|mi)\\s+)?$_recibo\\s+$_num)\\s*(?:,|y)\\s+((?:(?:el|la|mi)\\s+)?$_recibo\\s+$_num)\\s*,?\\s+(?:(?:vencen|tocan|toca|los\\s+dos|ambos|las\\s+dos|se\\s+pagan)\\s+)*((?:(?:para|hasta)\\s+)?(?:$plazoRe))\\s*\$',
    (m, g) => '${g(1)} ${g(3)} y ${g(2)} ${g(3)}',
  );
  final con = '(?:(?:para|hasta|vence|antes\\s+de|a\\s+mas\\s+tardar|maximo)\\s+)?(?:$plazoRe)';
  final que = '(?:(?:el|la|los|las|mi|mis)\\s+)?$_recibo\\b(?:\\s+(?!y\\b|pague|gaste|me\\b|le\\b|ya\\b)[a-z]+){0,4}?\\s*,?';
  final uno = '(?:$con\\s+$que\\s+$_num|$que\\s+$_num\\s*,?\\s+$con)';
  f.cambia(
    '^(?:oye\\s+)?(?:(?:anota|apunta|registra|agenda)(?:me)?\\s+(?:ahi\\s*,?\\s*)?|tengo\\s+(?:pendiente\\s+)?|pendiente\\s+|(?:me\\s+)?falta\\s+|hay\\s+)(?=$uno\\s*\$)',
    (m, g) => '',
  );
  if (!RegExp('^(?:oye\\s+|ah\\s+|y\\s+|porfa\\s+)*$uno(?:$_y$uno)*\\s*\$').hasMatch(f.n)) {
    // "el alquiler 1200 el primero y a Kike le debo 60".
    f.cambia('^$uno(?=$_y(?:a\\s|le\\s|me\\s|[a-z]+\\s+me\\s|gaste|pague|compre|tengo|recuerdame|llamar|comprar))', (m, g) => 'pago ${f.t.substring(0, m.end)}');
    return;
  }
  final trozos = <String>[];
  var ini = 0;
  for (final m in RegExp('$_y(?=$uno)').allMatches(f.n)) {
    trozos.add(f.t.substring(ini, m.start));
    ini = m.end;
  }
  trozos.add(f.t.substring(ini));
  f.t = [for (final t in trozos) 'pago $t'].join(' y ');
  f.n = normFecha(f.t);
}

// ── Antes de guardar ───────────────────────────────────────────────────────

const _dePlata = {
  TipoCosa.pago, TipoCosa.gasto, TipoCosa.ingreso, TipoCosa.deuda, //
  TipoCosa.transferencia,
};

final _montoSuelto = RegExp(
  r'(?<![\w:/.,-])(s/\.?\s*)?(\d+(?:[.,]\d+)*)(?![\d:%])\s*(soles|sol|lucas|dolares|usd)?(?=\s+(?:de|del|en|por|para|a|al|y|con|e|cada|me|le|el|la|los|las|mi|que|hasta|hoy|ayer)\b|\s*[,.;]|\s*$|(?<=soles|sol|lucas|dolares|usd))',
);

double? _valor(String s) {
  final m = RegExp(r'^(\d{1,3}(?:[.,]\d{3})+|\d+)(?:[.,](\d{1,2}))?$').firstMatch(s);
  return m == null
      ? null
      : double.parse('${m[1]!.replaceAll(RegExp('[.,]'), '')}.${m[2] ?? '0'}');
}

/// Las cantidades de plata que dijo, sin las fechas ni las horas.
List<double> montosDichos(String preparado) {
  var n = normFecha(preparado);
  for (final t in tiemposDe(n).reversed) {
    n = n.replaceRange(t.ini, t.fin, ' ' * (t.fin - t.ini));
  }
  // "la cuota 7", "el piso 3": cuál, no cuánto.
  for (final re in [
    RegExp('(?<![a-z0-9])$plazoRe(?![a-z0-9])'),
    RegExp(r'\b(?:cuota|numero|nro|piso|aula|capitulo|parte|nivel|talla|ruta|linea|semana|ciclo|mes)\s+\d{1,2}(?=\s+[a-z])'),
  ]) {
    n = n.replaceAllMapped(re, (m) => ' ' * m[0]!.length);
  }
  return [
    for (final m in _montoSuelto.allMatches(n))
      if (_valor(m[2]!) case final v? when v > 0) v,
  ];
}

final _intencion = RegExp(
  r'\b(?:quiero|quisiera|necesito|voy\s+a|vamos\s+a|pienso|planeo|espero|falta|faltan|tengo\s+que|hay\s+que|deberia|podria|me\s+gustaria|si\s+(?:junto|gano|pago))\b',
);
final _yaPaso = RegExp(
  r'\b(?:[a-z]+(?:aron|ieron)|gaste|gastamos|pague|pagamos|compre|compramos|yapee|plinee|costo|salio|comi|tome|cobre|vendi|gane|recibi|pago|yapeo|deposito|transfirio|dio|di|fue|fueron|puse|invite|almorce|cene|desayune|eche|cargue|recargue|perdi|deje|aboné|abone|transferi|lleve)\b',
);

/// "necesito 300 soles para el pasaje": todavía no gastó nada.
bool todaviaNo(String dicho) {
  final n = normFecha(dicho);
  return _intencion.hasMatch(n) && !_yaPaso.hasMatch(n);
}

Iterable<int> _cantidades(String n) => RegExp(r'(?<![\d.,])\d{1,2}(?![\d.,])').allMatches(n).map((m) => int.parse(m[0]!));

/// Plata que ya se movió. "Pagarle 80 a Ana" como tarea dice lo mismo que él
/// dijo; "pagué 80" como tarea, no.
final _plataMovida = RegExp(
  r'\b(?:pague|cancele|abone|yapee|plinee|transferi|deposite|gaste|cobre|preste|devolvi|compre|vendi|me\s+(?:pago|pagaron|yapeo|yapearon|plineo|deposito|depositaron|presto|prestaron|cobro|cobraron|debe|deben))\b',
);
final _loPide = RegExp(r'\b(?:recuerdame|avisame|tengo\s+que|hay\s+que|agendame)\b|^(?!ayer\b)[a-z]+[aei]r(?:l[eoa]s?|me)?\b');
final _verboMeta = RegExp(
  r'\b(?:mi\s+(?:meta|objetivo|proposito)|(?:objetivo|proposito)\s+(?:del?|para)|(?:quiero|quisiera|me\s+gustaria)\b.*\b(?:proximo\s+ano|este\s+ano|ano\s+que\s+viene|fin\s+de\s+ano))\b',
);

const _noGuarda = {TipoCosa.pregunta, TipoCosa.orden, TipoCosa.charla, TipoCosa.apunte};

/// Está contando algo, no pidiendo un recordatorio.
final _cuenta = RegExp(
  r'\b(?:me\s+dijeron|me\s+dijo|dicen?\s+que|llego|calculo|porque|pero|quedamos|quedo|siempre\s+se\s+me|se\s+me\s+pasa|saco|fui|sali|son\s+\d|a\s?si\s+que|los\s+otros|ya\s+se\s+l[oa]s?|iba\s+a|faltan)\b',
);
final _quiere = RegExp(
  r'\b(?:me\s+propongo|mi\s+(?:sueno|reto)\s+es|chanchito|alcancia|(?:ir|irme)\s+guardando|ir\s+(?:juntando|ahorrando)|poder\s+[a-z]+[aei]r|tengo\s+que\s+ahorrar|si\s+junto|quiero\s+(?:dejar\s+de|llegar\s+a|bajar|aprender))\b',
);

/// Un "gasto" que cuenta lo de otro, o algo que sigue debiéndose.
final _deOtro = RegExp(
  r'\b(?:pendientes?|me\s+tienen?\s+que|me\s+fio|me\s+fiaron|dicen?\s+que|esta\s+a|estan\s+a|cuesta|cuestan|ofrecieron|costaba|costaban|(?:yo\s+)?no\s+pague|pedian?|querian?)\b',
);
final _cambioDicho = RegExp(
  r'\b(?:ya\s+no\s+(?:es|sera|va\s+a\s+ser)|la\s+pasaron\s+(?:para|al)|lo\s+pasaron\s+(?:para|al)|lo\s+movieron|la\s+movieron|se\s+paso\s+para)\b',
);
final _diaYaPasado = RegExp(
  r'\b(?:ayer|anoche|anteayer|antier|(?:lunes|martes|miercoles|jueves|viernes|sabado|domingo)\s+pasado|el\s+(?:lunes|martes|miercoles|jueves|viernes|sabado|domingo)\s+(?:me|le|nos|fui|gaste|compre|pague|cobre|vendi|sali|almorce|cene|comi))\b',
);

/// Se entendió algo, pero hay señales de que era otra cosa: plata que quedó
/// como una tarea, una meta que no se leyó como tal, o una corrección que
/// terminó en dos gastos.
String? _sospecha(String n, List<Cosa> cosas, DateTime ahora) {
  final hayMonto = montosDichos(n).isNotEmpty;
  final guarda = [
    for (final c in cosas)
      // Con día se guarda igual, aunque no esté segura de qué es.
      if ((c.segura || c.inicio != null) && !_noGuarda.contains(c.tipo)) c,
  ];
  // Contó algo con plata y quedó un pedazo sin entender: que lo vea entero.
  final restos = [
    for (final c in cosas)
      if (!c.segura && c.inicio == null && c.tipo == TipoCosa.tarea) normFecha(c.texto),
  ];
  if (hayMonto &&
      restos.isNotEmpty &&
      // "del yape pasé 25 a efectivo": lo suelto es la cuenta.
      !guarda.any((c) => c.tipo == TipoCosa.transferencia) &&
      guarda.any((c) => !const {TipoCosa.pago, TipoCosa.deuda, TipoCosa.meta}.contains(c.tipo)) &&
      // "subió el pasaje, pagué 3.50": lo suelto solo da contexto.
      (restos.any((r) => montosDichos(r).isNotEmpty) ||
          guarda.any((c) => (c.tipo == TipoCosa.tarea || c.tipo == TipoCosa.evento) && montosDichos(c.titulo).isNotEmpty))) {
    return 'resto';
  }
  // "44 90", "2 50": una cifra partida que nadie juntó.
  if (hayMonto && RegExp(r'(?<![\d.,:/]|las |el |del )\d{1,3} \d{2,3}(?![\d:.,/]| ?(?:de\s|ml|gr?\b|kilo|min|soles de))').hasMatch(n)) return 'cifra';
  // "5000 1200", "1000 5", "1000 y 200 en el cable": no se sabe si es uno o dos.
  if (hayMonto && RegExp(r'(?<![\d.,:/])(?:\d{4,6} \d{1,4}|\d{1,3}000 y \d{2,3})(?![\d:.,/]| ?(?:de\s|ml\b|gr?\b|kilo|min|veces|cuotas?|mes|semana|dias?|horas?|por\s+ciento))').hasMatch(n)) return 'cifra';
  // Se corrigió y no se supo qué: "ya no es el 9, la pasaron para el 16".
  if (guarda.isNotEmpty && _cambioDicho.hasMatch(n)) return 'cambio';
  for (final c in guarda) {
    final t = normFecha(c.texto), q = normFecha(c.titulo).trim();
    if (c.tipo == TipoCosa.tarea || c.tipo == TipoCosa.evento) {
      if (q.isEmpty && cosas.length > 1 || RegExp(r'^[\d\s.,]+$').hasMatch(q)) return 'titulo';
      final pide = _loPide.hasMatch(t);
      if (RegExp(r'\d').hasMatch(q) && !pide && (_yaPaso.hasMatch(c.inicio == null ? q : q.replaceAll(RegExp(r'\b(?:pago|deposito)\b'), '')) || _cuenta.hasMatch(q))) return 'cuenta';
      if (_quiere.hasMatch(t)) return 'meta';
      if (!pide && q.split(' ').length > 9 && _cuenta.hasMatch(q)) return 'cuenta';
    }
    if ((c.tipo == TipoCosa.gasto || c.tipo == TipoCosa.ingreso) && c.monto != null) {
      if (_deOtro.hasMatch(t)) return 'deuda';
      // Dijo un día pasado y quedó como de hoy.
      final hoy = DateTime.utc(ahora.year, ahora.month, ahora.day);
      if ((c.dia == null || c.dia == hoy) &&
          !guarda.any((x) => x.monto != null && x.dia != null && x.dia!.isBefore(hoy)) &&
          _diaYaPasado.hasMatch(n) &&
          !RegExp(r'\b(?:hoy|ahora|ahorita|recien)\b').hasMatch(n)) {
        return 'fecha';
      }
    }
  }
  final sueltas = [
    for (final c in cosas)
      if (c.tipo == TipoCosa.tarea || c.tipo == TipoCosa.evento) c,
  ];
  for (final c in sueltas) {
    final t = normFecha(c.texto);
    if (montosDichos(t).isNotEmpty && _plataMovida.hasMatch(t) && !_loPide.hasMatch(t)) return 'plata';
    if (_verboMeta.hasMatch(t)) return 'meta';
  }
  final gastos = [
    for (final c in cosas)
      if (c.tipo == TipoCosa.gasto || c.tipo == TipoCosa.ingreso) c,
  ];
  if (gastos.any((c) => RegExp(r'\b(?:digo|perdon|miento|corrijo)\b').hasMatch(normFecha(c.texto))) ||
      gastos.length > 1 &&
          RegExp(r'\d\S*(?:\s+[a-z]+){0,2}\s+(?:no|digo|perdon|mejor|miento)\s+(?:[a-z]+\s+){0,2}\d').hasMatch(n)) {
    return 'correccion';
  }
  return null;
}

/// Por qué conviene ver lo entendido antes de guardarlo; null = está claro.
String? porRevisar(String original, List<Cosa> cosas, DateTime ahora) {
  final plata = [
    for (final c in cosas)
      if (_dePlata.contains(c.tipo)) c,
  ];
  final n = normFecha(prepararDicho(original, ahora));
  final montos = montosDichos(n);
  final duda = _sospecha(n, cosas, ahora);
  if (duda != null) return duda;
  if (plata.isEmpty) {
    // Dos montos dentro de una sola tarea: eran dos pagos.
    return cosas.length == 1 &&
            cosas.single.tipo == TipoCosa.tarea &&
            montos.length > 1 &&
            RegExp('\\b$_recibo\\b').hasMatch(n)
        ? 'montos'
        : null;
  }
  final usados = [
    for (final c in cosas)
      if (c.tipo == TipoCosa.deuda)
        ?(detectarDeuda(c.texto)?.dolares ?? detectarDeuda(c.texto)?.monto ?? c.monto)
      else
        ?c.monto,
  ];
  for (final v in montos) {
    final i = usados.indexWhere((u) => (u - v).abs() < .006);
    if (i >= 0) {
      usados.removeAt(i);
    } else if (usados.any((u) => u > v && _cantidades(n).any((k) => (k * v - u).abs() < .006))) {
      continue; // "3 tortas a 40": 120
    } else if (cosas.any((c) => c.tipo == TipoCosa.meta && c.monto == null)) {
      continue; // "200 al mes": ya se pregunta el total
    } else if (!cosas.any(
      (c) =>
          !_dePlata.contains(c.tipo) &&
          RegExp('\\b${v.round()}\\b').hasMatch(normFecha(c.titulo)),
    )) {
      return 'monto';
    }
  }
  final hoy = DateTime.utc(ahora.year, ahora.month, ahora.day);
  for (final c in plata) {
    final t = normFecha(c.texto);
    switch (c.tipo) {
      case TipoCosa.gasto || TipoCosa.ingreso:
        if (c.dia != null && c.dia!.isAfter(hoy)) return 'fecha';
        // Fiado o prestado nunca es un gasto.
        if (c.tipo == TipoCosa.gasto && RegExp(r'\b(?:fiad[oa]s?|prestad[oa]s?|debo|debe)\b').hasMatch(t)) return 'deuda';
        // "puse 60 por Ana, me lo paga mañana": eso es una deuda.
        if (RegExp(r'\bme\s+(?:l[oa]s?\s+)?(?:paga|pagan|devuelven?|deben?)\b').hasMatch(t)) return 'deuda';
        if (todaviaNo(cosas.length == 1 ? n : t)) return 'tiempo';
      case TipoCosa.pago:
        final q = normFecha(c.titulo);
        // "pagarle a la señora que limpia": el "que" dice quién es.
        if (!(c.pago?.aPersona ?? false) && RegExp(r'\bque\b').hasMatch(q)) return 'nombre';
        if (RegExp(r'\b(?:me|te|va|van|quedamos|cliente|jefe|quiero|no|si|cuando)\b|\d{2}').hasMatch(q) ||
            q.split(' ').length > 9) {
          return 'nombre';
        }
      case TipoCosa.deuda:
        final o = detectarDeuda(c.texto);
        if (o == null || o.accion != AccionDeuda.prestamo) continue;
        if (o.plazo == null && o.dia == null && plazoDicho(c.texto, hoy) != null) {
          return 'fecha';
        }
        if (RegExp(r'\b(?:desde|hasta|quedamos|quedo|cuando|que|semana|mes)\b|\d|^(?:ella|el|ellos|ellas|alguien)$').hasMatch(normFecha(o.persona))) {
          return 'persona';
        }
      default:
        break;
    }
  }
  // "Quedamos" suelto, "Es", "Cada mes": un pedazo de lo anterior.
  for (final c in cosas) {
    if (cosas.length > 1 && RegExp(r'^(?:pagar|devolver|dar|cancelar)(?:l[eoa]s?|sel[oa]s?|me)$').hasMatch(normFecha(c.titulo).trim())) {
      return 'pedazo';
    }
    if ((c.tipo == TipoCosa.tarea || c.tipo == TipoCosa.evento) &&
        RegExp(
          r'^(?:(?:y|que|pero|me|le|se|lo|la)\s+)*(?:quedamos|quedo|quedaron|dijo|dice|es|son|vence|paga|pago|pagan|cada|para|hasta|devuelvo|devuelve)\b(?:\s+[a-z]+)?$',
        ).hasMatch(normFecha(c.titulo).trim())) {
      return 'pedazo';
    }
  }
  return null;
}
