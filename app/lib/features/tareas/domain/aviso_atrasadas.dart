/// Texto del aviso "atrasadas" de Lo importante hoy (Revision_Apartados §1):
/// cuántas tareas quedaron sin hacer y cuál es la más vieja. La acción es
/// "Mover a hoy" (`moverVencidasAHoy`). Puro, para probarlo.
library;

import 'tarea.dart';
import 'vencidas_viejas.dart';

/// Título y detalle del aviso, o null si no hay atrasadas.
({String titulo, String detalle, int cuantas})? textoAvisoAtrasadas(
  List<Tarea> todas,
  DateTime ahora,
) {
  final atrasadas = vencidasViejas(todas, ahora, dias: 0);
  if (atrasadas.isEmpty) return null;
  final vieja = atrasadas.first; // vienen de la más vieja a la más nueva
  final n = atrasadas.length;
  final dias = diasVencida(vieja, ahora);
  final hace = switch (dias) {
    0 => 'de hoy',
    1 => 'de ayer',
    _ => 'de hace $dias días',
  };
  return (
    titulo: n == 1 ? '1 tarea atrasada' : '$n tareas atrasadas',
    detalle: n == 1
        ? '«${vieja.titulo}», $hace.'
        : 'La más vieja: «${vieja.titulo}», $hace.',
    cuantas: n,
  );
}
