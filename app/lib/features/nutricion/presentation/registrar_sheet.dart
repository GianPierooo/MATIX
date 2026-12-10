import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../theme/matix_colors.dart';
import '../domain/alimento.dart';
import '../domain/busqueda.dart';
import '../domain/guardada.dart';
import '../domain/registro.dart';
import '../domain/resumen_dia.dart';
import '../providers/nutricion_providers.dart';
import 'widgets_nutricion.dart';

/// Abre la hoja de Registrar para la comida [comida] del día [dia] (Lima).
/// Devuelve los registros creados (para ofrecer "Deshacer") o null.
Future<List<RegistroComida>?> abrirRegistrar(
  BuildContext context, {
  required Comida comida,
  required DateTime dia,
}) {
  return showModalBottomSheet<List<RegistroComida>>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: MatixColors.bg,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (_) => FractionallySizedBox(
      heightFactor: 0.92,
      child: _RegistrarSheet(comida: comida, dia: dia),
    ),
  );
}

enum _Lista { recientes, favoritos, guardadas, todo }

class _RegistrarSheet extends ConsumerStatefulWidget {
  const _RegistrarSheet({required this.comida, required this.dia});
  final Comida comida;
  final DateTime dia;

  @override
  ConsumerState<_RegistrarSheet> createState() => _RegistrarSheetState();
}

class _RegistrarSheetState extends ConsumerState<_RegistrarSheet> {
  final _busqueda = TextEditingController();
  late Comida _comida = widget.comida;
  _Lista _lista = _Lista.recientes;
  Alimento? _elegido;
  Porcion? _porcion;
  double _cantidad = 1;
  bool _guardando = false;

  @override
  void dispose() {
    _busqueda.dispose();
    super.dispose();
  }

  void _elegir(Alimento a, List<RegistroComida> historial) {
    final ultima = ultimaPorcion(historial, a.id);
    final porcion = a.porciones.firstWhere(
      (p) => p.nombre == ultima?.porcion,
      orElse: () => a.porcionPorDefecto,
    );
    setState(() {
      _elegido = a;
      _porcion = porcion;
      _cantidad = ultima?.cantidad ?? 1;
    });
  }

  Future<void> _guardar() async {
    final a = _elegido;
    final p = _porcion;
    if (a == null || p == null || _guardando) return;
    setState(() => _guardando = true);
    try {
      final fila = filaRegistroDesdeAlimento(
        alimento: a,
        porcion: p,
        cantidad: _cantidad,
        comida: _comida,
        comidoEn: instanteParaRegistro(
          _comida,
          widget.dia,
          DateTime.now().toUtc(),
        ),
      );
      final r = await ref.read(nutricionRepoProvider).insertarRegistro(fila);
      if (mounted) Navigator.of(context).pop([r]);
    } catch (e) {
      if (!mounted) return;
      setState(() => _guardando = false);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('No pude registrar: $e')));
    }
  }

  Future<void> _registroRapido() async {
    final r = await showDialog<RegistroComida>(
      context: context,
      builder: (_) => _RegistroRapidoDialog(comida: _comida, dia: widget.dia),
    );
    if (r != null && mounted) Navigator.of(context).pop([r]);
  }

  Future<void> _registrarGuardada(ComidaGuardada g) async {
    if (_guardando) return;
    setState(() => _guardando = true);
    try {
      final repo = ref.read(nutricionRepoProvider);
      final rs = await repo.insertarRegistros(
        filasRegistroDesdeGuardada(
          g,
          comida: _comida,
          comidoEn: instanteParaRegistro(
            _comida,
            widget.dia,
            DateTime.now().toUtc(),
          ),
        ),
      );
      // El contador de usos solo ordena la lista: si falla, no importa.
      try {
        await repo.sumarUsoGuardada(g);
        ref.invalidate(guardadasProvider);
      } catch (_) {}
      if (mounted) Navigator.of(context).pop(rs);
    } catch (e) {
      if (!mounted) return;
      setState(() => _guardando = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('No pude registrar la comida guardada: $e')),
      );
    }
  }

  Future<void> _favorito(Alimento a) async {
    try {
      await ref.read(nutricionRepoProvider).marcarFavorito(a.id, !a.favorito);
      ref.invalidate(catalogoNutricionProvider);
      if (_elegido?.id == a.id) {
        setState(() => _elegido = a.copyWith(favorito: !a.favorito));
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('No pude guardar el favorito: $e')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final catalogoAsync = ref.watch(catalogoNutricionProvider);
    final historial =
        ref.watch(historialNutricionProvider).valueOrNull ?? const [];

    return Column(
      children: [
        const SizedBox(height: 8),
        Container(
          width: 40,
          height: 4,
          decoration: BoxDecoration(
            color: MatixColors.tinte.withValues(alpha: 0.18),
            borderRadius: BorderRadius.circular(99),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 8, 4),
          child: Row(
            children: [
              if (_elegido != null)
                IconButton(
                  tooltip: 'Volver',
                  icon: const Icon(Icons.arrow_back),
                  onPressed: () => setState(() => _elegido = null),
                ),
              Expanded(
                child: Text(
                  _elegido == null ? 'Registrar' : _elegido!.nombre,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              _SelectorComida(
                valor: _comida,
                onCambio: (c) => setState(() => _comida = c),
              ),
            ],
          ),
        ),
        Expanded(
          child: catalogoAsync.when(
            loading: () => Center(
              child: CircularProgressIndicator(color: MatixColors.accent),
            ),
            error: (e, _) => _Error(
              mensaje: 'No pude cargar el catálogo: $e',
              onReintentar: () => ref.invalidate(catalogoNutricionProvider),
            ),
            data: (catalogo) => _elegido == null
                ? _listado(catalogo, historial)
                : _detalle(_elegido!),
          ),
        ),
      ],
    );
  }

  Widget _listado(List<Alimento> catalogo, List<RegistroComida> historial) {
    final q = _busqueda.text;
    List<Alimento> items;
    String vacio;
    if (q.trim().isNotEmpty) {
      items = buscarAlimentos(catalogo, q);
      vacio = 'No encontré "$q" en tu catálogo. Usa el registro rápido.';
    } else {
      switch (_lista) {
        case _Lista.recientes:
          final porId = {for (final a in catalogo) a.id: a};
          items = recientesOrdenados(
            historial,
            ahora: DateTime.now().toUtc(),
          ).map((id) => porId[id]).whereType<Alimento>().toList();
          vacio =
              'Aún no tienes recientes. Busca lo que comiste y desde '
              'mañana te lo pongo aquí arriba.';
        case _Lista.favoritos:
          items = catalogo.where((a) => a.favorito).toList();
          vacio = 'Marca con la estrella lo que comes seguido.';
        case _Lista.guardadas:
          items = const [];
          vacio = '';
        case _Lista.todo:
          items = catalogo;
          vacio = 'El catálogo está vacío.';
      }
    }

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
          child: TextField(
            controller: _busqueda,
            onChanged: (_) => setState(() {}),
            textInputAction: TextInputAction.search,
            decoration: InputDecoration(
              hintText: 'Busca: lomo, avena, ceviche...',
              prefixIcon: const Icon(Icons.search),
              suffixIcon: q.isEmpty
                  ? null
                  : IconButton(
                      icon: const Icon(Icons.close),
                      onPressed: () => setState(_busqueda.clear),
                    ),
              isDense: true,
            ),
          ),
        ),
        if (q.trim().isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: [
                for (final (l, t) in const [
                  (_Lista.recientes, 'Recientes'),
                  (_Lista.favoritos, 'Favoritos'),
                  (_Lista.guardadas, 'Guardadas'),
                  (_Lista.todo, 'Todo'),
                ])
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(t),
                      selected: _lista == l,
                      onSelected: (_) => setState(() => _lista = l),
                    ),
                  ),
              ],
            ),
          ),
        Expanded(
          child: q.trim().isEmpty && _lista == _Lista.guardadas
              ? _ListaGuardadas(onElegir: _registrarGuardada)
              : items.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(
                      vacio,
                      textAlign: TextAlign.center,
                      style: TextStyle(color: MatixColors.muted),
                    ),
                  ),
                )
              : ListView.builder(
                  itemCount: items.length,
                  itemBuilder: (_, i) {
                    final a = items[i];
                    final p = a.porcionPorDefecto;
                    return ListTile(
                      title: Text(a.nombre),
                      subtitle: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${p.nombre} · '
                            '${kcalTxt(a.macrosPara(p.gramos).kcal)} · '
                            '${gTxt(a.macrosPara(p.gramos).proteina)} proteína',
                            style: TextStyle(color: MatixColors.muted),
                          ),
                          PastillasEtiquetas(a.etiquetas),
                        ],
                      ),
                      trailing: IconButton(
                        tooltip: a.favorito
                            ? 'Quitar de favoritos'
                            : 'Marcar favorito',
                        icon: Icon(
                          a.favorito ? Icons.star : Icons.star_border,
                          color: a.favorito
                              ? MatixColors.amber
                              : MatixColors.muted,
                        ),
                        onPressed: () => _favorito(a),
                      ),
                      onTap: () => _elegir(a, historial),
                    );
                  },
                ),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: _registroRapido,
                icon: const Icon(Icons.bolt_outlined),
                label: const Text('Registro rápido (solo kcal)'),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _detalle(Alimento a) {
    final p = _porcion ?? a.porcionPorDefecto;
    final m = a.macrosPara(p.gramos * _cantidad);
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      children: [
        TarjetaNutri(
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              _Dato(valor: '${m.kcal.round()}', etiqueta: 'kcal'),
              _Dato(valor: gTxt(m.proteina), etiqueta: 'proteína'),
              _Dato(valor: gTxt(m.carbos), etiqueta: 'carbos'),
              _Dato(valor: gTxt(m.grasa), etiqueta: 'grasa'),
            ],
          ),
        ),
        const SizedBox(height: 16),
        Text('Porción', style: TextStyle(color: MatixColors.muted)),
        const SizedBox(height: 6),
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: [
            for (final x in [
              ...a.porciones,
              const Porcion(id: '', nombre: '100 g', gramos: 100),
            ])
              ChoiceChip(
                label: Text(
                  x.nombre == '100 g'
                      ? '100 g'
                      : '${x.nombre} (${x.gramos.round()} g)',
                ),
                selected: p.nombre == x.nombre,
                onSelected: (_) => setState(() => _porcion = x),
              ),
          ],
        ),
        const SizedBox(height: 16),
        Text('Cantidad', style: TextStyle(color: MatixColors.muted)),
        const SizedBox(height: 6),
        Row(
          children: [
            for (final c in const [0.5, 1.0, 1.5, 2.0])
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: ChoiceChip(
                  label: Text(cantidadLegible(c)),
                  selected: _cantidad == c,
                  onSelected: (_) => setState(() => _cantidad = c),
                ),
              ),
            const Spacer(),
            IconButton(
              tooltip: 'Menos',
              icon: const Icon(Icons.remove_circle_outline),
              onPressed: _cantidad > 0.5
                  ? () => setState(() => _cantidad -= 0.5)
                  : null,
            ),
            Text(
              cantidadLegible(_cantidad),
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
            ),
            IconButton(
              tooltip: 'Más',
              icon: const Icon(Icons.add_circle_outline),
              onPressed: _cantidad < 10
                  ? () => setState(() => _cantidad += 0.5)
                  : null,
            ),
          ],
        ),
        if (a.etiquetas.isNotEmpty || a.fuente != 'INS') ...[
          const SizedBox(height: 12),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final e in a.etiquetas.where((e) => e != 'plato'))
                Chip(
                  label: Text(etiquetaLegible(e)),
                  visualDensity: VisualDensity.compact,
                ),
              if (a.fuente == 'estimado')
                const Chip(
                  label: Text('Valor estimado'),
                  visualDensity: VisualDensity.compact,
                ),
            ],
          ),
        ],
        const SizedBox(height: 24),
        FilledButton(
          onPressed: _guardando ? null : _guardar,
          child: Text(
            _guardando
                ? 'Guardando...'
                : 'Registrar en ${_comida.etiqueta.toLowerCase()}',
          ),
        ),
      ],
    );
  }
}

class _SelectorComida extends StatelessWidget {
  const _SelectorComida({required this.valor, required this.onCambio});
  final Comida valor;
  final ValueChanged<Comida> onCambio;

  @override
  Widget build(BuildContext context) {
    return PopupMenuButton<Comida>(
      tooltip: 'Cambiar comida',
      initialValue: valor,
      onSelected: onCambio,
      itemBuilder: (_) => [
        for (final c in Comida.values)
          PopupMenuItem(value: c, child: Text(c.etiqueta)),
      ],
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(valor.etiqueta, style: TextStyle(color: MatixColors.accent)),
            Icon(Icons.arrow_drop_down, color: MatixColors.accent),
          ],
        ),
      ),
    );
  }
}

class _Dato extends StatelessWidget {
  const _Dato({required this.valor, required this.etiqueta});
  final String valor;
  final String etiqueta;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(
          valor,
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
        ),
        Text(
          etiqueta,
          style: TextStyle(fontSize: 11, color: MatixColors.muted),
        ),
      ],
    );
  }
}

class _Error extends StatelessWidget {
  const _Error({required this.mensaje, required this.onReintentar});
  final String mensaje;
  final VoidCallback onReintentar;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(mensaje, textAlign: TextAlign.center),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: onReintentar,
              child: const Text('Reintentar'),
            ),
          ],
        ),
      ),
    );
  }
}

class _RegistroRapidoDialog extends ConsumerStatefulWidget {
  const _RegistroRapidoDialog({required this.comida, required this.dia});
  final Comida comida;
  final DateTime dia;

  @override
  ConsumerState<_RegistroRapidoDialog> createState() =>
      _RegistroRapidoDialogState();
}

class _RegistroRapidoDialogState extends ConsumerState<_RegistroRapidoDialog> {
  final _nombre = TextEditingController();
  final _kcal = TextEditingController();
  final _proteina = TextEditingController();
  bool _guardando = false;

  @override
  void dispose() {
    _nombre.dispose();
    _kcal.dispose();
    _proteina.dispose();
    super.dispose();
  }

  Future<void> _guardar() async {
    final kcal = double.tryParse(_kcal.text.replaceAll(',', '.'));
    if (kcal == null || kcal <= 0 || kcal > 5000) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Pon las kcal (entre 1 y 5000).')),
      );
      return;
    }
    final prot = double.tryParse(_proteina.text.replaceAll(',', '.')) ?? 0;
    setState(() => _guardando = true);
    try {
      final r = await ref
          .read(nutricionRepoProvider)
          .insertarRegistro(
            filaRegistroRapido(
              nombre: _nombre.text,
              kcal: kcal,
              proteina: prot.clamp(0, 500).toDouble(),
              comida: widget.comida,
              comidoEn: instanteParaRegistro(
                widget.comida,
                widget.dia,
                DateTime.now().toUtc(),
              ),
            ),
          );
      if (mounted) Navigator.of(context).pop(r);
    } catch (e) {
      if (!mounted) return;
      setState(() => _guardando = false);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('No pude registrar: $e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Registro rápido'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: _nombre,
            decoration: const InputDecoration(labelText: 'Qué comiste'),
            textCapitalization: TextCapitalization.sentences,
          ),
          TextField(
            controller: _kcal,
            decoration: const InputDecoration(labelText: 'kcal'),
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
          ),
          TextField(
            controller: _proteina,
            decoration: const InputDecoration(
              labelText: 'Proteína en g (opcional)',
            ),
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: _guardando ? null : _guardar,
          child: const Text('Registrar'),
        ),
      ],
    );
  }
}

/// Pestaña Guardadas: un toque registra la comida completa.
class _ListaGuardadas extends ConsumerWidget {
  const _ListaGuardadas({required this.onElegir});
  final ValueChanged<ComidaGuardada> onElegir;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ref
        .watch(guardadasProvider)
        .when(
          loading: () => Center(
            child: CircularProgressIndicator(color: MatixColors.accent),
          ),
          error: (e, _) => _Error(
            mensaje: 'No pude cargar tus comidas guardadas: $e',
            onReintentar: () => ref.invalidate(guardadasProvider),
          ),
          data: (gs) => gs.isEmpty
              ? Center(
                  child: Padding(
                    padding: EdgeInsets.all(24),
                    child: Text(
                      'Aún no tienes comidas guardadas. Registra tu desayuno '
                      'de siempre y en su menú elige "Guardar como comida".',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: MatixColors.muted),
                    ),
                  ),
                )
              : ListView.builder(
                  itemCount: gs.length,
                  itemBuilder: (_, i) {
                    final g = gs[i];
                    return ListTile(
                      leading: Icon(
                        Icons.bookmark_outline,
                        color: MatixColors.accent,
                      ),
                      title: Text(g.nombre),
                      subtitle: Text(
                        '${g.items.map((e) => e.nombre).join(', ')}\n'
                        '${kcalTxt(g.total.kcal)} · '
                        '${gTxt(g.total.proteina)} proteína',
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: MatixColors.muted),
                      ),
                      isThreeLine: true,
                      onTap: () => onElegir(g),
                    );
                  },
                ),
        );
  }
}
