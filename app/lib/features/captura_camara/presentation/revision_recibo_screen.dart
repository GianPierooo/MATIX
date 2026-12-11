import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../theme/matix_colors.dart';
import '../../../theme/matix_button_styles.dart';
import '../../../theme/matix_spacing.dart';
import '../../finanzas/domain/catalogo_finanzas.dart';
import '../../finanzas/domain/movimiento.dart';
import '../../finanzas/providers/movimientos_providers.dart';
import '../application/extraccion_recibo_controller.dart';
import '../domain/recibo_propuesto.dart';

/// Hoja de revisión del recibo o la captura de Yape/Plin. Llega con lo que
/// leyó el lector local (monto, fecha, comercio o persona, tipo, cuenta,
/// categoría); el usuario lo corrige y, solo al confirmar, se guarda en
/// Finanzas. Si no hubo monto claro, el campo arranca vacío con un aviso:
/// se escribe a mano, no se inventan cifras.
class RevisionReciboScreen extends ConsumerStatefulWidget {
  const RevisionReciboScreen({super.key});

  @override
  ConsumerState<RevisionReciboScreen> createState() =>
      _RevisionReciboScreenState();
}

class _RevisionReciboScreenState extends ConsumerState<RevisionReciboScreen> {
  final _monto = TextEditingController();
  final _categoria = TextEditingController();
  final _nota = TextEditingController();
  DateTime _fecha = DateTime.now();
  TipoMovimiento _tipo = TipoMovimiento.gasto;
  String? _categoriaId;
  String? _cuentaId;
  String? _errorLocal;
  bool _sinMonto = false;
  ReciboPropuesto? _p;

  @override
  void initState() {
    super.initState();
    final p = ref.read(extraccionReciboControllerProvider).propuesta;
    _p = p;
    _sinMonto = p?.monto == null;
    _monto.text = p?.monto != null ? p!.monto!.toStringAsFixed(2) : '';
    _categoria.text = p?.categoria ?? '';
    _categoriaId = p?.categoriaId;
    _cuentaId = p?.cuentaId;
    _tipo = p?.tipo ?? TipoMovimiento.gasto;
    _nota.text = p?.comercio ?? '';
    _fecha = p?.fecha ?? DateTime.now();
  }

  @override
  void dispose() {
    _monto.dispose();
    _categoria.dispose();
    _nota.dispose();
    super.dispose();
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
    final v = double.tryParse(_monto.text.trim().replaceAll(',', '.'));
    if (v == null || v <= 0) return null;
    return v;
  }

  void _guardar() {
    final monto = _parseMonto();
    if (monto == null) {
      setState(() => _errorLocal = 'Pon un monto mayor que 0.');
      return;
    }
    setState(() => _errorLocal = null);
    ref.read(extraccionReciboControllerProvider.notifier).crear(
          monto: monto,
          tipo: _tipo,
          categoria: _categoria.text,
          categoriaId: _categoriaId,
          cuentaId: _cuentaId,
          fecha: _fecha,
          nota: _nota.text,
        );
  }

  void _cambiarTipo(TipoMovimiento t) {
    if (t == _tipo) return;
    setState(() {
      _tipo = t;
      // La categoría de gasto no sirve para un ingreso (y al revés).
      _categoriaId = null;
      _categoria.text = '';
    });
  }

  @override
  Widget build(BuildContext context) {
    // Al guardar bien, volvemos a la raíz y confirmamos con un snackbar.
    ref.listen<EstadoRecibo>(extraccionReciboControllerProvider, (prev, next) {
      if (prev?.fase == next.fase) return;
      if (next.fase == FaseRecibo.creado) {
        Navigator.of(context).popUntil((r) => r.isFirst);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(_tipo.esIngreso
                ? 'Ingreso guardado en Finanzas.'
                : 'Gasto guardado en Finanzas.'),
          ),
        );
      }
    });

    final estado = ref.watch(extraccionReciboControllerProvider);
    final guardando = estado.fase == FaseRecibo.creando;
    final error = _errorLocal ?? estado.error;
    final arbol = ref.watch(arbolCategoriasProvider);
    final cuentas = (ref.watch(cuentasFinProvider).valueOrNull ?? const <Cuenta>[])
        .where((c) => !c.archivada)
        .toList();
    final principales = arbol.principales(_tipo);
    final sugerencias = <String>{
      if (_categoriaId != null && arbol.porId(_categoriaId) != null)
        arbol.porId(_categoriaId)!.nombre,
      for (final c in principales) c.nombre,
      if (principales.isEmpty) ..._categoriasDefault,
    }.toList();
    final p = _p;

    return Scaffold(
      appBar: AppBar(title: const Text('Revisar movimiento')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(MatixSpacing.xl2),
          children: [
            if (p != null && !p.vacia) ...[
              _LoQueLei(p: p),
              const SizedBox(height: MatixSpacing.l),
            ],
            for (final a in p?.avisos ?? const <String>[]) ...[
              _AvisoBanner(mensaje: a),
              const SizedBox(height: MatixSpacing.m),
            ],
            if (_sinMonto && (p?.avisos.isEmpty ?? true)) ...[
              _AvisoBanner(
                mensaje: 'No detecté un monto claro. Escríbelo a mano.',
              ),
              const SizedBox(height: MatixSpacing.m),
            ],
            const SizedBox(height: MatixSpacing.s),
            SegmentedButton<TipoMovimiento>(
              segments: const [
                ButtonSegment(value: TipoMovimiento.gasto, label: Text('Gasto')),
                ButtonSegment(value: TipoMovimiento.ingreso, label: Text('Ingreso')),
              ],
              selected: {_tipo},
              onSelectionChanged: (s) => _cambiarTipo(s.first),
            ),
            const SizedBox(height: MatixSpacing.xl),
            TextField(
              controller: _monto,
              autofocus: _sinMonto,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
              ],
              decoration: const InputDecoration(
                labelText: 'Monto',
                prefixText: 'S/ ',
              ),
            ),
            const SizedBox(height: MatixSpacing.xl),
            TextField(
              controller: _categoria,
              textCapitalization: TextCapitalization.sentences,
              onChanged: (_) => _categoriaId = null,
              decoration: const InputDecoration(
                labelText: 'Categoría',
                hintText: 'Comida, Transporte…',
              ),
            ),
            const SizedBox(height: MatixSpacing.m),
            Wrap(
              spacing: MatixSpacing.m,
              runSpacing: MatixSpacing.s,
              children: [
                for (final c in sugerencias)
                  ChoiceChip(
                    label: Text(c),
                    selected: normalizarTexto(_categoria.text) == normalizarTexto(c),
                    onSelected: (_) => setState(() {
                      _categoria.text = c;
                      _categoriaId = arbol.buscar(c, _tipo)?.id;
                    }),
                  ),
              ],
            ),
            if (cuentas.isNotEmpty) ...[
              const SizedBox(height: MatixSpacing.xl),
              Text('Cuenta',
                  style: TextStyle(fontSize: 12, color: MatixColors.muted)),
              const SizedBox(height: MatixSpacing.s),
              Wrap(
                spacing: MatixSpacing.m,
                runSpacing: MatixSpacing.s,
                children: [
                  for (final c in cuentas)
                    ChoiceChip(
                      label: Text(c.nombre),
                      selected: _cuentaId == c.id,
                      onSelected: (sel) =>
                          setState(() => _cuentaId = sel ? c.id : null),
                    ),
                ],
              ),
              if (_cuentaId == null)
                Padding(
                  padding: const EdgeInsets.only(top: MatixSpacing.s),
                  child: Text('Si no eliges, va a la última cuenta que usaste.',
                      style: TextStyle(fontSize: 12, color: MatixColors.muted)),
                ),
            ],
            const SizedBox(height: MatixSpacing.xl),
            _FilaFecha(fecha: _fecha, onTap: _elegirFecha),
            const SizedBox(height: MatixSpacing.xl),
            TextField(
              controller: _nota,
              decoration: InputDecoration(
                labelText: p?.origen == OrigenRecibo.yape ||
                        p?.origen == OrigenRecibo.plin
                    ? 'Persona / nota (opcional)'
                    : 'Comercio / nota (opcional)',
              ),
              minLines: 1,
              maxLines: 3,
            ),
            if (error != null) ...[
              const SizedBox(height: MatixSpacing.xl),
              Text(error, style: TextStyle(color: MatixColors.red)),
            ],
            const SizedBox(height: MatixSpacing.xl2),
            FilledButton.icon(
              onPressed: guardando ? null : _guardar,
              icon: guardando
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                          color: Colors.white, strokeWidth: 2.2),
                    )
                  : const Icon(Icons.savings_outlined, size: 18),
              label: Text(guardando
                  ? 'Guardando…'
                  : _tipo.esIngreso
                      ? 'Guardar ingreso'
                      : 'Guardar gasto'),
              style: MatixButtonStyles.primarioMedio,
            ),
          ],
        ),
      ),
    );
  }
}

/// Categorías por si el catálogo de Finanzas aún no carga.
const List<String> _categoriasDefault = [
  'Comida',
  'Transporte',
  'Hogar',
  'Salud',
  'Ocio',
  'Estudios',
  'Otros',
];

/// Resumen de lo que se leyó: de dónde viene y, en un recibo, si la base
/// más el IGV da el total.
class _LoQueLei extends StatelessWidget {
  const _LoQueLei({required this.p});
  final ReciboPropuesto p;

  @override
  Widget build(BuildContext context) {
    String s(double v) => 'S/ ${v.toStringAsFixed(2)}';
    final titulo = switch (p.origen) {
      OrigenRecibo.yape => p.tipo.esIngreso ? 'Yape recibido' : 'Yape enviado',
      OrigenRecibo.plin => p.tipo.esIngreso ? 'Plin recibido' : 'Plin enviado',
      _ => 'Recibo',
    };
    final lineas = <String>[
      if (p.comercio != null) p.comercio!,
      if (p.ruc != null) 'RUC ${p.ruc}',
      if (p.subtotal != null && p.igv != null)
        'Base ${s(p.subtotal!)} + IGV ${s(p.igv!)}'
            '${p.cuadra == true ? ' = total, cuadra' : ''}',
      if (p.hora != null) 'Hora ${p.hora}',
    ];
    return Container(
      padding: const EdgeInsets.all(MatixSpacing.l),
      decoration: BoxDecoration(
        color: MatixColors.card,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: MatixColors.hairline),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            p.origen == OrigenRecibo.recibo
                ? Icons.receipt_long_outlined
                : Icons.phone_iphone,
            size: 20,
            color: MatixColors.muted,
          ),
          const SizedBox(width: MatixSpacing.l),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Leí: $titulo',
                    style: const TextStyle(fontWeight: FontWeight.w600)),
                for (final l in lineas)
                  Text(l,
                      style: TextStyle(fontSize: 12, color: MatixColors.muted)),
              ],
            ),
          ),
        ],
      ),
    );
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

class _AvisoBanner extends StatelessWidget {
  const _AvisoBanner({required this.mensaje});
  final String mensaje;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(MatixSpacing.l),
      decoration: BoxDecoration(
        color: MatixColors.amber.withValues(alpha: 0.12),
        border: Border.all(color: MatixColors.amber.withValues(alpha: 0.45)),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.info_outline, color: MatixColors.amber, size: 18),
          const SizedBox(width: MatixSpacing.m),
          Expanded(
            child: Text(mensaje,
                style: TextStyle(
                    fontSize: 13, color: MatixColors.text, height: 1.4)),
          ),
        ],
      ),
    );
  }
}
