import '../../hoy/domain/aviso_hoy.dart';
import 'perfil.dart';

/// Avisos de comida para "Lo importante hoy" (puro, para probarlo):
/// - agua baja por la tarde: desde las 15:00, si vas por debajo de lo que
///   tocaría a esa hora (meta repartida de 7:00 a 21:00) y te falta al menos
///   un vaso. Botón "+1 vaso" (lo pone el provider);
/// - proteína pendiente por la noche: desde las 19:00, si te faltan 20 g o
///   más.
List<AvisoHoy> avisosNutricion({
  required DateTime ahoraLima,
  required MetasNutricion metas,
  required int aguaMl,
  required double proteina,
  int vasoMl = 250,
  bool registraAgua = true,
}) {
  final h = ahoraLima.hour + ahoraLima.minute / 60;
  final avisos = <AvisoHoy>[];

  // Si no anotas agua (nada en la última semana), no se insiste a diario:
  // el aviso sería falso todos los días.
  if (h >= 15 && metas.aguaMl > 0 && registraAgua) {
    final esperado = (metas.aguaMl * ((h - 7) / 14).clamp(0.0, 1.0)).round();
    final falta = metas.aguaMl - aguaMl;
    if (aguaMl < esperado * 0.8 && falta >= vasoMl) {
      final vasos = (falta / vasoMl).ceil();
      avisos.add(
        AvisoHoy(
          id: 'comida:agua',
          area: AreaAviso.comida,
          prioridad: PrioridadAviso.baja + 2,
          titulo: 'Vas bajo de agua hoy',
          detalle:
              'Llevas $aguaMl de ${metas.aguaMl} ml. '
              'Te faltan $vasos ${vasos == 1 ? 'vaso' : 'vasos'}.',
          accion: '+1 vaso',
          ruta: 'nutricion',
        ),
      );
    }
  }

  if (h >= 19) {
    final falta = (metas.proteina - proteina).round();
    if (falta >= 20) {
      avisos.add(
        AvisoHoy(
          id: 'comida:proteina',
          area: AreaAviso.comida,
          prioridad: PrioridadAviso.baja,
          titulo: 'Te faltan $falta g de proteína',
          detalle: 'Una cena con proteína y llegas a tu meta.',
          accion: 'Registrar',
          ruta: 'nutricion',
        ),
      );
    }
  }
  return avisos;
}
