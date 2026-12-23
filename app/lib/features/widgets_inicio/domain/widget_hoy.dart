import '../../../core/formatos.dart' show horaCompactaMatix;
import '../../eventos/domain/evento.dart';
import '../../hoy/domain/hoy.dart';
import '../../tareas/domain/tarea.dart';
import 'widget_datos.dart';

/// Datos del widget de inicio armados EN LOCAL (sin el plan del cerebro), con
/// la misma lógica que la pantalla Hoy. Todo en hora de Lima. PURO.
///
/// Orden, igual que en Hoy:
/// 1. Lo de la tarjeta AHORA: el evento o la tarea con hora que está en
///    curso o que viene; si no hay nada con hora, la primera tarea de hoy.
/// 2. LUEGO HOY: lo demás de hoy por hora (eventos y tareas con hora), y
///    después las tareas sin hora.
/// 3. Lo atrasado de esta semana (en rojo), la más vieja primero.
///
/// [datosListos] en `false` (todavía no se pudo leer nada) deja el estado
/// "Abre Matix…"; con datos y nada pendiente queda el estado "todo hecho".
DatosWidget construirDatosWidgetHoy({
  required List<Tarea> tareas,
  required List<Evento> eventosHoy,
  required DateTime ahora,
  bool datosListos = true,
  int maxHoy = 4,
  int maxSiguientes = 8,
}) {
  final fecha = fechaCorta(pared(ahora));
  final actualizado = _hora(ahora);
  if (!datosListos) {
    return DatosWidget(
      vacio: true,
      fecha: fecha,
      proximo: null,
      proximoRel: '',
      hoy: const [],
      overflow: 0,
      actualizado: '',
    );
  }

  final paraHoy = tareasParaHoy(tareas, ahora);
  final s = siguienteDeHoy(eventosHoy, paraHoy, ahora);
  final enAhora = tareaAhora(s, paraHoy);

  WidgetItem? proximo;
  ItemSiguiente? sigProximo;
  var proximoRel = '';
  if (s != null) {
    proximo = s.tarea != null
        ? _itemTarea(s.tarea!, hora: _hora(s.inicio))
        : _itemEvento(s.evento!);
    proximoRel = s.enCurso(ahora) ? 'Ahora' : _mayuscula(s.cuanto(ahora));
    sigProximo = ItemSiguiente(
      item: proximo,
      inicio: s.inicio,
      fin: s.fin ?? s.tarea?.bloqueFin,
    );
  } else if (enAhora != null) {
    proximo = _itemTarea(enAhora, hora: 'Hoy');
    proximoRel = 'Cuando puedas';
    sigProximo = ItemSiguiente(item: proximo);
  }

  // LUEGO HOY: eventos que aún no terminan y tareas de hoy, sin lo de AHORA.
  final conHora = <ItemSiguiente>[];
  final sinHora = <ItemSiguiente>[];
  final hoyLima = pared(ahora);
  for (final e in eventosHoy) {
    if (s?.evento != null && _mismoEvento(e, s!.evento!)) continue;
    if (e.todoElDia) {
      sinHora.add(ItemSiguiente(item: _itemEvento(e, hora: 'Hoy')));
      continue;
    }
    final fin = e.terminaEn;
    final terminado = fin != null
        ? !fin.isAfter(ahora)
        : e.iniciaEn.isBefore(ahora);
    if (terminado || !_mismoDia(pared(e.iniciaEn), hoyLima)) continue;
    conHora.add(
      ItemSiguiente(item: _itemEvento(e), inicio: e.iniciaEn, fin: fin),
    );
  }
  for (final t in paraHoy) {
    if (t.id == enAhora?.id) continue;
    if (tareaTieneHora(t)) {
      final ini = t.bloqueInicio ?? t.plazoEfectivo!;
      conHora.add(
        ItemSiguiente(
          item: _itemTarea(t, hora: _hora(ini)),
          inicio: ini,
          fin: t.bloqueInicio != null ? t.bloqueFin : null,
        ),
      );
    } else {
      sinHora.add(ItemSiguiente(item: _itemTarea(t, hora: 'Hoy')));
    }
  }
  conHora.sort((a, b) => a.inicio!.compareTo(b.inicio!));

  final atras = atrasadas(tareas, ahora).semana;
  final siguientes = <ItemSiguiente>[?sigProximo, ...conHora, ...sinHora];
  final todos = <WidgetItem>[
    for (final x in siguientes) x.item,
    for (final t in atras) _itemAtrasada(t, ahora),
  ];
  final hoy = todos.take(maxHoy).toList();
  return DatosWidget(
    vacio: false,
    fecha: fecha,
    proximo: proximo,
    proximoRel: proximoRel,
    hoy: hoy,
    overflow: todos.length - hoy.length,
    actualizado: actualizado,
    atrasadas: atras.length,
    siguientes: siguientes.take(maxSiguientes).toList(),
  );
}

bool _mismoDia(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

/// Una ocurrencia de una serie comparte id con la serie: se distingue por la
/// hora de inicio.
bool _mismoEvento(Evento a, Evento b) =>
    a.id == b.id && a.iniciaEn.isAtSameMomentAs(b.iniciaEn);

String _mayuscula(String s) =>
    s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);

WidgetItem _itemTarea(Tarea t, {required String hora}) => WidgetItem(
  hora: hora,
  titulo: t.titulo,
  fijo: false,
  colorHex: colorWidget('tarea', false),
  sub: 'Tarea',
  payload: 'tarea:${t.id}',
);

WidgetItem _itemEvento(Evento e, {String? hora}) => WidgetItem(
  hora: hora ?? _hora(e.iniciaEn),
  titulo: e.titulo,
  fijo: true,
  colorHex: colorWidget('evento', true),
  sub: e.todoElDia ? 'Todo el día' : 'Evento',
  payload: 'evento:${e.id}',
);

WidgetItem _itemAtrasada(Tarea t, DateTime ahora) => WidgetItem(
  hora: _diaCorto(t.plazoEfectivo!, ahora),
  titulo: t.titulo,
  fijo: false,
  colorHex: colorWidget('tarea', false, vencido: true),
  sub: 'Atrasada',
  payload: 'tarea:${t.id}',
);

/// "Hoy" (vencida hoy con hora), "Ayer" o el día de la semana ("lun").
String _diaCorto(DateTime plazo, DateTime ahora) {
  final p = pared(plazo), h = pared(ahora);
  final dias = DateTime.utc(
    h.year,
    h.month,
    h.day,
  ).difference(DateTime.utc(p.year, p.month, p.day)).inDays;
  if (dias <= 0) return 'Hoy';
  if (dias == 1) return 'Ayer';
  const nombres = ['lun', 'mar', 'mié', 'jue', 'vie', 'sáb', 'dom'];
  return nombres[p.weekday - 1];
}

/// Cuánto falta para la próxima medianoche de Lima, más un minuto de margen
/// (así el re-armado ya cae en el día nuevo). PURO.
Duration hastaMedianocheLima(DateTime ahora) {
  final l = pared(ahora);
  final pasado = Duration(
    hours: l.hour,
    minutes: l.minute,
    seconds: l.second,
    milliseconds: l.millisecond,
  );
  return const Duration(days: 1) - pasado + const Duration(minutes: 1);
}

/// Columna de hora fija (40 dp) de los widgets de inicio: "14:30", no
/// "2:30 p. m." (no cabe). Ver `horaCompactaMatix` en core/formatos.dart.
String _hora(DateTime instante) => horaCompactaMatix(pared(instante));
