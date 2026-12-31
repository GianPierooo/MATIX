/// La "foto" de cada widget de pantalla de inicio: claves de texto listas para
/// pintar, armadas con lo que ya calcula cada área (nunca se recalcula aquí).
///
/// El nativo (RemoteViews en Android, WidgetKit en iPhone) solo lee estas
/// claves y pinta. Lo único que decide el nativo es lo que depende de la hora
/// del toque (el botón de Sueño) y las acciones que siguen en cola, para que
/// el widget cambie al instante aunque no haya red. Todo en hora de Lima. PURO.
library;

import '../../../core/formatos.dart' show horaCompactaMatix;
import 'dart:convert' show jsonEncode;

import '../../ejercicio/domain/entreno_hoy.dart' show EntrenoDeHoy;
import '../../finanzas/domain/disponible_hoy.dart';
import '../../finanzas/domain/pagos.dart';
import '../../hoy/domain/aviso_hoy.dart';
import '../../eventos/domain/evento.dart';
import '../../hoy/domain/hoy.dart'
    show atrasadas, pared, tareaTieneHora, tareasParaHoy;
import '../../metas/domain/resumen_meta.dart';
import '../../sueno/domain/avisos_sueno.dart' show kVentanaCompletar;
import '../../sueno/domain/completar_noche.dart';
import '../../sueno/domain/horario_sueno.dart';
import '../../sueno/domain/registro_sueno.dart';
import '../../tareas/domain/tarea.dart';
import 'cola_widgets.dart' show argDormido;
import 'widget_datos.dart' show colorWidget;

typedef Foto = Map<String, String>;

String _b(bool v) => v ? '1' : '0';

/// "S/ 1,234.50" sin signo, con el formateador que le pasa Finanzas.
typedef FormatoSoles = String Function(double monto);

// ── Plata ────────────────────────────────────────────────────────────────

/// Plata: "Hoy puedes gastar S/ X" (de [disponible], el mismo cálculo de la
/// tarjeta de Finanzas), el pago más urgente con su "Ya pagué" (el aviso de
/// Plata de Lo importante hoy, que ya trae el pago directo) o, si no hay
/// ninguno para hoy o mañana, el próximo pago del mes sin botón.
///
/// Con cuentas en dólares (bloque 4 de Plata), [tipoCambio] es el texto del
/// dólar listo para pintar («Dólar S/ 3.74» o «Dólar S/ 3.74 (de ayer)»; el
/// nativo no arma texto) y [tipoCambioViejo] dice si no es el de hoy. Sin
/// dólares, vacío.
Foto fotoPlata({
  required DisponibleHoy? disponible,
  required List<AvisoHoy> avisosPlata,
  required List<PagoPrevisto> pagos,
  required DateTime ahora,
  required FormatoSoles soles,
  required FormatoSoles solesCorto,
  String? tipoCambio,
  bool tipoCambioViejo = false,
}) {
  final f = <String, String>{
    'plata_hay': _b(disponible != null),
    'plata_tc': tipoCambio ?? '',
    'plata_tc_viejo': _b(tipoCambio != null && tipoCambioViejo),
  };
  if (disponible != null) {
    final neg = disponible.porDia < 0;
    f['plata_neg'] = _b(neg);
    f['plata_eti'] = neg ? 'Te pasaste' : 'Hoy puedes gastar';
    f['plata_eti_corta'] = neg ? 'Te pasaste' : 'Hoy puedes';
    f['plata_monto'] = soles(disponible.porDia);
    f['plata_monto_corto'] = solesCorto(disponible.porDia);
    f['plata_sub'] = _diasAlCobro(disponible.dias);
  }

  // El pago con botón: el primer aviso de pago con acción (vence hoy, mañana
  // o está atrasado). Los avisos ya vienen ordenados por urgencia.
  final conBoton = avisosPlata.where(
    (a) => a.id.startsWith('pago:') && a.accion != null,
  );
  if (conBoton.isNotEmpty) {
    final a = conBoton.first;
    f['plata_pago_hay'] = '1';
    f['plata_pago_titulo'] = a.titulo;
    f['plata_pago_sub'] = a.detalle;
    f['plata_pago_id'] = a.id;
    f['plata_pago_accion'] = a.accion!;
    f['plata_pago_ruta'] = a.ruta ?? 'pagos';
    return f;
  }
  final hoy = pared(ahora);
  final dia = DateTime(hoy.year, hoy.month, hoy.day);
  final proximos = [
    for (final p in pagos)
      if (!p.atrasado && !p.fecha.isBefore(dia)) p,
  ]..sort((a, b) => a.fecha.compareTo(b.fecha));
  if (proximos.isEmpty) {
    f['plata_pago_hay'] = '0';
    return f;
  }
  final p = proximos.first;
  f['plata_pago_hay'] = '1';
  f['plata_pago_titulo'] = 'Próximo: ${p.nombre}';
  f['plata_pago_sub'] = '${soles(p.monto)} · ${_diaMes(p.fecha)}';
  f['plata_pago_id'] = '';
  f['plata_pago_accion'] = '';
  f['plata_pago_ruta'] = 'pagos';
  return f;
}

String _diasAlCobro(int dias) => switch (dias) {
  <= 0 => 'Hoy cobras',
  1 => '1 día al cobro',
  _ => '$dias días al cobro',
};

const _meses = [
  'ene',
  'feb',
  'mar',
  'abr',
  'may',
  'jun',
  'jul',
  'ago',
  'sep',
  'oct',
  'nov',
  'dic',
];

String _diaMes(DateTime d) => '${d.day} ${_meses[d.month - 1]}';

// ── Sueño ────────────────────────────────────────────────────────────────

/// Sueño: la próxima noche del horario y la noche en curso (la que toca
/// "Me voy a dormir" ahora). El nativo elige el botón con la hora del toque:
/// "Me voy a dormir", "Durmiendo desde las 23:10" o "Ya estoy despierto".
Foto fotoSueno({
  required HorarioSueno? horario,
  required List<NocheSueno> noches,
  required DateTime ahora,
}) {
  if (horario == null) return {'sueno_hay': '0'};
  final prox = horario.proximaNoche(ahora);
  final enCurso = _nocheDe(noches, nocheDeAcostarse(ahora));
  final ultima = noches.where((n) => n.dormido != null).firstOrNull;
  // La mañana de hoy (la noche que terminó o termina hoy): de ahí sale la
  // ventana de "Ya estoy despierto" aunque no se haya tocado "Me voy a dormir".
  final estaManana = horario.nocheDe(nocheDeDespertar(ahora));
  return {
    'sueno_hay': '1',
    'sueno_dormir_ms': '${prox.inicio.millisecondsSinceEpoch}',
    'sueno_despertar_ms': '${prox.fin.millisecondsSinceEpoch}',
    'sueno_desp_hoy_ms': '${estaManana.fin.millisecondsSinceEpoch}',
    'sueno_hora_dormir': _hora(prox.inicio),
    'sueno_alarma': prox.alarma ? _hora(prox.fin) : '',
    'sueno_acostado_ms': '${enCurso?.acostado?.millisecondsSinceEpoch ?? 0}',
    'sueno_despertado_ms':
        '${enCurso?.despertado?.millisecondsSinceEpoch ?? 0}',
    'sueno_anoche': ultima == null
        ? ''
        : 'Anoche ${duracionTexto(ultima.dormido!)}',
  };
}

/// Las dos noches del horario que le sirven al nativo para poner a Matix a
/// dormir en el widget Hoy: la que está en curso o viene, y la siguiente (por
/// si la foto se queda un día sin refrescar). Sin horario, el de por defecto.
Foto fotoNocheMatix({required HorarioSueno? horario, required DateTime ahora}) {
  final h = horario ?? HorarioSueno.igual(HorarioSueno.porDefecto);
  final a = h.proximaNoche(ahora);
  final b = h.nocheDe(a.diaLima.add(const Duration(days: 1)));
  return {
    'noche_0_ini_ms': '${a.inicio.millisecondsSinceEpoch}',
    'noche_0_fin_ms': '${a.fin.millisecondsSinceEpoch}',
    'noche_1_ini_ms': '${b.inicio.millisecondsSinceEpoch}',
    'noche_1_fin_ms': '${b.fin.millisecondsSinceEpoch}',
  };
}

NocheSueno? _nocheDe(List<NocheSueno> noches, DateTime dia) {
  for (final n in noches) {
    if (n.noche.year == dia.year &&
        n.noche.month == dia.month &&
        n.noche.day == dia.day) {
      return n;
    }
  }
  return null;
}

// ── Agua y comida ────────────────────────────────────────────────────────

/// Agua y comida de hoy: lo tomado y comido contra las metas del día (las de
/// Nutrición, ya ajustadas por el entreno).
Foto fotoAgua({
  required int aguaMl,
  required int metaAguaMl,
  required int vasoMl,
  required double kcal,
  required int metaKcal,
  required double proteina,
  required int metaProteina,
}) => {
  'agua_hay': '1',
  'agua_ml': '$aguaMl',
  'agua_meta_ml': '${metaAguaMl <= 0 ? 2000 : metaAguaMl}',
  'agua_vaso_ml': '${vasoMl <= 0 ? 250 : vasoMl}',
  'kcal': '${kcal.round()}',
  'kcal_meta': '$metaKcal',
  'prot': '${proteina.round()}',
  'prot_meta': '$metaProteina',
};

// ── Metas ────────────────────────────────────────────────────────────────

/// La meta que más se atrasa (la de la tarjeta "Tus metas" de Hoy). Si es un
/// hábito que toca hoy, [avisoHoySi] es su aviso "Hoy lo hice" y el widget
/// muestra "Hoy sí" con su acción. La racha (semanas seguidas) la calcula
/// Metas en [ResumenMeta.racha].
Foto fotoMeta({required ResumenMeta? meta, AvisoHoy? avisoHoySi}) {
  if (meta == null) return {'meta_hay': '0'};
  final atrasada =
      meta.estado == EstadoAvanceMeta.enRiesgo ||
      meta.estado == EstadoAvanceMeta.atrasada;
  return {
    'meta_hay': '1',
    'meta_id': meta.id,
    'meta_titulo': meta.titulo,
    'meta_detalle': meta.detalle,
    'meta_estado': meta.estado.etiqueta,
    'meta_atrasada': _b(atrasada),
    'meta_progreso': '${(meta.progreso.clamp(0, 1) * 100).round()}',
    'meta_racha': switch (meta.racha) {
      <= 0 => '',
      1 => 'Racha 1 semana',
      final n => 'Racha $n semanas',
    },
    'meta_aviso_id': avisoHoySi?.id ?? '',
  };
}

// ── Entreno ──────────────────────────────────────────────────────────────

/// Entreno de hoy (el mismo [EntrenoDeHoy] de la tarjeta de Hoy), la racha y
/// la semana de lunes a domingo: `x` entrenó, `.` no.
Foto fotoEntreno({
  required EntrenoDeHoy hoy,
  required int racha,
  required Set<DateTime> dias,
  required DateTime ahora,
}) {
  final h = pared(ahora);
  final lunes = DateTime.utc(h.year, h.month, h.day - (h.weekday - 1));
  final hechos = {for (final d in dias) _iso(d)};
  return {
    'ent_estado': hoy.hecho
        ? 'hecho'
        : hoy.toca
        ? 'toca'
        : hoy.sinPlan
        ? 'sinplan'
        : 'descanso',
    'ent_titulo': hoy.titulo ?? '',
    'ent_sub': [
      if (!hoy.hecho && hoy.horaTexto != null) hoy.horaTexto!,
      if (hoy.minutosEstimados > 0) '${hoy.minutosEstimados} min',
    ].join(' · '),
    'ent_racha': racha > 1 ? 'Racha $racha' : '',
    'ent_semana': [
      for (var i = 0; i < 7; i++)
        hechos.contains(_iso(lunes.add(Duration(days: i)))) ? 'x' : '.',
    ].join(),
  };
}

// ── Lo importante hoy (para el widget Hoy) ───────────────────────────────

/// Los avisos de "Lo importante hoy" que se ven en el widget Hoy, capados.
/// Los que tienen acción en un toque llevan su id: el botón la corre sin
/// abrir la app. El resto abre su ruta.
Foto fotoImportante(List<AvisoHoy> avisos, {int max = 2}) {
  final l = avisos.take(max).toList();
  final f = <String, String>{'imp_count': '${l.length}'};
  for (var i = 0; i < l.length; i++) {
    final a = l[i];
    f['imp_${i}_titulo'] = a.titulo;
    f['imp_${i}_detalle'] = a.detalle;
    f['imp_${i}_id'] = a.id;
    f['imp_${i}_accion'] = a.alAccionar != null ? (a.accion ?? 'Listo') : '';
    f['imp_${i}_ruta'] = a.ruta ?? 'hoy';
    f['imp_${i}_area'] = a.area.name;
  }
  return f;
}

// ── Pregúntale a Matix ───────────────────────────────────────────────────

/// Si el asistente sin IA está prendido, la barra abre el asistente; si no,
/// la hoja de anotar.
Foto fotoPregunta({required bool asistente}) => {
  'preg_asistente': _b(asistente),
};

// ── ¿A qué hora te dormiste? (widget Sueño) ──────────────────────────────

/// "¿A qué hora te dormiste?" en el widget Sueño, con horas de un toque.
///
/// Dos casos, con la regla de Sueño:
///  - A la noche de anoche le falta la hora de acostarse (`acostado` vacío,
///    lo normal si toca "Ya estoy despierto" sin "Me voy a dormir"): las
///    opciones de `opcionesHoraDormir` (tu horario, lo de costumbre; sin la
///    del teléfono, que pide la app abierta), dentro de `kVentanaCompletar`
///    y sin las noches que dijo que no recuerda. Se guarda con
///    `completar_dormir`.
///  - Tiene acostado y una hora estimada por confirmar: la estimada primero
///    y la de acostarse +0, +15, +30 y +45 min. Se guarda con `dormido`.
/// Nunca para noches de Salud.
Foto fotoDormido({
  required List<NocheSueno> noches,
  required DateTime ahora,
  required HorarioSueno horario,
  Set<String> omitidas = const {},
  int max = 4,
}) {
  const no = {'dormido_preg': '0'};
  final completar = _opcionesCompletar(noches, ahora, horario, omitidas);
  if (completar != null) return completar;

  NocheSueno? n;
  for (final x in noches) {
    if (x.completa && (n == null || x.noche.isAfter(n.noche))) n = x;
  }
  if (n == null || n.fuente == FuenteSueno.salud || !n.dormidoPorConfirmar) {
    return no;
  }
  if (ahora.difference(n.despertado!) >= kVentanaCompletar) return no;
  final acostado = n.acostado!, desp = n.despertado!;
  final opciones = <DateTime>[];
  void sumar(DateTime t) {
    if (!t.isBefore(desp) || t.isBefore(acostado)) return;
    if (opciones.any((o) => o.difference(t).inMinutes.abs() < 5)) return;
    opciones.add(t);
  }

  sumar(n.dormidoEn!);
  for (final m in const [0, 15, 30, 45]) {
    sumar(acostado.add(Duration(minutes: m)));
  }
  return _fotoPregunta(
    tipo: 'dormido',
    estimada: true,
    noche: n.noche,
    horas: opciones.take(max).toList(),
  );
}

Foto? _opcionesCompletar(
  List<NocheSueno> noches,
  DateTime ahora,
  HorarioSueno horario,
  Set<String> omitidas,
) {
  final anoche = fechaIso(nocheDeDespertar(ahora));
  NocheSueno? n;
  for (final x in nochesSinHoraDeDormir(noches, omitidas: omitidas)) {
    if (fechaIso(x.noche) == anoche) n = x;
  }
  if (n == null || n.fuente == FuenteSueno.salud) return null;
  final desp = n.despertado!;
  if (ahora.isBefore(desp) || ahora.difference(desp) >= kVentanaCompletar) {
    return null;
  }
  final ops = opcionesHoraDormir(noche: n, horario: horario, noches: noches);
  if (ops.isEmpty) return null;
  return _fotoPregunta(
    tipo: 'completar_dormir',
    estimada: false,
    noche: n.noche,
    horas: [for (final o in ops) o.en],
  );
}

Foto _fotoPregunta({
  required String tipo,
  required bool estimada,
  required DateTime noche,
  required List<DateTime> horas,
}) {
  if (horas.isEmpty) return const {'dormido_preg': '0'};
  final f = <String, String>{
    'dormido_preg': '1',
    'dormido_tipo': tipo,
    'dormido_est': _b(estimada),
    'dormido_n': '${horas.length}',
  };
  for (var i = 0; i < horas.length; i++) {
    f['dormido_hora_$i'] = horaAmPm(minutoLima(horas[i]));
    f['dormido_arg_$i'] = argDormido(noche, horas[i]);
  }
  return f;
}

// ── Calendario + urgentes ────────────────────────────────────────────────

const _diasSemana = ['lun', 'mar', 'mié', 'jue', 'vie', 'sáb', 'dom'];
const _mesesLargos = [
  'Enero',
  'Febrero',
  'Marzo',
  'Abril',
  'Mayo',
  'Junio',
  'Julio',
  'Agosto',
  'Septiembre',
  'Octubre',
  'Noviembre',
  'Diciembre',
];

DateTime _diaUtc(DateTime pared) =>
    DateTime.utc(pared.year, pared.month, pared.day);

String _iso(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}-'
    '${d.day.toString().padLeft(2, '0')}';

/// El primer día (lunes) de la cuadrícula de 6 semanas del mes de [ahora].
DateTime inicioCuadricula(DateTime ahora) {
  final h = pared(ahora);
  final primero = DateTime.utc(h.year, h.month);
  return primero.subtract(Duration(days: primero.weekday - 1));
}

/// "Hoy", "Mañana", "Ayer" o "jue 26".
String _cuandoDia(DateTime dia, DateTime hoy) {
  final dif = dia.difference(hoy).inDays;
  if (dif == 0) return 'Hoy';
  if (dif == 1) return 'Mañana';
  if (dif == -1) return 'Ayer';
  return '${_diasSemana[dia.weekday - 1]} ${dia.day}';
}

/// Calendario + urgentes: el mes en una cuadrícula de 6 semanas con lo que
/// hay cada día (eventos y tareas pendientes, con punto rojo si quedó algo
/// atrasado) y, al lado, lo urgente con Hecho: lo atrasado de la semana, lo
/// de hoy y lo de los próximos [diasProximos] días. Usa la lógica de Hoy
/// (`atrasadas`, `tareasParaHoy`); no calcula nada nuevo.
///
/// [eventosPorDia]: los eventos de cada día de la cuadrícula (con las
/// ocurrencias de las series), con clave el día de Lima en UTC sin hora.
/// También deja `manana_txt` (lo primero de mañana) para el estado vacío del
/// widget Siguiente.
Foto fotoCalendario({
  required List<Tarea> tareas,
  required Map<DateTime, List<Evento>> eventosPorDia,
  required DateTime ahora,
  int maxPorDia = 4,
  int maxUrgentes = 6,
  int diasProximos = 3,
}) {
  final hoy = _diaUtc(pared(ahora));
  final ini = inicioCuadricula(ahora);
  final pendientes = [
    for (final t in tareas)
      if (!t.completada && t.plazoEfectivo != null) t,
  ];
  final porDia = <DateTime, List<Tarea>>{};
  for (final t in pendientes) {
    porDia.putIfAbsent(_diaUtc(pared(t.plazoEfectivo!)), () => []).add(t);
  }
  final dias = <Map<String, Object>>[];
  for (var i = 0; i < 42; i++) {
    final d = ini.add(Duration(days: i));
    final ev = eventosPorDia[d] ?? const <Evento>[];
    final ts = [...?porDia[d]]
      ..sort((a, b) => a.plazoEfectivo!.compareTo(b.plazoEfectivo!));
    final vencida = ts.any(
      (t) =>
          d.isBefore(hoy) ||
          (d == hoy && tareaTieneHora(t) && t.plazoEfectivo!.isBefore(ahora)),
    );
    final items = <Map<String, String>>[
      for (final e in ev)
        {
          'h': e.todoElDia ? 'Todo el día' : _hora(e.iniciaEn),
          't': e.titulo,
          'c': colorWidget('evento', true),
          'p': 'evento:${e.id}',
        },
      for (final t in ts)
        {
          'h': tareaTieneHora(t) ? _hora(t.plazoEfectivo!) : '',
          't': t.titulo,
          'c': colorWidget('tarea', false, vencido: d.isBefore(hoy)),
          'p': 'tarea:${t.id}',
        },
    ];
    dias.add({
      'n': ts.length,
      'e': ev.length,
      'v': vencida ? 1 : 0,
      'it': items.take(maxPorDia).toList(),
      'mas': (items.length - maxPorDia).clamp(0, 99),
    });
  }

  // Urgentes: atrasadas de la semana, luego hoy, luego los próximos días.
  final urg = <Map<String, String>>[];
  final atras = atrasadas(tareas, ahora);
  for (final t in atras.semana) {
    final d = _diaUtc(pared(t.plazoEfectivo!));
    urg.add({
      't': t.titulo,
      's': 'Atrasada · ${_cuandoDia(d, hoy)}',
      'k': 'v',
      'p': 'tarea:${t.id}',
    });
  }
  final deHoy = tareasParaHoy(tareas, ahora);
  for (final t in deHoy) {
    urg.add({
      't': t.titulo,
      's': tareaTieneHora(t) ? 'Hoy ${_hora(t.plazoEfectivo!)}' : 'Hoy',
      'k': 'h',
      'p': 'tarea:${t.id}',
    });
  }
  final proximas = [
    for (final t in pendientes)
      if (() {
        final d = _diaUtc(pared(t.plazoEfectivo!));
        final dif = d.difference(hoy).inDays;
        return dif >= 1 && dif <= diasProximos;
      }())
        t,
  ]..sort((a, b) => a.plazoEfectivo!.compareTo(b.plazoEfectivo!));
  for (final t in proximas) {
    final d = _diaUtc(pared(t.plazoEfectivo!));
    final h = tareaTieneHora(t) ? ' ${_hora(t.plazoEfectivo!)}' : '';
    urg.add({
      't': t.titulo,
      's': '${_cuandoDia(d, hoy)}$h',
      'k': 'p',
      'p': 'tarea:${t.id}',
    });
  }

  // Lo primero de mañana, para cuando ya no queda nada hoy.
  final manana = hoy.add(const Duration(days: 1));
  final idxManana = manana.difference(ini).inDays;
  var mananaTxt = '';
  if (idxManana >= 0 && idxManana < dias.length) {
    final it = dias[idxManana]['it']! as List;
    if (it.isNotEmpty) {
      final x = it.first as Map<String, String>;
      mananaTxt =
          'Mañana: ${[x['h']!, x['t']!].where((s) => s.isNotEmpty).join(' ')}';
    }
  }

  return {
    'cal_json': jsonEncode({
      'mes': '${_mesesLargos[pared(ahora).month - 1]} ${pared(ahora).year}',
      'mesn': pared(ahora).month,
      'hoy': _iso(hoy),
      'ini': _iso(ini),
      'd': dias,
      'u': urg.take(maxUrgentes).toList(),
      'um': (urg.length - maxUrgentes).clamp(0, 999),
      'viejas': atras.viejas,
    }),
    'manana_txt': mananaTxt,
  };
}

/// Columna de hora fija (40 dp) de los widgets de inicio: "14:30", no
/// "2:30 p. m." (no cabe). Ver `horaCompactaMatix` en core/formatos.dart.
String _hora(DateTime instante) => horaCompactaMatix(pared(instante));
