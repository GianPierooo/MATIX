/// Piezas de "Anotar en una línea" (rediseño, fila 5) que usa la hoja de
/// anotar única (`features/captura/presentation/captura_sheet.dart`): lo
/// que Matix reconoce (día, hora) aparece como etiqueta que se toca para
/// cambiarla.
library;

import 'package:flutter/material.dart';

/// Minutos antes del plazo para el aviso por defecto.
const kAvisoMinutos = 15;

const _dias = ['lun', 'mar', 'mié', 'jue', 'vie', 'sáb', 'dom'];

/// "Hoy", "Mañana" o "vie 18" para la hora de pared [p] (Lima).
String etiquetaDia(DateTime p, DateTime ahoraPared) {
  final dia = DateTime.utc(p.year, p.month, p.day);
  final hoy = DateTime.utc(ahoraPared.year, ahoraPared.month, ahoraPared.day);
  final dif = dia.difference(hoy).inDays;
  if (dif == 0) return 'Hoy';
  if (dif == 1) return 'Mañana';
  return '${_dias[p.weekday - 1]} ${p.day}';
}

/// `true` si la hora de pared lleva una hora de verdad (no fin del día ni
/// medianoche, que es como se guarda "sin hora").
bool tieneHora(DateTime p) =>
    !(p.hour == 23 && p.minute == 59) && !(p.hour == 0 && p.minute == 0);

String etiquetaHora(DateTime p) =>
    '${p.hour}:${p.minute.toString().padLeft(2, '0')}';

/// Etiqueta tocable (día, hora, aviso) de la hoja de anotar.
class EtiquetaToque extends StatelessWidget {
  const EtiquetaToque({
    super.key,
    required this.texto,
    required this.fondo,
    required this.color,
    this.onTap,
  });
  final String texto;
  final Color fondo;
  final Color color;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: fondo,
      borderRadius: BorderRadius.circular(999),
      child: InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
          child: Text(
            texto,
            style: TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w600,
              color: color,
            ),
          ),
        ),
      ),
    );
  }
}
