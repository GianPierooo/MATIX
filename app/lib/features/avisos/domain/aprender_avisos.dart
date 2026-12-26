/// Aprender qué avisos no atiendes, sin IA: cuenta, por tipo de aviso,
/// cuántas veces seguidas sonó sin que hicieras nada, y a partir de un
/// número ofrece UNA vez "¿Bajo este aviso?". Nunca decide solo. Pura.
///
/// "No tocó" no es "no lo leyó": el aviso se lee en la pantalla bloqueada y
/// uno puede tomar el vaso de agua sin tocarlo. Por eso:
/// - Cuenta como atendido cualquier toque o botón, y también hacer lo que
///   recuerda por otro lado (anotar el agua o la comida: `hechos`).
/// - En Android se sabe si el aviso sigue en la barra: si sigue, todavía no
///   cuenta (no lo has visto); si lo quitaste sin abrirlo, cuenta.
/// - En iPhone no se sabe nada de eso: cuenta tras [kRespuestaEspera] sin
///   respuesta, y pide más veces seguidas antes de preguntar.
/// - Solo pregunta; la respuesta (callado, a otra hora o nada) la das tú.
///
/// Mismos conceptos que el motor de BASE (`core/aprender`: señal, gesto,
/// conclusión con mínimo de señales); cuando BASE llegue a main, cada
/// [RespuestaAviso] se anota como una señal del área `avisos` y esto se
/// vuelve un adaptador (ver la nota de la ronda 3 de notificaciones).
library;

import '../../../core/comandos/fechas_es.dart' show ahoraLima;
import '../../../core/notificaciones/plan_avisos.dart';
import '../../../core/notificaciones/registro_avisos.dart' show AccionBitacora;

/// Cuánto se espera una respuesta antes de dar el aviso por no atendido.
const kRespuestaEspera = Duration(hours: 20);

/// Veces seguidas sin atender antes de preguntar: Android (se sabe si lo
/// quitaste) y iPhone (no se sabe).
const kSeguidosAndroid = 5;
const kSeguidosIphone = 8;

/// Qué pasó con un aviso que sonó.
enum RespuestaAviso {
  /// Lo tocaste, usaste un botón o hiciste lo que recordaba.
  atendido,

  /// Android: lo quitaste de la barra sin abrirlo.
  quitado,

  /// Pasó [kRespuestaEspera] sin respuesta (o en iPhone, sin saber más).
  sinRespuesta,
}

/// Lo que se sabe de un aviso que sonó a las [sono]; `null` si todavía no
/// se puede decir (sigue en la barra y no pasó la espera).
RespuestaAviso? respuestaDe(
  SolicitudAviso s,
  DateTime sono, {
  required List<AccionBitacora> bitacora,
  required Set<int>? activas,
  required Map<String, DateTime> hechos,
  required DateTime ahora,
}) {
  final fin = sono.add(kRespuestaEspera);
  final toco = bitacora.any(
    (b) => b.id == s.id && !b.en.isBefore(sono) && b.en.isBefore(fin),
  );
  final hecho = s.clave == null ? null : hechos[s.clave];
  if (toco || (hecho != null && hecho.isAfter(sono))) {
    return RespuestaAviso.atendido;
  }
  if (activas != null && !activas.contains(s.id)) {
    return RespuestaAviso.quitado;
  }
  return ahora.isAfter(fin) ? RespuestaAviso.sinRespuesta : null;
}

/// La cuenta de un tipo de aviso: cuántas veces seguidas sin atender, y el
/// último aviso ya contado (para no contarlo dos veces).
class CuentaAviso {
  const CuentaAviso({
    required this.seguidos,
    required this.hasta,
    required this.titulo,
    this.hora,
  });
  final int seguidos;
  final DateTime hasta;

  /// Título del último aviso (para la pregunta) y su hora en Lima (minuto
  /// del día, para "A otra hora").
  final String titulo;
  final int? hora;

  Map<String, dynamic> toJson() => {
    's': seguidos,
    'h': hasta.toUtc().toIso8601String(),
    't': titulo,
    'm': hora,
  };

  static CuentaAviso deJson(Map<String, dynamic> j) => CuentaAviso(
    seguidos: (j['s'] as num).toInt(),
    hasta: DateTime.parse(j['h'] as String),
    titulo: j['t'] as String? ?? '',
    hora: (j['m'] as num?)?.toInt(),
  );
}

/// Pone al día las [cuentas] con lo entregado que ya se puede juzgar.
Map<String, CuentaAviso> actualizarCuentas(
  Map<String, CuentaAviso> cuentas, {
  required List<SolicitudAviso> entregados,
  required List<AccionBitacora> bitacora,
  required Set<int>? activas,
  required Map<String, DateTime> hechos,
  required DateTime ahora,
}) {
  final fuera = {...cuentas};
  final orden = [
    for (final s in entregados)
      if (aprendible(s) && !s.callado && !s.cuando.isAfter(ahora)) s,
  ]..sort((a, b) => a.cuando.compareTo(b.cuando));
  for (final s in orden) {
    final tipo = tipoAviso(s);
    final c = fuera[tipo];
    if (c != null && !s.cuando.isAfter(c.hasta)) continue;
    final r = respuestaDe(
      s,
      s.cuando,
      bitacora: bitacora,
      activas: activas,
      hechos: hechos,
      ahora: ahora,
    );
    // Lo que todavía no se puede juzgar corta: lo de después espera.
    if (r == null) continue;
    final p = ahoraLima(s.cuando);
    fuera[tipo] = CuentaAviso(
      seguidos: r == RespuestaAviso.atendido ? 0 : (c?.seguidos ?? 0) + 1,
      hasta: s.cuando,
      titulo: sinEmojis(s.titulo),
      hora: p.hour * 60 + p.minute,
    );
  }
  return fuera;
}

/// El tipo por el que toca preguntar "¿Bajo este aviso?", o `null`. Uno a
/// la vez, el de más veces seguidas; nunca dos veces el mismo, y nunca uno
/// que ya ajustaste.
String? tipoParaPreguntar(
  Map<String, CuentaAviso> cuentas, {
  required Set<String> preguntados,
  required Iterable<String> ajustados,
  required bool sabeSiLoQuitaste,
}) {
  final minimo = sabeSiLoQuitaste ? kSeguidosAndroid : kSeguidosIphone;
  String? mejor;
  for (final e in cuentas.entries) {
    if (e.value.seguidos < minimo) continue;
    if (preguntados.contains(e.key) || ajustados.contains(e.key)) continue;
    if (mejor == null || e.value.seguidos > cuentas[mejor]!.seguidos) {
      mejor = e.key;
    }
  }
  return mejor;
}

/// La pregunta, en palabras de Matix.
({String titulo, String cuerpo}) textoPregunta(CuentaAviso c) => (
  titulo: '¿Bajo "${c.titulo}"?',
  cuerpo:
      'Te sonó ${c.seguidos} veces seguidas y no lo tocaste. Puedo hacer '
      'que llegue callado (sigue en la barra, sin sonar) o pasarlo a otra '
      'hora. Si lo usas sin tocarlo, déjalo así.',
);

/// Lo que elegiste, como ajuste: callado, o los minutos para pasar de
/// [desde] a [hasta] (minutos del día, Lima). `null` si no cambia nada.
AjusteAprendido? ajusteAOtraHora(int desde, int hasta) {
  final d = hasta - desde;
  return d == 0 ? null : AjusteAprendido(minutos: d);
}
