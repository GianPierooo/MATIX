import '../../../core/comandos/fechas_es.dart';
import 'alimento.dart';
import 'registro.dart';

/// El día de Nutrición ya armado: comidas agrupadas, totales y agua.
class ResumenDia {
  const ResumenDia({
    required this.dia,
    required this.registros,
    required this.agua,
  });

  /// Día de Lima (sin hora).
  final DateTime dia;
  final List<RegistroComida> registros;
  final List<RegistroAgua> agua;

  Macros get total =>
      registros.fold(Macros.cero, (acc, r) => acc + r.macros);

  int get aguaMl => agua.fold(0, (acc, a) => acc + a.ml);

  List<RegistroComida> de(Comida c) =>
      registros.where((r) => r.comida == c).toList()
        ..sort((a, b) => a.comidoEn.compareTo(b.comidoEn));

  Macros totalDe(Comida c) =>
      de(c).fold(Macros.cero, (acc, r) => acc + r.macros);

  bool get vacio => registros.isEmpty && agua.isEmpty;
}

/// Recientes para la hoja de Registrar: los alimentos que más has registrado,
/// con más peso a los que comes a esta misma hora del día (±2 h) y a los
/// más recientes. Determinista, sin IA.
List<String> recientesOrdenados(
  List<RegistroComida> historial, {
  required DateTime ahora,
  int limite = 12,
}) {
  final horaAhora = ahoraLima(ahora).hour;
  final puntos = <String, double>{};
  for (final r in historial) {
    final id = r.alimentoId;
    if (id == null) continue;
    final dias = ahora.difference(r.comidoEn).inHours / 24;
    final recencia = dias < 0 ? 1.0 : 1 / (1 + dias / 7);
    final h = ahoraLima(r.comidoEn).hour;
    var dh = (h - horaAhora).abs();
    if (dh > 12) dh = 24 - dh;
    final franja = dh <= 2 ? 2.0 : 1.0;
    puntos[id] = (puntos[id] ?? 0) + recencia * franja;
  }
  final ids = puntos.keys.toList()
    ..sort((a, b) => puntos[b]!.compareTo(puntos[a]!));
  return ids.take(limite).toList();
}

/// La última porción y cantidad que usaste para un alimento (para proponerla
/// por defecto).
({String porcion, double cantidad})? ultimaPorcion(
    List<RegistroComida> historial, String alimentoId) {
  RegistroComida? ultimo;
  for (final r in historial) {
    if (r.alimentoId != alimentoId) continue;
    if (ultimo == null || r.comidoEn.isAfter(ultimo.comidoEn)) ultimo = r;
  }
  if (ultimo == null) return null;
  return (porcion: ultimo.porcion, cantidad: ultimo.cantidad);
}
