/// "Dividir en pasos" de una tarea, programado y sin IA: propone pasos solo
/// si el tipo de tarea tiene plantilla (`pasosPara` del asistente) y si no,
/// deja la lista vacía para escribirlos rápido. Nunca inventa. Puro.
library;

import '../../asistente/conversar/pasos.dart' show editarPasos, pasosPara;

/// Los pasos de la plantilla que le toca a [titulo] (y su [nota]), o null
/// si no hay plantilla para ese tipo de tarea.
List<String>? plantillaDePasos(String titulo, {String? nota}) {
  final generico = pasosPara('');
  for (final texto in [
    titulo,
    if (nota != null && nota.trim().isNotEmpty) '$titulo $nota',
  ]) {
    final p = pasosPara(texto);
    if (!_iguales(p, generico)) return p;
  }
  return null;
}

/// Lo que se escribe en "Agrega un paso": un cambio a la lista ("quita el
/// segundo", "cambia el 1 por llamar al banco") o pasos nuevos; varios a la
/// vez separados por saltos de línea o punto y coma.
List<String> agregarALosPasos(List<String> pasos, String escrito) {
  final t = escrito.trim();
  if (t.isEmpty) return pasos;
  final cambio = editarPasos(pasos, t);
  if (cambio != null) return cambio;
  return [
    ...pasos,
    for (final p in t.split(RegExp(r'[\n;]+')))
      if (p.trim().isNotEmpty) _mayuscula(p.trim()),
  ];
}

String _mayuscula(String s) => s[0].toUpperCase() + s.substring(1);

bool _iguales(List<String> a, List<String> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}
