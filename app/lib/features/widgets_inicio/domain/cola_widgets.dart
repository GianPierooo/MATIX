/// Cola de lo que se tocó en un widget de pantalla de inicio.
///
/// El widget nativo escribe la acción aquí PRIMERO (y se repinta al instante
/// con ella aplicada), y Dart la sube a Supabase después: en segundo plano
/// apenas se toca, al abrir o volver a la app, o con WorkManager cuando hay
/// red. Si el teléfono mata el proceso a la mitad (Honor/MagicOS lo hace),
/// la acción sigue en la cola y se sube en el siguiente intento.
///
/// Formato (JSON en la clave [kClaveCola] del almacenamiento del widget):
/// `[{"id":"…","t":"agua","a":"250","en":1765900000000}, …]`. El nativo de
/// Android (`WidgetsMatix.kt`) y el de iPhone escriben lo mismo. PURO.
library;

import 'dart:convert';

/// Clave de la cola en el almacenamiento compartido del widget.
const kClaveCola = 'cola';

/// Ids ya subidos (los últimos [kMaxHechos]), para no repetir una acción si
/// el proceso murió entre subirla y sacarla de la cola.
const kClaveHechos = 'cola_hechos';
const kMaxHechos = 60;

/// Qué se tocó.
enum TipoAccionWidget {
  /// Hecho de una tarea. [AccionWidget.arg] = id de la tarea.
  completar('completar'),

  /// El botón de un aviso de Lo importante hoy ("Ya pagué", "Hoy sí",
  /// "+1 vaso" del aviso de agua). [AccionWidget.arg] = id del aviso.
  aviso('aviso'),

  /// +1 vaso. [AccionWidget.arg] = mililitros del vaso.
  agua('agua'),

  /// Me voy a dormir, con la hora real del toque.
  dormir('dormir'),

  /// Ya estoy despierto, con la hora real del toque.
  despierto('despierto'),

  /// Posponer una tarea con la regla del gesto de Tareas (lo atrasado a
  /// hoy, lo demás un día después). [AccionWidget.arg] = id de la tarea.
  posponer('posponer'),

  /// Deshacer un Hecho del widget. [AccionWidget.arg] = id de la tarea.
  descompletar('descompletar'),

  /// A qué hora se durmió. [AccionWidget.arg] = `yyyy-mm-dd|ms`: la noche
  /// (fecha de Lima en que empezó) y el instante elegido en milisegundos.
  dormido('dormido'),

  /// Completar la hora de dormir de una noche que no la tiene (acostado
  /// vacío), con la regla de Sueño. Mismo arg que [dormido].
  completarDormir('completar_dormir');

  const TipoAccionWidget(this.clave);
  final String clave;

  static TipoAccionWidget? deClave(String? c) {
    for (final t in values) {
      if (t.clave == c) return t;
    }
    return null;
  }
}

class AccionWidget {
  const AccionWidget({
    required this.id,
    required this.tipo,
    required this.arg,
    required this.en,
  });

  final String id;
  final TipoAccionWidget tipo;
  final String arg;

  /// Cuándo se tocó (instante real, para "Me voy a dormir" a las 23:10 aunque
  /// se suba a las 7:00).
  final DateTime en;

  Map<String, Object> toJson() => {
    'id': id,
    't': tipo.clave,
    'a': arg,
    'en': en.millisecondsSinceEpoch,
  };

  static AccionWidget? fromJson(Object? j) {
    if (j is! Map) return null;
    final tipo = TipoAccionWidget.deClave(j['t'] as String?);
    final id = j['id'];
    final en = j['en'];
    if (tipo == null || id is! String || id.isEmpty || en is! num) return null;
    return AccionWidget(
      id: id,
      tipo: tipo,
      arg: (j['a'] ?? '').toString(),
      en: DateTime.fromMillisecondsSinceEpoch(en.toInt(), isUtc: true),
    );
  }
}

/// Lee la cola. Lo que no se entiende se descarta (nunca rompe).
List<AccionWidget> leerCola(String? json) {
  if (json == null || json.isEmpty) return const [];
  try {
    final l = jsonDecode(json);
    if (l is! List) return const [];
    return [for (final e in l) ?AccionWidget.fromJson(e)];
  } catch (_) {
    return const [];
  }
}

String escribirCola(List<AccionWidget> cola) =>
    jsonEncode([for (final a in cola) a.toJson()]);

/// Ids ya subidos.
Set<String> leerHechos(String? json) {
  if (json == null || json.isEmpty) return {};
  try {
    final l = jsonDecode(json);
    return l is List ? {for (final e in l) e.toString()} : {};
  } catch (_) {
    return {};
  }
}

/// Suma [nuevos] a los hechos, quedándose con los últimos [kMaxHechos].
String escribirHechos(Iterable<String> previos, Iterable<String> nuevos) {
  final l = [...previos, ...nuevos];
  final desde = l.length > kMaxHechos ? l.length - kMaxHechos : 0;
  return jsonEncode(l.sublist(desde));
}

/// Lo que falta subir: en orden de toque y sin lo ya hecho.
List<AccionWidget> pendientes(List<AccionWidget> cola, Set<String> hechos) => [
  for (final a in cola)
    if (!hechos.contains(a.id)) a,
]..sort((a, b) => a.en.compareTo(b.en));

/// La cola que queda tras subir [subidas]: se relee la cola ACTUAL (el widget
/// pudo sumar algo mientras se subía) y solo se sacan las ya subidas.
List<AccionWidget> restar(List<AccionWidget> actual, Set<String> subidas) => [
  for (final a in actual)
    if (!subidas.contains(a.id)) a,
];

/// Arg de [TipoAccionWidget.dormido]: la noche (fecha de Lima en que empezó,
/// contenedor UTC sin hora) y la hora elegida.
String argDormido(DateTime noche, DateTime en) {
  final m = noche.month.toString().padLeft(2, '0');
  final d = noche.day.toString().padLeft(2, '0');
  return '${noche.year}-$m-$d|${en.millisecondsSinceEpoch}';
}

/// Lee el arg de [TipoAccionWidget.dormido]; `null` si viene mal.
({DateTime noche, DateTime en})? leerArgDormido(String arg) {
  final partes = arg.split('|');
  if (partes.length != 2) return null;
  final f = partes[0].split('-').map(int.tryParse).toList();
  final ms = int.tryParse(partes[1]);
  if (f.length != 3 || f.contains(null) || ms == null || ms <= 0) return null;
  return (
    noche: DateTime.utc(f[0]!, f[1]!, f[2]!),
    en: DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true),
  );
}
