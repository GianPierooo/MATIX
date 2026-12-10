import 'package:flutter/material.dart';

import '../../../theme/matix_colors.dart';
import '../data/eventos_repository.dart';

/// Pregunta qué parte de una serie recurrente se edita o se borra (estilo
/// Google Calendar). Devuelve `null` si el usuario cancela.
Future<AlcanceSerie?> elegirAlcanceSerie(
  BuildContext context, {
  required bool borrar,
}) {
  final verbo = borrar ? 'borrar' : 'cambiar';
  return showDialog<AlcanceSerie>(
    context: context,
    builder: (ctx) => SimpleDialog(
      title: Text('Este evento se repite. ¿Qué quieres $verbo?'),
      children: [
        for (final (alcance, texto) in const [
          (AlcanceSerie.soloEsta, 'Solo este'),
          (AlcanceSerie.estaYFuturas, 'Este y los siguientes'),
          (AlcanceSerie.todaSerie, 'Todos los de la serie'),
        ])
          SimpleDialogOption(
            onPressed: () => Navigator.of(ctx).pop(alcance),
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
            child: Text(
              texto,
              style: TextStyle(
                color: borrar ? MatixColors.red : null,
                fontSize: 16,
              ),
            ),
          ),
        Align(
          alignment: Alignment.centerRight,
          child: Padding(
            padding: const EdgeInsets.only(right: 8),
            child: TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Cancelar'),
            ),
          ),
        ),
      ],
    ),
  );
}

/// Cambios para editar TODA la serie desde una ocurrencia: la diferencia de
/// hora (o de día) que el usuario aplicó a la ocurrencia se aplica al inicio
/// de la serie, para no moverle el ancla a la fecha de la ocurrencia. Pura.
({DateTime inicia, DateTime? termina}) desplazarSerie({
  required DateTime inicioSerie,
  required DateTime inicioOcurrencia,
  required DateTime nuevoInicio,
  DateTime? nuevoFin,
}) {
  final delta = nuevoInicio.difference(inicioOcurrencia);
  final inicia = inicioSerie.add(delta);
  final termina = nuevoFin == null
      ? null
      : inicia.add(nuevoFin.difference(nuevoInicio));
  return (inicia: inicia, termina: termina);
}
