import 'entender.dart';

/// El reconocedor del teléfono da varias versiones de lo que oyó ("haste 20
/// en taxi", "gasté 20 en taxi"). Se queda la que mejor se entiende; si
/// empatan, la que el teléfono puso primero.
String mejorAlternativa(List<String> versiones, DateTime ahora) {
  final vs = <String>[
    for (final v in versiones)
      if (v.trim().isNotEmpty) v.trim(),
  ];
  if (vs.length < 2) return vs.firstOrNull ?? '';
  var mejor = vs.first;
  var nota = _nota(mejor, ahora);
  for (final v in vs.skip(1).take(5)) {
    // Una versión mucho más corta se comió algo de lo que dijo.
    if (v.split(' ').length < vs.first.split(' ').length - 1) continue;
    final n = _nota(v, ahora);
    if (n > nota) {
      mejor = v;
      nota = n;
    }
  }
  return mejor;
}

/// De 0 a 1: qué parte de lo dicho quedó clara.
double _nota(String texto, DateTime ahora) {
  final cs = entender(texto, ahora);
  if (cs.isEmpty) return 0;
  return cs.where((c) => c.segura && c.titulo.isNotEmpty).length / cs.length;
}
