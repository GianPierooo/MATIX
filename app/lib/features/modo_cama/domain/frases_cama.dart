/// Lo poco que el Modo cama entiende por su cuenta, antes de pasarle la frase
/// al asistente de siempre: cerrar la conversación, "me voy a dormir" y el
/// cierre del día hablado. Todo lo demás (agenda, tareas, confirmar con "sí"
/// o "no") lo entiende el asistente; aquí no se duplica.
library;

/// Minúsculas, sin tildes ni signos, espacios simples.
String planoCama(String s) {
  const de = 'áéíóúüñ';
  const a = 'aeiouun';
  final b = StringBuffer();
  for (final r in s.toLowerCase().runes) {
    final c = String.fromCharCode(r);
    final i = de.indexOf(c);
    b.write(i >= 0 ? a[i] : c);
  }
  return b
      .toString()
      .replaceAll(RegExp(r'[^a-z0-9 ]'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
}

/// "Oye Matix, ..." / "Matix ..." al inicio no cuenta.
String sinLlamadoCama(String plano) =>
    plano.replaceFirst(RegExp(r'^(?:oye |hola |ey )?matix\b ?'), '').trim();

enum IntencionCama {
  /// "gracias", "eso es todo": se calla y espera otro toque.
  cerrar,

  /// "me voy a dormir": registra la noche y oscurece.
  meVoyADormir,

  /// "hagamos el cierre del día": 3 cosas que sí hice y descarga mental.
  cierreDelDia,

  /// Lo demás va al asistente.
  asistente,
}

final _reCerrar = RegExp(
  r'^(?:(?:ya |ok |bueno |listo |no )?(?:muchas )?gracias(?: matix)?|eso (?:es|seria|era) todo(?: gracias)?|nada mas(?: gracias)?|ya esta(?: gracias)?|chau|adios|hasta luego|(?:ya )?no (?:nada|gracias))$',
);
final _reDormir = RegExp(
  r'^(?:(?:ya|bueno|listo|ok|chau|ya chau|bueno chau) )?(?:me voy a (?:dormir|acostar|la cama)|me (?:voy|fui) a dormir|me (?:acuesto|duermo)|ya me (?:acuesto|duermo)|a dormir|hora de dormir|buenas noches|hasta manana)(?: matix)?(?: ya| nomas)?$',
);
final _reCierre = RegExp(
  r'\b(?:cierre del dia|cerrar (?:el )?dia|cerremos (?:el )?dia|hagamos el cierre|hacer el cierre|mi cierre)\b',
);

IntencionCama intencionCama(String dicho) {
  final n = sinLlamadoCama(planoCama(dicho));
  if (n.isEmpty) return IntencionCama.cerrar;
  if (_reCerrar.hasMatch(n)) return IntencionCama.cerrar;
  if (_reDormir.hasMatch(n)) return IntencionCama.meVoyADormir;
  if (_reCierre.hasMatch(n)) return IntencionCama.cierreDelDia;
  return IntencionCama.asistente;
}

/// Respuesta a "¿lo guardo?" del cierre del día. null = no quedó claro (no
/// se guarda: se vuelve a preguntar una vez y si sigue sin quedar claro, no).
bool? siONoCama(String dicho) {
  final n = sinLlamadoCama(planoCama(dicho));
  if (RegExp(
    r'^(?:no|no gracias|mejor no|no lo guardes|dejalo|olvidalo|cancela(?:lo)?)$',
  ).hasMatch(n)) {
    return false;
  }
  if (RegExp(
    r'^(?:si|si por favor|dale|ya|ok|okey|claro|listo|guardalo|guarda|si guardalo|correcto|esta bien|perfecto)$',
  ).hasMatch(n)) {
    return true;
  }
  return null;
}

/// "Comí bien, avancé la tesis y fui al gym" → tres cosas. Corta en comas,
/// "y" y "también"; descarta lo vacío. Como mucho 5.
List<String> cosasDelCierre(String dicho) {
  final t = dicho
      .replaceAll(
        RegExp(
          r'\s+(?:y|e|tambi[eé]n|adem[aá]s|luego)\s+',
          caseSensitive: false,
        ),
        ',',
      )
      .split(RegExp(r'[,;.]'))
      .map((s) => s.trim())
      .where((s) => s.length > 1)
      .toList();
  return t.take(5).map((s) => s[0].toUpperCase() + s.substring(1)).toList();
}

/// En pantalla, la plata va oculta por defecto: "S/ 120.50", "120 soles",
/// "US$ 30" se ven como "S/ •••". La voz no cambia.
String ocultarPlata(String texto) => texto
    .replaceAll(
      RegExp(r'(?:US\$|S/\.?|\$)\s?\d[\d.,]*', caseSensitive: false),
      'S/ •••',
    )
    .replaceAll(
      RegExp(
        r'\b\d[\d.,]*\s?(?:soles|sol|d[oó]lares|lucas)\b',
        caseSensitive: false,
      ),
      'S/ •••',
    );
