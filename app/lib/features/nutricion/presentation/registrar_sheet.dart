import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../theme/matix_colors.dart';
import '../domain/motivo_error.dart';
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

/// Un alimento ya elegido para esta comida, con su porción y cantidad.
class _EnBandeja {
  const _EnBandeja(this.alimento, this.porcion, this.cantidad);
  final Alimento alimento;
  final Porcion porcion;
  final double cantidad;

  Macros get macros => alimento.macrosPara(porcion.gramos * cantidad);
}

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

  /// Lo que va en esta comida (boceto "Registrar comida"): se suma con +
  /// o desde el detalle, y se guarda todo junto.
  final List<_EnBandeja> _bandeja = [];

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

  /// Suma el alimento del detalle a la bandeja y vuelve a la lista.
  void _agregarElegido() {
    final a = _elegido;
    final p = _porcion ?? a?.porcionPorDefecto;
    if (a == null || p == null) return;
    setState(() {
      _bandeja.add(_EnBandeja(a, p, _cantidad));
      _elegido = null;
    });
  }

  /// "+" de la lista: suma con la última porción que usaste (o la normal).
  void _agregarRapido(Alimento a, List<RegistroComida> historial) {
    final ultima = ultimaPorcion(historial, a.id);
    final porcion = a.porciones.firstWhere(
      (p) => p.nombre == ultima?.porcion,
      orElse: () => a.porcionPorDefecto,
    );
    setState(() => _bandeja.add(_EnBandeja(a, porcion, ultima?.cantidad ?? 1)));
  }

  Future<void> _guardar() async {
    if (_bandeja.isEmpty || _guardando) return;
    setState(() => _guardando = true);
    try {
      final comidoEn = instanteParaRegistro(
        _comida,
        widget.dia,
        DateTime.now().toUtc(),
      );
      final rs = await ref.read(nutricionRepoProvider).insertarRegistros([
        for (final b in _bandeja)
          filaRegistroDesdeAlimento(
            alimento: b.alimento,
            porcion: b.porcion,
            cantidad: b.cantidad,
            comida: _comida,
            comidoEn: comidoEn,
          ),
      ]);
      if (mounted) Navigator.of(context).pop(rs);
    } catch (e) {
      if (!mounted) return;
      setState(() => _guardando = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('No pude registrar. ${motivoError(e)}')),
      );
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
        SnackBar(
          content: Text(
            'No pude registrar la comida guardada. ${motivoError(e)}',
          ),
        ),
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
        SnackBar(
          content: Text('No pude guardar el favorito. ${motivoError(e)}'),
        ),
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
                  _elegido == null ? 'Registrar comida' : _elegido!.nombre,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ),
        if (_elegido == null)
          SizedBox(
            height: 44,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              children: [
                for (final c in Comida.values)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(c == Comida.snack ? 'Snack' : c.etiqueta),
                      selected: _comida == c,
                      selectedColor: MatixColors.teal,
                      labelStyle: TextStyle(
                        color: _comida == c
                            ? MatixColors.tintaSobre(MatixColors.teal)
                            : MatixColors.text,
                      ),
                      showCheckmark: false,
                      onSelected: (_) => setState(() => _comida = c),
                    ),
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
              mensaje: 'No pude cargar el catálogo. ${motivoError(e)}',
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
          // Recientes primero y luego tus favoritos, sin repetir.
          final ids = <String>{
            ...recientesOrdenados(historial, ahora: DateTime.now().toUtc()),
            for (final a in catalogo)
              if (a.favorito) a.id,
          };
          items = ids.map((id) => porId[id]).whereType<Alimento>().toList();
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
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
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
                          IconButton.filledTonal(
                            tooltip: 'Agregar a ${_nombreComida()}',
                            icon: const Icon(Icons.add),
                            onPressed: () => _agregarRapido(a, historial),
                          ),
                        ],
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
            child: _bandeja.isEmpty
                ? SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: _registroRapido,
                      icon: const Icon(Icons.bolt_outlined),
                      label: const Text('Registro rápido (solo kcal)'),
                    ),
                  )
                : _resumenBandeja(),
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
          onPressed: _agregarElegido,
          child: Text('Agregar a ${_nombreComida()}'),
        ),
      ],
    );
  }

  String _nombreComida() =>
      _comida == Comida.snack ? 'snack' : _comida.etiqueta.toLowerCase();

  /// "EN ESTE ALMUERZO": lo elegido, el total y Guardar.
  Widget _resumenBandeja() {
    final kcal = _bandeja.fold<double>(0, (s, b) => s + b.macros.kcal);
    final prot = _bandeja.fold<double>(0, (s, b) => s + b.macros.proteina);
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
      decoration: BoxDecoration(
        color: MatixColors.card,
        border: Border.all(color: MatixColors.hairline),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'EN ESTE ${_nombreComida().toUpperCase()}',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.8,
              color: MatixColors.muted,
            ),
          ),
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 140),
            child: ListView(
              shrinkWrap: true,
              children: [
                for (var i = 0; i < _bandeja.length; i++)
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          '${_bandeja[i].alimento.nombre} · '
                          '${cantidadLegible(_bandeja[i].cantidad)} '
                          '${_bandeja[i].porcion.nombre}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      Text('${_bandeja[i].macros.kcal.round()}'),
                      IconButton(
                        tooltip: 'Quitar',
                        visualDensity: VisualDensity.compact,
                        icon: Icon(
                          Icons.close,
                          size: 18,
                          color: MatixColors.muted,
                        ),
                        onPressed: () => setState(() => _bandeja.removeAt(i)),
                      ),
                    ],
                  ),
              ],
            ),
          ),
          const Divider(height: 12),
          Text(
            'Total ${kcalTxt(kcal)} · ${gTxt(prot)} proteína',
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 10),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: MatixColors.teal),
            onPressed: _guardando ? null : _guardar,
            child: Text(
              _guardando ? 'Guardando...' : 'Guardar ${_nombreComida()}',
            ),
          ),
        ],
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
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('No pude registrar. ${motivoError(e)}')),
      );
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
            mensaje: 'No pude cargar tus comidas guardadas. ${motivoError(e)}',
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
