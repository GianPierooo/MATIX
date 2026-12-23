/// Lo que de verdad pasó cada noche: a qué hora se acostó, a qué hora se
/// levantó, cuántas horas salen, la racha de noches cumplidas y el consejo
/// para hoy. Puro, en hora de Lima.
library;

import '../../../core/comandos/fechas_es.dart' show ahoraLima, limaAInstante;
import 'horario_sueno.dart';

/// De dónde salió el dato.
enum FuenteSueno {
  /// Botones "Me voy a dormir" / "Ya estoy despierto".
  boton,

  /// Health Connect (Android) o Salud (iPhone).
  salud,

  /// Lo corrigió a mano.
  manual;

  static FuenteSueno desde(String? s) => FuenteSueno.values.firstWhere(
    (f) => f.name == s,
    orElse: () => FuenteSueno.manual,
  );
}

class NocheSueno {
  const NocheSueno({
    this.id,
    required this.noche,
    this.acostado,
    this.despertado,
    this.fuente = FuenteSueno.boton,
    this.pospuso = 0,
    this.dormidoEn,
    this.dormidoConfirmado = false,
  });

  final String? id;

  /// Día de Lima en que EMPIEZA la noche (00:00 UTC, solo fecha).
  final DateTime noche;

  /// Cuándo se metió a la cama ("Me voy a dormir").
  final DateTime? acostado;
  final DateTime? despertado;
  final FuenteSueno fuente;

  /// Cuántas veces tocó "5 min más" esa mañana.
  final int pospuso;

  /// Cuándo se quedó dormido: estimado con el último uso del teléfono
  /// (Android) o puesto a mano. Solo cuenta si [dormidoConfirmado].
  final DateTime? dormidoEn;
  final bool dormidoConfirmado;

  bool get completa => acostado != null && despertado != null;

  /// Hay una hora estimada esperando que la confirme.
  bool get dormidoPorConfirmar => dormidoEn != null && !dormidoConfirmado;

  /// Tiempo en la cama: de "Me voy a dormir" a "Ya estoy despierto".
  Duration? get enCama {
    if (!completa) return null;
    final d = despertado!.difference(acostado!);
    return d.isNegative ? null : d;
  }

  /// Horas dormidas: desde que se quedó dormido si lo confirmó (y cae dentro
  /// de la noche); si no, las horas en cama.
  Duration? get dormido {
    final cama = enCama;
    if (cama == null) return null;
    final ini = dormidoEn;
    if (dormidoConfirmado &&
        ini != null &&
        !ini.isBefore(acostado!) &&
        ini.isBefore(despertado!)) {
      return despertado!.difference(ini);
    }
    return cama;
  }

  /// [borrarDormido]: se volvió a acostar, la hora estimada ya no vale.
  NocheSueno copyWith({
    DateTime? acostado,
    DateTime? despertado,
    FuenteSueno? fuente,
    int? pospuso,
    DateTime? dormidoEn,
    bool? dormidoConfirmado,
    bool borrarDormido = false,
  }) => NocheSueno(
    id: id,
    noche: noche,
    acostado: acostado ?? this.acostado,
    despertado: despertado ?? this.despertado,
    fuente: fuente ?? this.fuente,
    pospuso: pospuso ?? this.pospuso,
    dormidoEn: borrarDormido ? null : dormidoEn ?? this.dormidoEn,
    dormidoConfirmado: borrarDormido
        ? false
        : dormidoConfirmado ?? this.dormidoConfirmado,
  );

  static NocheSueno desdeFila(Map<String, dynamic> f) {
    final n = DateTime.parse(f['noche'] as String);
    DateTime? t(String k) {
      final v = f[k];
      return v is String ? DateTime.parse(v).toUtc() : null;
    }

    return NocheSueno(
      id: f['id'] as String?,
      noche: DateTime.utc(n.year, n.month, n.day),
      acostado: t('acostado'),
      despertado: t('despertado'),
      fuente: FuenteSueno.desde(f['fuente'] as String?),
      pospuso: (f['pospuso'] as num?)?.toInt() ?? 0,
      dormidoEn: t('dormido_en'),
      dormidoConfirmado: f['dormido_confirmado'] == true,
    );
  }

  Map<String, dynamic> aFila() => {
    'noche': fechaIso(noche),
    'acostado': acostado?.toUtc().toIso8601String(),
    'despertado': despertado?.toUtc().toIso8601String(),
    'fuente': fuente.name,
    'pospuso': pospuso,
    'dormido_en': dormidoEn?.toUtc().toIso8601String(),
    'dormido_confirmado': dormidoConfirmado,
  };
}

String fechaIso(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-'
    '${d.month.toString().padLeft(2, '0')}-'
    '${d.day.toString().padLeft(2, '0')}';

DateTime _soloDia(DateTime pared) =>
    DateTime.utc(pared.year, pared.month, pared.day);

/// ¿A qué noche pertenece "Me voy a dormir" tocado en [instante]?
/// Antes del mediodía de Lima cuenta como la noche de AYER (se acostó de
/// madrugada); desde el mediodía, la de hoy.
DateTime nocheDeAcostarse(DateTime instante) {
  final p = ahoraLima(instante);
  final dia = _soloDia(p);
  return p.hour < 12 ? dia.subtract(const Duration(days: 1)) : dia;
}

/// ¿A qué noche pertenece "Ya estoy despierto" tocado en [instante]? A la
/// que terminó esa mañana: la que empezó el día anterior. Si se despierta
/// pasado el mediodía (siesta larga, turno raro) igual es la de ayer.
DateTime nocheDeDespertar(DateTime instante) =>
    _soloDia(ahoraLima(instante)).subtract(const Duration(days: 1));

/// Una noche cuenta como cumplida si durmió 7 a 8,5 h y se acostó a más
/// tardar 30 min después de su hora de dormir.
const Duration kToleranciaAcostarse = Duration(minutes: 30);

bool nocheCumplida(NocheSueno n, HorarioSueno h) {
  final d = n.dormido;
  if (d == null) return false;
  if (d < kSuenoMinimo || d > kSuenoMaximo) return false;
  final prog = h.nocheDe(n.noche);
  return !n.acostado!.isAfter(prog.inicio.add(kToleranciaAcostarse));
}

/// Cómo le fue a una noche con dato, separando las horas dormidas de la
/// hora de acostarse: "dormiste bien, te acostaste 1 h 10 min tarde".
String estadoNoche(NocheSueno n, HorarioSueno h) {
  final d = n.dormido;
  if (d == null) return '';
  if (nocheCumplida(n, h)) return 'meta cumplida';
  final tarde = n.acostado!.difference(h.nocheDe(n.noche).inicio);
  final esTarde = tarde > kToleranciaAcostarse;
  final cola = 'te acostaste ${duracionTexto(tarde)} tarde';
  final horas = d < kSuenoMinimo
      ? 'te faltó sueño'
      : d > kSuenoMaximo
      ? 'dormiste de más'
      : 'dormiste bien';
  return esTarde ? '$horas, $cola' : horas;
}

/// Noches cumplidas seguidas, contando hacia atrás desde la última noche
/// que ya terminó. Si la última noche todavía no tiene registro (es de
/// mañana y aún no confirma), se salta sin romper la racha.
int racha(List<NocheSueno> noches, HorarioSueno h, DateTime ahora) {
  final porDia = {for (final n in noches) n.noche: n};
  final hoy = _soloDia(ahoraLima(ahora));
  var dia = hoy.subtract(const Duration(days: 1));
  // La noche de ayer todavía no termina o aún no se registra: no cuenta ni
  // rompe.
  final ayer = porDia[dia];
  if (ayer == null || !ayer.completa) {
    dia = dia.subtract(const Duration(days: 1));
  }
  var cuenta = 0;
  for (var i = 0; i < 400; i++) {
    final n = porDia[dia];
    if (n == null || !nocheCumplida(n, h)) break;
    cuenta++;
    dia = dia.subtract(const Duration(days: 1));
  }
  return cuenta;
}

/// Una barra del gráfico semanal.
class BarraSueno {
  const BarraSueno({
    required this.noche,
    required this.horas,
    required this.cumplida,
  });

  final DateTime noche;

  /// `null`: sin dato.
  final double? horas;
  final bool cumplida;
}

/// Las últimas 7 noches terminadas (la más vieja primero).
List<BarraSueno> semana(
  List<NocheSueno> noches,
  HorarioSueno h,
  DateTime ahora,
) {
  final porDia = {for (final n in noches) n.noche: n};
  final ultima = _soloDia(ahoraLima(ahora)).subtract(const Duration(days: 1));
  return [
    for (var i = 6; i >= 0; i--)
      () {
        final dia = ultima.subtract(Duration(days: i));
        final n = porDia[dia];
        final d = n?.dormido;
        return BarraSueno(
          noche: dia,
          horas: d == null ? null : d.inMinutes / 60,
          cumplida: n != null && nocheCumplida(n, h),
        );
      }(),
  ];
}

/// Promedio de horas de las noches con dato (null si no hay).
double? promedioHoras(List<BarraSueno> barras) {
  final con = barras.where((b) => b.horas != null).toList();
  if (con.isEmpty) return null;
  return con.map((b) => b.horas!).reduce((a, b) => a + b) / con.length;
}

/// "Anoche dormiste 6 h 40 min, hoy intenta acostarte 9:45 pm."
///
/// Si le faltó sueño, adelanta la hora de dormir de hoy lo que le faltó,
/// con un máximo de 30 min y redondeado a 15. Si cumplió, lo felicita.
String? consejoDeHoy(List<NocheSueno> noches, HorarioSueno h, DateTime ahora) {
  final hoy = _soloDia(ahoraLima(ahora));
  final anoche = noches
      .where((n) => n.noche == hoy.subtract(const Duration(days: 1)))
      .firstOrNull;
  final d = anoche?.dormido;
  if (d == null) return null;
  final dormirHoy = h.nocheDe(hoy);
  final hora = minutoLima(dormirHoy.inicio);
  if (d >= kSuenoMinimo) {
    return 'Anoche dormiste ${duracionTexto(d)}. Bien ahí: hoy repite y '
        'acuéstate a las ${horaAmPm(hora)}.';
  }
  final falta = kSuenoMinimo - d;
  var adelanto = falta.inMinutes.clamp(15, 30);
  adelanto = ((adelanto + 14) ~/ 15) * 15;
  if (adelanto > 30) adelanto = 30;
  final sugerida = (hora - adelanto) % (24 * 60);
  return 'Anoche dormiste ${duracionTexto(d)}, hoy intenta acostarte a las '
      '${horaAmPm(sugerida)}.';
}

/// Para registrar a mano: arma el instante de una hora de Lima en un día.
DateTime instanteLima(DateTime diaLima, MinutoDia m) =>
    limaAInstante(_soloDia(diaLima).add(Duration(minutes: m)));
