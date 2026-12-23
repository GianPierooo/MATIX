import 'package:flutter/material.dart';

/// Ancho de la columna de horas de Agenda y Calendario: cabe "12:45 pm" a
/// 13 px.
const double anchoColumnaHora = 58;

/// Una hora ("1:23 pm") que nunca se parte en dos líneas: si no cabe en su
/// columna, se achica un poco en vez de saltar de línea.
class HoraEnUnaLinea extends StatelessWidget {
  const HoraEnUnaLinea(this.texto, {super.key, this.style, this.alinear});

  final String texto;
  final TextStyle? style;

  /// Por defecto a la izquierda.
  final AlignmentGeometry? alinear;

  @override
  Widget build(BuildContext context) => FittedBox(
    fit: BoxFit.scaleDown,
    alignment: alinear ?? AlignmentDirectional.centerStart,
    child: Text(texto, maxLines: 1, softWrap: false, style: style),
  );
}
