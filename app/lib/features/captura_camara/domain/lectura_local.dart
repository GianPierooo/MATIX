/// La cámara inteligente sin cerebro: a qué flujo va el texto de una foto y
/// cómo se vuelve tareas o eventos, con reglas fijas (sin IA ni red). Puro.
library;

import '../../../core/comandos/fechas_es.dart' show ahoraLima;
import '../../tareas/domain/captura_tarea.dart';
import 'destino_ocr.dart';
import 'estado_cuenta.dart' show pareceEstadoDeCuenta;
import 'evento_propuesto.dart';
import 'lector_recibo.dart' show pareceReciboOPago;
import 'tarea_propuesta.dart';

List<String> _lineas(String t) => [
  for (final l in t.split(RegExp(r'\r?\n')))
    if (l.trim().isNotEmpty) l.replaceAll(RegExp(r'\s+'), ' ').trim(),
];

// ── Clasificación ────────────────────────────────────────────────────────────

/// Recibo o Yape → finanzas; horario o fechas de sílabo → eventos; lista de
/// pendientes → tareas; lo demás, apunte (el catch-all que no pierde nada).
DestinoOcr clasificarCaptura(String texto) {
  if (texto.trim().isEmpty) return DestinoOcr.apunte;
  if (pareceReciboOPago(texto)) return DestinoOcr.recibo;
  final lineas = _lineas(texto);
  final conEvento = lineas.where((l) => _lecturaEvento(l, DateTime(2000)) != null).length;
  if (conEvento >= 2 && conEvento * 2 >= lineas.length) return DestinoOcr.eventos;
  final vinetas = lineas.where(_reVineta.hasMatch).length;
  if (vinetas >= 2 && vinetas * 2 >= lineas.length - 1) return DestinoOcr.tareas;
  return DestinoOcr.apunte;
}

/// Como [clasificarCaptura], pero antes mira si es un estado de cuenta o una
/// lista de movimientos (pasa sobre todo con PDF de bancos y tarjetas).
DestinoOcr clasificarDocumento(String texto, DateTime hoy) {
  if (pareceEstadoDeCuenta(texto, hoy)) return DestinoOcr.movimientos;
  return clasificarCaptura(texto);
}

/// Título y contenido para guardar un texto largo como apunte: el título es
/// [sugerido] (p. ej. el nombre del PDF sin «.pdf») o, si no hay, el primer
/// renglón con letras, cortado a 80 caracteres; el contenido es el texto
/// entero. Un texto de un solo renglón corto queda solo como título.
(String, String) tituloYCuerpo(String texto, {String? sugerido}) {
  final t = texto.trim();
  final lineas = _lineas(t);
  var titulo = (sugerido ?? '')
      .replaceAll(RegExp(r'\.pdf$', caseSensitive: false), '')
      .replaceAll(RegExp(r'[_]+'), ' ')
      .trim();
  if (titulo.isEmpty) {
    titulo = lineas.firstWhere(
      (l) => RegExp(r'[A-Za-zÁÉÍÓÚÑáéíóúñ]{2}').hasMatch(l),
      orElse: () => lineas.isEmpty ? 'Apunte' : lineas.first,
    );
  }
  if (titulo.length > 80) titulo = '${titulo.substring(0, 79).trimRight()}…';
  if (sugerido == null && lineas.length <= 1 && t.length <= 80) return (t, '');
  return (titulo, t);
}

/// Aviso para una foto cuyo texto pinta mal: casi vacío (borrosa, oscura o
/// con reflejo) o con más de una boleta. null si todo bien.
String? avisoFoto(String texto) {
  final t = texto.trim();
  if (t.isEmpty) return null; // la pantalla ya dice "no detecté texto"
  final utiles = RegExp(r'[A-Za-zÁÉÍÓÚÑáéíóúñ0-9]').allMatches(t).length;
  if (utiles < 12) {
    return 'Leí muy poco. Si la foto salió borrosa, oscura o con reflejo, '
        'tómala otra vez de frente y con más luz.';
  }
  final totales = RegExp(
    r'^\s*(?:importe\s+)?total(?:\s+a\s+pagar)?\b[^\n]*\d+[.,]\d{2}',
    caseSensitive: false,
    multiLine: true,
  ).allMatches(t).length;
  final rucs = RegExp(r'\bR\.?U\.?C\.?\s*:?\s*\d{11}\b', caseSensitive: false)
      .allMatches(t)
      .length;
  if (totales >= 2 && rucs >= 2) {
    return 'Parece que hay más de una boleta en la foto. Revisa el monto o '
        'toma una foto por boleta.';
  }
  return null;
}

// ── Tareas ───────────────────────────────────────────────────────────────────

final _reVineta = RegExp(
  r'^\s*(?:[-–•*·▪►✓✔☐☑□○●]|\[\s?[xX✓]?\s?\]|\(\s?\)|\d{1,2}[.)])\s*',
);

/// Una tarea por renglón (sin viñetas ni encabezados como «Pendientes:»;
/// en una lista con viñetas, solo los renglones con viñeta),
/// con su fecha si la dice («entregar informe el viernes»). Máximo 30.
List<TareaPropuesta> tareasDeTexto(String texto, DateTime ahora) {
  final out = <TareaPropuesta>[];
  final lineas = _lineas(texto);
  // Si la lista trae viñetas (2 o más), solo esos renglones son tareas: el
  // resto es el título o notas («Pendientes de la semana»).
  final conVineta = lineas.where((l) => _reVineta.hasMatch(l)).length;
  for (final l in lineas) {
    if (conVineta >= 2 && !_reVineta.hasMatch(l)) continue;
    final sin = l.replaceFirst(_reVineta, '').trim();
    if (sin.length < 3 || sin.endsWith(':')) continue;
    if (!RegExp(r'[A-Za-zÁÉÍÓÚÑáéíóúñ]{2}').hasMatch(sin)) continue;
    final c = interpretarCaptura(sin, ahora);
    if (c.titulo.isEmpty) continue;
    DateTime? vence;
    if (c.venceEn != null) {
      final p = ahoraLima(c.venceEn);
      vence = DateTime(p.year, p.month, p.day);
    }
    out.add(TareaPropuesta(titulo: c.titulo, venceEn: vence));
    if (out.length == 30) break;
  }
  return out;
}

// ── Eventos (horario o sílabo) ──────────────────────────────────────────────

const _dias = {
  'lunes': 1, 'lun': 1, 'martes': 2, 'mar': 2, 'miercoles': 3, 'mie': 3,
  'mier': 3, 'jueves': 4, 'jue': 4, 'viernes': 5, 'vie': 5, 'sabado': 6,
  'sab': 6, 'domingo': 7, 'dom': 7,
};
const _meses = {
  'enero': 1, 'febrero': 2, 'marzo': 3, 'abril': 4, 'mayo': 5, 'junio': 6,
  'julio': 7, 'agosto': 8, 'setiembre': 9, 'septiembre': 9, 'octubre': 10,
  'noviembre': 11, 'diciembre': 12,
};

final _reDia = RegExp(
  r'\b(lunes|lun|martes|mar|mi[eé]rcoles|mi[eé]r?|jueves|jue|viernes|vie|s[aá]bado|s[aá]b|domingo|dom)\b\.?',
  caseSensitive: false,
);
final _reHora = RegExp(r'(?<!\d)(\d{1,2})[:.h](\d{2})\s*(a\.?\s?m\.?|p\.?\s?m\.?)?', caseSensitive: false);
final _reFechaNum = RegExp(r'(?<![\d/])(\d{1,2})/(\d{1,2})(?:/(\d{2,4}))?(?![\d/])');
final _reFechaTexto = RegExp(
  r'\b(\d{1,2})\s+de\s+(enero|febrero|marzo|abril|mayo|junio|julio|agosto|se(?:p)?tiembre|octubre|noviembre|diciembre)(?:\s+(?:de|del)\s+(\d{4}))?',
  caseSensitive: false,
);

String _sinTilde(String s) => s
    .toLowerCase()
    .replaceAll('á', 'a')
    .replaceAll('é', 'e')
    .replaceAll('í', 'i')
    .replaceAll('ó', 'o')
    .replaceAll('ú', 'u');

String? _hhmm(RegExpMatch m) {
  var h = int.parse(m[1]!);
  final mm = int.parse(m[2]!);
  final mer = m[3]?.toLowerCase();
  if (mer != null && mer.startsWith('p') && h < 12) h += 12;
  if (mer != null && mer.startsWith('a') && h == 12) h = 0;
  if (h > 23 || mm > 59) return null;
  return '${h.toString().padLeft(2, '0')}:${mm.toString().padLeft(2, '0')}';
}

/// La fecha más próxima que no haya pasado (los sílabos miran adelante).
DateTime? _proxima(int dia, int mes, int? anio, DateTime hoy) {
  if (mes < 1 || mes > 12 || dia < 1) return null;
  var a = anio == null ? hoy.year : (anio < 100 ? 2000 + anio : anio);
  var f = DateTime(a, mes, dia);
  if (f.month != mes) return null;
  if (anio == null && f.isBefore(DateTime(hoy.year, hoy.month, hoy.day))) {
    a += 1;
    f = DateTime(a, mes, dia);
  }
  return f;
}

EventoPropuesto? _lecturaEvento(String linea, DateTime hoy) {
  final dias = <int>{
    for (final m in _reDia.allMatches(linea)) ?_dias[_sinTilde(m[1]!)],
  };
  final horas = [for (final m in _reHora.allMatches(linea)) ?_hhmm(m)];
  DateTime? fecha;
  final ft = _reFechaTexto.firstMatch(linea);
  if (ft != null) {
    fecha = _proxima(int.parse(ft[1]!), _meses[_sinTilde(ft[2]!)] ?? 0,
        ft[3] == null ? null : int.parse(ft[3]!), hoy);
  } else {
    final fn = _reFechaNum.firstMatch(linea);
    if (fn != null) {
      fecha = _proxima(int.parse(fn[1]!), int.parse(fn[2]!),
          fn[3] == null ? null : int.parse(fn[3]!), hoy);
    }
  }
  if (fecha == null && (dias.isEmpty || horas.isEmpty)) return null;

  var titulo = linea
      .replaceAll(_reFechaTexto, ' ')
      .replaceAll(_reFechaNum, ' ')
      .replaceAll(_reHora, ' ')
      .replaceAll(_reDia, ' ')
      .replaceFirst(_reVineta, '')
      .replaceAll(RegExp(r'\b(y|a|de|del|al|hasta|desde)\b(?=\s*[-–,|/]*\s*$)', caseSensitive: false), ' ')
      .replaceAll(RegExp(r'\s*[-–,|/]+\s*(?=[-–,|/]|$)'), ' ')
      .replaceAll(RegExp(r'^[\s\-–,|/:]+|[\s\-–,|/:]+$'), '')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  if (titulo.isEmpty) titulo = fecha != null ? 'Evento' : 'Clase';
  if (fecha != null) {
    return EventoPropuesto(
      tipo: TipoEventoPropuesto.unico,
      titulo: titulo,
      fecha: fecha,
      horaInicio: horas.isEmpty ? null : horas.first,
      horaFin: horas.length > 1 ? horas[1] : null,
    );
  }
  return EventoPropuesto(
    tipo: TipoEventoPropuesto.recurrente,
    titulo: titulo,
    diasSemana: dias,
    horaInicio: horas.first,
    horaFin: horas.length > 1 ? horas[1] : null,
  );
}

/// Clases recurrentes («Cálculo lunes y miércoles 8:00 - 10:00») y fechas
/// únicas («15/04 Parcial»). Los renglones sin día+hora ni fecha se omiten.
List<EventoPropuesto> eventosDeTexto(String texto, DateTime hoy) => [
  for (final l in _lineas(texto)) ?_lecturaEvento(l, hoy),
].take(40).toList();
