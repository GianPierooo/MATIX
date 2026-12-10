import '../../../core/comandos/ruta_rapida.dart' show normRuta;

/// Un atajo que Matix aprendió de Gian, SIN IA (tabla `atajos_aprendidos`,
/// migración 0060): cuando el chat local no entendió [fraseOriginal], Gian le
/// dijo qué quería, y la próxima vez se reconoce directo.
///
/// Comandos:
/// - [cmdFrase]: reescribe a otra frase que el chat ya entiende
///   (`parametros['frase']`). Se vuelve a evaluar en cada uso, así "mañana"
///   siempre es mañana.
/// - [cmdCrearTarea] / [cmdCrearApunte]: crea con `parametros['titulo']`.
class Atajo {
  const Atajo({
    required this.frase,
    required this.comando,
    this.fraseOriginal = '',
    this.parametros = const {},
    this.usos = 0,
  });

  static const cmdFrase = 'frase';
  static const cmdCrearTarea = 'crear_tarea';
  static const cmdCrearApunte = 'crear_apunte';

  /// Frase normalizada ([normalizarFrase]); es la clave única.
  final String frase;

  /// Como la escribió Gian la primera vez (para mostrarla en Ajustes).
  final String fraseOriginal;
  final String comando;
  final Map<String, dynamic> parametros;
  final int usos;

  Atajo conUsos(int n) => Atajo(
    frase: frase,
    comando: comando,
    fraseOriginal: fraseOriginal,
    parametros: parametros,
    usos: n,
  );

  /// Texto corto de qué hace, para la lista de Ajustes.
  String get descripcion {
    final p = (parametros['frase'] ?? parametros['titulo'] ?? '').toString();
    return switch (comando) {
      cmdFrase => 'Lo entiendo como «$p»',
      cmdCrearTarea => 'Crea la tarea «$p»',
      cmdCrearApunte => 'Guarda el apunte «$p»',
      _ => comando,
    };
  }

  factory Atajo.fromJson(Map<String, dynamic> j) => Atajo(
    frase: j['frase'] as String,
    fraseOriginal: (j['frase_original'] as String?) ?? '',
    comando: j['comando'] as String,
    parametros: Map<String, dynamic>.from(
      (j['parametros'] as Map?) ?? const <String, dynamic>{},
    ),
    usos: (j['usos'] as num?)?.toInt() ?? 0,
  );

  Map<String, dynamic> toJson() => {
    'frase': frase,
    'frase_original': fraseOriginal,
    'comando': comando,
    'parametros': parametros,
    'usos': usos,
  };
}

final RegExp _puntuacion = RegExp(r'''[¿?¡!.,;:"'«»()\-]+''');
final RegExp _espacios = RegExp(r'\s+');

/// Normaliza una frase para comparar atajos: minúsculas, sin tildes, sin
/// signos y con espacios simples. «¿Qué hay pa' hoy?» → «que hay pa hoy».
String normalizarFrase(String texto) => normRuta(
  texto,
).replaceAll(_puntuacion, ' ').replaceAll(_espacios, ' ').trim();
