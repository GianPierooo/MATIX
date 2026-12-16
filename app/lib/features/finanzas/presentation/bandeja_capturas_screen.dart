import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/movimiento.dart' show Aparecer, Tacto;
import '../../../theme/matix_colors.dart';
import '../../../theme/matix_spacing.dart';
import '../../../widgets/estados.dart';
import '../../../widgets/matix_personaje.dart' show GestoMatix;
import '../domain/captura_auto.dart';
import '../domain/catalogo_finanzas.dart';
import '../domain/movimiento.dart';
import '../providers/captura_auto_providers.dart';
import '../providers/movimientos_providers.dart';
import 'formato_finanzas.dart';
import 'selector_categoria.dart';

/// Bandeja de lo que entró solo: "Por revisar", "Sin categoría" y "No
/// entendido". Un toque para categorizar, guardar o botar.
class BandejaCapturasScreen extends ConsumerWidget {
  const BandejaCapturasScreen({super.key, this.pestana = 0});
  final int pestana;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(capturasProvider);
    final p = ref.watch(pendientesCapturaProvider);
    return DefaultTabController(
      length: 3,
      initialIndex: pestana,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Lo que entró solo'),
          bottom: TabBar(
            tabs: [
              Tab(text: 'Por revisar (${p.porRevisar.length})'),
              Tab(text: 'Sin categoría (${p.sinCategoria.length})'),
              Tab(text: 'No entendido (${p.noEntendido.length})'),
            ],
          ),
        ),
        body: async.when(
          loading: () => const Esqueleto(filas: 5, alto: 88),
          error: (_, _) => EstadoError(
            texto: 'No pude cargar lo que entró solo. Revisa tu internet.',
            onReintentar: () => ref.invalidate(capturasProvider),
          ),
          data: (_) => TabBarView(
            children: [
              _PorRevisar(lista: p.porRevisar),
              _SinCategoria(lista: p.sinCategoria),
              _NoEntendido(lista: p.noEntendido),
            ],
          ),
        ),
      ),
    );
  }
}

final _hora = DateFormat("d MMM, h:mm a", 'es');

String _cuandoTexto(Captura c) => _hora.format(c.cuando.toLocal());

class _PorRevisar extends ConsumerWidget {
  const _PorRevisar({required this.lista});
  final List<Captura> lista;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (lista.isEmpty) {
      return const EstadoVacio(
        texto: 'No hay nada por revisar.',
        ejemplo: 'Cuando llegue un yapeo o una compra, aparece aquí.',
        gesto: GestoMatix.feliz,
      );
    }
    final listos = [
      for (final c in lista)
        if (!c.faltaCuentaDestino &&
            (c.tipo != TipoMovimiento.gasto || c.categoriaId != null))
          c,
    ];
    return ListView(
      padding: const EdgeInsets.all(MatixSpacing.xl),
      children: [
        if (listos.length > 1)
          Padding(
            padding: const EdgeInsets.only(bottom: MatixSpacing.l),
            child: FilledButton.icon(
              onPressed: () => _guardarTodo(context, ref, listos),
              icon: const Icon(Icons.done_all),
              label: Text(
                'Guardar los ${listos.length} que ya tienen categoría',
              ),
            ),
          ),
        for (final (i, c) in lista.indexed)
          Aparecer(
            orden: i < 8 ? i : 8,
            child: FilaCaptura(captura: c),
          ),
      ],
    );
  }

  Future<void> _guardarTodo(
    BuildContext context,
    WidgetRef ref,
    List<Captura> listos,
  ) async {
    final repo = ref.read(capturaAutoRepoProvider);
    try {
      for (final c in listos) {
        await repo.guardar(c.id);
      }
      Tacto.exito();
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(errorLegible(e))));
      }
    }
    refrescarCapturas(ref);
  }
}

class FilaCaptura extends ConsumerWidget {
  const FilaCaptura({super.key, required this.captura});
  final Captura captura;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = captura;
    final arbol = ref.watch(arbolCategoriasProvider);
    final cuentas = ref.watch(cuentasFinProvider).valueOrNull ?? const [];
    String cuenta(String? id) =>
        cuentas.where((k) => k.id == id).firstOrNull?.nombre ?? '¿Qué cuenta?';
    final tipo = c.tipo ?? TipoMovimiento.gasto;
    final color = switch (tipo) {
      TipoMovimiento.ingreso => MatixColors.green,
      TipoMovimiento.transferencia => MatixColors.accent,
      _ => MatixColors.text,
    };
    final etiquetaCat = tipo == TipoMovimiento.transferencia
        ? '${cuenta(c.cuentaId)} → ${cuenta(c.cuentaDestinoId)}'
        : (c.categoriaId == null
              ? 'Elegir categoría'
              : arbol.nombreCompleto(c.categoriaId));
    return Card(
      margin: const EdgeInsets.only(bottom: MatixSpacing.m),
      child: Padding(
        padding: const EdgeInsets.all(MatixSpacing.l),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(
                  '${tipo == TipoMovimiento.ingreso ? '+ ' : ''}${montoSoles(c.monto ?? 0)}',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: color,
                  ),
                ),
                const SizedBox(width: MatixSpacing.m),
                Expanded(
                  child: Text(
                    c.comercio ?? 'Sin nombre',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      color: MatixColors.text,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 2),
            Text(
              '${etiquetaFuente(c.fuente)} · ${c.esCorreo ? 'correo' : 'aviso'} · '
              '${_cuandoTexto(c)}',
              style: TextStyle(fontSize: 12, color: MatixColors.muted),
            ),
            const SizedBox(height: MatixSpacing.s),
            Row(
              children: [
                Expanded(
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: ActionChip(
                      avatar: Icon(
                        tipo == TipoMovimiento.transferencia
                            ? Icons.swap_horiz
                            : Icons.sell_outlined,
                        size: 16,
                      ),
                      label: Text(etiquetaCat, overflow: TextOverflow.ellipsis),
                      onPressed: () => tipo == TipoMovimiento.transferencia
                          ? _elegirCuentas(context, ref)
                          : _elegirCategoria(context, ref, arbol, tipo),
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'No es un movimiento',
                  icon: Icon(Icons.close, color: MatixColors.muted),
                  onPressed: () async {
                    Tacto.ligero();
                    await ref.read(capturaAutoRepoProvider).descartar(c.id);
                    refrescarCapturas(ref);
                  },
                ),
                FilledButton(
                  onPressed: c.faltaCuentaDestino
                      ? null
                      : () => _guardar(context, ref),
                  child: const Text('Guardar'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _guardar(
    BuildContext context,
    WidgetRef ref, {
    String? categoriaId,
    String? cuentaId,
    String? cuentaDestinoId,
  }) async {
    try {
      await ref
          .read(capturaAutoRepoProvider)
          .guardar(
            captura.id,
            categoriaId: categoriaId,
            cuentaId: cuentaId,
            cuentaDestinoId: cuentaDestinoId,
          );
      Tacto.exito();
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(errorLegible(e))));
      }
    }
    refrescarCapturas(ref);
  }

  Future<void> _elegirCategoria(
    BuildContext context,
    WidgetRef ref,
    ArbolCategorias arbol,
    TipoMovimiento tipo,
  ) async {
    Tacto.ligero();
    final id = await elegirCategoria(
      context,
      arbol: arbol,
      tipo: tipo,
      actualId: captura.categoriaId,
    );
    if (id == null || !context.mounted) return;
    // Elegir la categoría ya la guarda: un toque menos.
    await _guardar(context, ref, categoriaId: id);
  }

  Future<void> _elegirCuentas(BuildContext context, WidgetRef ref) async {
    Tacto.ligero();
    final origen =
        captura.cuentaId ??
        await elegirCuenta(context, ref, titulo: '¿De qué cuenta salió?');
    if (origen == null || !context.mounted) return;
    final destino =
        captura.cuentaDestinoId ??
        await elegirCuenta(
          context,
          ref,
          titulo: '¿A qué cuenta llegó?',
          excepto: origen,
        );
    if (destino == null || !context.mounted) return;
    await _guardar(context, ref, cuentaId: origen, cuentaDestinoId: destino);
  }
}

/// Hoja con tus cuentas activas. Devuelve el id o null.
Future<String?> elegirCuenta(
  BuildContext context,
  WidgetRef ref, {
  required String titulo,
  String? excepto,
}) {
  final cuentas = [
    for (final c in ref.read(cuentasFinProvider).valueOrNull ?? const [])
      if (!c.archivada && c.id != excepto) c,
  ];
  return showModalBottomSheet<String>(
    context: context,
    backgroundColor: MatixColors.card,
    builder: (_) => SafeArea(
      child: ListView(
        shrinkWrap: true,
        children: [
          ListTile(
            title: Text(
              titulo,
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
          if (cuentas.isEmpty)
            const ListTile(title: Text('Primero crea tus cuentas en Cuentas.')),
          for (final c in cuentas)
            ListTile(
              leading: const Icon(Icons.account_balance_wallet_outlined),
              title: Text(c.nombre),
              onTap: () => Navigator.of(context).pop(c.id),
            ),
        ],
      ),
    ),
  );
}

class _SinCategoria extends ConsumerWidget {
  const _SinCategoria({required this.lista});
  final List<Captura> lista;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (lista.isEmpty) {
      return const EstadoVacio(
        texto: 'Todo lo que entró ya tiene categoría.',
        gesto: GestoMatix.feliz,
      );
    }
    final arbol = ref.watch(arbolCategoriasProvider);
    return ListView(
      padding: const EdgeInsets.all(MatixSpacing.xl),
      children: [
        for (final (i, c) in lista.indexed)
          Aparecer(
            orden: i < 8 ? i : 8,
            child: Card(
              margin: const EdgeInsets.only(bottom: MatixSpacing.m),
              child: ListTile(
                title: Text(c.comercio ?? 'Sin nombre'),
                subtitle: Text(
                  '${etiquetaFuente(c.fuente)} · ${_cuandoTexto(c)}',
                ),
                trailing: Text(
                  montoSoles(c.monto ?? 0),
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                onTap: () async {
                  Tacto.ligero();
                  final tipo = c.tipo ?? TipoMovimiento.gasto;
                  final id = await elegirCategoria(
                    context,
                    arbol: arbol,
                    tipo: tipo,
                  );
                  if (id == null || c.movimientoId == null) return;
                  await ref
                      .read(capturaAutoRepoProvider)
                      .categorizarMovimiento(
                        c.movimientoId!,
                        categoriaId: id,
                        categoriaTexto: textoCategoriaPrincipal(id, arbol),
                      );
                  Tacto.exito();
                  refrescarCapturas(ref);
                },
              ),
            ),
          ),
      ],
    );
  }
}

class _NoEntendido extends ConsumerWidget {
  const _NoEntendido({required this.lista});
  final List<Captura> lista;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (lista.isEmpty) {
      return const EstadoVacio(
        texto: 'Todo lo que llegó se entendió bien.',
        gesto: GestoMatix.feliz,
      );
    }
    return ListView(
      padding: const EdgeInsets.all(MatixSpacing.xl),
      children: [
        Text(
          'Estos avisos vienen de tus bancos pero en un formato que aún no '
          'conozco. Anótalos a mano si eran gastos y bótalos; con este texto '
          'se puede enseñar el formato nuevo.',
          style: TextStyle(color: MatixColors.muted, height: 1.4),
        ),
        const SizedBox(height: MatixSpacing.l),
        for (final c in lista)
          Card(
            margin: const EdgeInsets.only(bottom: MatixSpacing.m),
            child: ListTile(
              title: Text(
                c.asunto.isEmpty ? etiquetaFuente(c.fuente) : c.asunto,
              ),
              subtitle: Text(
                '${_cuandoTexto(c)}\n${c.texto}',
                maxLines: 6,
                overflow: TextOverflow.ellipsis,
              ),
              isThreeLine: true,
              trailing: IconButton(
                tooltip: 'Botar',
                icon: const Icon(Icons.delete_outline),
                onPressed: () async {
                  Tacto.ligero();
                  await ref.read(capturaAutoRepoProvider).descartar(c.id);
                  refrescarCapturas(ref);
                },
              ),
            ),
          ),
      ],
    );
  }
}
