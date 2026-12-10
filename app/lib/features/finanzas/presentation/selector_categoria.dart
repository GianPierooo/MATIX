import 'package:flutter/material.dart';

import '../../../theme/matix_colors.dart';
import '../../../theme/matix_spacing.dart';
import '../domain/catalogo_finanzas.dart';
import '../domain/movimiento.dart';
import 'iconos_finanzas.dart';

/// Abre la hoja para elegir categoría: primero la principal (cuadrícula con
/// íconos) y luego, si tiene, una subcategoría. Devuelve el id elegido o
/// `null` si se cerró sin elegir.
Future<String?> elegirCategoria(
  BuildContext context, {
  required ArbolCategorias arbol,
  required TipoMovimiento tipo,
  String? actualId,
}) {
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    backgroundColor: MatixColors.card,
    builder: (_) => _HojaCategoria(
      arbol: arbol,
      tipo: tipo,
      inicial: arbol.principalDe(actualId),
    ),
  );
}

class _HojaCategoria extends StatefulWidget {
  const _HojaCategoria({
    required this.arbol,
    required this.tipo,
    this.inicial,
  });
  final ArbolCategorias arbol;
  final TipoMovimiento tipo;
  final CategoriaFin? inicial;

  @override
  State<_HojaCategoria> createState() => _HojaCategoriaState();
}

class _HojaCategoriaState extends State<_HojaCategoria> {
  CategoriaFin? _principal;

  @override
  void initState() {
    super.initState();
    final ini = widget.inicial;
    if (ini != null && widget.arbol.hijas(ini.id).isNotEmpty) _principal = ini;
  }

  void _tocarPrincipal(CategoriaFin c) {
    if (widget.arbol.hijas(c.id).isEmpty) {
      Navigator.pop(context, c.id);
    } else {
      setState(() => _principal = c);
    }
  }

  @override
  Widget build(BuildContext context) {
    final principal = _principal;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(MatixSpacing.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                if (principal != null)
                  IconButton(
                    tooltip: 'Volver',
                    icon: const Icon(Icons.arrow_back),
                    onPressed: () => setState(() => _principal = null),
                  ),
                Text(
                  principal?.nombre ?? 'Elige una categoría',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: MatixColors.text,
                  ),
                ),
              ],
            ),
            const SizedBox(height: MatixSpacing.l),
            if (principal == null)
              _Cuadricula(
                categorias: widget.arbol.principales(widget.tipo),
                onTap: _tocarPrincipal,
              )
            else
              Wrap(
                spacing: MatixSpacing.m,
                runSpacing: MatixSpacing.s,
                children: [
                  ActionChip(
                    avatar: Icon(iconoCategoria(principal.icono), size: 16),
                    label: Text('Solo ${principal.nombre}'),
                    onPressed: () => Navigator.pop(context, principal.id),
                  ),
                  for (final h in widget.arbol.hijas(principal.id))
                    ActionChip(
                      label: Text(h.nombre),
                      onPressed: () => Navigator.pop(context, h.id),
                    ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

class _Cuadricula extends StatelessWidget {
  const _Cuadricula({required this.categorias, required this.onTap});
  final List<CategoriaFin> categorias;
  final ValueChanged<CategoriaFin> onTap;

  @override
  Widget build(BuildContext context) {
    return GridView.count(
      crossAxisCount: 4,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      mainAxisSpacing: MatixSpacing.m,
      crossAxisSpacing: MatixSpacing.m,
      childAspectRatio: 0.85,
      children: [
        for (final c in categorias)
          InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: () => onTap(c),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                CircleAvatar(
                  radius: 22,
                  backgroundColor: MatixColors.accent.withValues(alpha: 0.15),
                  child: Icon(iconoCategoria(c.icono),
                      color: MatixColors.accent, size: 22),
                ),
                const SizedBox(height: MatixSpacing.s),
                Text(
                  c.nombre,
                  maxLines: 2,
                  textAlign: TextAlign.center,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 11, color: MatixColors.text),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
