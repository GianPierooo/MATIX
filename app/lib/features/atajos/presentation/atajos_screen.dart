import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../theme/matix_colors.dart';
import '../domain/atajo.dart';
import '../providers/atajos_providers.dart';

/// Ajustes > Lo que Matix aprendió: los atajos que Gian le enseñó al chat
/// (sin IA). Se pueden ver y borrar; enseñar se hace desde el chat.
class AtajosScreen extends ConsumerWidget {
  const AtajosScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final atajos = ref.watch(atajosListProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Lo que Matix aprendió')),
      body: atajos.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => _Mensaje(
          'No pude cargar tus atajos. Revisa tu conexión e intenta de nuevo.',
          onReintentar: () => ref.invalidate(atajosListProvider),
        ),
        data: (lista) => lista.isEmpty
            ? const _Mensaje(
                'Todavía no me enseñaste nada. Cuando en el chat no entienda '
                'una frase, te pregunto qué quisiste decir y la recuerdo aquí.',
              )
            : RefreshIndicator(
                onRefresh: () async => ref.invalidate(atajosListProvider),
                child: ListView.separated(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  itemCount: lista.length,
                  separatorBuilder: (_, _) => const Divider(height: 1),
                  itemBuilder: (_, i) => _AtajoTile(atajo: lista[i]),
                ),
              ),
      ),
    );
  }
}

class _AtajoTile extends ConsumerWidget {
  const _AtajoTile({required this.atajo});
  final Atajo atajo;

  Future<void> _borrar(BuildContext context, WidgetRef ref) async {
    final frase = atajo.fraseOriginal.isEmpty
        ? atajo.frase
        : atajo.fraseOriginal;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('¿Borrar este atajo?'),
        content: Text(
          'Matix ya no reconocerá «$frase» directo; si lo vuelves '
          'a decir, te preguntará otra vez.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text('Borrar', style: TextStyle(color: MatixColors.red)),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await ref.read(atajosRepoProvider).borrar(atajo.frase);
    ref.invalidate(atajosListProvider);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final frase = atajo.fraseOriginal.isEmpty
        ? atajo.frase
        : atajo.fraseOriginal;
    final usos = atajo.usos == 1 ? '1 vez' : '${atajo.usos} veces';
    return ListTile(
      title: Text('«$frase»'),
      subtitle: Text('${atajo.descripcion} · usado $usos'),
      trailing: IconButton(
        tooltip: 'Borrar atajo',
        icon: Icon(Icons.delete_outline, color: MatixColors.muted),
        onPressed: () => _borrar(context, ref),
      ),
    );
  }
}

class _Mensaje extends StatelessWidget {
  const _Mensaje(this.texto, {this.onReintentar});
  final String texto;
  final VoidCallback? onReintentar;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              texto,
              textAlign: TextAlign.center,
              style: TextStyle(color: MatixColors.muted),
            ),
            if (onReintentar != null) ...[
              const SizedBox(height: 16),
              TextButton(
                onPressed: onReintentar,
                child: const Text('Reintentar'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
