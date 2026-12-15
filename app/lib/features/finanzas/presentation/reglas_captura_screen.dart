import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/movimiento.dart' show Aparecer, Tacto;
import '../../../theme/matix_colors.dart';
import '../../../theme/matix_spacing.dart';
import '../../../widgets/estados.dart';
import '../domain/movimiento.dart';
import '../providers/captura_auto_providers.dart';
import '../providers/movimientos_providers.dart';
import 'selector_categoria.dart';

/// Reglas "si el comercio dice X, va a la categoría Y" (sin IA). Además, el
/// mismo comercio toma solo la categoría que le diste la última vez.
class ReglasCapturaScreen extends ConsumerWidget {
  const ReglasCapturaScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(reglasCapturaProvider);
    final arbol = ref.watch(arbolCategoriasProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Reglas por palabra')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _nueva(context, ref),
        icon: const Icon(Icons.add),
        label: const Text('Regla'),
      ),
      body: async.when(
        loading: () => const Esqueleto(),
        error: (_, _) => EstadoError(
          texto: 'No pude cargar tus reglas. Revisa tu internet.',
          onReintentar: () => ref.invalidate(reglasCapturaProvider),
        ),
        data: (reglas) => reglas.isEmpty
            ? EstadoVacio(
                texto: 'Aún no tienes reglas.',
                ejemplo: 'Por ejemplo: si dice "rappi", va a Comida.',
                accion: 'Crear una regla',
                onAccion: () => _nueva(context, ref),
              )
            : ListView(
                padding: const EdgeInsets.fromLTRB(
                  MatixSpacing.xl,
                  MatixSpacing.l,
                  MatixSpacing.xl,
                  96,
                ),
                children: [
                  Text(
                    'Además de estas reglas, cuando corriges la categoría de '
                    'un comercio, la próxima vez ya llega bien.',
                    style: TextStyle(color: MatixColors.muted, height: 1.4),
                  ),
                  const SizedBox(height: MatixSpacing.l),
                  for (final (i, r) in reglas.indexed)
                    Aparecer(
                      orden: i < 8 ? i : 8,
                      child: ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text('"${r.palabra}"'),
                        subtitle: Text(arbol.nombreCompleto(r.categoriaId)),
                        trailing: IconButton(
                          tooltip: 'Borrar regla',
                          icon: const Icon(Icons.delete_outline),
                          onPressed: () async {
                            Tacto.ligero();
                            await ref
                                .read(capturaAutoRepoProvider)
                                .borrarRegla(r.id);
                            ref.invalidate(reglasCapturaProvider);
                          },
                        ),
                      ),
                    ),
                ],
              ),
      ),
    );
  }

  Future<void> _nueva(BuildContext context, WidgetRef ref) async {
    final ctrl = TextEditingController();
    final palabra = await showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Si el comercio dice…'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          decoration: const InputDecoration(hintText: 'Por ejemplo: rappi'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, ctrl.text),
            child: const Text('Elegir categoría'),
          ),
        ],
      ),
    );
    if (palabra == null || palabra.trim().length < 2 || !context.mounted) {
      return;
    }
    final cat = await elegirCategoria(
      context,
      arbol: ref.read(arbolCategoriasProvider),
      tipo: TipoMovimiento.gasto,
    );
    if (cat == null) return;
    await ref.read(capturaAutoRepoProvider).crearRegla(palabra, cat);
    Tacto.exito();
    ref.invalidate(reglasCapturaProvider);
  }
}
