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
/// Es un adaptador del motor común (`core/aprender`, docs/Aprender_Sin_IA.md):
/// cada aviso que sonó es una señal del área `avisos` ("atendido" o
/// "ignorado") y `concluir` decide si ya toca preguntar. Lo que respondes se
/// guarda en la memoria común (`core/notificaciones/memoria_avisos.dart`): se
/// ve, se corrige, se olvida y se pausa en "Lo que Matix sabe de ti".
library;

import '../../../core/aprender/memoria.dart';
import '../../../core/aprender/motor.dart';
import '../../../core/aprender/sabido.dart';
import '../../../core/comandos/fechas_es.dart' show ahoraLima;
import '../../../core/formatos.dart' show horaMatix;
import '../../../core/notificaciones/memoria_avisos.dart';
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

/// Una vez que sonó un aviso de un tipo: cuándo y si lo atendiste.
typedef VezAviso = ({DateTime cuando, bool atendido});

/// Cuántas veces sonadas se guardan por tipo (de sobra para 8 seguidas).
const kVecesGuardadas = 12;

/// La cuenta de un tipo de aviso: las últimas veces que sonó (la evidencia
/// que lee el motor) y el último aviso ya contado (para no contarlo dos
/// veces).
class CuentaAviso {
  const CuentaAviso({
    required this.veces,
    required this.hasta,
    required this.titulo,
    this.hora,
  });
  final List<VezAviso> veces;
  final DateTime hasta;

  /// Título del último aviso (para la pregunta) y su hora en Lima (minuto
  /// del día, para "A otra hora").
  final String titulo;
  final int? hora;

  /// Veces seguidas sin atender, desde lo último atendido (o desde que lo
  /// olvidaste, si das [desde]).
  int seguidos({DateTime? desde}) {
    var n = 0;
    for (final v in veces.reversed) {
      if (v.atendido || (desde != null && !v.cuando.isAfter(desde))) break;
      n++;
    }
    return n;
  }

  CuentaAviso sumar(DateTime cuando, bool atendido, String titulo, int hora) {
    final l = [...veces, (cuando: cuando, atendido: atendido)];
    return CuentaAviso(
      veces: l.length > kVecesGuardadas
          ? l.sublist(l.length - kVecesGuardadas)
          : l,
      hasta: cuando,
      titulo: titulo,
      hora: hora,
    );
  }

  /// Las señales para el motor.
  List<Senal> senales(String tipo) => [
    for (final v in veces)
      Senal(temaAviso(tipo), v.atendido ? 'atendido' : 'ignorado', v.cuando),
  ];

  Map<String, dynamic> toJson() => {
    'v': [
      for (final v in veces) [v.cuando.toUtc().toIso8601String(), v.atendido],
    ],
    'h': hasta.toUtc().toIso8601String(),
    't': titulo,
    'm': hora,
  };

  /// Lee también lo guardado en la ronda 3, que solo llevaba cuántas veces
  /// seguidas ('s'): se vuelven esas veces sin atender, todas en [hasta]
  /// (el motor solo necesita el orden). Nada de lo ya contado se pierde.
  static CuentaAviso deJson(Map<String, dynamic> j) {
    final hasta = DateTime.parse(j['h'] as String);
    final crudas = j['v'] as List?;
    final List<VezAviso> veces;
    if (crudas != null) {
      veces = [
        for (final x in crudas)
          (
            cuando: DateTime.parse((x as List)[0] as String),
            atendido: x[1] as bool,
          ),
      ];
    } else {
      final s = (j['s'] as num?)?.toInt() ?? 0;
      veces = s == 0
          ? [(cuando: hasta, atendido: true)]
          : [
              for (var i = 0; i < s && i < kVecesGuardadas; i++)
                (cuando: hasta, atendido: false),
            ];
    }
    return CuentaAviso(
      veces: veces,
      hasta: hasta,
      titulo: j['t'] as String? ?? '',
      hora: (j['m'] as num?)?.toInt(),
    );
  }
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
    fuera[tipo] =
        (c ?? CuentaAviso(veces: const [], hasta: s.cuando, titulo: '')).sumar(
          s.cuando,
          r == RespuestaAviso.atendido,
          sinEmojis(s.titulo),
          p.hour * 60 + p.minute,
        );
  }
  return fuera;
}

/// Cuántas seguidas pide el motor antes de preguntar, según se sepa o no si
/// quitaste el aviso.
int minimoSeguidos({required bool sabeSiLoQuitaste}) =>
    sabeSiLoQuitaste ? kSeguidosAndroid : kSeguidosIphone;

/// Lo que el motor concluye de un tipo de aviso: con las últimas
/// [minimoSeguidos] veces todas sin atender, "ignorado". Si ya respondiste,
/// lo que dijiste (`dichoPorTi`). En pausa u olvidado, lo que corresponda.
Conclusion? concluirAviso(
  String tipo,
  CuentaAviso c, {
  required Memoria memoria,
  required bool sabeSiLoQuitaste,
  required DateTime ahora,
}) {
  final n = minimoSeguidos(sabeSiLoQuitaste: sabeSiLoQuitaste);
  return concluir(
    temaAviso(tipo),
    c.senales(tipo),
    memoria: memoria,
    ahora: ahora,
    regla: Regla(ultimas: n, minSugiere: n, minPuesto: n, mayoria: 1),
  );
}

/// El tipo por el que toca preguntar "¿Bajo este aviso?", o `null`. Uno a
/// la vez, el de más veces seguidas. Nunca uno sobre el que ya respondiste
/// (queda en la memoria común), ni con lo de avisos en pausa.
String? tipoParaPreguntar(
  Map<String, CuentaAviso> cuentas, {
  required Memoria memoria,
  required bool sabeSiLoQuitaste,
  required DateTime ahora,
}) {
  String? mejor;
  var mas = 0;
  for (final e in cuentas.entries) {
    final c = concluirAviso(
      e.key,
      e.value,
      memoria: memoria,
      sabeSiLoQuitaste: sabeSiLoQuitaste,
      ahora: ahora,
    );
    if (c == null || c.dichoPorTi || c.valor != 'ignorado') continue;
    final n = e.value.seguidos(desde: memoria.olvidadoDesde(temaAviso(e.key)));
    if (n > mas) {
      mejor = e.key;
      mas = n;
    }
  }
  return mejor;
}

/// La pregunta, en palabras de Matix.
({String titulo, String cuerpo}) textoPregunta(
  CuentaAviso c, {
  DateTime? desde,
}) => (
  titulo: '¿Bajo "${c.titulo}"?',
  cuerpo:
      'Te sonó ${c.seguidos(desde: desde)} veces seguidas y no lo tocaste. Puedo hacer '
      'que llegue callado (sigue en la barra, sin sonar) o pasarlo a otra '
      'hora. Si lo usas sin tocarlo, déjalo así.',
);

/// Lo que elegiste, como ajuste: callado, o los minutos para pasar de
/// [desde] a [hasta] (minutos del día, Lima). `null` si no cambia nada.
AjusteAprendido? ajusteAOtraHora(int desde, int hasta) {
  final d = hasta - desde;
  return d == 0 ? null : AjusteAprendido(minutos: d);
}

// ─── En "Lo que Matix sabe de ti" ───────────────────────────────────────────

/// Lo que cambia en tus avisos, en corto: si cambia, hay que rearmarlos.
String firmaAvisos(Memoria m) {
  final a = ajustesDeMemoria(m).entries.toList()
    ..sort((x, y) => x.key.compareTo(y.key));
  return [
    for (final e in a) '${e.key}=${e.value.callado}/${e.value.minutos}',
  ].join(';');
}

const _nombres = {
  'nutricion-agua': 'Toma un vaso de agua',
  'nutricion-desayuno': 'El desayuno',
  'nutricion-almuerzo': 'El almuerzo',
  'nutricion-cena': 'La cena',
  'nutricion-peso': 'Hoy toca pesarte',
};

String _nombre(String tipo, CuentaAviso? c) {
  final t = c?.titulo.trim() ?? '';
  return t.isNotEmpty ? t : _nombres[tipo] ?? 'Un aviso';
}

String _hora(int minutoDelDia) {
  final m = ((minutoDelDia % 1440) + 1440) % 1440;
  return horaMatix(DateTime(2000, 1, 1, m ~/ 60, m % 60));
}

/// A qué hora llega un aviso corrido: "a las 9:00 am" o "30 min más tarde".
String _corrido(int m, int? hora) => hora != null
    ? 'a las ${_hora(hora + m)}'
    : m > 0
    ? '$m min más tarde'
    : '${-m} min antes';

/// Cómo se lee una decisión sobre un aviso.
String textoDecision(String nombre, String valor, {int? hora}) {
  if (valor == kValorCallado) return '"$nombre" llega callado';
  final m = minutosDeValor(valor);
  if (m == 0) return '"$nombre" suena aunque no lo toques';
  return '"$nombre" llega ${_corrido(m, hora)}';
}

/// Lo que Matix sabe de tus avisos: lo que le dijiste (se corrige y se
/// olvida) y lo que va notando (cuántas veces seguidas sonó sin que lo
/// tocaras; se olvida). Nada de esto sale en la frase de la semana: la
/// pregunta de avisos es la de la bandeja.
List<Sabido> sabidoDeAvisos(
  Memoria memoria,
  Map<String, CuentaAviso> cuentas, {
  required bool sabeSiLoQuitaste,
  required Future<void> Function(Tema) olvidar,
}) {
  final fuera = <Sabido>[];
  final dichos = <String>{};
  for (final e in memoria.fijados.entries) {
    final tipo = tipoDeClave(e.key);
    if (tipo == null) continue;
    dichos.add(tipo);
    final c = cuentas[tipo];
    final nombre = _nombre(tipo, c);
    final valor = e.value.valor;
    fuera.add(
      Sabido(
        id: 'avisos|$tipo',
        area: AreaAprender.avisos,
        texto: textoDecision(nombre, valor, hora: c?.hora),
        porque: 'Me lo dijiste tú',
        nivel: NivelAprender.puesto,
        tema: temaAviso(tipo),
        valor: valor,
        opciones: {
          kValorIgual: 'Que suene como siempre',
          kValorCallado: 'Que llegue callado',
          if (minutosDeValor(valor) != 0)
            valor: 'Que llegue ${_corrido(minutosDeValor(valor), c?.hora)}',
        },
      ),
    );
  }
  if (memoria.estaPausada(AreaAprender.avisos)) return fuera;
  final minimo = minimoSeguidos(sabeSiLoQuitaste: sabeSiLoQuitaste);
  for (final e in cuentas.entries) {
    if (dichos.contains(e.key)) continue;
    final t = temaAviso(e.key);
    final n = e.value.seguidos(desde: memoria.olvidadoDesde(t));
    if (n < 2) continue;
    fuera.add(
      Sabido(
        id: 'avisos-cuenta|${e.key}',
        area: AreaAprender.avisos,
        texto:
            '"${_nombre(e.key, e.value)}" sonó $n veces seguidas sin que lo '
            'tocaras',
        porque: n >= minimo
            ? 'Te pregunto una vez si lo bajo'
            : 'Con $minimo seguidas te pregunto una vez si lo bajo',
        nivel: NivelAprender.nada,
        alOlvidar: () => olvidar(t),
      ),
    );
  }
  return fuera;
}
