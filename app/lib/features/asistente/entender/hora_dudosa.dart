/// "El martes a las 7": ¿de la mañana o de la noche? Si lo que va a hacer lo
/// dice (una cena, el banco) se usa eso y queda a un toque la otra; si no,
/// la cosa sale marcada como dudosa para preguntarlo. Puro.
library;

import '../../../core/comandos/fechas_es.dart' show normFecha;
import '../conversar/asunto.dart';
import 'cosa.dart';

final _deNoche = RegExp(
  r'\b(?:cen(?:a|as|o|ar|amos)|fiestas?|tono|juerga|chelas?|chelitas?|cervezas?|tragos?|conciertos?|pichangas?|discoteca|bar|cine|pelicula|teatro|karaoke|previa|matrimonio|boda|quinceanero|serenata|lonche|noche)\b',
);
final _deManana = RegExp(
  r'\b(?:desayun[a-z]*|amanecer|despertar(?:me)?|levantar(?:me)?|colegio|nido)\b',
);

/// Atienden de día.
final _atienden = RegExp(
  '\\b(?:banco|agencia|bcp|bbva|interbank|scotiabank|clinica|hospital|posta|consultorio|doctora?|medic[oa]|dentista|odontolog[oa]|oculista|pediatra|analisis|sangre|ecografia|radiografia|vacuna(?:r(?:me|lo|la)?)?|mercado|ferreteria|imprenta|taller|veterinari[oa]|[a-z]+olog[oa]|gasfiter[oa]|electricista|tecnic[oa]|carpinter[oa]|cerrajer[oa]|albanil|mecanic[oa]|pintor|contador[a]?|abogad[oa]|notari[oa]|$oficinaDicha)\\b',
);
final _trabajo = RegExp(
  r'\b(?:trabajo|chamba|oficina|jef[ea]|clientes?|proveedor(?:es)?|entrevista|capacitacion|planta|almacen|obra)\b',
);

/// 'am', 'pm' o null si no hay cómo saberlo.
String? pistaDeMitad(String titulo, int h12, {Asunto? asunto}) {
  final n = normFecha(titulo);
  if (h12 >= 5 && h12 <= 11 && _deManana.hasMatch(n)) return 'am';
  if (h12 >= 6 && h12 != 12 && _deNoche.hasMatch(n)) return 'pm';
  if (h12 >= 7 && h12 <= 9 && (_atienden.hasMatch(n) || asunto == Asunto.tramite)) {
    return 'am';
  }
  if ((h12 == 8 || h12 == 9) && _trabajo.hasMatch(n)) return 'am';
  return null;
}

String mitadDe(DateTime d) => d.hour < 12 ? 'am' : 'pm';

/// Clave de lo aprendido para una hora en un tipo de asunto ("h7 reunion").
String claveMitad(DateTime d, Asunto a) =>
    'h${d.hour % 12 == 0 ? 12 : d.hour % 12} ${a.name}';

Asunto asuntoDeCosa(Cosa c) =>
    asuntoDe(c.titulo, tipo: c.tipo, conHora: c.conHora, dicho: c.texto);

/// Elige la mitad del día por la pista o deja la cosa marcada como dudosa.
Cosa resolverMitad(Cosa c) {
  final i = c.inicio, alt = c.alternativa;
  if (!c.conHora || i == null || alt == null || mitadDe(i) == mitadDe(alt)) {
    return c;
  }
  final h = i.hour % 12 == 0 ? 12 : i.hour % 12;
  final pista = pistaDeMitad(
    '${c.titulo} ${c.texto}',
    h,
    asunto: asuntoDeCosa(c),
  );
  if (pista != null) return pista == mitadDe(i) ? c : c.conLaOtra();
  final mismoDia = alt.year == i.year && alt.month == i.month && alt.day == i.day;
  return h >= 6 && h <= 9 && (mismoDia || c.recurrencia != null)
      ? c.copyWith(dudaHora: true)
      : c;
}

/// "7 de la mañana", "7:30 de la noche", "6 de la tarde".
String horaConMitad(DateTime d) =>
    '${horaSinMitad(d)} de la ${d.hour < 12
        ? 'mañana'
        : d.hour < 19
        ? 'tarde'
        : 'noche'}';

String horaSinMitad(DateTime d) =>
    '${d.hour % 12 == 0 ? 12 : d.hour % 12}${d.minute == 0 ? '' : ':${d.minute.toString().padLeft(2, '0')}'}';
