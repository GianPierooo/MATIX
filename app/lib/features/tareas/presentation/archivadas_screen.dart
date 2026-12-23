import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/comandos/fechas_es.dart';
import '../../../theme/matix_colors.dart';
import '../domain/tarea.dart';
import '../providers/tareas_providers.dart';
import '../../../widgets/estados.dart' show Esqueleto;

/// Tareas archivadas (0065). Nada aquí está borrado: cada una se puede
/// sacar del archivo y vuelve a Tareas e Inicio tal como estaba.
class ArchivadasScreen extends ConsumerWidget {
  const ArchivadasScreen({super.key});

  Future<void> _sacar(BuildContext context, WidgetRef ref, Tarea t) async {
    final m = ScaffoldMessenger.of(context);
    try {
      await ref.read(archivoTareasRepositoryProvider).desarchivar([t.id]);
      ref.invalidate(tareasProvider);
      ref.invalidate(tareasArchivadasProvider);
      m.showSnackBar(const SnackBar(content: Text('Volvió a tus tareas.')));
    } catch (_) {
      m.showSnackBar(
        const SnackBar(
          content: Text('No pude sacarla del archivo. Revisa tu conexión.'),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(tareasArchivadasProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Archivadas')),
      body: async.when(
        loading: () => const Esqueleto(filas: 5),
        error: (_, _) => Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'No pude cargar el archivo. Revisa tu conexión.',
                style: TextStyle(color: MatixColors.text),
              ),
              const SizedBox(height: 12),
              FilledButton(
                onPressed: () => ref.invalidate(tareasArchivadasProvider),
                child: const Text('Reintentar'),
              ),
            ],
          ),
        ),
        data: (lista) => lista.isEmpty
            ? Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text(
                    'No tienes tareas archivadas.',
                    style: TextStyle(color: MatixColors.muted),
                  ),
                ),
              )
            : ListView.separated(
                padding: const EdgeInsets.symmetric(vertical: 8),
                itemCount: lista.length,
                separatorBuilder: (_, _) => const Divider(height: 1),
                itemBuilder: (_, i) {
                  final t = lista[i];
                  final v = t.venceEn == null ? null : ahoraLima(t.venceEn!);
                  return ListTile(
                    title: Text(
                      t.titulo,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    subtitle: v == null
                        ? null
                        : Text(
                            'Vencía el ${DateFormat("d 'de' MMMM 'de' y", 'es').format(DateTime(v.year, v.month, v.day))}',
                          ),
                    trailing: TextButton(
                      onPressed: () => _sacar(context, ref, t),
                      child: const Text('Sacar'),
                    ),
                  );
                },
              ),
      ),
    );
  }
}
