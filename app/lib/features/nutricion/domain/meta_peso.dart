import 'perfil.dart';
import 'registro.dart';

/// Meta principal de peso (bajar, subir o mantener) con un ritmo SANO.
///
/// Sin IA, con reglas conservadoras:
/// - Bajar: hasta 1 % de tu peso por semana (y nunca más de 1 kg). Si no hay
///   fecha, 0,5 % por semana.
/// - Subir (ganar músculo): hasta 0,5 kg por semana; sin fecha, 0,25.
/// - 1 kg de cambio ≈ 7700 kcal, repartidas en los 7 días.
/// - Las kcal del día nunca bajan de un piso (1500 hombre, 1200 mujer): si el
///   ritmo lo pide, se frena el ritmo y se corre la fecha.
/// - Proteína: 2 g/kg al bajar (cuida el músculo), 1,8 al subir, 1,6 al
///   mantener.
const kcalPorKg = 7700;
const ritmoMaxBajarPct = 0.01;
const ritmoMaxBajarKg = 1.0;
const ritmoMaxGanarKg = 0.5;

class PlanMetaPeso {
  const PlanMetaPeso({
    required this.objetivo,
    required this.ritmoKgSemana,
    required this.ajusteKcal,
    required this.proteinaGKg,
    required this.llegada,
    required this.texto,
    this.ritmoPedido,
    this.frenado = false,
  });

  final Objetivo objetivo;

  /// Siempre positivo; el signo lo da el objetivo.
  final double ritmoKgSemana;

  /// Kcal sobre (+) o bajo (−) tu mantenimiento.
  final int ajusteKcal;
  final double proteinaGKg;

  /// Cuándo llegas a ese ritmo (null si es mantener).
  final DateTime? llegada;

  /// El ritmo que pedía tu fecha (null si no pusiste fecha).
  final double? ritmoPedido;

  /// true si tu fecha pedía un ritmo poco sano y se frenó.
  final bool frenado;

  /// Explicación simple, sin extremos.
  final String texto;
}

/// El plan para ir de [pesoActual] a [pesoMeta] (opcional, para el
/// [fechaMeta]). [mantenimiento] permite cuidar el piso de kcal.
PlanMetaPeso planMetaPeso({
  required double pesoActual,
  required double pesoMeta,
  DateTime? fechaMeta,
  required DateTime hoy,
  int? mantenimiento,
  String? sexo,
}) {
  final h = soloDia(hoy);
  final dif = pesoMeta - pesoActual;
  if (dif.abs() < 0.5) {
    return PlanMetaPeso(
      objetivo: Objetivo.mantener,
      ritmoKgSemana: 0,
      ajusteKcal: 0,
      proteinaGKg: 1.6,
      llegada: null,
      texto:
          'Ya estás en tu peso meta: toca mantener. Come cerca de tu '
          'mantenimiento${mantenimiento == null ? '' : ' ($mantenimiento kcal)'} '
          'y sigue pesándote una vez por semana.',
    );
  }
  final bajar = dif < 0;
  final kg = dif.abs();
  final maximo = bajar
      ? _min(ritmoMaxBajarKg, pesoActual * ritmoMaxBajarPct)
      : ritmoMaxGanarKg;
  final porDefecto = bajar ? pesoActual * 0.005 : 0.25;

  double? pedido;
  if (fechaMeta != null) {
    final dias = soloDia(fechaMeta).difference(h).inDays;
    pedido = dias < 7 ? double.infinity : kg / (dias / 7);
  }
  var ritmo = pedido ?? porDefecto;
  var frenado = false;
  if (ritmo > maximo) {
    ritmo = maximo;
    frenado = true;
  }
  ritmo = _r05(ritmo < 0.05 ? 0.05 : ritmo);

  var ajuste = ((ritmo * kcalPorKg / 7) / 10).round() * 10;
  if (bajar && mantenimiento != null) {
    final piso = sexo == 'hombre' ? 1500 : 1200;
    final margen = mantenimiento - piso;
    if (ajuste > margen) {
      ajuste = margen < 0 ? 0 : (margen / 10).floor() * 10;
      final r = ajuste * 7 / kcalPorKg;
      frenado = frenado || r < ritmo;
      ritmo = r < 0.05 ? 0.05 : _r05Abajo(r);
    }
  }
  final llegada = h.add(Duration(days: (kg / ritmo * 7).ceil()));
  final objetivo = bajar ? Objetivo.bajar : Objetivo.ganar;
  final proteina = bajar ? 2.0 : 1.8;
  final verbo = bajar ? 'bajar' : 'subir';
  final metaTxt = '${_kg(pesoMeta)} kg';
  final ritmoTxt = '${_kg2(ritmo)} kg por semana';
  final kcalTxt = bajar
      ? 'unas $ajuste kcal menos que tu mantenimiento'
      : 'unas $ajuste kcal más que tu mantenimiento';
  final cuidado = bajar
      ? '${_kg(proteina)} g de proteína por kilo para cuidar tu músculo'
      : 'entrena fuerza para que lo que subas sea músculo';

  final String texto;
  if (pedido == null) {
    texto =
        'Sin fecha, te propongo $verbo $ritmoTxt, un ritmo sano: '
        'llegas a $metaTxt hacia el ${fechaCorta(llegada)}. Comerás $kcalTxt, '
        'y $cuidado.';
  } else if (frenado) {
    final pedidoTxt = pedido.isInfinite
        ? 'en menos de una semana'
        : 'a ${_kg2(pedido)} kg por semana';
    texto =
        'Llegar a $metaTxt el ${fechaCorta(fechaMeta!)} pide $verbo '
        '$pedidoTxt, y eso es demasiado rápido: cuesta sostenerlo'
        '${bajar ? ' y pierdes músculo' : ' y sube más grasa que músculo'}. '
        'Te propongo $ritmoTxt: llegas hacia el ${fechaCorta(llegada)}. '
        'Comerás $kcalTxt, y $cuidado.';
  } else {
    texto =
        'Para llegar a $metaTxt el ${fechaCorta(fechaMeta!)} necesitas $verbo '
        '$ritmoTxt. Es un ritmo sano: comerás $kcalTxt, y $cuidado.';
  }
  return PlanMetaPeso(
    objetivo: objetivo,
    ritmoKgSemana: ritmo,
    ajusteKcal: bajar ? -ajuste : ajuste,
    proteinaGKg: proteina,
    llegada: llegada,
    ritmoPedido: pedido == null || pedido.isInfinite ? null : pedido,
    frenado: frenado,
    texto: texto,
  );
}

/// Cuándo llegas a [pesoMeta] al [ritmoKgSemana] actual (con signo). null si
/// vas en la dirección contraria o casi no te mueves.
DateTime? llegadaAlRitmoActual({
  required double pesoActual,
  required double pesoMeta,
  required double? ritmoKgSemana,
  required DateTime hoy,
}) {
  final r = ritmoKgSemana;
  if (r == null || r.abs() < 0.05) return null;
  final dif = pesoMeta - pesoActual;
  if (dif.abs() < 0.5) return null;
  if (dif.sign != r.sign) return null;
  final semanas = dif / r;
  if (semanas > 260) return null; // más de 5 años: no es una proyección útil
  return soloDia(hoy).add(Duration(days: (semanas * 7).ceil()));
}

const _meses = [
  'ene',
  'feb',
  'mar',
  'abr',
  'may',
  'jun',
  'jul',
  'ago',
  'set',
  'oct',
  'nov',
  'dic',
];

/// "1 mar 2027".
String fechaCorta(DateTime d) => '${d.day} ${_meses[d.month - 1]} ${d.year}';

double _min(double a, double b) => a < b ? a : b;
double _r05(double v) => (v * 20).round() / 20;
double _r05Abajo(double v) => (v * 20).floor() / 20;

String _kg(double v) =>
    (v == v.roundToDouble() ? v.toInt().toString() : v.toStringAsFixed(1))
        .replaceAll('.', ',');

String _kg2(double v) {
  final s = v.toStringAsFixed(2);
  final limpio = s.endsWith('0') ? s.substring(0, s.length - 1) : s;
  return limpio.replaceAll('.', ',');
}
