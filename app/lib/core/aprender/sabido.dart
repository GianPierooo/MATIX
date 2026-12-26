/// Cómo se cuenta algo aprendido en "Lo que Matix sabe de ti" y en la frase
/// de la semana. Puro.
library;

import 'memoria.dart';
import 'motor.dart';

class Sabido {
  const Sabido({
    required this.id,
    required this.area,
    required this.texto,
    required this.porque,
    this.nivel = NivelAprender.sugiere,
    this.pregunta,
    this.tema,
    this.valor,
    this.opciones = const {},
    this.esHora = false,
    this.alOlvidar,
  });

  /// Único y estable.
  final String id;
  final AreaAprender area;

  /// "En Wong pagas con Yape".
  final String texto;
  final String porque;
  final NivelAprender nivel;

  /// "Noté que en Wong pagas con Yape. ¿Lo dejo así?" Null: nunca se pregunta.
  final String? pregunta;

  /// Si sale del motor: con esto se corrige, se olvida y se confirma.
  final Tema? tema;
  final String? valor;

  /// Para corregir eligiendo: valor → nombre.
  final Map<String, String> opciones;

  /// Para corregir con el reloj (el valor son minutos del día).
  final bool esHora;

  /// Cómo olvidarlo si no sale del motor.
  final Future<void> Function()? alOlvidar;

  bool get sePuedeCorregir => tema != null && (esHora || opciones.isNotEmpty);
}

const _semana = Duration(days: 7);

/// La única cosa que Matix comenta esta semana, o null. Mientras no
/// respondas es la misma; respondida o no, la siguiente espera siete días.
Sabido? fraseDeLaSemana(
  Iterable<Sabido> todo,
  Memoria memoria,
  DateTime ahora,
) {
  final aptos = [
    for (final s in todo)
      if (s.pregunta != null &&
          s.tema != null &&
          !memoria.estaPausada(s.area) &&
          // Ya le dijiste que sí, o se lo dictaste tú.
          memoria.fijado(s.tema!) == null &&
          !memoria.senales.any(
            (x) => x.tema == s.tema && x.gesto == Gesto.confirmado,
          ))
        s,
  ];
  final f = memoria.frase;
  if (f != null && ahora.difference(f.vista) < _semana) {
    return f.respondida ? null : aptos.where((s) => s.id == f.clave).firstOrNull;
  }
  // No insiste con la misma que ya dejaste pasar si hay otra.
  final otros = aptos.where((s) => s.id != f?.clave);
  return otros.where((s) => s.nivel == NivelAprender.puesto).firstOrNull ??
      otros.firstOrNull;
}
