import '../../../api/matix_client.dart';
import '../../apuntes/data/apuntes_repository.dart';

/// Ítem recién creado por la captura rápida desde "Tu día" / Inicio.
///
/// Lo devuelve `POST /api/v1/matix/capturar-apunte`: el cerebro CLASIFICA el
/// texto entre **tarea** (acción / pendiente) o **apunte** (idea / nota), y
/// guarda en BD el correcto. NUNCA crea evento desde aquí (los eventos solo
/// vienen por la ruta explícita con hora fija del usuario).
class ApunteCapturado {
  const ApunteCapturado({
    required this.tipo,
    required this.id,
    required this.titulo,
    required this.etiquetas,
    required this.general,
    this.proyectoNombre,
    this.cursoNombre,
  });

  /// 'tarea' o 'apunte'. Define qué snackbar mostrar y qué providers refrescar.
  final String tipo;
  final String id;
  final String titulo;
  final List<String> etiquetas;
  final bool general;
  final String? proyectoNombre;
  final String? cursoNombre;

  bool get esTarea => tipo == 'tarea';

  /// Frase de una línea para el snackbar de confirmación.
  String get destinoLabel {
    if (esTarea) {
      if (proyectoNombre != null && proyectoNombre!.isNotEmpty) {
        return 'Lo metí como tarea en $proyectoNombre';
      }
      return 'Lo metí como tarea';
    }
    if (proyectoNombre != null && proyectoNombre!.isNotEmpty) {
      return 'Guardado en proyecto $proyectoNombre';
    }
    if (cursoNombre != null && cursoNombre!.isNotEmpty) {
      return 'Guardado en el curso $cursoNombre';
    }
    return 'Guardado como apunte general';
  }

  factory ApunteCapturado.fromJson(Map<String, dynamic> j) {
    return ApunteCapturado(
      tipo: (j['tipo'] as String?) ?? 'apunte',
      id: j['id'].toString(),
      titulo: (j['titulo'] as String?) ?? '',
      etiquetas: (j['etiquetas'] as List? ?? const [])
          .map((e) => e.toString())
          .toList(growable: false),
      general: (j['general'] as bool?) ?? true,
      proyectoNombre: j['proyecto_nombre'] as String?,
      cursoNombre: j['curso_nombre'] as String?,
    );
  }
}

/// Wrapper sobre `POST /api/v1/matix/capturar-apunte`.
///
/// Recibe un texto ya transcrito (Whisper) y lo guarda como apunte
/// clasificado en una sola pasada, SIN abrir el chat de Matix. La
/// clasificación (a qué proyecto/curso pertenece) la decide el
/// cerebro; este repo solo traduce el JSON.
class CapturaApunteRepository {
  CapturaApunteRepository(this._client);
  final MatixClient _client;

  /// Guarda `texto` como apunte. Lanza `MatixApiException` si el
  /// cerebro falla (503 si falta OPENAI_API_KEY, 502 si el modelo o
  /// la tool fallaron). El caller NO debe crear nada si esto lanza:
  /// así no quedan apuntes huérfanos.
  Future<ApunteCapturado> capturar(String texto) async {
    final j = await _client.post('/api/v1/matix/capturar-apunte', {
      'texto': texto,
    });
    return ApunteCapturado.fromJson(j);
  }
}

/// Captura rápida SIN cerebro: guarda el texto tal cual como apunte general
/// en Supabase (vía el repo de apuntes). Determinista, sin IA.
class CapturaApunteLocal implements CapturaApunteRepository {
  CapturaApunteLocal(this._apuntes);
  final ApuntesRepository _apuntes;

  /// Sin cerebro no hay cliente HTTP: nunca se usa.
  @override
  MatixClient get _client =>
      throw UnsupportedError('La captura local no usa el cerebro');

  @override
  Future<ApunteCapturado> capturar(String texto) async {
    final a = await _apuntes.crear(titulo: texto.trim());
    return ApunteCapturado(
      tipo: 'apunte',
      id: a.id,
      titulo: a.titulo,
      etiquetas: const [],
      general: true,
    );
  }
}
