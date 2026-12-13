import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/error_amable.dart';
import '../../../core/movimiento.dart';
import '../../../theme/matix_colors.dart';
import '../domain/meta.dart';
import '../domain/resumen_meta.dart';
import '../domain/ritmo_metas.dart';
import '../providers/metas_providers.dart';
import 'acciones_metas.dart';
import 'editor_meta_screen.dart';
import 'widgets_metas.dart';

/// Una meta general: su porqué, cómo va, el siguiente paso (con "pasar a
/// Tareas"), los pasos y el registro de avances.
class DetalleMetaScreen extends ConsumerWidget {
  const DetalleMetaScreen({super.key, required this.metaId});
  final String metaId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lista = ref.watch(metasProvider);
    final mc = ref.watch(metaPorIdProvider(metaId));
    if (mc == null) {
      return Scaffold(
        appBar: AppBar(),
        body: Center(
          child: lista.isLoading
              ? const CircularProgressIndicator()
              : Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text(
                    lista.hasError
                        ? 'No pude cargar la meta. ${explicarError(lista.error)}'
                        : 'Esta meta ya no existe.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: MatixColors.muted),
                  ),
                ),
        ),
      );
    }
    final m = mc.meta;
    final r = calcularRitmo(mc, hoyMetas());
    final sig = sugerirSiguientePaso(mc, r);
    final color = colorEstadoMeta(r.estado);

    return Scaffold(
      appBar: AppBar(
        actions: [
          IconButton(
            tooltip: 'Editar',
            icon: const Icon(Icons.edit_outlined),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => EditorMetaScreen(meta: m)),
            ),
          ),
          _Menu(mc: mc),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () async => ref.invalidate(metasProvider),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 40),
          children: [
            Text(
              m.titulo,
              style: TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.4,
                color: MatixColors.text,
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                ChipEstadoMeta(r.estado),
                const SizedBox(width: 8),
                Text(
                  [
                    m.tipo.etiqueta,
                    if (m.fechaLimite != null)
                      'hasta el ${DateFormat("d MMM y", 'es').format(m.fechaLimite!)}',
                  ].join(' · '),
                  style: TextStyle(fontSize: 13, color: MatixColors.muted),
                ),
              ],
            ),
            if ((m.porque ?? '').trim().isNotEmpty) ...[
              const SizedBox(height: 16),
              _Caja(
                titulo: 'Por qué la quieres',
                child: Text(
                  m.porque!.trim(),
                  style: TextStyle(fontSize: 15, color: MatixColors.text),
                ),
              ),
            ],
            const SizedBox(height: 16),
            _Caja(
              titulo: 'Cómo vas',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  BarraProgresoMeta(
                    progreso: r.progreso,
                    color: color,
                    alto: 10,
                  ),
                  const SizedBox(height: 10),
                  Text(
                    r.linea,
                    style: TextStyle(fontSize: 15, color: MatixColors.text),
                  ),
                  if (m.tipo == TipoMeta.habito && r.racha > 0) ...[
                    const SizedBox(height: 6),
                    Text(
                      r.racha == 1
                          ? 'Racha: 1 semana'
                          : 'Racha: ${r.racha} semanas seguidas',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: MatixColors.green,
                      ),
                    ),
                    const SizedBox(height: 10),
                    _SemanaPuntos(mc: mc),
                  ],
                  if (m.activa && m.tipo != TipoMeta.hito) ...[
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        Expanded(
                          child: FilledButton.icon(
                            onPressed: r.hechoHoy
                                ? null
                                : () => registrarAvanceMeta(context, ref, mc),
                            icon: const Icon(Icons.check),
                            label: Text(
                              m.tipo == TipoMeta.habito
                                  ? (r.hechoHoy
                                        ? 'Hoy ya cumpliste'
                                        : 'Hoy lo hice')
                                  : 'Sumar 1',
                            ),
                          ),
                        ),
                        if (m.tipo == TipoMeta.numerica) ...[
                          const SizedBox(width: 8),
                          OutlinedButton(
                            onPressed: () =>
                                registrarCantidadMeta(context, ref, mc),
                            child: const Text('Otra cantidad'),
                          ),
                        ],
                      ],
                    ),
                  ],
                ],
              ),
            ),
            if (sig != null) ...[
              const SizedBox(height: 16),
              _Caja(
                titulo: 'Siguiente paso',
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        sig,
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: MatixColors.text,
                        ),
                      ),
                    ),
                    if ((m.siguientePaso ?? '').trim().isNotEmpty ||
                        m.tipo == TipoMeta.hito)
                      TextButton.icon(
                        onPressed: () {
                          final paso = mc.pasos
                              .where((p) => !p.hecho && p.titulo == sig)
                              .firstOrNull;
                          pasarATareas(
                            context,
                            ref,
                            meta: m,
                            titulo: sig,
                            paso: paso,
                          );
                        },
                        icon: const Icon(Icons.add_task, size: 18),
                        label: const Text('A Tareas'),
                      ),
                  ],
                ),
              ),
            ],
            if (m.tipo == TipoMeta.hito || mc.pasos.isNotEmpty) ...[
              const SizedBox(height: 16),
              _Pasos(mc: mc),
            ],
            if (m.tipo != TipoMeta.hito && mc.avances.isNotEmpty) ...[
              const SizedBox(height: 16),
              _Historial(mc: mc),
            ],
            if (m.activa &&
                r.estado != EstadoAvanceMeta.cumplida &&
                (m.tipo == TipoMeta.hito && r.progreso >= 1)) ...[
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: () => _cumplir(context, ref, m),
                icon: const Icon(Icons.emoji_events_outlined),
                label: const Text('Marcar como cumplida'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

Future<void> _cumplir(BuildContext context, WidgetRef ref, Meta m) async {
  final contenedor = ProviderScope.containerOf(context, listen: false);
  try {
    await ref
        .read(metasRepositoryProvider)
        .cambiarEstado(m.id, EstadoGuardado.cumplida);
    contenedor.invalidate(metasProvider);
    if (context.mounted) {
      await mostrarCelebracionMeta(
        context,
        'Lo lograste: ${m.titulo}. Bien ahí.',
      );
    }
  } catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('No pude guardarlo. ${explicarError(e)}')),
      );
    }
  }
}

class _Caja extends StatelessWidget {
  const _Caja({required this.titulo, required this.child});
  final String titulo;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: MatixColors.card,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: MatixColors.hairline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            titulo,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: MatixColors.muted,
            ),
          ),
          const SizedBox(height: 8),
          child,
        ],
      ),
    );
  }
}

/// Los 7 días de esta semana (L a D), rellenos los que cumpliste.
class _SemanaPuntos extends StatelessWidget {
  const _SemanaPuntos({required this.mc});
  final MetaCompleta mc;

  @override
  Widget build(BuildContext context) {
    final hoy = hoyMetas();
    final lunes = lunesDe(hoy);
    final hechos = {for (final a in mc.avances) soloDiaMeta(a.fecha)};
    const letras = ['L', 'M', 'X', 'J', 'V', 'S', 'D'];
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        for (var i = 0; i < 7; i++)
          Builder(
            builder: (_) {
              final dia = DateTime.utc(lunes.year, lunes.month, lunes.day + i);
              final hecho = hechos.contains(dia);
              final toca = mc.meta.diasSemana.contains(i + 1);
              final esHoy = dia == hoy;
              return Column(
                children: [
                  AnimatedContainer(
                    duration: duracionMov(context, MovMatix.media),
                    width: 30,
                    height: 30,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: hecho ? MatixColors.green : Colors.transparent,
                      border: Border.all(
                        color: hecho
                            ? MatixColors.green
                            : (esHoy ? MatixColors.text : MatixColors.hairline),
                        width: esHoy ? 2 : 1,
                      ),
                    ),
                    child: hecho
                        ? const Icon(Icons.check, size: 16, color: Colors.white)
                        : null,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    letras[i],
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: toca ? FontWeight.w800 : FontWeight.w500,
                      color: toca ? MatixColors.text : MatixColors.muted,
                    ),
                  ),
                ],
              );
            },
          ),
      ],
    );
  }
}

class _Pasos extends ConsumerStatefulWidget {
  const _Pasos({required this.mc});
  final MetaCompleta mc;

  @override
  ConsumerState<_Pasos> createState() => _PasosState();
}

class _PasosState extends ConsumerState<_Pasos> {
  final _nuevo = TextEditingController();

  @override
  void dispose() {
    _nuevo.dispose();
    super.dispose();
  }

  Future<void> _agregar() async {
    final t = _nuevo.text.trim();
    if (t.isEmpty) return;
    final orden = widget.mc.pasos.isEmpty
        ? 0
        : widget.mc.pasos.map((p) => p.orden).reduce((a, b) => a > b ? a : b) +
              1;
    try {
      await ref
          .read(metasRepositoryProvider)
          .agregarPaso(widget.mc.meta.id, t, orden);
      _nuevo.clear();
      ref.invalidate(metasProvider);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('No pude agregar el paso. ${explicarError(e)}'),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final mc = widget.mc;
    return _Caja(
      titulo: 'Pasos',
      child: Column(
        children: [
          for (final p in mc.pasos)
            Dismissible(
              key: ValueKey(p.id),
              direction: DismissDirection.endToStart,
              background: Container(
                alignment: Alignment.centerRight,
                padding: const EdgeInsets.only(right: 12),
                color: MatixColors.red.withValues(alpha: 0.15),
                child: Icon(Icons.delete_outline, color: MatixColors.red),
              ),
              onDismissed: (_) async {
                final contenedor = ProviderScope.containerOf(
                  context,
                  listen: false,
                );
                try {
                  await ref.read(metasRepositoryProvider).borrarPaso(p.id);
                } finally {
                  contenedor.invalidate(metasProvider);
                }
              },
              child: Row(
                children: [
                  Checkbox(
                    value: p.hecho,
                    onChanged: (v) =>
                        marcarPasoMeta(context, ref, mc, p, v ?? false),
                  ),
                  Expanded(
                    child: Text(
                      p.titulo,
                      style: TextStyle(
                        fontSize: 15,
                        color: p.hecho ? MatixColors.muted : MatixColors.text,
                        decoration: p.hecho ? TextDecoration.lineThrough : null,
                      ),
                    ),
                  ),
                  if (!p.hecho)
                    p.tareaId != null
                        ? Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                            child: Text(
                              'En Tareas',
                              style: TextStyle(
                                fontSize: 12,
                                color: MatixColors.muted,
                              ),
                            ),
                          )
                        : IconButton(
                            tooltip: 'Pasar a Tareas',
                            icon: const Icon(Icons.add_task, size: 20),
                            onPressed: () => pasarATareas(
                              context,
                              ref,
                              meta: mc.meta,
                              titulo: p.titulo,
                              paso: p,
                            ),
                          ),
                ],
              ),
            ),
          TextField(
            controller: _nuevo,
            textCapitalization: TextCapitalization.sentences,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _agregar(),
            decoration: InputDecoration(
              hintText: 'Agregar un paso',
              border: InputBorder.none,
              prefixIcon: const Icon(Icons.add),
              suffixIcon: IconButton(
                tooltip: 'Agregar',
                icon: const Icon(Icons.check),
                onPressed: _agregar,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Historial extends ConsumerWidget {
  const _Historial({required this.mc});
  final MetaCompleta mc;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final recientes = mc.avances.reversed.take(10).toList();
    final fmt = DateFormat("EEE d 'de' MMM", 'es');
    return _Caja(
      titulo: 'Tus avances',
      child: Column(
        children: [
          for (final a in recientes)
            ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              title: Text(fmt.format(a.fecha)),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (mc.meta.tipo == TipoMeta.numerica)
                    Text(
                      '+${numMeta(a.cantidad)}',
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        color: MatixColors.text,
                      ),
                    ),
                  IconButton(
                    tooltip: 'Quitar este avance',
                    icon: const Icon(Icons.close, size: 18),
                    onPressed: () async {
                      final contenedor = ProviderScope.containerOf(
                        context,
                        listen: false,
                      );
                      try {
                        await ref
                            .read(metasRepositoryProvider)
                            .borrarAvance(a.id);
                      } catch (e) {
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                'No pude quitarlo. ${explicarError(e)}',
                              ),
                            ),
                          );
                        }
                      } finally {
                        contenedor.invalidate(metasProvider);
                      }
                    },
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _Menu extends ConsumerWidget {
  const _Menu({required this.mc});
  final MetaCompleta mc;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final m = mc.meta;
    return PopupMenuButton<String>(
      tooltip: 'Más',
      onSelected: (v) async {
        final repo = ref.read(metasRepositoryProvider);
        final contenedor = ProviderScope.containerOf(context, listen: false);
        final nav = Navigator.of(context);
        try {
          switch (v) {
            case 'pausar':
              await repo.cambiarEstado(m.id, EstadoGuardado.pausada);
            case 'reanudar':
              await repo.cambiarEstado(m.id, EstadoGuardado.activa);
            case 'cumplir':
              if (context.mounted) await _cumplir(context, ref, m);
            case 'archivar':
              await repo.cambiarEstado(m.id, EstadoGuardado.archivada);
              nav.pop();
            case 'borrar':
              final ok = await showDialog<bool>(
                context: context,
                builder: (ctx) => AlertDialog(
                  title: const Text('¿Borrar esta meta?'),
                  content: const Text(
                    'Se borran también sus avances y pasos. No se puede deshacer.',
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.of(ctx).pop(false),
                      child: const Text('Cancelar'),
                    ),
                    FilledButton(
                      onPressed: () => Navigator.of(ctx).pop(true),
                      child: const Text('Borrar'),
                    ),
                  ],
                ),
              );
              if (ok != true) return;
              Tacto.fuerte();
              await repo.borrar(m.id);
              nav.pop();
          }
          contenedor.invalidate(metasProvider);
        } catch (e) {
          if (context.mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text('No pude hacerlo. ${explicarError(e)}')),
            );
          }
        }
      },
      itemBuilder: (_) => [
        if (m.estado == EstadoGuardado.activa)
          const PopupMenuItem(value: 'pausar', child: Text('Poner en pausa')),
        if (m.estado != EstadoGuardado.activa)
          const PopupMenuItem(value: 'reanudar', child: Text('Reactivar')),
        if (m.estado != EstadoGuardado.cumplida)
          const PopupMenuItem(
            value: 'cumplir',
            child: Text('Marcar como cumplida'),
          ),
        const PopupMenuItem(value: 'archivar', child: Text('Archivar')),
        const PopupMenuItem(value: 'borrar', child: Text('Borrar')),
      ],
    );
  }
}
