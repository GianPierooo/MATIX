import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/comandos/fechas_es.dart' show ahoraLima;
import '../data/lo_aprendido_cama.dart';
import '../domain/aprendizaje_cama.dart';
import '../domain/pantalla_cama.dart';

/// "Lo que aprendí de ti": lo que pides en el Modo cama y a qué hora. Se ve,
/// se borra y se apaga. Vive solo en este teléfono.
class LoAprendidoScreen extends ConsumerWidget {
  const LoAprendidoScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final prefs = ref.watch(prefsCamaProvider).valueOrNull ?? const PrefsCama();
    final pedidos = ref.watch(loAprendidoCamaProvider).valueOrNull ?? const [];
    final lista = todoLoAprendido(pedidos, ahoraLima());
    final n = ref.read(loAprendidoCamaProvider.notifier);
    return Scaffold(
      appBar: AppBar(title: const Text('Lo que aprendí de ti')),
      body: ListView(
        children: [
          SwitchListTile(
            title: const Text('Aprender de lo que me pides'),
            subtitle: const Text(
              'Cuento qué me pides y a qué hora para sugerirte lo de siempre. '
              'Solo en este teléfono; no sale de aquí.',
            ),
            value: prefs.aprender,
            onChanged: (v) => ref
                .read(prefsCamaProvider.notifier)
                .guardar(prefs.copyWith(aprender: v)),
          ),
          const Divider(),
          if (lista.isEmpty)
            const Padding(
              padding: EdgeInsets.all(24),
              child: Text(
                'Todavía nada. Cuando me pidas cosas en el Modo cama, aquí '
                'vas a ver lo que sueles pedir.',
              ),
            ),
          for (final h in lista)
            ListTile(
              title: Text(h.texto),
              subtitle: Text(
                '${h.veces} ${h.veces == 1 ? 'vez' : 'veces'}, sobre todo '
                'cerca de ${h.horaTipica % 12 == 1 ? 'la' : 'las'} '
                '${_hora(h.horaTipica)}',
              ),
              trailing: IconButton(
                tooltip: 'Olvidar',
                icon: const Icon(Icons.delete_outline),
                onPressed: () => n.olvidar(h.clave),
              ),
            ),
          if (lista.isNotEmpty)
            Padding(
              padding: const EdgeInsets.all(16),
              child: OutlinedButton.icon(
                icon: const Icon(Icons.delete_sweep_outlined),
                label: const Text('Borrar todo lo aprendido'),
                onPressed: () async {
                  final ok = await showDialog<bool>(
                    context: context,
                    builder: (c) => AlertDialog(
                      title: const Text('¿Borro todo?'),
                      content: const Text('No se puede deshacer.'),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.pop(c, false),
                          child: const Text('Cancelar'),
                        ),
                        FilledButton(
                          onPressed: () => Navigator.pop(c, true),
                          child: const Text('Borrar'),
                        ),
                      ],
                    ),
                  );
                  if (ok == true) await n.borrarTodo();
                },
              ),
            ),
        ],
      ),
    );
  }

  static String _hora(int h) {
    final g = horaGrande(DateTime(2026, 1, 1, h));
    return '${g.hora.split(':').first} ${g.ampm}';
  }
}
