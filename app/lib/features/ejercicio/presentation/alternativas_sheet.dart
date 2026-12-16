import 'package:flutter/material.dart';

import '../domain/alternativas.dart';
import '../domain/rutina.dart';

/// Hoja para elegir con qué cambiar [e], agrupada de más fácil a más duro.
/// Devuelve la alternativa elegida o null.
Future<Alternativa?> elegirAlternativa(
  BuildContext context,
  EjercicioRutina e,
) {
  final alts = alternativasDe(e);
  return showModalBottomSheet<Alternativa>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (ctx) => _HojaAlternativas(ejercicio: e, alternativas: alts),
  );
}

class _HojaAlternativas extends StatelessWidget {
  const _HojaAlternativas({
    required this.ejercicio,
    required this.alternativas,
  });

  final EjercicioRutina ejercicio;
  final List<Alternativa> alternativas;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final tenue = t.colorScheme.onSurfaceVariant;
    final hijos = <Widget>[
      Text('Cambiar ${ejercicio.nombre}', style: t.textTheme.titleLarge),
      const SizedBox(height: 4),
      Text(
        'Con lo que tienes: barra, paralelas, silla y piso. Mismas series y '
        'descanso.',
        style: TextStyle(color: tenue),
      ),
    ];
    if (alternativas.isEmpty) {
      hijos.addAll([
        const SizedBox(height: 16),
        Text(
          'No tengo alternativas para este. Puedes saltarlo o editarlo en '
          'la rutina.',
          style: TextStyle(color: tenue),
        ),
      ]);
    }
    for (final d in Dificultad.values) {
      final grupo = alternativas.where((a) => a.dificultad == d).toList();
      if (grupo.isEmpty) continue;
      hijos.add(
        Padding(
          padding: const EdgeInsets.only(top: 16, bottom: 4),
          child: Text(
            d.etiqueta,
            style: t.textTheme.labelLarge?.copyWith(
              color: t.colorScheme.primary,
            ),
          ),
        ),
      );
      for (final a in grupo) {
        hijos.add(
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(a.nombre + (a.porLado ? ' (por lado)' : '')),
            subtitle: Text('${a.equipoTexto} · ${a.tecnica}'),
            trailing: const Icon(Icons.swap_horiz),
            onTap: () => Navigator.pop(context, a),
          ),
        );
      }
    }
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.8,
        ),
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          children: hijos,
        ),
      ),
    );
  }
}
