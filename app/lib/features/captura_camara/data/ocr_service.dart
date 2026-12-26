import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';

import '../domain/renglones.dart';

/// OCR on-device con ML Kit (Capa 7-A).
///
/// Envuelve el `TextRecognizer` de ML Kit para que el resto de la
/// feature no dependa del SDK directamente. El reconocimiento corre
/// **local en el teléfono** con el modelo latino empaquetado: la
/// imagen nunca sale del dispositivo. Es el único OCR de la app: lo
/// usan las fotos y las páginas escaneadas de un PDF.
///
/// El `TextRecognizer` reserva recursos nativos; hay que cerrarlo con
/// [dispose] cuando ya no se usa (lo hace el provider vía `onDispose`).
class OcrService {
  OcrService({TextRecognizer? recognizer})
      : _recognizer =
            recognizer ?? TextRecognizer(script: TextRecognitionScript.latin);

  final TextRecognizer _recognizer;

  /// Extrae el texto de la imagen en [rutaImagen], por renglones en orden de
  /// lectura: ML Kit entrega bloques (en una tabla, columna por columna), así
  /// que se rearman las filas con la posición de cada renglón y, si la foto
  /// está girada, se endereza antes. Vacía si no hay texto (no lanza: eso
  /// es un resultado válido que la UI traduce a "escribe a mano").
  Future<String> extraerTexto(String rutaImagen) async {
    final entrada = InputImage.fromFilePath(rutaImagen);
    final reconocido = await _recognizer.processImage(entrada);
    final fragmentos = <Fragmento>[];
    final direcciones = <(double, double)>[];
    for (final bloque in reconocido.blocks) {
      for (final linea in bloque.lines) {
        final b = linea.boundingBox;
        fragmentos.add(Fragmento(linea.text, b.left, b.top, b.width, b.height));
        final es = linea.elements;
        if (es.length >= 2) {
          final a = es.first.boundingBox.center;
          final z = es.last.boundingBox.center;
          direcciones.add((z.dx - a.dx, z.dy - a.dy));
        }
      }
    }
    if (fragmentos.isEmpty) return reconocido.text.trim();
    final giro = giroDominante(direcciones);
    return reconstruirTexto(enderezar(fragmentos, giro)).trim();
  }

  Future<void> dispose() => _recognizer.close();
}
