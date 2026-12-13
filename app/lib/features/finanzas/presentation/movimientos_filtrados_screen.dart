import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../theme/matix_colors.dart';
import '../../../theme/matix_spacing.dart';
import '../../../widgets/estados.dart';
import '../domain/catalogo_finanzas.dart';
import '../domain/medidores_finanzas.dart';
import '../domain/movimiento.dart';
import '../providers/movimientos_providers.dart';
import 'captura_rapida_finanzas.dart' show hoyLima;
import 'editor_movimiento_screen.dart';
import 'finanzas_screen.dart' show MovimientoTile;
import 'formato_finanzas.dart';
import 'selector_categoria.dart';

enum RangoFiltro { mes, mesPasado, tresMeses, anio, todo }

extension RangoFiltroX on RangoFiltro {
  String get label => switch (this) {
    RangoFiltro.mes => 'Este mes',
    RangoFiltro.mesPasado => 'Mes pasado',
    RangoFiltro.tresMeses => '3 meses',
    RangoFiltro.anio => 'Este año',
    RangoFiltro.todo => 'Todo',
  };

  (DateTime?, DateTime?) rango(DateTime hoy) => switch (this) {
    RangoFiltro.mes => (DateTime(hoy.year, hoy.month), DateTime(hoy.year, hoy.month + 1, 0)),
    RangoFiltro.mesPasado => (DateTime(hoy.year, hoy.month - 1), DateTime(hoy.year, hoy.month, 0)),
    RangoFiltro.tresMeses => (DateTime(hoy.year, hoy.month - 2), DateTime(hoy.year, hoy.month + 1, 0)),
    RangoFiltro.anio => (DateTime(hoy.year), DateTime(hoy.year, 12, 31)),
    RangoFiltro.todo => (null, null),
  };
}

/// Buscar y filtrar movimientos (bloque D) con su total. Se abre desde la
/// lupa de Finanzas o al tocar una categoría/cuenta en el dashboard.
class MovimientosFiltradosScreen extends ConsumerStatefulWidget {
  const MovimientosFiltradosScreen({
    super.key,
    this.inicial = const FiltroMovimientos(),
    this.rango = RangoFiltro.mes,
    this.titulo,
  });

  final FiltroMovimientos inicial;
  final RangoFiltro rango;
  final String? titulo;

  @override
  ConsumerState<MovimientosFiltradosScreen> createState() =>
      _MovimientosFiltradosScreenState();
}

class _MovimientosFiltradosScreenState
    extends ConsumerState<MovimientosFiltradosScreen> {
  late FiltroMovimientos _f = widget.inicial;
  late RangoFiltro _rango = widget.rango;
  final _busca = TextEditingController();

  @override
  void dispose() {
    _busca.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final movsAsync = ref.watch(movimientosListProvider);
    final todos = movsAsync.valueOrNull ?? const <Movimiento>[];
    final arbol = ref.watch(arbolCategoriasProvider);
    final cuentas = ref.watch(cuentasFinProvider).valueOrNull ?? const <Cuenta>[];
    final nombreCuenta = {for (final c in cuentas) c.id: c.nombre};
    final (desde, hasta) = _rango.rango(hoyLima());
    final filtro = _f.copyWith(desde: () => desde, hasta: () => hasta);
    final lista = filtrarMovimientos(todos, filtro, arbol);
    final r = resumenDe(lista);
    final etiquetas = etiquetasUsadas(todos);

    String nombreCat() {
      if (_f.categoriaId != null) return arbol.nombreCompleto(_f.categoriaId);
      return _f.categoriaTexto ?? 'Categoría';
    }

    Widget chip(String label, bool activo, VoidCallback onTap, {VoidCallback? onQuitar}) =>
        Padding(
          padding: const EdgeInsets.only(right: 6),
          child: InputChip(
            label: Text(label),
            selected: activo,
            onPressed: onTap,
            onDeleted: activo ? onQuitar : null,
          ),
        );

    return Scaffold(
      appBar: AppBar(title: Text(widget.titulo ?? 'Buscar movimientos')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(MatixSpacing.xl, MatixSpacing.m, MatixSpacing.xl, 32),
        children: [
          TextField(
            controller: _busca,
            onChanged: (t) => setState(() => _f = _f.copyWith(texto: t)),
            decoration: const InputDecoration(
              prefixIcon: Icon(Icons.search),
              hintText: 'Nota, categoría, #etiqueta o monto',
            ),
          ),
          const SizedBox(height: MatixSpacing.m),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final rg in RangoFiltro.values)
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: ChoiceChip(
                      label: Text(rg.label),
                      selected: _rango == rg,
                      onSelected: (_) => setState(() => _rango = rg),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 6),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                chip(
                  _f.tipo?.label ?? 'Tipo',
                  _f.tipo != null,
                  () async {
                    final t = await showModalBottomSheet<TipoMovimiento>(
                      context: context,
                      builder: (ctx) => SafeArea(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            for (final t in TipoMovimiento.values)
                              ListTile(title: Text(t.label), onTap: () => Navigator.pop(ctx, t)),
                          ],
                        ),
                      ),
                    );
                    if (t != null) setState(() => _f = _f.copyWith(tipo: () => t));
                  },
                  onQuitar: () => setState(() => _f = _f.copyWith(tipo: () => null)),
                ),
                chip(
                  nombreCat(),
                  _f.categoriaId != null || _f.categoriaTexto != null,
                  () async {
                    final id = await elegirCategoria(
                      context,
                      arbol: arbol,
                      tipo: _f.tipo == TipoMovimiento.ingreso
                          ? TipoMovimiento.ingreso
                          : TipoMovimiento.gasto,
                      actualId: _f.categoriaId,
                    );
                    if (id != null) setState(() => _f = _f.copyWith(categoriaId: () => id));
                  },
                  onQuitar: () => setState(() => _f = _f.copyWith(categoriaId: () => null)),
                ),
                chip(
                  nombreCuenta[_f.cuentaId] ?? 'Cuenta',
                  _f.cuentaId != null,
                  () async {
                    final id = await showModalBottomSheet<String>(
                      context: context,
                      builder: (ctx) => SafeArea(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            for (final c in cuentas)
                              ListTile(title: Text(c.nombre), onTap: () => Navigator.pop(ctx, c.id)),
                          ],
                        ),
                      ),
                    );
                    if (id != null) setState(() => _f = _f.copyWith(cuentaId: () => id));
                  },
                  onQuitar: () => setState(() => _f = _f.copyWith(cuentaId: () => null)),
                ),
                if (etiquetas.isNotEmpty)
                  chip(
                    _f.etiqueta == null ? 'Etiqueta' : '#${_f.etiqueta}',
                    _f.etiqueta != null,
                    () async {
                      final e = await showModalBottomSheet<String>(
                        context: context,
                        builder: (ctx) => SafeArea(
                          child: Wrap(
                            spacing: 6,
                            children: [
                              for (final e in etiquetas)
                                ActionChip(label: Text('#$e'), onPressed: () => Navigator.pop(ctx, e)),
                            ],
                          ),
                        ),
                      );
                      if (e != null) setState(() => _f = _f.copyWith(etiqueta: () => e));
                    },
                    onQuitar: () => setState(() => _f = _f.copyWith(etiqueta: () => null)),
                  ),
              ],
            ),
          ),
          const SizedBox(height: MatixSpacing.l),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: MatixColors.card,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    '${lista.length} ${lista.length == 1 ? 'movimiento' : 'movimientos'}',
                    style: TextStyle(color: MatixColors.muted, fontSize: 12.5),
                  ),
                ),
                if (r.gastos > 0)
                  Text('- ${montoSoles(r.gastos)}',
                      style: TextStyle(color: MatixColors.red, fontWeight: FontWeight.w700)),
                if (r.gastos > 0 && r.ingresos > 0) const SizedBox(width: 12),
                if (r.ingresos > 0)
                  Text('+ ${montoSoles(r.ingresos)}',
                      style: TextStyle(color: MatixColors.green, fontWeight: FontWeight.w700)),
              ],
            ),
          ),
          const SizedBox(height: MatixSpacing.m),
          if (!movsAsync.hasValue && movsAsync.isLoading)
            Padding(
              padding: const EdgeInsets.all(MatixSpacing.xl),
              child: Center(
                  child: CircularProgressIndicator(color: MatixColors.accent)),
            )
          else if (!movsAsync.hasValue && movsAsync.hasError)
            EstadoError(
              texto: 'No pude cargar tus movimientos. Revisa tu internet.',
              onReintentar: () => ref.invalidate(movimientosListProvider),
            )
          else if (lista.isEmpty)
            Padding(
              padding: const EdgeInsets.all(MatixSpacing.xl),
              child: Text('Nada con estos filtros.',
                  textAlign: TextAlign.center, style: TextStyle(color: MatixColors.muted)),
            ),
          for (final m in lista)
            MovimientoTile(
              movimiento: m,
              titulo: etiquetaCategoria(m, arbol),
              icono: arbol.porId(m.categoriaId)?.icono,
              cuenta: m.tipo.esTransferencia
                  ? '${nombreCuenta[m.cuentaId] ?? '?'} → ${nombreCuenta[m.cuentaDestinoId] ?? '?'}'
                  : nombreCuenta[m.cuentaId],
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => EditorMovimientoScreen(movimientoId: m.id)),
              ),
            ),
        ],
      ),
    );
  }
}
