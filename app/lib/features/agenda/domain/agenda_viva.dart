/// Agenda más clara y viva (pedido del 26-dic): de qué tipo es cada bloque,
/// qué está pasando ahora y qué viene, qué texto lleva un hueco, qué tarea
/// cabe en él y qué eventos son rutinas que se repiten. Todo puro: la hora
/// llega como parámetro.
library;

import 'package:matix/core/formatos.dart';

import '../../eventos/domain/evento.dart';
import '../../eventos/domain/titulo_visible.dart';
import '../../hoy/domain/hoy.dart';
import '../../tareas/domain/tarea.dart';
import 'linea_tiempo.dart';

// ── Tipo de bloque ──────────────────────────────────────────────────────

/// De qué va un bloque, para darle color e ícono (siempre con ícono, nunca
/// solo color).
enum TipoBloque {
  trabajo('Trabajo'),
  estudio('Estudio'),
  salud('Salud y deporte'),
  comida('Comida'),
  descanso('Descanso'),
  sueno('Sueño'),
  social('Gente'),
  personal('Personal'),
  tarea('Tarea');

  const TipoBloque(this.etiqueta);
  final String etiqueta;
}

String _norm(String s) {
  const de = 'áéíóúüñ';
  const a = 'aeiouun';
  final b = StringBuffer();
  for (final c in tituloVisible(s).toLowerCase().split('')) {
    final i = de.indexOf(c);
    b.write(i < 0 ? c : a[i]);
  }
  return ' ${b.toString().replaceAll(RegExp(r'[^a-z0-9]+'), ' ')} ';
}

bool _tiene(String t, List<String> palabras) =>
    palabras.any((p) => t.contains(' $p '));

// Orden: lo más específico primero ("cena con amigos" es gente, no comida;
// "almuerzo de trabajo" es trabajo).
const _sueno = [
  'dormir', 'a la cama', 'acostarme', 'acostarse', 'despertar',
  'despertarme', 'levantarme', 'siesta',
];
const _social = [
  'cumpleanos', 'cumple', 'fiesta', 'amigos', 'amiga', 'amigo', 'familia',
  'mama', 'papa', 'salida', 'cita con', 'boda', 'reunion familiar',
];
const _estudio = [
  'clase', 'clases', 'curso', 'examen', 'parcial', 'estudiar',
  'estudio', 'universidad', 'u', 'practica', 'taller', 'seminario', 'tesis',
  'laboratorio', 'tutoria',
];
const _trabajo = [
  'reunion', 'meeting', 'oficina', 'trabajo', 'chamba', 'call', 'llamada',
  'cliente', 'clientes', 'catch up', 'standup', 'daily', 'junta', 'demo',
  'entrega', 'presentacion', 'pitch', 'sprint', 'revision', 'entrevista',
  'proyecto', 'importacion', 'indicadores',
];
const _salud = [
  'gym', 'gimnasio', 'entreno', 'entrenar', 'correr', 'running', 'yoga',
  'pilates', 'futbol', 'natacion', 'nadar', 'bici', 'deporte', 'caminar',
  'medico', 'doctor', 'doctora', 'dentista', 'terapia', 'psicologo',
  'clinica', 'medica', 'medico', 'fisio',
];
const _comida = [
  'almuerzo', 'almorzar', 'cena', 'cenar', 'desayuno', 'desayunar', 'lonche',
  'comida', 'comer',
];
const _descanso = [
  'descanso', 'descansar', 'pausa', 'break', 'relax', 'meditar',
  'meditacion', 'leer', 'lectura', 'paseo', 'pelicula',
];

/// Tipo de un evento: primero lo que dicen sus datos (curso o proyecto
/// ligados), luego las palabras del título. Lo que no encaja es personal.
TipoBloque tipoDeEvento(Evento e) {
  final t = _norm(e.titulo);
  if (_tiene(t, _sueno)) return TipoBloque.sueno;
  if (e.cursoId != null) return TipoBloque.estudio;
  if (e.proyectoId != null) return TipoBloque.trabajo;
  if (_tiene(t, _social)) return TipoBloque.social;
  if (_tiene(t, _salud)) return TipoBloque.salud;
  if (_tiene(t, _estudio)) return TipoBloque.estudio;
  if (_tiene(t, _trabajo)) return TipoBloque.trabajo;
  if (_tiene(t, _comida)) return TipoBloque.comida;
  if (_tiene(t, _descanso)) return TipoBloque.descanso;
  return TipoBloque.personal;
}

TipoBloque tipoDeItem(ItemAgenda it) =>
    it.esEvento ? tipoDeEvento(it.evento!) : TipoBloque.tarea;

// ── Ahora y lo que sigue ────────────────────────────────────────────────

/// Qué está pasando y qué viene en la lista del día: índices en [conHora]
/// (-1 si no hay). Solo eventos: una tarea con hora es un plazo, no un rato.
({int actual, int siguiente}) enVivo(List<ItemAgenda> conHora, DateTime ahora) {
  var actual = -1;
  var siguiente = -1;
  for (var i = 0; i < conHora.length; i++) {
    final it = conHora[i];
    if (!it.esEvento) continue;
    final fin = it.fin ?? it.cuando.add(const Duration(hours: 1));
    if (!it.cuando.isAfter(ahora) && fin.isAfter(ahora)) {
      if (actual < 0) actual = i;
    } else if (it.cuando.isAfter(ahora) && siguiente < 0) {
      siguiente = i;
    }
  }
  return (actual: actual, siguiente: siguiente);
}

/// "45 min", "1 h", "1 h 20 min", "3 h" (sin minutos desde 3 horas).
String cuantoFalta(Duration d) {
  final m = (d.inSeconds / 60).ceil();
  if (m < 1) return 'menos de 1 min';
  if (m < 60) return '$m min';
  final h = m ~/ 60;
  final r = m % 60;
  if (r == 0 || h >= 3) return '$h h';
  return '$h h $r min';
}

/// Lo que se dice junto a un bloque vivo: "Ahora · termina en 25 min" o
/// "Empieza en 40 min".
String textoEnVivo(ItemAgenda it, DateTime ahora, {required bool esActual}) {
  if (esActual) {
    final fin = it.fin ?? it.cuando.add(const Duration(hours: 1));
    return 'Ahora · termina en ${cuantoFalta(fin.difference(ahora))}';
  }
  return 'Empieza en ${cuantoFalta(it.cuando.difference(ahora))}';
}

// ── Huecos ───────────────────────────────────────────────────────────────

/// "Libre hasta las 4:00 pm", o "Libre hasta tu hora de dormir, 10:00 pm"
/// cuando el hueco se corta porque toca dormir (SUEÑO): así no parece un
/// error si lo siguiente en la lista es más tarde. [inicioSueno] es un
/// instante; los huecos están en pared de Lima.
String textoHueco(HuecoLibre h, DateTime? inicioSueno) {
  if (inicioSueno != null) {
    final s = pared(inicioSueno);
    final mismoDia =
        s.year == h.fin.year && s.month == h.fin.month && s.day == h.fin.day;
    final corte = DateTime.utc(s.year, s.month, s.day, s.hour);
    if (mismoDia && h.fin == corte) {
      return 'Libre hasta tu hora de dormir, ${horaMatix(s)}';
    }
  }
  return 'Libre hasta las ${horaMatix(h.fin)}';
}

/// Para cada hueco, una tarea pendiente que se podría avanzar ahí (o null):
/// primero las de hoy sin hora, luego las atrasadas; por prioridad. Nunca la
/// misma tarea en dos huecos. [hoy] es la fecha de Lima; [ahora] un instante.
List<Tarea?> tareasParaHuecos(
  List<HuecoLibre> huecos,
  List<Tarea> tareas,
  DateTime hoy,
  DateTime ahora,
) {
  final hoyL = DateTime.utc(hoy.year, hoy.month, hoy.day);
  int grupo(Tarea t) {
    final p = pared(t.plazoEfectivo!);
    final dia = DateTime.utc(p.year, p.month, p.day);
    return dia == hoyL ? 0 : 1;
  }

  final candidatas = [
    for (final t in tareas)
      if (!t.completada &&
          t.eliminadoEn == null &&
          t.bloqueInicio == null &&
          t.plazoEfectivo != null &&
          !tareaTieneHora(t) &&
          !pared(t.plazoEfectivo!).isAfter(
            DateTime.utc(hoyL.year, hoyL.month, hoyL.day, 23, 59, 59),
          ))
        t,
  ]..sort((a, b) {
      final g = grupo(a).compareTo(grupo(b));
      if (g != 0) return g;
      final p = a.prioridad.index.compareTo(b.prioridad.index);
      if (p != 0) return p;
      return a.plazoEfectivo!.compareTo(b.plazoEfectivo!);
    });
  final out = <Tarea?>[];
  var i = 0;
  for (final _ in huecos) {
    out.add(i < candidatas.length ? candidatas[i++] : null);
  }
  return out;
}

/// Cuánto se separa para una tarea en un hueco: una hora o lo que dure el
/// hueco si es menos.
int minutosParaTarea(HuecoLibre h) => h.minutos >= 60 ? 60 : h.minutos;

// ── Rutinas ──────────────────────────────────────────────────────────────

String claveTitulo(String titulo) => _norm(titulo).trim();

/// Títulos de eventos que se repiten en [minimo] o más de [dias] (Despertar,
/// A dormir): en los días próximos se agrupan en una línea discreta en vez de
/// llenar la lista.
Set<String> titulosRutina(List<DiaAgenda> dias, {int minimo = 3}) {
  final cuenta = <String, int>{};
  for (final d in dias) {
    final vistos = <String>{
      for (final it in d.conHora)
        if (it.esEvento) claveTitulo(it.titulo),
    };
    for (final k in vistos) {
      cuenta[k] = (cuenta[k] ?? 0) + 1;
    }
  }
  return {
    for (final e in cuenta.entries)
      if (e.value >= minimo) e.key,
  };
}

bool esRutina(ItemAgenda it, Set<String> rutinas) =>
    it.esEvento && rutinas.contains(claveTitulo(it.titulo));

/// "Despertar 8:00 am · A dormir 11:30 pm": las rutinas de un día en una
/// línea, por hora.
String lineaRutinas(List<ItemAgenda> rutinas) => [
  for (final it in rutinas)
    '${tituloVisible(it.titulo)} ${horaMatix(pared(it.cuando))}',
].join(' · ');
