import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../api/matix_client.dart';
import '../../../../theme/matix_colors.dart';
import '../../../../widgets/check_matix.dart';
import '../../../../widgets/estados.dart';
import '../../domain/plantillas_arbol.dart';
import '../../domain/proyecto.dart';
import '../../providers/proyectos_providers.dart';

/// Plan del proyecto (árbol de fases → pasos), editable a mano y sin IA.
///
/// - Sin plan: ofrece una plantilla por tipo de proyecto o empezar en blanco.
/// - Tocar un paso cambia su estado (pendiente → en curso → hecho).
/// - El menú de cada fase/paso permite renombrar, subir, bajar, agregar paso
///   y borrar. Todo queda en Supabase (RPCs de 0066).
class ArbolEditable extends ConsumerWidget {
  const ArbolEditable({super.key, required this.proyectoId});
  final String proyectoId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(arbolProyectoProvider(proyectoId));
    return async.when(
      loading: () =>
          const SizedBox(height: 140, child: Esqueleto(filas: 3, alto: 40)),
      error: (e, _) => Padding(
        padding: const EdgeInsets.all(16),
        child: Text(
          'No pude cargar el plan. Desliza para reintentar.',
          style: TextStyle(color: MatixColors.muted),
        ),
      ),
      data: (nodos) => _Plan(proyectoId: proyectoId, nodos: nodos),
    );
  }
}

/// Ejecuta un cambio del árbol y refresca el plan, el proyecto y la lista
/// (por el % de avance). Los errores salen en un SnackBar.
Future<void> _cambiar(
  BuildContext context,
  WidgetRef ref,
  String proyectoId,
  Future<void> Function() op,
) async {
  try {
    await op();
  } on MatixApiException catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(e.message)));
    }
  }
  ref.invalidate(arbolProyectoProvider(proyectoId));
  ref.invalidate(proyectoProvider(proyectoId));
  ref.invalidate(proyectosListProvider);
}

Future<String?> _pedirTexto(
  BuildContext context, {
  required String titulo,
  String inicial = '',
  String accion = 'Guardar',
}) {
  final ctrl = TextEditingController(text: inicial);
  return showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(titulo),
      content: TextField(
        controller: ctrl,
        autofocus: true,
        textCapitalization: TextCapitalization.sentences,
        onSubmitted: (v) => Navigator.pop(ctx, v.trim()),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
          child: Text(accion),
        ),
      ],
    ),
  ).then((v) => (v == null || v.isEmpty) ? null : v);
}

class _Plan extends ConsumerWidget {
  const _Plan({required this.proyectoId, required this.nodos});
  final String proyectoId;
  final List<NodoArbol> nodos;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final raices = nodos.where((n) => n.esRaiz).toList()
      ..sort((a, b) => a.orden.compareTo(b.orden));
    final hijosDe = <String, List<NodoArbol>>{};
    for (final n in nodos) {
      if (n.parentId != null) (hijosDe[n.parentId!] ??= []).add(n);
    }
    for (final l in hijosDe.values) {
      l.sort((a, b) => a.orden.compareTo(b.orden));
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(6, 6, 0, 8),
                child: Text(
                  'PLAN',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1,
                    color: MatixColors.muted,
                  ),
                ),
              ),
              const Spacer(),
              if (raices.isNotEmpty) ...[
                TextButton.icon(
                  onPressed: () => _elegirPlantilla(context, ref),
                  icon: const Icon(
                    Icons.auto_awesome_mosaic_outlined,
                    size: 16,
                  ),
                  label: const Text('Plantilla'),
                ),
                TextButton.icon(
                  onPressed: () => _agregarFase(context, ref),
                  icon: const Icon(Icons.add, size: 16),
                  label: const Text('Fase'),
                ),
              ],
            ],
          ),
          if (raices.isEmpty)
            _SinPlan(
              onPlantilla: () => _elegirPlantilla(context, ref),
              onBlanco: () => _agregarFase(context, ref),
            )
          else
            for (var i = 0; i < raices.length; i++)
              _FaseTile(
                proyectoId: proyectoId,
                fase: raices[i],
                pasos: hijosDe[raices[i].id] ?? const [],
                esPrimera: i == 0,
                esUltima: i == raices.length - 1,
              ),
        ],
      ),
    );
  }

  Future<void> _agregarFase(BuildContext context, WidgetRef ref) async {
    final t = await _pedirTexto(
      context,
      titulo: 'Nueva fase',
      accion: 'Agregar',
    );
    if (t == null || !context.mounted) return;
    await _cambiar(
      context,
      ref,
      proyectoId,
      () => ref
          .read(proyectosRepositoryProvider)
          .agregarNodo(proyectoId, null, t),
    );
  }

  Future<void> _elegirPlantilla(BuildContext context, WidgetRef ref) async {
    final elegida = await showModalBottomSheet<PlantillaArbol>(
      context: context,
      isScrollControlled: true,
      backgroundColor: MatixColors.cardHi,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (ctx) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(8, 16, 8, 16),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
              child: Text(
                nodos.isEmpty
                    ? 'Elige una plantilla. Luego la ajustas a tu gusto.'
                    : 'La plantilla se agrega al final de tu plan, no borra nada.',
                style: TextStyle(color: MatixColors.muted),
              ),
            ),
            for (final p in plantillasArbol)
              ListTile(
                title: Text(p.nombre),
                subtitle: Text(
                  '${p.descripcion} · ${p.fases.map((f) => f.titulo).join(' → ')}',
                ),
                onTap: () => Navigator.pop(ctx, p),
              ),
          ],
        ),
      ),
    );
    if (elegida == null || !context.mounted) return;
    await _cambiar(
      context,
      ref,
      proyectoId,
      () => ref
          .read(proyectosRepositoryProvider)
          .aplicarPlantilla(proyectoId, elegida.toJson()),
    );
  }
}

class _SinPlan extends StatelessWidget {
  const _SinPlan({required this.onPlantilla, required this.onBlanco});
  final VoidCallback onPlantilla;
  final VoidCallback onBlanco;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: MatixColors.card,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: MatixColors.hairline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Este proyecto aún no tiene plan. Divídelo en fases y pasos para '
            'ver tu avance.',
            style: TextStyle(color: MatixColors.text, height: 1.35),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              FilledButton.icon(
                onPressed: onPlantilla,
                icon: const Icon(Icons.auto_awesome_mosaic_outlined, size: 18),
                label: const Text('Usar plantilla'),
              ),
              OutlinedButton.icon(
                onPressed: onBlanco,
                icon: const Icon(Icons.add, size: 18),
                label: const Text('Empezar en blanco'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

enum _AccionNodo { renombrar, subir, bajar, agregarPaso, borrar }

class _FaseTile extends ConsumerWidget {
  const _FaseTile({
    required this.proyectoId,
    required this.fase,
    required this.pasos,
    required this.esPrimera,
    required this.esUltima,
  });
  final String proyectoId;
  final NodoArbol fase;
  final List<NodoArbol> pasos;
  final bool esPrimera;
  final bool esUltima;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final total = pasos.length;
    final hechos = pasos.where((p) => p.hecho).length;
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.fromLTRB(12, 6, 4, 10),
      decoration: BoxDecoration(
        color: MatixColors.card,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: MatixColors.hairline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  fase.titulo,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: MatixColors.text,
                  ),
                ),
              ),
              if (total > 0)
                Text(
                  '$hechos/$total',
                  style: TextStyle(fontSize: 12, color: MatixColors.muted),
                ),
              _MenuNodo(
                esFase: true,
                esPrimero: esPrimera,
                esUltimo: esUltima,
                onAccion: (a) => _accion(context, ref, fase, a),
              ),
            ],
          ),
          if (pasos.isEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 2, right: 8),
              child: Text(
                'Sin pasos aún. Agrégalos cuando te acerques a esta fase.',
                style: TextStyle(
                  fontSize: 12.5,
                  color: MatixColors.muted,
                  fontStyle: FontStyle.italic,
                ),
              ),
            ),
          for (var i = 0; i < pasos.length; i++)
            _PasoTile(
              paso: pasos[i],
              onTap: () => _cambiar(
                context,
                ref,
                proyectoId,
                () => ref.read(proyectosRepositoryProvider).editarNodo(
                  pasos[i].id,
                  {'estado': siguienteEstadoNodo(pasos[i].estado)},
                ),
              ),
              // El check marca o desmarca de una (sin pasar por "en curso").
              onCheck: (v) => _cambiar(
                context,
                ref,
                proyectoId,
                () => ref.read(proyectosRepositoryProvider).editarNodo(
                  pasos[i].id,
                  {'estado': v ? 'hecho' : 'pendiente'},
                ),
              ),
              menu: _MenuNodo(
                esFase: false,
                esPrimero: i == 0,
                esUltimo: i == pasos.length - 1,
                onAccion: (a) => _accion(context, ref, pasos[i], a),
              ),
            ),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: () =>
                  _accion(context, ref, fase, _AccionNodo.agregarPaso),
              icon: const Icon(Icons.add, size: 16),
              label: const Text('Paso'),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _accion(
    BuildContext context,
    WidgetRef ref,
    NodoArbol nodo,
    _AccionNodo a,
  ) async {
    final repo = ref.read(proyectosRepositoryProvider);
    switch (a) {
      case _AccionNodo.renombrar:
        final t = await _pedirTexto(
          context,
          titulo: nodo.esRaiz ? 'Renombrar fase' : 'Renombrar paso',
          inicial: nodo.titulo,
        );
        if (t == null || !context.mounted) return;
        await _cambiar(
          context,
          ref,
          proyectoId,
          () => repo.editarNodo(nodo.id, {'titulo': t}),
        );
      case _AccionNodo.subir:
        await _cambiar(
          context,
          ref,
          proyectoId,
          () => repo.moverNodo(nodo.id, -1),
        );
      case _AccionNodo.bajar:
        await _cambiar(
          context,
          ref,
          proyectoId,
          () => repo.moverNodo(nodo.id, 1),
        );
      case _AccionNodo.agregarPaso:
        final t = await _pedirTexto(
          context,
          titulo: 'Nuevo paso en ${nodo.titulo}',
          accion: 'Agregar',
        );
        if (t == null || !context.mounted) return;
        await _cambiar(
          context,
          ref,
          proyectoId,
          () => repo.agregarNodo(proyectoId, nodo.id, t),
        );
      case _AccionNodo.borrar:
        final esFaseConPasos = nodo.esRaiz && pasos.isNotEmpty;
        final ok = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: Text(nodo.esRaiz ? 'Borrar fase' : 'Borrar paso'),
            content: Text(
              esFaseConPasos
                  ? 'Se borra «${nodo.titulo}» con sus ${pasos.length} pasos. '
                        'No se puede deshacer.'
                  : 'Se borra «${nodo.titulo}». No se puede deshacer.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Cancelar'),
              ),
              FilledButton(
                style: FilledButton.styleFrom(backgroundColor: MatixColors.red),
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Borrar'),
              ),
            ],
          ),
        );
        if (ok != true || !context.mounted) return;
        await _cambiar(
          context,
          ref,
          proyectoId,
          () => repo.borrarNodo(nodo.id),
        );
    }
  }
}

class _PasoTile extends StatelessWidget {
  const _PasoTile({
    required this.paso,
    required this.onTap,
    required this.onCheck,
    required this.menu,
  });
  final NodoArbol paso;

  /// Tocar la fila avanza el estado (pendiente → en curso → hecho).
  final VoidCallback onTap;
  final ValueChanged<bool> onCheck;
  final Widget menu;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(
          children: [
            CheckMatix(
              marcado: paso.hecho,
              size: 20,
              etiqueta: paso.hecho ? 'Paso hecho' : 'Marcar paso como hecho',
              onChanged: onCheck,
            ),
            if (paso.enCurso) ...[
              Tooltip(
                message: 'En curso',
                child: Icon(
                  Icons.timelapse,
                  size: 16,
                  color: MatixColors.accent,
                ),
              ),
              const SizedBox(width: 6),
            ],
            Expanded(
              child: Text(
                paso.titulo,
                style: TextStyle(
                  fontSize: 13.5,
                  height: 1.3,
                  color: paso.hecho ? MatixColors.muted : MatixColors.text,
                  decoration: paso.hecho ? TextDecoration.lineThrough : null,
                ),
              ),
            ),
            menu,
          ],
        ),
      ),
    );
  }
}

class _MenuNodo extends StatelessWidget {
  const _MenuNodo({
    required this.esFase,
    required this.esPrimero,
    required this.esUltimo,
    required this.onAccion,
  });
  final bool esFase;
  final bool esPrimero;
  final bool esUltimo;
  final ValueChanged<_AccionNodo> onAccion;

  @override
  Widget build(BuildContext context) {
    return PopupMenuButton<_AccionNodo>(
      tooltip: 'Opciones',
      icon: Icon(Icons.more_vert, size: 18, color: MatixColors.muted),
      onSelected: onAccion,
      itemBuilder: (_) => [
        const PopupMenuItem(
          value: _AccionNodo.renombrar,
          child: Text('Renombrar'),
        ),
        if (esFase)
          const PopupMenuItem(
            value: _AccionNodo.agregarPaso,
            child: Text('Agregar paso'),
          ),
        if (!esPrimero)
          const PopupMenuItem(value: _AccionNodo.subir, child: Text('Subir')),
        if (!esUltimo)
          const PopupMenuItem(value: _AccionNodo.bajar, child: Text('Bajar')),
        PopupMenuItem(
          value: _AccionNodo.borrar,
          child: Text('Borrar', style: TextStyle(color: MatixColors.red)),
        ),
      ],
    );
  }
}
