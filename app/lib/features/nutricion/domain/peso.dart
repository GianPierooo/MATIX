import 'registro.dart';

/// Tendencia del peso: media móvil exponencial (estilo MacroFactor) para que
/// un día de más agua o de comida salada no engañe. Recibe los pesos en
/// cualquier orden y devuelve la tendencia en orden de fecha ascendente.
List<({DateTime fecha, double kg})> tendenciaPeso(
  List<RegistroPeso> pesos, {
  double alfa = 0.25,
}) {
  final orden = [...pesos]..sort((a, b) => a.fecha.compareTo(b.fecha));
  final salida = <({DateTime fecha, double kg})>[];
  double? t;
  for (final p in orden) {
    t = t == null ? p.kg : t + alfa * (p.kg - t);
    salida.add((fecha: p.fecha, kg: t));
  }
  return salida;
}

/// Cambio de la tendencia en kg por semana entre el primer y el último punto
/// de las últimas [dias] (null si hay menos de 2 pesos o menos de 7 días).
double? ritmoSemanal(List<RegistroPeso> pesos, {int dias = 28}) {
  final t = tendenciaPeso(pesos);
  if (t.length < 2) return null;
  final fin = t.last;
  final desde = fin.fecha.subtract(Duration(days: dias));
  final ventana = t.where((p) => !p.fecha.isBefore(desde)).toList();
  if (ventana.length < 2) return null;
  final d = fin.fecha.difference(ventana.first.fecha).inDays;
  if (d < 7) return null;
  return (fin.kg - ventana.first.kg) / d * 7;
}

/// Si toca pesarse hoy: es lunes y aún no te pesas hoy, o llevas 7 días o
/// más sin pesarte (o nunca lo hiciste). [hoy] es un día de Lima.
bool tocaPesarse(List<RegistroPeso> pesos, DateTime hoy) {
  final h = soloDia(hoy);
  if (pesos.isEmpty) return true;
  final ultimo = pesos
      .map((p) => soloDia(p.fecha))
      .reduce((a, b) => a.isAfter(b) ? a : b);
  if (ultimo == h) return false;
  if (h.weekday == DateTime.monday) return true;
  return h.difference(ultimo).inDays >= 7;
}
