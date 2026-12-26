import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../theme/matix_colors.dart';
import '../entender/por_confirmar.dart';
import 'conversar_providers.dart';
import 'habitos.dart';

/// Lo que Matix contó de tus respuestas, con cuántas veces lo vio. Todo se
/// puede olvidar.
class LoAprendido extends ConsumerWidget {
  const LoAprendido({super.key});

  Future<void> _olvidar(WidgetRef ref, Aprendido a) async {
    final repo = ref.read(habitosRepoProvider);
    final cat = a.olvidarCategoria;
    if (cat != null) {
      await repo.anotar(cat, 'categoria', 'olvidado');
    } else {
      await repo.olvidar(a.filas);
    }
    ref.invalidate(loAprendidoProvider);
  }

  Future<void> _olvidarTodo(
    BuildContext context,
    WidgetRef ref,
    List<Aprendido> lista,
  ) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('¿Olvidar todo esto?'),
        content: const Text(
          'Borro lo que conté de tus respuestas y vuelvo a empezar. Tus tareas '
          'y eventos no se tocan.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text('Olvidar', style: TextStyle(color: MatixColors.red)),
          ),
        ],
      ),
    );
    if (ok != true) return;
    final repo = ref.read(habitosRepoProvider);
    await repo.olvidarTodo();
    for (final a in lista) {
      final cat = a.olvidarCategoria;
      if (cat != null) await repo.anotar(cat, 'categoria', 'olvidado');
    }
    ref.invalidate(loAprendidoProvider);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lista = ref.watch(loAprendidoProvider).value ?? const [];
    Widget rotulo(String t) => Padding(
      padding: const EdgeInsets.fromLTRB(4, 20, 4, 8),
      child: Text(
        t,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.8,
          color: MatixColors.muted,
        ),
      ),
    );
    Widget fila(Aprendido a) => Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.fromLTRB(14, 10, 6, 10),
      decoration: BoxDecoration(
        color: MatixColors.card,
        border: Border.all(color: MatixColors.hairline),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  a.texto,
                  style: TextStyle(fontSize: 14, color: MatixColors.text),
                ),
                const SizedBox(height: 2),
                Text(
                  a.detalle,
                  style: TextStyle(fontSize: 12, color: MatixColors.muted),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Olvidar',
            icon: Icon(Icons.close, color: MatixColors.muted),
            onPressed: () => _olvidar(ref, a),
          ),
        ],
      ),
    );
    final seguros = lista.where((a) => a.seguro).toList();
    final mirando = lista.where((a) => !a.seguro).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 8),
        SwitchListTile(
          contentPadding: const EdgeInsets.symmetric(horizontal: 4),
          title: const Text('Matix me pregunta lo que falta'),
          subtitle: const Text('Hasta tres preguntas, después de guardar'),
          value: ref.watch(mePreguntaProvider).value ?? true,
          onChanged: ref.read(mePreguntaProvider.notifier).poner,
        ),
        SwitchListTile(
          contentPadding: const EdgeInsets.symmetric(horizontal: 4),
          title: const Text('Confirmar pagos y deudas antes de guardar'),
          subtitle: const Text('También las metas, por voz o escritas'),
          value: ref.watch(confirmarPagosProvider).value ?? true,
          onChanged: ref.read(confirmarPagosProvider.notifier).poner,
        ),
        if (seguros.isNotEmpty) rotulo('DE TUS RESPUESTAS'),
        for (final a in seguros) fila(a),
        if (mirando.isNotEmpty) rotulo('TODAVÍA MIRANDO'),
        for (final a in mirando) fila(a),
        if (lista.isNotEmpty)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              onPressed: () => _olvidarTodo(context, ref, lista),
              child: const Text('Olvidar todo'),
            ),
          ),
      ],
    );
  }
}
