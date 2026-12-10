import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../api/matix_client.dart';
import '../../../theme/matix_colors.dart';
import '../../../theme/matix_button_styles.dart';
import '../../../theme/matix_spacing.dart';
import '../domain/captura_rapida.dart';
import '../domain/catalogo_finanzas.dart';
import '../domain/movimiento.dart';
import '../providers/movimientos_providers.dart';
import 'iconos_finanzas.dart';
import 'selector_categoria.dart';

/// Categorías sugeridas cuando NO hay catálogo (modo cerebro): el campo cae
/// al texto libre de Finanzas-1.
const List<String> _categoriasDefault = [
  'Comida',
  'Transporte',
  'Hogar',
  'Salud',
  'Ocio',
  'Estudios',
  'Sueldo',
  'Otros',
];

/// Crea o edita un movimiento. Sin `movimientoId` es alta; con él, edición
/// (y aparece el botón de borrar).
class EditorMovimientoScreen extends ConsumerStatefulWidget {
  const EditorMovimientoScreen({super.key, this.movimientoId, this.inicial});
  final String? movimientoId;

  /// Movimiento nuevo prellenado (lo que entendió la captura rápida).
  final BorradorMovimiento? inicial;

  @override
  ConsumerState<EditorMovimientoScreen> createState() =>
      _EditorMovimientoScreenState();
}

class _EditorMovimientoScreenState
    extends ConsumerState<EditorMovimientoScreen> {
  final _monto = TextEditingController();
  final _categoria = TextEditingController();
  final _nota = TextEditingController();
  final _etiquetas = TextEditingController();

  TipoMovimiento _tipo = TipoMovimiento.gasto;

  /// Categoría elegida del catálogo (0062). `null` = sin elegir.
  String? _categoriaId;
  String? _cuentaId;
  String? _cuentaDestinoId;
  DateTime _fecha = DateTime.now();
  bool _cargando = false;
  bool _guardando = false;
  String? _error;

  bool get _esEdicion => widget.movimientoId != null;

  @override
  void initState() {
    super.initState();
    if (_esEdicion) {
      _cargar();
    } else {
      _cuentaId = _ultimaCuentaUsada();
      final b = widget.inicial;
      if (b != null) {
        _tipo = b.tipo;
        if (b.monto != null) _monto.text = b.monto!.toStringAsFixed(2);
        _fecha = b.fecha;
        _categoriaId = b.categoriaId;
        _cuentaId = b.cuentaId ?? _cuentaId;
        _cuentaDestinoId = b.cuentaDestinoId;
        _nota.text = b.nota;
        _etiquetas.text = b.etiquetas.join(', ');
      }
    }
  }

  /// Como Wallet: un movimiento nuevo arranca en la última cuenta usada.
  String? _ultimaCuentaUsada() {
    final lista = ref.read(movimientosListProvider).valueOrNull ?? const [];
    for (final m in lista) {
      if (m.cuentaId != null) return m.cuentaId;
    }
    return null;
  }

  @override
  void dispose() {
    _monto.dispose();
    _categoria.dispose();
    _nota.dispose();
    _etiquetas.dispose();
    super.dispose();
  }

  Future<void> _cargar() async {
    setState(() => _cargando = true);
    try {
      final m = await ref
          .read(movimientosRepoProvider)
          .obtener(widget.movimientoId!);
      // El catálogo hace falta para preseleccionar la categoría; si falla,
      // el editor sigue con el texto libre.
      try {
        await ref.read(categoriasFinProvider.future);
      } catch (_) {}
      setState(() {
        _tipo = m.tipo;
        _monto.text = m.monto.toStringAsFixed(2);
        _categoria.text = m.categoria;
        _nota.text = m.nota;
        _fecha = m.fecha;
        _cuentaId = m.cuentaId;
        _cuentaDestinoId = m.cuentaDestinoId;
        _etiquetas.text = m.etiquetas.join(', ');
        // Movimiento viejo sin categoria_id: si su texto coincide con una
        // categoría del catálogo, la preselecciona.
        _categoriaId = m.categoriaId ??
            ref.read(arbolCategoriasProvider).buscar(m.categoria, m.tipo)?.id;
      });
    } catch (e) {
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _cargando = false);
    }
  }

  Future<void> _elegirFecha() async {
    final elegida = await showDatePicker(
      context: context,
      initialDate: _fecha,
      firstDate: DateTime(2015),
      lastDate: DateTime(2100),
    );
    if (elegida != null) setState(() => _fecha = elegida);
  }

  double? _parseMonto() {
    final txt = _monto.text.trim().replaceAll(',', '.');
    final v = double.tryParse(txt);
    if (v == null || v <= 0) return null;
    return v;
  }

  Future<void> _guardar() async {
    final monto = _parseMonto();
    if (monto == null) {
      setState(() => _error = 'Pon un monto mayor que 0.');
      return;
    }
    final arbol = ref.read(arbolCategoriasProvider);
    final conCatalogo = arbol.principales(TipoMovimiento.gasto).isNotEmpty;
    if (_tipo.esTransferencia &&
        (_cuentaId == null ||
            _cuentaDestinoId == null ||
            _cuentaId == _cuentaDestinoId)) {
      setState(() => _error = 'Elige de qué cuenta sale y a cuál entra '
          '(tienen que ser distintas).');
      return;
    }
    final categoriaId = _tipo.esTransferencia ? null : _categoriaId;
    final categoria = _tipo.esTransferencia
        ? 'Transferencia'
        : conCatalogo
            ? textoCategoriaPrincipal(categoriaId, arbol)
            : (_categoria.text.trim().isEmpty
                ? 'General'
                : _categoria.text.trim());
    final etiquetas = normalizarEtiquetas(_etiquetas.text);
    final cuentaDestinoId = _tipo.esTransferencia ? _cuentaDestinoId : null;
    setState(() {
      _guardando = true;
      _error = null;
    });
    try {
      final repo = ref.read(movimientosRepoProvider);
      if (_esEdicion) {
        await repo.actualizar(
          id: widget.movimientoId!,
          tipo: _tipo,
          monto: monto,
          categoria: categoria,
          fecha: _fecha,
          nota: _nota.text.trim(),
          categoriaId: categoriaId,
          cuentaId: _cuentaId,
          cuentaDestinoId: cuentaDestinoId,
          etiquetas: etiquetas,
        );
      } else {
        await repo.crear(
          tipo: _tipo,
          monto: monto,
          categoria: categoria,
          fecha: _fecha,
          nota: _nota.text.trim(),
          categoriaId: categoriaId,
          cuentaId: _cuentaId,
          cuentaDestinoId: cuentaDestinoId,
          etiquetas: etiquetas,
        );
      }
      ref.invalidate(movimientosListProvider);
      if (mounted) Navigator.of(context).pop(true);
    } on MatixApiException catch (e) {
      setState(() => _error = e.message);
    } catch (e) {
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _guardando = false);
    }
  }

  Future<void> _borrar() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: MatixColors.card,
        title: const Text('Borrar movimiento'),
        content: const Text('¿Seguro que quieres borrar este movimiento?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text('Borrar',
                style: TextStyle(color: MatixColors.red)),
          ),
        ],
      ),
    );
    if (ok != true) return;
    setState(() => _guardando = true);
    try {
      await ref.read(movimientosRepoProvider).borrar(widget.movimientoId!);
      ref.invalidate(movimientosListProvider);
      if (mounted) Navigator.of(context).pop();
    } on MatixApiException catch (e) {
      setState(() {
        _guardando = false;
        _error = e.message;
      });
    } catch (e) {
      setState(() {
        _guardando = false;
        _error = e.toString();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final arbol = ref.watch(arbolCategoriasProvider);
    final cuentas = (ref.watch(cuentasFinProvider).valueOrNull ?? const [])
        .where((c) => !c.archivada || c.id == _cuentaId ||
            c.id == _cuentaDestinoId)
        .toList();
    final conCatalogo = arbol.principales(TipoMovimiento.gasto).isNotEmpty;
    final sugerencias = <String>{
      ..._categoriasUsadas(),
      ..._categoriasDefault,
    }.toList();
    final etiquetasSugeridas = etiquetasUsadas(
            ref.watch(movimientosListProvider).valueOrNull ?? const [])
        .take(8)
        .toList();

    return Scaffold(
      appBar: AppBar(
        title: Text(_esEdicion ? 'Editar movimiento' : 'Nuevo movimiento'),
        actions: [
          if (_esEdicion)
            IconButton(
              tooltip: 'Borrar',
              icon: const Icon(Icons.delete_outline),
              onPressed: _guardando ? null : _borrar,
            ),
        ],
      ),
      body: _cargando
          ? Center(
              child: CircularProgressIndicator(color: MatixColors.accent),
            )
          : SafeArea(
              child: ListView(
                padding: const EdgeInsets.all(MatixSpacing.xl2),
                children: [
                  SegmentedButton<TipoMovimiento>(
                    segments: const [
                      ButtonSegment(
                        value: TipoMovimiento.gasto,
                        label: Text('Gasto'),
                        icon: Icon(Icons.south_west, size: 16),
                      ),
                      ButtonSegment(
                        value: TipoMovimiento.ingreso,
                        label: Text('Ingreso'),
                        icon: Icon(Icons.north_east, size: 16),
                      ),
                      ButtonSegment(
                        value: TipoMovimiento.transferencia,
                        label: Text('Transferir'),
                        icon: Icon(Icons.swap_horiz, size: 16),
                      ),
                    ],
                    selected: {_tipo},
                    onSelectionChanged: (s) => setState(() {
                      final nuevo = s.first;
                      // La categoría es de un tipo: al cambiar de tipo se
                      // vuelve a elegir.
                      if (nuevo != _tipo) _categoriaId = null;
                      _tipo = nuevo;
                    }),
                    showSelectedIcon: false,
                  ),
                  const SizedBox(height: MatixSpacing.xl2),
                  TextField(
                    controller: _monto,
                    autofocus: !_esEdicion,
                    keyboardType: const TextInputType.numberWithOptions(
                        decimal: true),
                    inputFormatters: [
                      FilteringTextInputFormatter.allow(
                          RegExp(r'[0-9.,]')),
                    ],
                    decoration: const InputDecoration(
                      labelText: 'Monto',
                      prefixText: 'S/ ',
                    ),
                  ),
                  const SizedBox(height: MatixSpacing.xl),
                  if (_tipo.esTransferencia) ...[
                    _SelectorCuenta(
                      titulo: 'Sale de',
                      cuentas: cuentas,
                      elegida: _cuentaId,
                      permitirNinguna: false,
                      onElegir: (id) => setState(() => _cuentaId = id),
                    ),
                    const SizedBox(height: MatixSpacing.xl),
                    _SelectorCuenta(
                      titulo: 'Entra a',
                      cuentas: cuentas,
                      elegida: _cuentaDestinoId,
                      permitirNinguna: false,
                      onElegir: (id) => setState(() => _cuentaDestinoId = id),
                    ),
                  ] else ...[
                    if (conCatalogo)
                      _FilaCategoria(
                        texto: arbol.nombreCompleto(_categoriaId),
                        icono: arbol.porId(_categoriaId)?.icono,
                        onTap: () async {
                          final id = await elegirCategoria(
                            context,
                            arbol: arbol,
                            tipo: _tipo,
                            actualId: _categoriaId,
                          );
                          if (id != null) setState(() => _categoriaId = id);
                        },
                      )
                    else ...[
                      TextField(
                        controller: _categoria,
                        textCapitalization: TextCapitalization.sentences,
                        decoration: const InputDecoration(
                          labelText: 'Categoría',
                          hintText: 'Comida, Transporte, Sueldo…',
                        ),
                      ),
                      const SizedBox(height: MatixSpacing.m),
                      Wrap(
                        spacing: MatixSpacing.m,
                        runSpacing: MatixSpacing.s,
                        children: [
                          for (final c in sugerencias)
                            ActionChip(
                              label: Text(c),
                              backgroundColor: MatixColors.card,
                              side: BorderSide(color: MatixColors.hairline),
                              labelStyle: TextStyle(
                                fontSize: 12,
                                color: MatixColors.text,
                              ),
                              onPressed: () => setState(() {
                                _categoria.text = c;
                              }),
                            ),
                        ],
                      ),
                    ],
                    if (cuentas.isNotEmpty) ...[
                      const SizedBox(height: MatixSpacing.xl),
                      _SelectorCuenta(
                        titulo: _tipo.esIngreso ? 'Entra a' : 'Pagaste con',
                        cuentas: cuentas,
                        elegida: _cuentaId,
                        permitirNinguna: true,
                        onElegir: (id) => setState(() => _cuentaId = id),
                      ),
                    ],
                  ],
                  const SizedBox(height: MatixSpacing.xl),
                  _FilaFecha(fecha: _fecha, onTap: _elegirFecha),
                  const SizedBox(height: MatixSpacing.xl),
                  TextField(
                    controller: _etiquetas,
                    decoration: const InputDecoration(
                      labelText: 'Etiquetas (opcional)',
                      hintText: 'viaje, uni…',
                    ),
                  ),
                  if (etiquetasSugeridas.isNotEmpty) ...[
                    const SizedBox(height: MatixSpacing.m),
                    Wrap(
                      spacing: MatixSpacing.m,
                      runSpacing: MatixSpacing.s,
                      children: [
                        for (final e in etiquetasSugeridas)
                          ActionChip(
                            label: Text('#$e'),
                            onPressed: () => setState(() {
                              final actuales =
                                  normalizarEtiquetas(_etiquetas.text);
                              if (!actuales.contains(e)) {
                                _etiquetas.text = [...actuales, e].join(', ');
                              }
                            }),
                          ),
                      ],
                    ),
                  ],
                  const SizedBox(height: MatixSpacing.xl),
                  TextField(
                    controller: _nota,
                    decoration: const InputDecoration(
                      labelText: 'Nota (opcional)',
                      alignLabelWithHint: true,
                    ),
                    minLines: 2,
                    maxLines: 5,
                  ),
                  if (_error != null) ...[
                    const SizedBox(height: MatixSpacing.xl),
                    Text(_error!,
                        style: TextStyle(color: MatixColors.red)),
                  ],
                  const SizedBox(height: MatixSpacing.xl2),
                  FilledButton(
                    onPressed: _guardando ? null : _guardar,
                    style: MatixButtonStyles.primarioMedio,
                    child: _guardando
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                                color: Colors.white, strokeWidth: 2.2),
                          )
                        : Text(_esEdicion ? 'Guardar' : 'Registrar'),
                  ),
                ],
              ),
            ),
    );
  }

  List<String> _categoriasUsadas() {
    final lista = ref.read(movimientosListProvider).valueOrNull;
    if (lista == null) return const [];
    return categoriasUsadas(lista);
  }
}

class _FilaFecha extends StatelessWidget {
  const _FilaFecha({required this.fecha, required this.onTap});
  final DateTime fecha;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.all(MatixSpacing.lg),
        decoration: BoxDecoration(
          color: MatixColors.card,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: MatixColors.hairline),
        ),
        child: Row(
          children: [
            Icon(Icons.calendar_today_outlined,
                size: 18, color: MatixColors.muted),
            const SizedBox(width: MatixSpacing.l),
            Text(
              DateFormat("d 'de' MMMM yyyy", 'es').format(fecha),
              style: TextStyle(fontSize: 14, color: MatixColors.text),
            ),
            const Spacer(),
            Text('Cambiar',
                style: TextStyle(fontSize: 12, color: MatixColors.accent)),
          ],
        ),
      ),
    );
  }
}

/// Fila que muestra la categoría elegida y abre la hoja para cambiarla.
class _FilaCategoria extends StatelessWidget {
  const _FilaCategoria({required this.texto, this.icono, required this.onTap});
  final String texto;
  final String? icono;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final vacio = texto.isEmpty;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.all(MatixSpacing.lg),
        decoration: BoxDecoration(
          color: MatixColors.card,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: MatixColors.hairline),
        ),
        child: Row(
          children: [
            Icon(vacio ? Icons.category_outlined : iconoCategoria(icono),
                size: 18, color: vacio ? MatixColors.muted : MatixColors.accent),
            const SizedBox(width: MatixSpacing.l),
            Expanded(
              child: Text(
                vacio ? 'Elige una categoría' : texto,
                style: TextStyle(
                  fontSize: 14,
                  color: vacio ? MatixColors.muted : MatixColors.text,
                ),
              ),
            ),
            Text('Cambiar',
                style: TextStyle(fontSize: 12, color: MatixColors.accent)),
          ],
        ),
      ),
    );
  }
}

/// Chips para elegir una cuenta (o ninguna, si se permite).
class _SelectorCuenta extends StatelessWidget {
  const _SelectorCuenta({
    required this.titulo,
    required this.cuentas,
    required this.elegida,
    required this.permitirNinguna,
    required this.onElegir,
  });
  final String titulo;
  final List<Cuenta> cuentas;
  final String? elegida;
  final bool permitirNinguna;
  final ValueChanged<String?> onElegir;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(titulo,
            style: TextStyle(fontSize: 12, color: MatixColors.muted)),
        const SizedBox(height: MatixSpacing.s),
        Wrap(
          spacing: MatixSpacing.m,
          runSpacing: MatixSpacing.s,
          children: [
            for (final c in cuentas)
              ChoiceChip(
                avatar: Icon(iconoCuenta(c.tipo), size: 16),
                label: Text(c.nombre),
                selected: elegida == c.id,
                onSelected: (_) => onElegir(c.id),
              ),
            if (permitirNinguna)
              ChoiceChip(
                label: const Text('Sin cuenta'),
                selected: elegida == null,
                onSelected: (_) => onElegir(null),
              ),
          ],
        ),
      ],
    );
  }
}
