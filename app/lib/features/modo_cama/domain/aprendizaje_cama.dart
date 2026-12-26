/// Aprender de Gian sin IA: qué pide y a qué hora. Frecuencia + recencia con
/// decaimiento (lo de hace un mes pesa poco), mirando solo la franja de la
/// hora actual. Vive solo en el teléfono.
library;

import 'dart:math' as math;

import 'package:flutter/foundation.dart';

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

/// Lo que pesa la mitad tras este tiempo.
const Duration kVidaMedia = Duration(days: 10);

/// Franja: la hora de ahora ± esto (dando la vuelta a medianoche).
const int kFranjaHoras = 1;

/// Debajo de este puntaje no se sugiere (una sola vez hace tiempo no basta).
const double kPuntajeMinimo = 1.2;

/// Lo que se guarda como mucho, y hasta cuándo.
const int kMaxPedidos = 300;
const Duration kOlvidarTras = Duration(days: 90);

/// ¿Vale la pena aprender esta frase? No: respuestas cortas ("sí", "mañana"),
/// cerrar, ni frases de una sola palabra.
bool aprendible(String texto) {
  final n = claveCama(texto);
  if (n.split(' ').length < 2) return false;
  if (siONoCama(texto) != null) return false;
  if (intencionCama(texto) == IntencionCama.cerrar) return false;
  return n.length <= 80;
}

int _distanciaHoras(int a, int b) {
  final d = (a - b).abs() % 24;
  return math.min(d, 24 - d);
}

double _peso(DateTime en, DateTime ahora) {
  final dias = ahora.difference(en).inMinutes / (60 * 24);
  if (dias < 0) return 1;
  return math.pow(0.5, dias / kVidaMedia.inDays).toDouble();
}

/// Una sugerencia con lo que costó llegar a ella (para "Lo que aprendí").
@immutable
class Habito {
  const Habito({
    required this.texto,
    required this.clave,
    required this.veces,
    required this.puntaje,
    required this.horaTipica,
  });

  final String texto;
  final String clave;
  final int veces;
  final double puntaje;

  /// La hora en que más lo pide (0-23).
  final int horaTipica;
}

/// Hasta [n] cosas que suele pedir a esta hora, la más fuerte primero.
List<Habito> sugerenciasCama(
  List<PedidoCama> pedidos,
  DateTime ahora, {
  int n = 3,
}) {
  final porClave = <String, List<PedidoCama>>{};
  for (final p in pedidos) {
    if (_distanciaHoras(p.en.hour, ahora.hour) > kFranjaHoras) continue;
    (porClave[p.clave] ??= []).add(p);
  }
  final hs = <Habito>[];
  for (final e in porClave.entries) {
    final puntaje = e.value.fold<double>(0, (s, p) => s + _peso(p.en, ahora));
    if (puntaje < kPuntajeMinimo) continue;
    hs.add(_habito(e.key, e.value, puntaje));
  }
  hs.sort((a, b) => b.puntaje.compareTo(a.puntaje));
  return hs.take(n).toList();
}

/// Todo lo aprendido, a cualquier hora (para verlo y borrarlo).
List<Habito> todoLoAprendido(List<PedidoCama> pedidos, DateTime ahora) {
  final porClave = <String, List<PedidoCama>>{};
  for (final p in pedidos) {
    (porClave[p.clave] ??= []).add(p);
  }
  final hs = [
    for (final e in porClave.entries)
      _habito(
        e.key,
        e.value,
        e.value.fold<double>(0, (s, p) => s + _peso(p.en, ahora)),
      ),
  ];
  hs.sort((a, b) => b.puntaje.compareTo(a.puntaje));
  return hs;
}

Habito _habito(String clave, List<PedidoCama> ps, double puntaje) {
  final porHora = <int, int>{};
  for (final p in ps) {
    porHora[p.en.hour] = (porHora[p.en.hour] ?? 0) + 1;
  }
  final hora = porHora.entries.reduce((a, b) => b.value > a.value ? b : a).key;
  final ultimo = ps.reduce((a, b) => b.en.isAfter(a.en) ? b : a);
  return Habito(
    texto: ultimo.texto.trim(),
    clave: clave,
    veces: ps.length,
    puntaje: puntaje,
    horaTipica: hora,
  );
}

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
