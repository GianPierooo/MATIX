/// A qué noche pertenece cada par de avisos de la rutina (puro, sin plugins),
/// para silenciar la de esta noche cuando marcas "Me voy a dormir" desde el
/// widget, el panel rápido, un atajo o Siri, aunque no haya red.
library;

/// "yyyy-MM-dd" de una noche (día de pared en Lima guardado como UTC).
String diaIso(DateTime dia) =>
    '${dia.year.toString().padLeft(4, '0')}-'
    '${dia.month.toString().padLeft(2, '0')}-'
    '${dia.day.toString().padLeft(2, '0')}';

/// Lo que se guarda al programar: las noches de la rutina en orden (k = 0, 1).
String escribirNochesRutina(List<DateTime> noches) =>
    noches.map(diaIso).join(',');

/// Qué noches de la rutina (k) son [dia]. `null` si nunca se guardó (una
/// versión vieja programó la rutina): el que llama decide qué hacer.
List<int>? nochesRutinaDe(String? guardado, DateTime dia) {
  if (guardado == null || guardado.isEmpty) return null;
  final buscado = diaIso(dia);
  final partes = guardado.split(',');
  return [
    for (var k = 0; k < partes.length; k++)
      if (partes[k] == buscado) k,
  ];
}
