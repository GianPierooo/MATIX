import 'perfil.dart';
import 'registro.dart';

/// Ajuste semanal de la meta (docs/Nutricion.md, fase N4), estilo MacroFactor
/// pero sin IA: aritmética sobre la tendencia del peso.
///
/// Con al menos 2 semanas de pesos, compara el ritmo real con el que elegiste
/// en tu perfil. El ritmo real es la pendiente de una recta ajustada a los
/// pesos de las últimas 4 semanas (mínimos cuadrados): no se engaña con un día
/// suelto y, a diferencia de la tendencia suavizada, no va con retraso (con
/// pocas semanas la media móvil subestima el ritmo y haría proponer kcal de
/// más).
/// - si vas 0,1 kg/semana o más por debajo, propone subir 100 kcal (150 si
///   vas 0,2 o más por debajo);
/// - si vas 0,2 kg/semana o más por encima, propone bajar 100 kcal.
/// Nunca cambia la meta solo: tú aceptas. Si aceptas o lo dejas pasar, no
/// vuelve a proponer hasta dentro de 7 días.
class PropuestaAjuste {
  const PropuestaAjuste({
    required this.kcal,
    required this.ritmoReal,
    required this.ritmoObjetivo,
  });

  /// Cuántas kcal sumar (positivo) o quitar (negativo) a la meta diaria.
  final int kcal;
  final double ritmoReal;
  final double ritmoObjetivo;

  String get texto {
    String r(double v) =>
        '${v >= 0 ? '+' : '−'}${v.abs().toStringAsFixed(2).replaceAll('.', ',')}';
    final como = kcal > 0
        ? 'Vas más lento de lo previsto'
        : 'Vas más rápido de lo previsto';
    return '$como: tu peso cambia ${r(ritmoReal)} kg por semana y tu plan es '
        '${r(ritmoObjetivo)}. Te propongo ${kcal > 0 ? 'subir' : 'bajar'} tu '
        'meta ${kcal.abs()} kcal al día.';
  }
}

PropuestaAjuste? proponerAjuste({
  required List<RegistroPeso> pesos,
  required PerfilNutricion perfil,
  required DateTime hoy,
}) {
  final h = soloDia(hoy);
  final revisado = perfil.ajusteRevisadoEn;
  if (revisado != null && h.difference(revisado).inDays < 7) return null;
  if (pesos.length < 4) return null;
  final orden = [...pesos]..sort((a, b) => a.fecha.compareTo(b.fecha));
  final ultimo = soloDia(orden.last.fecha);
  // Pesos viejos no sirven: el último debe ser de esta semana.
  if (h.difference(ultimo).inDays > 7) return null;
  final ventana = orden
      .where(
        (p) => !soloDia(
          p.fecha,
        ).isBefore(ultimo.subtract(const Duration(days: 28))),
      )
      .toList();
  if (ventana.length < 4 ||
      ultimo.difference(soloDia(ventana.first.fecha)).inDays < 14) {
    return null;
  }
  final real = pendienteSemanal(ventana);
  final objetivo = perfil.ritmoObjetivo;
  final dif = real - objetivo;
  final int kcal;
  if (dif <= -0.2) {
    kcal = 150;
  } else if (dif <= -0.1) {
    kcal = 100;
  } else if (dif >= 0.2) {
    kcal = -100;
  } else {
    return null;
  }
  return PropuestaAjuste(kcal: kcal, ritmoReal: real, ritmoObjetivo: objetivo);
}

/// El perfil con la propuesta aceptada: si tienes meta de kcal a mano se
/// ajusta esa; si no, el ajuste sobre mantenimiento (entre −1000 y +1000).
PerfilNutricion aplicarAjuste(
  PerfilNutricion p,
  PropuestaAjuste a,
  DateTime hoy,
) {
  final manual = p.metaKcalManual;
  if (manual != null) {
    return p.copyWith(
      metaKcalManual: (manual + a.kcal).clamp(1000, 6000),
      ajusteRevisadoEn: soloDia(hoy),
    );
  }
  return p.copyWith(
    ajusteKcal: (p.ajusteKcal + a.kcal).clamp(-1000, 1000),
    ajusteRevisadoEn: soloDia(hoy),
  );
}

/// Pendiente en kg por semana de la recta de mínimos cuadrados.
double pendienteSemanal(List<RegistroPeso> pesos) {
  final t0 = soloDia(pesos.first.fecha);
  final xs = [for (final p in pesos) soloDia(p.fecha).difference(t0).inDays];
  final n = pesos.length;
  final mx = xs.fold<int>(0, (a, x) => a + x) / n;
  final my = pesos.fold<double>(0, (a, p) => a + p.kg) / n;
  var num = 0.0;
  var den = 0.0;
  for (var i = 0; i < n; i++) {
    num += (xs[i] - mx) * (pesos[i].kg - my);
    den += (xs[i] - mx) * (xs[i] - mx);
  }
  return den == 0 ? 0 : num / den * 7;
}
