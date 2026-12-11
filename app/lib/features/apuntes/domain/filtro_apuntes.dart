import 'apunte.dart';

String _norm(String s) => s
    .toLowerCase()
    .replaceAll('á', 'a')
    .replaceAll('é', 'e')
    .replaceAll('í', 'i')
    .replaceAll('ó', 'o')
    .replaceAll('ú', 'u');

/// Las etiquetas que usan tus apuntes, de la más usada a la menos.
List<String> etiquetasDe(Iterable<Apunte> apuntes) {
  final cuenta = <String, int>{};
  for (final a in apuntes) {
    for (final e in a.etiquetas) {
      cuenta[e] = (cuenta[e] ?? 0) + 1;
    }
  }
  final l = cuenta.keys.toList()
    ..sort((a, b) {
      final c = cuenta[b]!.compareTo(cuenta[a]!);
      return c != 0 ? c : a.compareTo(b);
    });
  return l;
}

/// Filtra por texto (título, contenido o etiqueta, sin tildes) y por
/// etiqueta (null = todas).
List<Apunte> filtrarApuntes(
  Iterable<Apunte> apuntes, {
  String texto = '',
  String? etiqueta,
}) {
  final q = _norm(texto.trim());
  return apuntes.where((a) {
    if (etiqueta != null && !a.etiquetas.contains(etiqueta)) return false;
    if (q.isEmpty) return true;
    return _norm(a.titulo).contains(q) ||
        _norm(a.contenido).contains(q) ||
        a.etiquetas.any((e) => _norm(e).contains(q));
  }).toList();
}
