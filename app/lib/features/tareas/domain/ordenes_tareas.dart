/// Órdenes sobre tareas EXISTENTES dichas en lenguaje natural, sin IA
/// (Plan_Sin_Servidor, Fase 1.4/1.5): "completa la tarea pagar la luz",
/// "ya hice comprar pan", "mueve el dentista para el viernes 4pm", "borra la
/// tarea X", "restaura la tarea X".
///
/// PURO (sin BD ni reloj): detecta la orden y busca candidatas por título. El
/// que ejecuta (el chat local) decide qué hacer con 0, 1 o varias candidatas.
/// Igual que la ruta rápida: ante la duda, `null` (nunca adivina).
library;

import 'package:matix/core/formatos.dart';
import '../../../core/comandos/fechas_es.dart' as fechas;
import '../../../core/comandos/ruta_rapida.dart' show normRuta;
import 'tarea.dart';

enum AccionTarea { completar, reabrir, mover, borrar, restaurar }

class OrdenTarea {
  const OrdenTarea(
    this.accion,
    this.consulta, {
    this.nuevaFecha,
    this.fechaAmbigua = false,
  });

  final AccionTarea accion;

  /// Lo que identifica a la tarea ("pagar la luz"), tal como lo dijo.
  final String consulta;

  /// Solo para [AccionTarea.mover]: hora de pared de Lima.
  final DateTime? nuevaFecha;

  /// [AccionTarea.mover] con una fecha que no se pudo resolver sin adivinar.
  final bool fechaAmbigua;

  @override
  String toString() =>
      'OrdenTarea($accion, "$consulta", $nuevaFecha, ambigua=$fechaAmbigua)';
}

const String _objeto = r'\s+(?:(?:la|el|mi)\s+)?(?:tarea\s+)?(?:de\s+)?(.+?)';

final Map<AccionTarea, RegExp> _patrones = {
  AccionTarea.completar: RegExp(
    r'^(?:ya\s+)?(?:complete|completa|completar|marca|marcar|termine|hice|'
    r'tacha|tachar|cumpli)'
    '$_objeto'
    r'(?:\s+como\s+(?:hecha|hecho|completada|completado|lista|listo))?$',
  ),
  AccionTarea.reabrir: RegExp(
    '^(?:reabre|reabrir|desmarca|desmarcar)$_objeto\$',
  ),
  AccionTarea.borrar: RegExp('^(?:borra|borrar|elimina|eliminar)$_objeto\$'),
  AccionTarea.restaurar: RegExp(
    '^(?:restaura|restaurar|recupera|recuperar)$_objeto\$',
  ),
  AccionTarea.mover: RegExp(
    r'^(?:mueve|mover|pasa|pasar|pospon|posponer|reprograma|reprogramar|'
    r'cambia|cambiar)'
    '$_objeto\$',
  ),
};

/// Detecta una orden sobre una tarea existente. [ahora]: hora de pared de
/// Lima (solo se usa para mover).
OrdenTarea? detectarOrdenTarea(String mensaje, DateTime ahora) {
  final norm = fechas.recortar(normRuta(mensaje), ' .!?¡¿"\'');
  if (norm.isEmpty) return null;
  for (final e in _patrones.entries) {
    final m = e.value.firstMatch(norm);
    if (m == null) continue;
    final resto = m.group(1)!.trim();
    if (resto.isEmpty) return null;
    if (e.key != AccionTarea.mover) {
      // "marca X para mañana" no es completar: trae fecha → no adivinamos.
      if (fechas.haySenalDeFecha(resto) && e.key == AccionTarea.completar) {
        return null;
      }
      return OrdenTarea(e.key, resto);
    }
    final r = fechas.parsear(resto, ahora);
    if (r == null) {
      if (!fechas.haySenalDeFecha(resto)) return null; // "cambia X" sin fecha
      return OrdenTarea(
        AccionTarea.mover,
        _sinConectorFinal(resto),
        fechaAmbigua: true,
      );
    }
    final consulta = _sinConectorFinal(r.textoLimpio);
    if (consulta.isEmpty) return null;
    return OrdenTarea(AccionTarea.mover, consulta, nuevaFecha: r.fecha);
  }
  return null;
}

final RegExp _conectorFinal = RegExp(
  r'\s+(?:para|a|al|hasta|en)(?:\s+(?:el|la))?$',
);

String _sinConectorFinal(String s) => s.replaceFirst(_conectorFinal, '').trim();

String _clave(String s) => normRuta(
  s,
).replaceAll(RegExp(r'[^a-z0-9 ]'), ' ').replaceAll(RegExp(r'\s+'), ' ').trim();

const Set<String> _vacias = {
  'el',
  'la',
  'los',
  'las',
  'de',
  'del',
  'a',
  'al',
  'y',
  'en',
  'un',
  'una',
  'mi',
  'que',
  'con',
  'por',
  'para',
};

/// Tareas cuyo título encaja con [consulta], de la más a la menos precisa:
/// igual → contiene la frase → contiene todas sus palabras. Devuelve solo el
/// nivel más preciso que tenga resultados.
List<Tarea> buscarTareas(Iterable<Tarea> tareas, String consulta) {
  final q = _clave(consulta);
  if (q.isEmpty) return const [];
  final lista = tareas.toList(growable: false);
  final iguales = lista.where((t) => _clave(t.titulo) == q).toList();
  if (iguales.isNotEmpty) return iguales;
  final contienen = lista.where((t) => _clave(t.titulo).contains(q)).toList();
  if (contienen.isNotEmpty) return contienen;
  final palabras = q
      .split(' ')
      .where((p) => p.length > 2 && !_vacias.contains(p))
      .toList();
  if (palabras.isEmpty) return const [];
  return lista.where((t) {
    final tit = _clave(t.titulo).split(' ').toSet();
    return palabras.every(tit.contains);
  }).toList();
}

const List<String> _diasSemana = [
  'lunes',
  'martes',
  'miércoles',
  'jueves',
  'viernes',
  'sábado',
  'domingo',
];
const List<String> _mesesNombre = [
  'enero',
  'febrero',
  'marzo',
  'abril',
  'mayo',
  'junio',
  'julio',
  'agosto',
  'setiembre',
  'octubre',
  'noviembre',
  'diciembre',
];

/// "hoy a las 3 p. m.", "mañana a las 9 a. m.", "el viernes 10 de julio a las
/// 3:30 p. m.". Ambas fechas en hora de pared de Lima.
String fraseFecha(DateTime pared, DateTime ahora) {
  final dia = DateTime.utc(pared.year, pared.month, pared.day);
  final hoy = DateTime.utc(ahora.year, ahora.month, ahora.day);
  final dif = dia.difference(hoy).inDays;
  final String cuando;
  if (dif == 0) {
    cuando = 'hoy';
  } else if (dif == 1) {
    cuando = 'mañana';
  } else {
    cuando =
        'el ${_diasSemana[pared.weekday - 1]} ${pared.day} de '
        '${_mesesNombre[pared.month - 1]}'
        '${pared.year != ahora.year ? ' de ${pared.year}' : ''}';
  }
  final h12 = pared.hour % 12 == 0 ? 12 : pared.hour % 12;
  final mm = pared.minute == 0
      ? ''
      : ':${pared.minute.toString().padLeft(2, '0')}';
  final suf = sufijoMatix(pared.hour);
  final art = h12 == 1 ? 'a la' : 'a las';
  return '$cuando $art $h12$mm $suf';
}

/// "a, b y c" (como `_unir_es` del cerebro).
String unirEs(List<String> items) {
  if (items.isEmpty) return '';
  if (items.length == 1) return items.first;
  return '${items.sublist(0, items.length - 1).join(', ')} y ${items.last}';
}
