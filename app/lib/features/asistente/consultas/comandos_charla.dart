import '../../../core/formatos.dart';
import '../../../core/comandos/fechas_es.dart' show normFecha;
import '../../finanzas/domain/disponible_hoy.dart';
import '../../finanzas/presentation/formato_finanzas.dart';
import '../../matix/data/matix_chat_repository.dart';
import '../../nutricion/domain/registro.dart' show RegistroPeso;
import '../entender/vocabulario.dart' show rePreguntaAlarma;
import '../registro/comando_matix.dart';

/// Lo que se le dice a Matix y no es un registro: "cuánto puedo gastar hoy",
/// "qué puedes hacer", "estoy triste". Respuestas fijas o con sus datos, sin IA.
class ComandosCharla {
  ComandosCharla({
    DisponibleHoy? Function()? disponible,
    Future<String?> Function()? motivacion,
    Future<List<RegistroPeso>> Function()? pesos,
  }) : _pesos = pesos,
       _disponible = disponible,
       _motivacion = motivacion;

  final DisponibleHoy? Function()? _disponible;

  final Future<List<RegistroPeso>> Function()? _pesos;

  /// Su porqué o frase del día, la misma de Hoy.
  final Future<String?> Function()? _motivacion;

  /// Antes que Plata: "cuánto puedo gastar" no es "cuánto gasté".
  static const prioridad = 1010;

  static String _norm(String m) => normFecha(m)
      .replaceAll(RegExp(r'[¿?¡!.,;]'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();

  static final _reDisponible = RegExp(
    r'^(?:y\s+)?(?:cuanto|cuanta\s+plata|que\s+tanto)\s+(?:mas\s+)?(?:puedo|me\s+queda\s+para|tengo\s+para|podria)\s+gastar(?:\s+(?:hoy|al\s+dia|por\s+dia|todavia|aun))?$'
    r'|^(?:mi\s+)?disponible(?:\s+(?:de\s+|para\s+)?hoy)?$|^cuanto\s+tengo\s+(?:disponible|libre)(?:\s+(?:para\s+)?hoy)?$',
  );
  static final _reAyuda = RegExp(
    r'^(?:(?:y\s+)?(?:que|q)\s+(?:mas\s+)?(?:puedes|sabes|podrias)\s+(?:hacer|decir|entender)(?:\s+por\s+mi)?'
    r'|(?:que|q)\s+(?:haces|entiendes)|(?:en|con)\s+que\s+(?:me\s+)?(?:puedes\s+)?(?:ayudar|ayudarme|ayudas)'
    r'|como\s+(?:funcionas|te\s+uso|te\s+hablo)|para\s+que\s+sirves|ayuda|que\s+te\s+puedo\s+(?:decir|pedir|preguntar))$',
  );
  static final _reAnimo = RegExp(
    r'^(?:(?:hoy|la\s+verdad|ando|uf+|pucha|ay)\s+)*(?:(?:estoy|me\s+siento|ando|toy|sigo)\s+(?:muy\s+|bien\s+|re\s+|un\s+poco\s+|medio\s+|algo\s+|super\s+|tan\s+)?'
    r'(?:triste|mal|cansad[oa]|agotad[oa]|estresad[oa]|desanimad[oa]|bajonead[oa]|deprimid[oa]|solo|sola|ansios[oa]|preocupad[oa]|abrumad[oa]|frustrad[oa]|harto|harta|sin\s+ganas|aburrid[oa]|de\s+bajon)'
    r'|no\s+(?:tengo\s+ganas(?:\s+de\s+nada)?|puedo\s+mas|doy\s+mas)|(?:tuve|fue)\s+un\s+(?:mal|pesimo)\s+dia|que\s+dia\s+(?:tan\s+)?(?:pesado|feo|horrible))(?:\s+hoy)?$',
  );
  static final _reCrisis = RegExp(
    r'\b(?:quiero\s+morir(?:me)?|no\s+quiero\s+vivir|quitarme\s+la\s+vida|matarme|suicid\w*|hacerme\s+dano)\b',
  );

  List<ComandoMatix> comandos() => [
    if (_disponible != null)
      _cmd(
        'consultar_disponible',
        'Cuánto puedes gastar hoy.',
        _reDisponible,
        _cuanto,
        const ['cuánto puedo gastar hoy'],
      ),
    if (_pesos != null)
      _cmd('consultar_peso', 'Tu último peso.', _rePesos, _peso, const [
        'cuánto peso',
      ]),
    _cmd(
      'consultar_alarma',
      'Dónde se ven tus alarmas.',
      rePreguntaAlarma,
      () async =>
          'Eso no lo puedo ver desde aquí. Tus alarmas están en el Reloj del teléfono y en Sueño.',
      const ['tengo alarma para mañana'],
    ),
    _cmd(
      'decir_ayuda',
      'Qué cosas entiende Matix.',
      _reAyuda,
      () async => ayuda,
      const ['qué puedes hacer'],
    ),
    _cmd(
      'acompanar_crisis',
      'Acompaña y da la línea de ayuda.',
      _reCrisis,
      () async => crisis,
      const [],
    ),
    _cmd(
      'acompanar',
      'Te acompaña cuando no estás bien.',
      _reAnimo,
      _acompanar,
      const ['estoy triste'],
    ),
  ];

  ComandoMatix _cmd(
    String nombre,
    String que,
    RegExp re,
    Future<String> Function() decir,
    List<String> ejemplos,
  ) => ComandoMatix(
    nombre: nombre,
    dominio: 'charla',
    descripcion: que,
    riesgo: Riesgo.segura,
    reconocer: (m, _) => re.hasMatch(_norm(m)) ? Reconocimiento(nombre) : null,
    handler: (_, _) async => ChatTurno(
      respuesta: await decir(),
      toolsUsadas: const [],
      tablasCambiadas: const [],
    ),
    ejemplos: ejemplos,
    prioridad: prioridad,
  );

  /// Desahogo dicho con más palabras ("me siento estresado con tanta chamba").
  static bool pareceBajon(String n) => RegExp(
    r'\b(?:triste|estresad[oa]|cansad[oa]|agotad[oa]|mal|harto|harta|preocupad[oa]|ansios[oa]|abrumad[oa]|frustrad[oa]|desanimad[oa]|deprimid[oa]|renegue|dolor|duele|feo|pesado|horrible|llorar)\b',
  ).hasMatch(n);

  static const ayuda =
      'Dímelo como te salga, aunque sean varias cosas juntas: «gasté 25 en '
      'taxi, reunión con Ana el viernes 4pm y comprar pan». Anoto tareas, '
      'eventos, gastos, ingresos, comida, agua, peso, sueño, entreno y apuntes, y '
      'pongo alarmas. También te contesto «qué hago el sábado», «cuánto '
      'puedo gastar hoy» o «cuánto gasté este mes». Todo se puede deshacer.';

  // Línea 113, opción 5: salud mental, gratuita, del Ministerio de Salud.
  static const crisis =
      'Siento mucho que estés pasando por esto, y me importa que estés a '
      'salvo. Llama ahora al 113 y marca la opción 5: es gratis y te atienden '
      'a toda hora. Si corres peligro, llama al 106 o ve a emergencias. Si '
      'puedes, busca ahorita a alguien de confianza y no te quedes sin compañía.';

  static final _rePesos = RegExp(
    r'^(?:y\s+)?(?:cuanto\s+(?:peso|pese|estoy\s+pesando|he\s+(?:bajado|subido))|cual\s+(?:es|fue)\s+mi\s+(?:ultimo\s+)?peso|mi\s+ultimo\s+peso|como\s+va\s+mi\s+peso)(?:\s+(?:la\s+)?ultima\s+vez|\s+(?:hoy|ahora|ultimamente))?$',
  );

  Future<String> _peso() async {
    final l = [...await _pesos!()]..sort((a, b) => b.fecha.compareTo(a.fecha));
    if (l.isEmpty)
      return 'Todavía no tengo ningún peso tuyo. Dímelo así: «peso 72.5».';
    String kg(double v) => numeroMatix(v, hastaDecimales: 1);
    final u = l.first;
    final base =
        'Tu último peso fue ${kg(u.kg)} kg, el ${u.fecha.day}/${u.fecha.month}.';
    if (l.length < 2) return base;
    final d = u.kg - l[1].kg;
    return d.abs() < 0.05
        ? '$base Igual que la vez anterior.'
        : '$base ${d < 0 ? 'Bajaste' : 'Subiste'} ${kg(d.abs())} kg desde el ${l[1].fecha.day}/${l[1].fecha.month}.';
  }

  Future<String> _cuanto() async {
    final d = _disponible!();
    if (d == null) {
      return 'Todavía no puedo calcularlo: necesito tus cuentas de Plata. Si ya las tienes, vuelve a preguntarme en un momento.';
    }
    if (d.libre < 0) {
      return 'Hoy, mejor nada: te faltan ${montoSoles(d.faltaAntesDelCobro)} para llegar a ${d.nombreDelCobro}.';
    }
    if (d.porDia <= 0) {
      return 'Por hoy ya llegaste a tu tope: llevas gastado ${montoSoles(d.gastadoHoy)}. Te quedan ${montoSoles(d.libre)} libres hasta ${d.nombreDelCobro}.';
    }
    return 'Hoy puedes gastar ${montoSoles(d.porDia)}. Te quedan ${montoSoles(d.libre)} libres hasta ${d.nombreDelCobro}, ya contando tus pagos.';
  }

  Future<String> _acompanar() async {
    String? m;
    try {
      m = await _motivacion?.call();
    } catch (_) {}
    return 'Lamento que estés así. No tienes que resolver todo hoy: con una cosa chiquita basta, y descansar también cuenta.'
        '${m == null ? '' : ' Te dejo esto: $m'}';
  }
}
