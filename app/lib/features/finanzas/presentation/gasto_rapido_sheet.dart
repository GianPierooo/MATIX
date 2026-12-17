import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/movimiento.dart' show duracionMov;

import '../../../theme/matix_colors.dart';
import '../domain/captura_rapida.dart';
import '../domain/catalogo_finanzas.dart';
import '../domain/movimiento.dart';
import '../providers/movimientos_providers.dart';
import 'captura_rapida_finanzas.dart' show guardarRapido, hoyLima;
import 'iconos_finanzas.dart';

/// Abre «Anotar gasto»: escribes el monto y tocas la categoría. Dos toques y
/// listo (la cuenta es la última que usaste). [masDetalles] abre el editor
/// completo para lo que no cabe aquí (otra fecha, ingreso, transferencia).
Future<void> abrirGastoRapido(
  BuildContext context, {
  required VoidCallback masDetalles,
}) async {
  final irADetalles = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    backgroundColor: MatixColors.card,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (_) => const GastoRapidoSheet(),
  );
  if (irADetalles == true) masDetalles();
}

class GastoRapidoSheet extends ConsumerStatefulWidget {
  const GastoRapidoSheet({super.key});

  @override
  ConsumerState<GastoRapidoSheet> createState() => _GastoRapidoSheetState();
}

class _GastoRapidoSheetState extends ConsumerState<GastoRapidoSheet> {
  final _monto = TextEditingController();
  final _donde = TextEditingController();
  bool _guardando = false;
  bool _listo = false;
  bool _faltaMonto = false;

  @override
  void dispose() {
    _monto.dispose();
    _donde.dispose();
    super.dispose();
  }

  Future<void> _elegir(String categoriaId) async {
    if (_guardando) return;
    final monto = montoDeCampo(_monto.text);
    if (monto == null) {
      setState(() => _faltaMonto = true);
      return;
    }
    setState(() => _guardando = true);
    final ok = await guardarRapido(
      context,
      ref,
      BorradorMovimiento(
        tipo: TipoMovimiento.gasto,
        monto: double.parse(monto.toStringAsFixed(2)),
        fecha: hoyLima(),
        categoriaId: categoriaId,
        nota: _donde.text.trim(),
        // El campo dice «S/»: aunque la cuenta sea en dólares, son soles.
        moneda: Moneda.pen,
      ),
    );
    if (!mounted) return;
    if (!ok) {
      setState(() => _guardando = false);
      return;
    }
    // Un momento para ver el check y se cierra solo.
    HapticFeedback.lightImpact();
    setState(() => _listo = true);
    await Future<void>.delayed(const Duration(milliseconds: 750));
    if (mounted) Navigator.of(context).pop(false);
  }

  @override
  Widget build(BuildContext context) {
    final movs =
        ref.watch(movimientosListProvider).valueOrNull ?? const <Movimiento>[];
    final arbol = ref.watch(arbolCategoriasProvider);
    final ids = categoriasSugeridas(
      movs,
      arbol,
      comercio: _donde.text,
      monto: montoDeCampo(_monto.text),
      limite: 8,
    );
    final abajo = MediaQuery.viewInsetsOf(context).bottom;

    return Padding(
      padding: EdgeInsets.fromLTRB(20, 12, 20, 16 + abajo),
      child: AnimatedSwitcher(
        duration: duracionMov(context, const Duration(milliseconds: 250)),
        child: _listo
            ? const _Hecho(key: ValueKey('hecho'))
            : Column(
                key: const ValueKey('form'),
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 36,
                      height: 4,
                      decoration: BoxDecoration(
                        color: MatixColors.hairline,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'Anotar gasto',
                    style: TextStyle(fontSize: 13, color: MatixColors.muted),
                  ),
                  TextField(
                    key: const Key('gasto-rapido-monto'),
                    controller: _monto,
                    autofocus: true,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    inputFormatters: [
                      FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
                    ],
                    style: TextStyle(
                      fontSize: 36,
                      fontWeight: FontWeight.w800,
                      color: MatixColors.text,
                    ),
                    decoration: InputDecoration(
                      prefixText: 'S/ ',
                      hintText: '0.00',
                      border: InputBorder.none,
                      errorText: _faltaMonto ? 'Primero pon el monto.' : null,
                    ),
                    onChanged: (_) => setState(() => _faltaMonto = false),
                  ),
                  TextField(
                    controller: _donde,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: const InputDecoration(
                      hintText: 'Dónde o en qué (opcional)',
                      isDense: true,
                    ),
                    onChanged: (_) => setState(() {}),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    'Toca la categoría y queda anotado',
                    style: TextStyle(fontSize: 12, color: MatixColors.muted),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final (i, id) in ids.indexed)
                        _ChipCategoria(
                          categoria: arbol.porId(id),
                          icono: iconoCategoria(
                            arbol.porId(id)?.icono ??
                                arbol.principalDe(id)?.icono,
                          ),
                          sugerida: i == 0,
                          activo: !_guardando,
                          onTap: () => _elegir(id),
                        ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton(
                      onPressed: _guardando
                          ? null
                          : () => Navigator.of(context).pop(true),
                      child: const Text('Más detalles'),
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}

class _ChipCategoria extends StatelessWidget {
  const _ChipCategoria({
    required this.categoria,
    required this.icono,
    required this.sugerida,
    required this.activo,
    required this.onTap,
  });

  final CategoriaFin? categoria;
  final IconData icono;
  final bool sugerida;
  final bool activo;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = sugerida ? MatixColors.accent : MatixColors.text;
    return Material(
      color: sugerida
          ? MatixColors.accent.withValues(alpha: 0.12)
          : MatixColors.cardHi,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: activo ? onTap : null,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icono, size: 18, color: color),
              const SizedBox(width: 6),
              Text(
                categoria?.nombre ?? 'Otros',
                style: TextStyle(fontWeight: FontWeight.w600, color: color),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// El check que aparece al guardar: crece con rebote y se desvanece el
/// formulario detrás.
class _Hecho extends StatelessWidget {
  const _Hecho({super.key});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 180,
      child: Center(
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: 1),
          duration: duracionMov(context, const Duration(milliseconds: 500)),
          curve: Curves.elasticOut,
          builder: (_, v, child) => Transform.scale(scale: v, child: child),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 72,
                height: 72,
                decoration: BoxDecoration(
                  color: MatixColors.green,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.check,
                  color: MatixColors.tintaSobre(MatixColors.green),
                  size: 44,
                ),
              ),
              const SizedBox(height: 10),
              Text(
                'Anotado',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: MatixColors.text,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
