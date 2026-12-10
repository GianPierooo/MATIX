/// % de avance de un proyecto, calculado desde su árbol (`arbol_nodos`).
///
/// Port fiel de `cerebro/app/matix/avance.py` (Plan sin servidor, Fase 4).
/// Pondera POR FASE RAÍZ: cada fase aporta su peso al total y dentro de cada
/// fase su propia completitud, así una fase muy detallada no hunde el % frente
/// a las fases todavía sin desglosar. Puro: recibe las filas crudas.
library;

const _valorEstado = {'hecho': 1.0, 'en_curso': 0.5, 'pendiente': 0.0};
const _pesoTamano = {'chico': 1.0, 'medio': 2.0, 'grande': 3.0};

double _peso(Map<String, dynamic> n) =>
    _pesoTamano[((n['tamano'] as String?) ?? '').trim().toLowerCase()] ?? 1.0;

Map<Object?, List<Map<String, dynamic>>> _porPadre(
  List<Map<String, dynamic>> nodos,
) {
  final hijos = <Object?, List<Map<String, dynamic>>>{};
  for (final n in nodos) {
    hijos.putIfAbsent(n['parent_id'], () => []).add(n);
  }
  for (final l in hijos.values) {
    l.sort(
      (a, b) =>
          ((a['orden'] as num?) ?? 0).compareTo((b['orden'] as num?) ?? 0),
    );
  }
  return hijos;
}

double _completitud(
  Map<String, dynamic> n,
  Map<Object?, List<Map<String, dynamic>>> hijosDe,
) {
  final hijos = hijosDe[n['id']];
  if (hijos == null || hijos.isEmpty) {
    return _valorEstado[n['estado']] ?? 0.0;
  }
  final total = hijos.fold<double>(0, (a, h) => a + _peso(h));
  if (total == 0) return 0;
  return hijos.fold<double>(
        0,
        (a, h) => a + _peso(h) * _completitud(h, hijosDe),
      ) /
      total;
}

/// % de avance (0..100), o `null` si el proyecto no tiene árbol.
int? porcentajeAvance(List<Map<String, dynamic>> nodos) {
  if (nodos.isEmpty) return null;
  final hijosDe = _porPadre(nodos);
  final raices = hijosDe[null] ?? const [];
  if (raices.isEmpty) return null;
  final total = raices.fold<double>(0, (a, r) => a + _peso(r));
  if (total == 0) return null;
  final avance =
      raices.fold<double>(
        0,
        (a, r) => a + _peso(r) * _completitud(r, hijosDe),
      ) /
      total;
  // Python `round` redondea .5 al par; con el % entero no cambia nada útil,
  // pero lo replicamos para que las fixtures den idéntico.
  return _redondeoBanquero(avance * 100);
}

int _redondeoBanquero(double x) {
  final piso = x.floorToDouble();
  final resto = x - piso;
  if ((resto - 0.5).abs() < 1e-9) {
    return piso.toInt().isEven ? piso.toInt() : piso.toInt() + 1;
  }
  return x.round();
}

/// Agrupa nodos por proyecto y calcula el % de cada uno. Puro.
Map<String, int?> avancePorProyecto(
  List<String> proyectoIds,
  List<Map<String, dynamic>> nodos,
) {
  final por = <String, List<Map<String, dynamic>>>{};
  for (final n in nodos) {
    por.putIfAbsent(n['proyecto_id'].toString(), () => []).add(n);
  }
  return {
    for (final id in proyectoIds) id: porcentajeAvance(por[id] ?? const []),
  };
}
