/// Reglas de la pantalla del Modo cama: cuidarla de noche (y en un techo).
library;

import 'dart:math' as math;
import 'dart:ui' show Offset;

/// Sin tocar nada ni conversar, se atenúa tras esto.
const Duration kAtenuarTras = Duration(seconds: 45);

/// Brillo del contenido: normal, atenuado y ya dormido.
const double kBrilloNormal = 1;
const double kBrilloAtenuado = 0.35;
const double kBrilloDormido = 0.08;

/// Mientras respira o escucha un relato (con los ojos cerrados) y al tocarla
/// de madrugada: que se vea sin encandilar.
const double kBrilloGuia = 0.45;
const double kBrilloMadrugada = 0.6;

/// Cuánto se mueve el contenido, en píxeles, para no quemar la pantalla.
const double kRadioMovimiento = 12;

/// Dónde va el contenido en este minuto: da una vuelta lenta en 8 minutos.
Offset desplazamientoCama(int minuto) {
  final a = (minuto % 8) * math.pi / 4;
  return Offset(
    (math.cos(a) * kRadioMovimiento).roundToDouble(),
    (math.sin(a) * kRadioMovimiento).roundToDouble(),
  );
}

/// El brillo que toca.
double brilloCama({
  required bool dormido,
  required bool conversando,
  required Duration sinTocar,
  bool guia = false,
  bool madrugada = false,
}) {
  if (guia) return kBrilloGuia;
  if (conversando) return kBrilloNormal;
  if (dormido) return kBrilloDormido;
  if (sinTocar >= kAtenuarTras) return kBrilloAtenuado;
  return madrugada ? kBrilloMadrugada : kBrilloNormal;
}

/// "10:42" y "pm" aparte, para la hora grande.
({String hora, String ampm}) horaGrande(DateTime limaPared) {
  final h = limaPared.hour % 12 == 0 ? 12 : limaPared.hour % 12;
  final m = limaPared.minute.toString().padLeft(2, '0');
  return (hora: '$h:$m', ampm: limaPared.hour < 12 ? 'am' : 'pm');
}

const _dias = [
  'lunes',
  'martes',
  'miércoles',
  'jueves',
  'viernes',
  'sábado',
  'domingo',
];

/// Cuánto va de la noche (7 pm a 7 am), de 0 a 1; null de día.
double? avanceNoche(DateTime limaPared) {
  final h = limaPared.hour;
  if (h >= 7 && h < 19) return null;
  final m = ((h + 24 - 19) % 24) * 60 + limaPared.minute;
  return m / 720;
}

/// "viernes 26".
String fechaCama(DateTime limaPared) =>
    '${_dias[limaPared.weekday - 1]} ${limaPared.day}';

/// Sin cargador no hay forma de saberlo sin una dependencia nueva, así que la
/// pantalla se suelta siempre: tras "buenas noches" y este rato sin tocar,
/// o en reposo y sin tocar este otro, el teléfono se apaga solo como siempre.
/// Un toque la vuelve a prender.
const Duration kSoltarDormido = Duration(minutes: 20);
const Duration kSoltarReposo = Duration(minutes: 60);

/// Para salir con el gesto de atrás hay que hacerlo dos veces en este rato.
const Duration kSalirDosVeces = Duration(seconds: 3);
const kAvisoSalir = 'Para salir, haz atrás otra vez.';

/// Cuándo soltar la pantalla desde el último toque.
Duration soltarTras({required bool dormido}) =>
    dormido ? kSoltarDormido : kSoltarReposo;
