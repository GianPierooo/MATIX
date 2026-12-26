import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../data/lector_pdf_service.dart';

import '../../../core/error_amable.dart';
import 'lectura_pdf_screen.dart';

/// Abre el selector de archivos del teléfono (solo PDF) y, si elige uno, lo
/// lee en el teléfono con [LecturaPdfScreen]. El selector deja una copia en
/// el temporal de la app, que se borra al terminar de leer.
Future<void> elegirYLeerPdf(BuildContext context) async {
  FilePickerResult? r;
  try {
    r = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['pdf'],
      withData: false,
    );
  } catch (e) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('No pude abrir tus archivos. ${explicarError(e)}')),
    );
    return;
  }
  if (r == null || r.files.isEmpty || !context.mounted) return; // canceló
  final f = r.files.first;
  await abrirPdf(context, ruta: f.path ?? '', nombre: f.name);
}

/// Lleva a leer el PDF en [ruta] (una copia temporal nuestra).
Future<void> abrirPdf(
  BuildContext context, {
  required String ruta,
  required String nombre,
}) {
  return Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => LecturaPdfScreen(ruta: ruta, nombre: nombre),
    ),
  );
}

/// Nombre a mostrar de una ruta de archivo, sin la carpeta.
String nombreDePdf(String ruta) {
  final base = ruta.split(RegExp(r'[\\/]')).last.trim();
  if (base.isEmpty || base == 'MUY_PESADO') return 'Documento';
  return base;
}

/// Escucha los PDF que llegan de otra app (Compartir o Abrir con Matix), con
/// la app abierta o al abrirla por uno, y los lleva a leer con [navegador].
/// Lo llama `main.dart` una vez al arrancar.
Future<void> escucharPdfsCompartidos(
  LectorPdfService lector,
  GlobalKey<NavigatorState> navegador,
) async {
  Future<void> abrir(String ruta) async {
    // Al abrir la app por un PDF el navegador puede no estar listo aún.
    for (var i = 0; i < 20 && navegador.currentState == null; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 150));
    }
    final nav = navegador.currentState;
    if (nav == null) return;
    nav.push(
      MaterialPageRoute<void>(
        builder: (_) => LecturaPdfScreen(ruta: ruta, nombre: nombreDePdf(ruta)),
      ),
    );
  }

  lector.escuchar((ruta) => abrir(ruta));
  final inicial = await lector.recibidoInicial();
  if (inicial != null) await abrir(inicial);
}
