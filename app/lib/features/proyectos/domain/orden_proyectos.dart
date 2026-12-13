/// Orden de prioridad de los proyectos de trabajo activos (sin skills, que
/// no cuentan para el tope ni para el número). Puro, para probarlo.
library;

import 'proyecto.dart';

/// Los activos de trabajo en su orden actual: primero los que tienen
/// número (1, 2, 3), luego los sin número en el orden de la lista.
List<Proyecto> activosEnOrden(List<Proyecto> todos) {
  final activos = [
    for (final p in todos)
      if (p.estado == EstadoProyecto.activo && !p.esSkill) p,
  ];
  final conNumero = activos.where((p) => p.prioridad != null).toList()
    ..sort((a, b) => a.prioridad!.compareTo(b.prioridad!));
  return [...conNumero, ...activos.where((p) => p.prioridad == null)];
}

/// Ids en el orden nuevo tras poner [id] en la posición [posicion]
/// (0 = primero). Si [id] no estaba (p. ej. se está reactivando), se inserta.
List<String> ordenConMovido(List<Proyecto> activos, String id, int posicion) {
  final ids = [
    for (final p in activos)
      if (p.id != id) p.id,
  ];
  final pos = posicion.clamp(0, ids.length);
  return ids..insert(pos, id);
}

/// El proyecto activo que ya tiene el número de [p], si choca al
/// reactivarlo (la regla de la base solo deja un activo por número).
Proyecto? chocaAlReactivar(Proyecto p, List<Proyecto> todos) {
  final n = p.prioridad;
  if (n == null || p.esSkill) return null;
  for (final o in todos) {
    if (o.id != p.id && o.estado == EstadoProyecto.activo && o.prioridad == n) {
      return o;
    }
  }
  return null;
}
