import 'package:flutter/material.dart';

import 'matix_colors.dart';

/// Un color por área (rediseño, sistema visual): Tareas azul, Finanzas verde,
/// Nutrición turquesa, Proyectos naranja, Apuntes amarillo, Matix violeta.
/// `fg` es el color del ícono y del texto de acento (contraste AA sobre
/// blanco en el modo claro); `bg` es el fondo suave del ícono o del chip.
enum AreaMatix {
  tareas,
  agenda,
  finanzas,
  nutricion,
  proyectos,
  apuntes,
  universidad,
  matix;

  Color get fg => switch (this) {
    AreaMatix.tareas || AreaMatix.agenda => MatixColors.accent,
    AreaMatix.finanzas => MatixColors.green,
    AreaMatix.nutricion => MatixColors.teal,
    AreaMatix.proyectos =>
      MatixColors.esOscuro ? const Color(0xFFFF9A52) : const Color(0xFFB4530F),
    AreaMatix.apuntes =>
      MatixColors.esOscuro ? const Color(0xFFE5C04A) : const Color(0xFF8A6000),
    AreaMatix.universidad => MatixColors.pink,
    AreaMatix.matix => MatixColors.purple,
  };

  Color get bg => fg.withValues(alpha: MatixColors.esOscuro ? 0.18 : 0.12);

  IconData get icono => switch (this) {
    AreaMatix.tareas => Icons.check_circle_outline,
    AreaMatix.agenda => Icons.calendar_today_outlined,
    AreaMatix.finanzas => Icons.account_balance_wallet_outlined,
    AreaMatix.nutricion => Icons.water_drop_outlined,
    AreaMatix.proyectos => Icons.flag_outlined,
    AreaMatix.apuntes => Icons.sticky_note_2_outlined,
    AreaMatix.universidad => Icons.school_outlined,
    AreaMatix.matix => Icons.auto_awesome,
  };

  String get etiqueta => switch (this) {
    AreaMatix.tareas => 'Tarea',
    AreaMatix.agenda => 'Evento',
    AreaMatix.finanzas => 'Finanzas',
    AreaMatix.nutricion => 'Nutrición',
    AreaMatix.proyectos => 'Proyectos',
    AreaMatix.apuntes => 'Apunte',
    AreaMatix.universidad => 'Universidad',
    AreaMatix.matix => 'Matix',
  };
}

/// Cuadradito redondeado con el ícono del área sobre su fondo suave.
class IconoArea extends StatelessWidget {
  const IconoArea(this.area, {super.key, this.size = 36, this.icono});
  final AreaMatix area;
  final double size;
  final IconData? icono;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: area.bg,
        borderRadius: BorderRadius.circular(size * 0.3),
      ),
      child: Icon(icono ?? area.icono, size: size / 2, color: area.fg),
    );
  }
}
