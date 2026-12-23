import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/undo_snackbar.dart';
import '../../../theme/matix_colors.dart';
import '../../../widgets/pantalla_scroll.dart';
import '../domain/motivo_error.dart';
import '../domain/plan.dart';
import '../domain/registro.dart';
import '../providers/nutricion_providers.dart';
import 'widgets_nutricion.dart';

/// Plan de comidas semanal (fase N3): armado por reglas desde el catálogo,
/// cambiable plato por plato, y "Lo comí" lo registra de un toque.
class PlanScreen extends ConsumerStatefulWidget {
  const PlanScreen({super.key});

  @override
  ConsumerState<PlanScreen> createState() => _PlanScreenState();
}

class _PlanScreenState extends ConsumerState<PlanScreen> {
  late DateTime _lunes = lunesDe(hoyLima());
  bool _armando = false;

  bool get _esEstaSemana => _lunes == lunesDe(hoyLima());

  String _titulo() {
    final dom = _lunes.add(const Duration(days: 6));
    final f = DateFormat('d MMM', 'es');
    final rango = '${f.format(_lunes)} al ${f.format(dom)}';
    return _esEstaSemana ? 'Esta semana · $rango' : 'Próxima semana · $rango';
  }

  Future<void> _armar(List<ItemPlan> actuales) async {
    final pendientes = actuales.where((i) => !i.hecho).isNotEmpty;
    if (pendientes) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('¿Armar de nuevo?'),
          content: const Text(
            'Cambio lo que aún no comiste desde hoy. Lo que ya marcaste como '
            'comido se queda.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Armar'),
            ),
          ],
        ),
      );
      if (ok != true) return;
    }
    setState(() => _armando = true);
    try {
      final repo = ref.read(nutricionRepoProvider);
      final catalogo = await ref.read(catalogoNutricionProvider.future);
      final metas = await ref.read(metasNutricionProvider.future);
      final historial = await ref.read(historialNutricionProvider.future);
      final hoy = hoyLima();
      final desde = _lunes.isBefore(hoy) ? hoy : _lunes;
      final filas = generarPlan(
        lunes: _lunes,
        catalogo: catalogo,
        metas: metas,
        historial: historial,
        desde: desde,
      );
      await repo.reemplazarPlan(
        desde,
        _lunes.add(const Duration(days: 6)),
        filas,
      );
      ref.invalidate(planSemanaProvider(_lunes));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('No pude armar el plan. ${motivoError(e)}')),
      );
    } finally {
      if (mounted) setState(() => _armando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final planAsync = ref.watch(planSemanaProvider(_lunes));
    final actuales = planAsync.valueOrNull ?? const <ItemPlan>[];
    return PantallaScroll(
      appBar: AppBar(
        title: const Text('Plan de comidas'),
        actions: [
          if (actuales.isNotEmpty)
            IconButton(
              tooltip: 'Armar de nuevo',
              icon: const Icon(Icons.autorenew),
              onPressed: _armando ? null : () => _armar(actuales),
            ),
        ],
      ),
      onRefresh: () async {
        ref.invalidate(planSemanaProvider(_lunes));
        await ref.read(planSemanaProvider(_lunes).future);
      },
      children: [
        Row(
          children: [
            IconButton(
              tooltip: 'Esta semana',
              icon: const Icon(Icons.chevron_left),
              onPressed: _esEstaSemana
                  ? null
                  : () => setState(() => _lunes = lunesDe(hoyLima())),
            ),
            Expanded(
              child: Text(
                _titulo(),
                textAlign: TextAlign.center,
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
            IconButton(
              tooltip: 'Próxima semana',
              icon: const Icon(Icons.chevron_right),
              onPressed: _esEstaSemana
                  ? () => setState(
                      () => _lunes = _lunes.add(const Duration(days: 7)),
                    )
                  : null,
            ),
          ],
        ),
        planAsync.when(
          loading: () => Padding(
            padding: const EdgeInsets.only(top: 80),
            child: Center(
              child: CircularProgressIndicator(color: MatixColors.accent),
            ),
          ),
          error: (e, _) => Padding(
            padding: const EdgeInsets.only(top: 60),
            child: Column(
              children: [
                Icon(Icons.error_outline, color: MatixColors.red, size: 40),
                const SizedBox(height: 12),
                Text(
                  'No pude cargar el plan. ${motivoError(e)}',
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 12),
                FilledButton(
                  onPressed: () => ref.invalidate(planSemanaProvider(_lunes)),
                  child: const Text('Reintentar'),
                ),
              ],
            ),
          ),
          data: (items) => items.isEmpty
              ? _Vacio(armando: _armando, onArmar: () => _armar(items))
              : _Semana(lunes: _lunes, items: items),
        ),
      ],
    );
  }
}

class _Vacio extends StatelessWidget {
  const _Vacio({required this.armando, required this.onArmar});
  final bool armando;
  final VoidCallback onArmar;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 48),
    child: Column(
      children: [
        Icon(Icons.restaurant_menu, size: 48, color: MatixColors.muted),
        const SizedBox(height: 12),
        const Text(
          'Aún no tienes plan para esta semana.',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 6),
        Text(
          'Lo armo con lo que sueles comer, repartiendo tu meta del día entre '
          'las 4 comidas y siguiendo la guía del plato. Luego cambias lo que '
          'no te provoque.',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 13, color: MatixColors.muted),
        ),
        const SizedBox(height: 16),
        FilledButton.icon(
          onPressed: armando ? null : onArmar,
          icon: const Icon(Icons.auto_awesome_motion),
          label: Text(armando ? 'Armando...' : 'Armar mi semana'),
        ),
      ],
    ),
  );
}

class _Semana extends StatelessWidget {
  const _Semana({required this.lunes, required this.items});
  final DateTime lunes;
  final List<ItemPlan> items;

  @override
  Widget build(BuildContext context) {
    final hoy = hoyLima();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var d = 0; d < 7; d++)
          _DiaPlan(
            lunes: lunes,
            fecha: lunes.add(Duration(days: d)),
            esHoy: lunes.add(Duration(days: d)) == hoy,
            items: items
                .where((i) => i.fecha == lunes.add(Duration(days: d)))
                .toList(),
          ),
      ],
    );
  }
}

class _DiaPlan extends StatelessWidget {
  const _DiaPlan({
    required this.lunes,
    required this.fecha,
    required this.esHoy,
    required this.items,
  });
  final DateTime lunes;
  final DateTime fecha;
  final bool esHoy;
  final List<ItemPlan> items;

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) return const SizedBox.shrink();
    final kcal = items.fold<double>(0, (a, i) => a + i.macros.kcal).round();
    final prot = items.fold<double>(0, (a, i) => a + i.macros.proteina).round();
    final nombre = DateFormat('EEEE d', 'es').format(fecha);
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 0, 4, 6),
            child: Row(
              children: [
                Text(
                  esHoy ? 'Hoy, $nombre' : _mayuscula(nombre),
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: esHoy ? MatixColors.accent : null,
                  ),
                ),
                const Spacer(),
                Text(
                  '$kcal kcal · $prot g prot.',
                  style: TextStyle(fontSize: 12, color: MatixColors.muted),
                ),
              ],
            ),
          ),
          for (final c in Comida.values)
            if (items.any((i) => i.comida == c))
              _ComidaPlan(
                lunes: lunes,
                fecha: fecha,
                comida: c,
                items: items.where((i) => i.comida == c).toList(),
              ),
        ],
      ),
    );
  }
}

String _mayuscula(String s) =>
    s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);

class _ComidaPlan extends ConsumerWidget {
  const _ComidaPlan({
    required this.lunes,
    required this.fecha,
    required this.comida,
    required this.items,
  });
  final DateTime lunes;
  final DateTime fecha;
  final Comida comida;
  final List<ItemPlan> items;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hecho = items.every((i) => i.hecho);
    final kcal = items.fold<double>(0, (a, i) => a + i.macros.kcal).round();
    final futuro = fecha.isAfter(hoyLima());
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: TarjetaNutri(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(
                  comida.etiqueta.toUpperCase(),
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.8,
                    color: MatixColors.muted,
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  '$kcal kcal',
                  style: TextStyle(fontSize: 11, color: MatixColors.muted),
                ),
                const Spacer(),
                if (hecho)
                  Row(
                    children: [
                      Icon(Icons.check, size: 16, color: MatixColors.green),
                      const SizedBox(width: 4),
                      Text(
                        'Comido',
                        style: TextStyle(
                          fontSize: 12,
                          color: MatixColors.green,
                        ),
                      ),
                    ],
                  )
                else if (!futuro)
                  TextButton.icon(
                    onPressed: () => loComiDelPlan(
                      context,
                      ref,
                      items.where((i) => !i.hecho).toList(),
                      lunes,
                    ),
                    icon: const Icon(Icons.check, size: 18),
                    label: const Text('Lo comí'),
                  ),
              ],
            ),
            for (final i in items)
              InkWell(
                onTap: i.hecho
                    ? null
                    : () => _opcionesItem(context, ref, i, items, lunes),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          i.descripcionPorcion.isEmpty
                              ? i.nombre
                              : '${i.nombre} · ${i.descripcionPorcion}',
                          style: TextStyle(
                            fontSize: 14,
                            decoration: i.hecho
                                ? TextDecoration.lineThrough
                                : null,
                          ),
                        ),
                      ),
                      Text(
                        '${i.macros.kcal.round()}',
                        style: TextStyle(
                          fontSize: 12,
                          color: MatixColors.muted,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

Future<void> _opcionesItem(
  BuildContext context,
  WidgetRef ref,
  ItemPlan item,
  List<ItemPlan> mismaComida,
  DateTime lunes,
) async {
  final accion = await showModalBottomSheet<String>(
    context: context,
    backgroundColor: MatixColors.card,
    builder: (ctx) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            leading: const Icon(Icons.swap_horiz),
            title: Text('Cambiar ${item.nombre} por otro'),
            onTap: () => Navigator.pop(ctx, 'cambiar'),
          ),
          ListTile(
            leading: Icon(Icons.delete_outline, color: MatixColors.red),
            title: const Text('Quitar del plan'),
            onTap: () => Navigator.pop(ctx, 'quitar'),
          ),
        ],
      ),
    ),
  );
  if (accion == null || !context.mounted) return;
  final repo = ref.read(nutricionRepoProvider);
  try {
    if (accion == 'quitar') {
      await repo.borrarItemPlan(item.id);
    } else {
      final catalogo = await ref.read(catalogoNutricionProvider.future);
      final historial = await ref.read(historialNutricionProvider.future);
      final fila = reemplazoDe(item, mismaComida, catalogo, historial);
      if (fila == null) {
        if (!context.mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('No tengo otra opción para cambiarlo.')),
        );
        return;
      }
      await repo.actualizarItemPlan(item.id, fila);
    }
    ref.invalidate(planSemanaProvider(lunes));
  } catch (e) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('No pude cambiar el plan. ${motivoError(e)}')),
    );
  }
}

/// Registra lo pendiente de una comida del plan y lo marca como comido, con
/// "Deshacer". La usan el plan y la tarjeta de Inicio.
Future<void> loComiDelPlan(
  BuildContext context,
  WidgetRef ref,
  List<ItemPlan> items,
  DateTime lunes,
) async {
  if (items.isEmpty) return;
  final repo = ref.read(nutricionRepoProvider);
  final fecha = items.first.fecha;
  try {
    final rs = await repo.insertarRegistros(
      filasRegistroDesdePlan(
        items,
        comidoEn: instanteParaRegistro(
          items.first.comida,
          fecha,
          DateTime.now().toUtc(),
        ),
      ),
    );
    await Future.wait([
      for (var k = 0; k < items.length && k < rs.length; k++)
        repo.marcarPlan(items[k].id, hecho: true, registroId: rs[k].id),
    ]);
    ref.invalidate(planSemanaProvider(lunes));
    refrescarDia(ref, fecha);
    if (!context.mounted) return;
    final kcal = rs.fold<double>(0, (a, r) => a + r.macros.kcal).round();
    mostrarSnackbarDeshacer(
      context,
      mensaje:
          'Registré ${items.first.comida.etiqueta.toLowerCase()}: '
          '${kcalTxt(kcal.toDouble())}',
      onUndo: (app) async {
        await repo.borrarRegistros([for (final r in rs) r.id]);
        await Future.wait([
          for (final i in items) repo.marcarPlan(i.id, hecho: false),
        ]);
        app.invalidate(planSemanaProvider(lunes));
        refrescarDiaEn(app, fecha);
      },
    );
  } catch (e) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('No pude registrarlo. ${motivoError(e)}')),
    );
  }
}
