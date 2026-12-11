import '../../../core/comandos/ruta_rapida.dart' show normRuta;
import '../../nutricion/domain/comandos_nutricion.dart';

/// A qué área va lo que se escribe en la hoja del botón Matix.
enum TipoCaptura {
  tarea('Tarea'),
  evento('Evento'),
  gasto('Gasto'),
  comida('Comida'),
  agua('Agua'),
  apunte('Apunte');

  const TipoCaptura(this.etiqueta);
  final String etiqueta;
}

/// Palabras que suelen ser una cita con hora (van a la Agenda como evento,
/// no como tarea). Sin tildes, en minúsculas.
const _pistasEvento = <String>[
  'cita',
  'reunion',
  'dentista',
  'doctor',
  'medico',
  'clinica',
  'cumple',
  'cumpleanos',
  'llamada con',
  'almuerzo con',
  'cena con',
  'desayuno con',
  'cafe con',
  'partido',
  'vuelo',
  'viaje',
  'concierto',
  'entrevista',
  'misa',
  'boda',
  'evento',
  'junta',
  'clase de',
];

final _prefijoApunte = RegExp(
  r'^(anota(r|me)?|apunta(r|me)?|apunte|nota|idea)\b\s*[:,.-]?\s*',
);

/// Si el texto empieza con "anota:", "idea:", etc., devuelve lo que sigue;
/// si no, null.
String? textoDeApunte(String texto) {
  final t = texto.trim();
  final m = _prefijoApunte.firstMatch(normRuta(t));
  if (m == null) return null;
  final resto = t.substring(m.end).trim();
  return resto.isEmpty ? null : resto;
}

bool pareceEvento(String texto) {
  final n = normRuta(texto);
  return _pistasEvento.any(
    (p) => RegExp('(^|\\W)${RegExp.escape(p)}(\\W|\$)').hasMatch(n),
  );
}

/// Elige el área sin IA, con señales ya calculadas por los parsers de cada
/// sección: [nutricion] (de `detectarNutricion`), [hayMovimiento] (si
/// `parsearMovimiento` con verbo entendió un gasto o ingreso) y [conHora]
/// (si el parser de fechas encontró una hora). Ante la duda, Tarea: es lo
/// que menos se pierde y se cambia con un toque.
TipoCaptura tipoSugerido(
  String texto, {
  OrdenNutricion? nutricion,
  bool hayMovimiento = false,
  bool conHora = false,
}) {
  if (texto.trim().isEmpty) return TipoCaptura.tarea;
  if (textoDeApunte(texto) != null) return TipoCaptura.apunte;
  if (nutricion is OrdenAgua) return TipoCaptura.agua;
  if (nutricion is OrdenComer) return TipoCaptura.comida;
  if (hayMovimiento) return TipoCaptura.gasto;
  if (conHora && pareceEvento(texto)) return TipoCaptura.evento;
  return TipoCaptura.tarea;
}

final _hora = RegExp(
  r'(\ba\s+la?s?\s+\d)|(\b\d{1,2}(:\d{2})?\s*(am|pm|a\.\s?m|p\.\s?m|hrs?|h)\b)'
  r'|(\b\d{1,2}:\d{2}\b)|\b(mediodia|medianoche)\b',
);

/// Si el texto dice una hora ("a las 5", "5pm", "17:30").
bool mencionaHora(String texto) => _hora.hasMatch(normRuta(texto));
