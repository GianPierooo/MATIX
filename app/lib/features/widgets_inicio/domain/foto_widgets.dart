/// La "foto" de cada widget de pantalla de inicio: claves de texto listas para
/// pintar, armadas con lo que ya calcula cada área (nunca se recalcula aquí).
///
/// El nativo (RemoteViews en Android, WidgetKit en iPhone) solo lee estas
/// claves y pinta. Lo único que decide el nativo es lo que depende de la hora
/// del toque (el botón de Sueño) y las acciones que siguen en cola, para que
/// el widget cambie al instante aunque no haya red. Todo en hora de Lima. PURO.
library;

import '../../finanzas/domain/disponible_hoy.dart';
import '../../finanzas/domain/pagos.dart';
import '../../hoy/domain/aviso_hoy.dart';
import '../../hoy/domain/hoy.dart' show horaCorta, pared;
import '../../metas/domain/resumen_meta.dart';
import '../../sueno/domain/horario_sueno.dart';
import '../../sueno/domain/registro_sueno.dart';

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
  'ene', 'feb', 'mar', 'abr', 'may', 'jun',
  'jul', 'ago', 'sep', 'oct', 'nov', 'dic',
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
    'sueno_hora_dormir': horaCorta(prox.inicio),
    'sueno_alarma': prox.alarma ? horaCorta(prox.fin) : '',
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
