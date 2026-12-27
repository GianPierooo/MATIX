/// Aprender de Gian sin IA: qué pide en la cama y a qué hora. Los pedidos
/// son la evidencia (solo en el teléfono); quien cuenta y decide es el motor
/// común (`core/aprender`, docs/Aprender_Sin_IA.md): cada frase es un tema de
/// Sueño cuyo valor es la hora en que la pides. Así se ve, se corrige, se
/// olvida y se pausa desde "Lo que Matix sabe de ti".
library;

import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import '../../../core/aprender/memoria.dart';
import '../../../core/aprender/motor.dart';
import '../../../core/aprender/sabido.dart';
import '../../../core/comandos/fechas_es.dart' show limaAInstante;
import '../../sueno/domain/aprendido_sueno.dart' show cercaDe;
import 'frases_cama.dart';

/// Cada vez que pidió algo.
@immutable
class PedidoCama {
  const PedidoCama({required this.texto, required this.en});

  /// Tal como lo dijo (la última vez), para mostrarlo y volver a pedirlo.
  final String texto;

  /// Hora de Lima en que lo pidió (DateTime "de pared", sin zona).
  final DateTime en;

  String get clave => claveCama(texto);

  Map<String, dynamic> toJson() => {'t': texto, 'en': en.toIso8601String()};

  factory PedidoCama.fromJson(Map<String, dynamic> j) => PedidoCama(
    texto: j['t'] as String,
    en: DateTime.parse(j['en'] as String),
  );
}

/// Dos frases iguales salvo tildes, signos o "oye Matix" son la misma.
String claveCama(String texto) => sinLlamadoCama(planoCama(texto));

/// Lo que se guarda como mucho, y hasta cuándo.
const int kMaxPedidos = 300;
const Duration kOlvidarTras = Duration(days: 180);

/// ¿Vale la pena aprender esta frase? No: respuestas cortas ("sí", "mañana"),
/// cerrar, ni frases de una sola palabra.
bool aprendible(String texto) {
  final n = claveCama(texto);
  if (n.split(' ').length < 2) return false;
  if (siONoCama(texto) != null) return false;
  if (intencionCama(texto) == IntencionCama.cerrar) return false;
  return n.length <= 80;
}

int _distanciaMin(int a, int b) {
  final d = (a - b).abs() % Duration.minutesPerDay;
  return math.min(d, Duration.minutesPerDay - d);
}

/// Lo que suele pedir: la frase y a qué hora.
@immutable
class Habito {
  const Habito({
    required this.texto,
    required this.clave,
    required this.conclusion,
  });

  /// Tal como lo dijo la última vez.
  final String texto;
  final String clave;
  final Conclusion conclusion;

  /// La hora en que lo pide (minutos del día, de Lima).
  int get minuto => int.parse(conclusion.valor);
}

/// El tema de una frase del Modo cama.
Tema temaPedidoCama(String clave) => Tema(AreaAprender.sueno, 'pide', clave);

/// Cada pedido como señal: la frase y la hora en que la pidió.
List<Senal> senalesCama(List<PedidoCama> pedidos) => [
  for (final p in pedidos)
    Senal(
      temaPedidoCama(p.clave),
      '${p.en.hour * 60 + p.en.minute}',
      p.en,
      anotada: limaAInstante(p.en),
    ),
];

/// Todo lo que el motor concluye de tus pedidos (ya sin lo olvidado ni lo
/// pausado), lo más seguro primero.
List<Habito> todoLoAprendido(
  List<PedidoCama> pedidos,
  Memoria memoria,
  DateTime ahora,
) {
  final senales = senalesCama(pedidos);
  final ultimo = <String, PedidoCama>{};
  for (final p in pedidos) {
    final u = ultimo[p.clave];
    if (u == null || !p.en.isBefore(u.en)) ultimo[p.clave] = p;
  }
  final hs = <Habito>[];
  for (final e in ultimo.entries) {
    final c = concluir(
      temaPedidoCama(e.key),
      senales,
      memoria: memoria,
      ahora: ahora,
      regla: const Regla.hora(),
    );
    if (c == null) continue;
    hs.add(Habito(texto: e.value.texto.trim(), clave: e.key, conclusion: c));
  }
  double fuerza(Habito h) =>
      h.conclusion.confianza * h.conclusion.veces +
      (h.conclusion.puesto ? 100 : 0);
  hs.sort((a, b) => fuerza(b).compareTo(fuerza(a)));
  return hs;
}

/// Hasta [n] cosas que sueles pedir a esta hora (una hora antes o después).
List<Habito> sugerenciasCama(
  List<PedidoCama> pedidos,
  Memoria memoria,
  DateTime ahora, {
  int n = 3,
}) {
  final m = ahora.hour * 60 + ahora.minute;
  return todoLoAprendido(
    pedidos,
    memoria,
    ahora,
  ).where((h) => _distanciaMin(h.minuto, m) <= 60).take(n).toList();
}

/// Para "Lo que Matix sabe de ti". La hora se corrige con el reloj; nunca se
/// pregunta en la frase de la semana (son solo botones de la cama).
List<Sabido> sabidoCama(
  List<PedidoCama> pedidos,
  Memoria memoria,
  DateTime ahora,
) => [
  for (final h in todoLoAprendido(pedidos, memoria, ahora))
    Sabido(
      id: h.conclusion.tema.clave,
      area: AreaAprender.sueno,
      texto: 'En la cama sueles pedir «${h.texto}» ${cercaDe(h.minuto)}',
      porque: h.conclusion.porque,
      nivel: h.conclusion.nivel,
      tema: h.conclusion.tema,
      valor: h.conclusion.valor,
      esHora: true,
    ),
];

/// Suma un pedido; olvida lo muy viejo y deja como mucho [kMaxPedidos].
List<PedidoCama> anotarPedido(
  List<PedidoCama> pedidos,
  String texto,
  DateTime ahora,
) {
  final lista = [
    for (final p in pedidos)
      if (ahora.difference(p.en) <= kOlvidarTras) p,
    if (aprendible(texto)) PedidoCama(texto: texto.trim(), en: ahora),
  ];
  return lista.length <= kMaxPedidos
      ? lista
      : lista.sublist(lista.length - kMaxPedidos);
}

/// Saca todo lo de esa frase.
List<PedidoCama> olvidarPedido(List<PedidoCama> pedidos, String clave) => [
  for (final p in pedidos)
    if (p.clave != clave) p,
];
