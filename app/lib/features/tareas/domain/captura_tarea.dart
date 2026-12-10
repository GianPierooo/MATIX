import '../../../core/comandos/fechas_es.dart';

/// Captura rápida de tareas: "llamar a Ana mañana a las 5pm" se vuelve
/// título + vencimiento, sin IA, con el mismo parser de fechas del chat.
///
/// Si la hora no dice a. m. ni p. m. ("a las 5"), se supone la más común
/// (de 1 a 6, de la tarde; de 7 a 11, de la mañana; 12, mediodía) y se marca
/// [horaSupuesta] para que la pantalla muestre la otra opción a un toque.
class CapturaTarea {
  const CapturaTarea({
    required this.titulo,
    this.venceEn,
    this.horaSupuesta = false,
    this.alternativa,
  });

  final String titulo;

  /// Instante real (UTC) o null si no dijo fecha.
  final DateTime? venceEn;
  final bool horaSupuesta;

  /// La otra lectura de la hora (a. m. ↔ p. m.) cuando [horaSupuesta].
  final CapturaTarea? alternativa;
}

final _aLasN = RegExp(
  r'\ba\s+la?s?\s+(\d{1,2})(?::(\d{2}))?\b(?!\s*(?:a\.?\s?m|p\.?\s?m|de\s+la|del))',
  caseSensitive: false,
);
final _hoySolo = RegExp(r'\b(para\s+)?hoy\b', caseSensitive: false);

/// [ahora] es el instante real; el cálculo se hace en hora de Lima.
CapturaTarea interpretarCaptura(String texto, DateTime ahora) {
  final limpio = texto.trim();
  final pared = ahoraLima(ahora);
  if (limpio.isEmpty) return const CapturaTarea(titulo: '');

  CapturaTarea? leer(String t) {
    final r = parsear(t, pared);
    if (r == null) return null;
    final titulo = recortar(r.textoLimpio, ' ,.;:');
    if (titulo.isEmpty) return null;
    return CapturaTarea(titulo: titulo, venceEn: limaAInstante(r.fecha));
  }

  final directo = leer(limpio);
  if (directo != null) return directo;

  // "a las 5" sin meridiano: el parser no adivina; aquí suponemos y avisamos.
  final m = _aLasN.firstMatch(limpio);
  if (m != null) {
    final h = int.parse(m.group(1)!);
    if (h >= 1 && h <= 12) {
      final pmPrimero = h <= 6 || h == 12;
      String con(String mer) =>
          limpio.replaceRange(m.start, m.end, '${m.group(0)}$mer');
      final a = leer(con(pmPrimero ? 'pm' : 'am'));
      final b = leer(con(pmPrimero ? 'am' : 'pm'));
      if (a != null) {
        return CapturaTarea(
          titulo: a.titulo,
          venceEn: a.venceEn,
          horaSupuesta: true,
          alternativa: b == null
              ? null
              : CapturaTarea(
                  titulo: b.titulo,
                  venceEn: b.venceEn,
                  horaSupuesta: true,
                ),
        );
      }
    }
  }

  // "comprar pan hoy": sin hora, para el final del día.
  final hoy = _hoySolo.firstMatch(limpio);
  if (hoy != null) {
    final titulo = recortar(
      limpio
          .replaceRange(hoy.start, hoy.end, '')
          .replaceAll(RegExp(r'\s+'), ' '),
      ' ,.;:',
    );
    if (titulo.isNotEmpty) {
      final fin = limaAInstante(
        DateTime.utc(pared.year, pared.month, pared.day, 23, 59),
      );
      if (fin.isAfter(ahora)) return CapturaTarea(titulo: titulo, venceEn: fin);
    }
  }

  return CapturaTarea(titulo: limpio);
}
