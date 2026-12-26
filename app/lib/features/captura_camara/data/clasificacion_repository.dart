import '../../../core/comandos/fechas_es.dart' show ahoraLima;
import '../domain/destino_ocr.dart';
import '../domain/lectura_local.dart';

/// Clasifica el texto de una captura (OCR en el teléfono) en uno de los tres
/// destinos de la cámara inteligente: tareas, eventos o apunte. Ante duda,
/// apunte. La imagen no sale del teléfono.
abstract class ClasificacionRepository {
  Future<DestinoOcr> clasificar(String texto);
}

/// la misma decisión con reglas fijas ([clasificarCaptura]).
class ClasificacionLocal implements ClasificacionRepository {
  const ClasificacionLocal();
  @override
  Future<DestinoOcr> clasificar(String texto) async =>
      clasificarDocumento(texto, ahoraLima(DateTime.now()));
}
