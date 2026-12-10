import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../theme/matix_colors.dart';
import '../../../theme/matix_spacing.dart';
import '../domain/catalogo_finanzas.dart';
import '../domain/movimiento.dart';
import '../providers/movimientos_providers.dart';
import 'iconos_finanzas.dart';

/// Categorías de Finanzas: principales con sus subcategorías. Puedes
/// renombrar, agregar subcategorías o principales nuevas y archivar las que
/// no uses (no se borran, para no dejar movimientos sin categoría).
class CategoriasFinanzasScreen extends ConsumerStatefulWidget {
  const CategoriasFinanzasScreen({super.key});

  @override
  ConsumerState<CategoriasFinanzasScreen> createState() =>
      _CategoriasFinanzasScreenState();
}

class _CategoriasFinanzasScreenState
    extends ConsumerState<CategoriasFinanzasScreen> {
  TipoMovimiento _tipo = TipoMovimiento.gasto;

  Future<void> _guardar({
    CategoriaFin? existente,
    String? padreId,
  }) async {
    final nombre = await _pedirNombre(
      context,
      titulo: existente != null
          ? 'Renombrar'
          : padreId != null
              ? 'Nueva subcategoría'
              : 'Nueva categoría',
      inicial: existente?.nombre ?? '',
    );
    if (nombre == null) return;
    final padre = ref.read(arbolCategoriasProvider).porId(padreId);
    try {
      await ref.read(catalogoFinanzasRepoProvider).guardarCategoria(
            id: existente?.id,
            nombre: nombre,
            tipo: existente?.tipo ?? _tipo,
            padreId: existente?.padreId ?? padreId,
            icono: existente?.icono ?? padre?.icono ?? 'otros',
          );
      ref.invalidate(categoriasFinProvider);
    } catch (e) {
      _avisar('No pude guardarla (¿ya existe ese nombre?).');
    }
  }

  Future<void> _archivar(CategoriaFin c) async {
    try {
      await ref
          .read(catalogoFinanzasRepoProvider)
          .archivarCategoria(c.id, archivada: !c.archivada);
      ref.invalidate(categoriasFinProvider);
    } catch (e) {
      _avisar('No pude guardarlo: $e');
    }
  }

  void _avisar(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(categoriasFinProvider);
    final arbol = ref.watch(arbolCategoriasProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Categorías')),
      floatingActionButton: FloatingActionButton(
        backgroundColor: MatixColors.accent,
        foregroundColor: Colors.white,
        tooltip: 'Nueva categoría',
        onPressed: () => _guardar(),
        child: const Icon(Icons.add),
      ),
      body: async.when(
        loading: () => Center(
            child: CircularProgressIndicator(color: MatixColors.accent)),
        error: (e, _) => Center(
          child: Padding(
            padding: const EdgeInsets.all(MatixSpacing.xl4),
            child: Text('No pude cargar las categorías.\n$e',
                textAlign: TextAlign.center,
                style: TextStyle(color: MatixColors.muted)),
          ),
        ),
        data: (_) => ListView(
          padding: const EdgeInsets.fromLTRB(
              MatixSpacing.xl, MatixSpacing.l, MatixSpacing.xl, 96),
          children: [
            SegmentedButton<TipoMovimiento>(
              segments: const [
                ButtonSegment(
                    value: TipoMovimiento.gasto, label: Text('Gastos')),
                ButtonSegment(
                    value: TipoMovimiento.ingreso, label: Text('Ingresos')),
              ],
              selected: {_tipo},
              onSelectionChanged: (s) => setState(() => _tipo = s.first),
              showSelectedIcon: false,
            ),
            const SizedBox(height: MatixSpacing.l),
            for (final p in arbol.principales(_tipo, incluirArchivadas: true))
              Card(
                color: MatixColors.card,
                child: ExpansionTile(
                  leading: Icon(iconoCategoria(p.icono),
                      color: p.archivada
                          ? MatixColors.muted
                          : MatixColors.accent),
                  title: Text(
                    p.archivada ? '${p.nombre} (archivada)' : p.nombre,
                    style: TextStyle(
                        color: p.archivada
                            ? MatixColors.muted
                            : MatixColors.text),
                  ),
                  trailing: _Menu(
                    archivada: p.archivada,
                    onRenombrar: () => _guardar(existente: p),
                    onArchivar: () => _archivar(p),
                  ),
                  children: [
                    for (final h in arbol.hijas(p.id, incluirArchivadas: true))
                      ListTile(
                        dense: true,
                        contentPadding:
                            const EdgeInsets.only(left: 56, right: 8),
                        title: Text(
                          h.archivada ? '${h.nombre} (archivada)' : h.nombre,
                          style: TextStyle(
                              color: h.archivada
                                  ? MatixColors.muted
                                  : MatixColors.text),
                        ),
                        trailing: _Menu(
                          archivada: h.archivada,
                          onRenombrar: () => _guardar(existente: h),
                          onArchivar: () => _archivar(h),
                        ),
                      ),
                    ListTile(
                      dense: true,
                      contentPadding: const EdgeInsets.only(left: 56),
                      leading: Icon(Icons.add, color: MatixColors.accent),
                      title: Text('Agregar subcategoría',
                          style: TextStyle(color: MatixColors.accent)),
                      onTap: () => _guardar(padreId: p.id),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _Menu extends StatelessWidget {
  const _Menu({
    required this.archivada,
    required this.onRenombrar,
    required this.onArchivar,
  });
  final bool archivada;
  final VoidCallback onRenombrar;
  final VoidCallback onArchivar;

  @override
  Widget build(BuildContext context) {
    return PopupMenuButton<int>(
      tooltip: 'Opciones',
      onSelected: (v) => v == 0 ? onRenombrar() : onArchivar(),
      itemBuilder: (_) => [
        const PopupMenuItem(value: 0, child: Text('Renombrar')),
        PopupMenuItem(
            value: 1, child: Text(archivada ? 'Desarchivar' : 'Archivar')),
      ],
    );
  }
}

Future<String?> _pedirNombre(BuildContext context,
    {required String titulo, required String inicial}) {
  final ctrl = TextEditingController(text: inicial);
  return showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      backgroundColor: MatixColors.card,
      title: Text(titulo),
      content: TextField(
        controller: ctrl,
        autofocus: true,
        textCapitalization: TextCapitalization.sentences,
        decoration: const InputDecoration(labelText: 'Nombre'),
        onSubmitted: (v) =>
            Navigator.pop(ctx, v.trim().isEmpty ? null : v.trim()),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancelar')),
        TextButton(
          onPressed: () => Navigator.pop(
              ctx, ctrl.text.trim().isEmpty ? null : ctrl.text.trim()),
          child: const Text('Guardar'),
        ),
      ],
    ),
  );
}
