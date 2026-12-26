import 'package:flutter/material.dart';

import '../../../theme/area_colors.dart';
import '../../../theme/matix_colors.dart';
import '../domain/agenda_viva.dart';

/// Color e ícono de cada tipo de bloque, con los tokens del tema (se ven
/// bien en claro y en oscuro). El color nunca va solo: siempre con ícono.
extension EstiloBloque on TipoBloque {
  Color get color => switch (this) {
    TipoBloque.trabajo => AreaMatix.proyectos.fg,
    TipoBloque.estudio => AreaMatix.universidad.fg,
    TipoBloque.salud => MatixColors.green,
    TipoBloque.comida || TipoBloque.descanso => MatixColors.teal,
    TipoBloque.sueno => MatixColors.muted,
    TipoBloque.social => AreaMatix.apuntes.fg,
    TipoBloque.personal => AreaMatix.matix.fg,
    TipoBloque.tarea => AreaMatix.tareas.fg,
  };

  IconData get icono => switch (this) {
    TipoBloque.trabajo => Icons.work_outline,
    TipoBloque.estudio => Icons.school_outlined,
    TipoBloque.salud => Icons.favorite_border,
    TipoBloque.comida => Icons.restaurant,
    TipoBloque.descanso => Icons.spa_outlined,
    TipoBloque.sueno => Icons.bedtime_outlined,
    TipoBloque.social => Icons.people_outline,
    TipoBloque.personal => Icons.event_outlined,
    TipoBloque.tarea => Icons.check_circle_outline,
  };
}
