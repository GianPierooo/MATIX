import 'package:flutter/material.dart';

/// Ancho de la columna de horas de Agenda y Calendario: cabe "12:45 pm" a
/// 13 px.
const double anchoColumnaHora = 66;

/// Aire fijo entre la hora y el bloque de al lado: sin él, "11:30 pm" se
/// achicaba justo hasta el borde y tocaba el bloque (iPhone, 25-dic).
const double aireColumnaHora = 8;

/// Una hora ("1:23 pm") que nunca se parte en dos líneas: si no cabe en su
/// columna, se achica un poco en vez de saltar de línea.
class HoraEnUnaLinea extends StatelessWidget {
  const HoraEnUnaLinea(this.texto, {super.key, this.style, this.alinear});

  final String texto;
  final TextStyle? style;

  /// Por defecto a la izquierda.
  final AlignmentGeometry? alinear;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsetsDirectional.only(end: aireColumnaHora),
    child: FittedBox(
      fit: BoxFit.scaleDown,
      alignment: alinear ?? AlignmentDirectional.centerStart,
      child: Text(texto, maxLines: 1, softWrap: false, style: style),
    ),
  );
}
