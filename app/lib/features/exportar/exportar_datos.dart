import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/supabase/supabase_base.dart';
import '../hoy/domain/hoy.dart';

/// Tablas con lo tuyo que entran en el archivo de exportación.
const tablasExportables = [
  'tareas',
  'eventos',
  'proyectos',
  'arbol_nodos',
  'apuntes',
  'categorias',
  'cierres_dia',
  'movimientos',
  'fin_cuentas',
  'fin_categorias',
  'fin_programados',
  'fin_presupuestos',
  'fin_deudas',
  'fin_deuda_abonos',
  'nutri_perfil',
  'nutri_registros',
  'nutri_agua',
  'nutri_peso',
  'nutri_plan',
  'nutri_guardadas',
  'nutri_guardada_items',
  'nutri_habitos',
  'nutri_habito_checks',
  'cursos',
  'sesiones_clase',
  'evaluaciones',
];

/// Arma el JSON con todas las tablas (una tabla que falla queda fuera, no
/// corta la exportación).
String armarExportacion(Map<String, List<dynamic>> datos, DateTime cuando) =>
    const JsonEncoder.withIndent('  ').convert({
      'app': 'Matix',
      'exportado_en': cuando.toUtc().toIso8601String(),
      'tablas': datos,
    });

/// Descarga todo de Supabase y deja que elijas dónde guardar el archivo.
Future<void> exportarDatos(BuildContext context, WidgetRef ref) async {
  final messenger = ScaffoldMessenger.of(context);
  messenger.showSnackBar(
    const SnackBar(content: Text('Juntando tus datos...')),
  );
  final db = ref.read(supabaseClientProvider);
  final datos = <String, List<dynamic>>{};
  for (final t in tablasExportables) {
    try {
      datos[t] = await db.from(t).select();
    } catch (_) {
      // Tabla que no existe o no se pudo leer: se omite.
    }
  }
  final l = pared(DateTime.now());
  final nombre =
      'matix-${l.year}-${l.month.toString().padLeft(2, '0')}-'
      '${l.day.toString().padLeft(2, '0')}.json';
  try {
    final ruta = await FilePicker.platform.saveFile(
      dialogTitle: 'Guardar tus datos',
      fileName: nombre,
      bytes: Uint8List.fromList(
        utf8.encode(armarExportacion(datos, DateTime.now())),
      ),
    );
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          ruta == null
              ? 'No se guardó el archivo.'
              : 'Listo, guardé $nombre con ${datos.length} tablas.',
        ),
      ),
    );
  } catch (_) {
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      const SnackBar(content: Text('No pude guardar el archivo.')),
    );
  }
}
