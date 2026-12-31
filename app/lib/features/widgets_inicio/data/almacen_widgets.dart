/// Dónde vive la foto de los widgets: UNA sola clave ([kClaveFoto]) con todo
/// en JSON.
///
/// Antes cada dato era una clave aparte, y `home_widget` escribe el archivo
/// completo en el hilo principal por cada una (unas 90 veces por publicación).
/// Ahora es una escritura, y ninguna si la foto no cambió. El nativo lee de
/// aquí y, si no está (recién actualizado), de las claves sueltas viejas.
library;

import 'dart:convert' show jsonDecode, jsonEncode;

import 'package:home_widget/home_widget.dart';

const kClaveFoto = 'foto';

/// [actual] con lo de [parte] encima, o `null` si nada cambió. PURO.
String? fundirFoto(String? actual, Map<String, String> parte) {
  final foto = leerFoto(actual);
  var cambio = false;
  for (final e in parte.entries) {
    if (foto[e.key] == e.value) continue;
    foto[e.key] = e.value;
    cambio = true;
  }
  return cambio ? jsonEncode(foto) : null;
}

/// La foto guardada; vacía si no hay o está dañada. PURO.
Map<String, String> leerFoto(String? s) {
  if (s == null || s.isEmpty) return {};
  try {
    final m = jsonDecode(s);
    if (m is! Map) return {};
    return {for (final e in m.entries) '${e.key}': '${e.value}'};
  } catch (_) {
    return {};
  }
}

/// Guarda lo que cambió. `true` si hubo algo que guardar (hay que repintar).
Future<bool> guardarFoto(Map<String, String> parte) async {
  String? actual;
  try {
    actual = await HomeWidget.getWidgetData<String>(kClaveFoto);
  } catch (_) {}
  final nueva = fundirFoto(actual, parte);
  if (nueva == null) return false;
  await HomeWidget.saveWidgetData<String>(kClaveFoto, nueva);
  return true;
}
