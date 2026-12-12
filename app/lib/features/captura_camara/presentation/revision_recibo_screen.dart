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
import 'captura_camara_screen.dart';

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

  /// Solo en transferencias: la cuenta a la que entra la plata.
  String? _cuentaDestinoId;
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
    ref
        .read(extraccionReciboControllerProvider.notifier)
        .crear(
          monto: monto,
          tipo: _tipo,
          categoria: _categoria.text,
          categoriaId: _categoriaId,
          cuentaId: _cuentaId,
          cuentaDestinoId: _esTransferencia ? _cuentaDestinoId : null,
          fecha: _fecha,
          nota: _nota.text,
        );
  }

  bool get _esTransferencia => _tipo == TipoMovimiento.transferencia;

  void _cambiarTipo(TipoMovimiento t) {
    if (t == _tipo) return;
    setState(() {
      _tipo = t;
      // La categoría de gasto no sirve para un ingreso (y al revés).
      _categoriaId = null;
      _categoria.text = '';
      if (t != TipoMovimiento.transferencia) _cuentaDestinoId = null;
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
            content: Text(
              _esTransferencia
                  ? 'Transferencia guardada en Finanzas.'
                  : _tipo.esIngreso
                  ? 'Ingreso guardado en Finanzas.'
                  : 'Gasto guardado en Finanzas.',
            ),
          ),
        );
      }
    });

    final estado = ref.watch(extraccionReciboControllerProvider);
    final guardando = estado.fase == FaseRecibo.creando;
    final error = _errorLocal ?? estado.error;
    final arbol = ref.watch(arbolCategoriasProvider);
    final cuentas =
        (ref.watch(cuentasFinProvider).valueOrNull ?? const <Cuenta>[])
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

    final esCaptura =
        p?.origen == OrigenRecibo.yape || p?.origen == OrigenRecibo.plin;
    final queEs = switch (p?.origen) {
      OrigenRecibo.yape => 'Es una captura de Yape.',
      OrigenRecibo.plin => 'Es una captura de Plin.',
      OrigenRecibo.recibo => 'Es un recibo.',
      _ => 'No reconocí bien qué es.',
    };
    // Estado de cada dato: lo leí del papel, te lo sugiero, o es opcional.
    final leiFecha = p?.fecha != null;
    final leiCuenta = p?.cuentaId != null && p!.cuentaId == _cuentaId;
    final sugerida = _categoriaId != null || _categoria.text.trim().isNotEmpty;

    return Scaffold(
      appBar: AppBar(title: const Text('Leer recibo o Yape')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(MatixSpacing.xl2),
          children: [
            Text(
              'Revisa antes de guardar',
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w700,
                color: MatixColors.text,
              ),
            ),
            Text(
              'Leído con la cámara, en tu teléfono',
              style: TextStyle(fontSize: 13, color: MatixColors.muted),
            ),
            const SizedBox(height: MatixSpacing.l),
            Text(
              '$queEs Revisa los datos; lo que no leí bien, lo tocas y lo '
              'cambias.',
              style: TextStyle(fontSize: 14, color: MatixColors.text),
            ),
            const SizedBox(height: MatixSpacing.l),
            SegmentedButton<TipoMovimiento>(
              segments: const [
                ButtonSegment(
                  value: TipoMovimiento.gasto,
                  label: Text('Gasto'),
                ),
                ButtonSegment(
                  value: TipoMovimiento.ingreso,
                  label: Text('Ingreso'),
                ),
                ButtonSegment(
                  value: TipoMovimiento.transferencia,
                  label: Text('Transferencia'),
                ),
              ],
              selected: {_tipo},
              onSelectionChanged: (s) => _cambiarTipo(s.first),
            ),
            const SizedBox(height: MatixSpacing.xl),
            // Monto grande, como en el boceto.
            Container(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
              decoration: BoxDecoration(
                color: MatixColors.card,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: MatixColors.hairline),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        'Monto',
                        style: TextStyle(
                          fontSize: 12,
                          color: MatixColors.muted,
                        ),
                      ),
                      const Spacer(),
                      _sinMonto
                          ? const _EstadoDato.escribelo()
                          : const _EstadoDato.leido('Leído con seguridad'),
                    ],
                  ),
                  TextField(
                    controller: _monto,
                    autofocus: _sinMonto,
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
                    decoration: const InputDecoration(
                      prefixText: 'S/ ',
                      border: InputBorder.none,
                      isDense: true,
                      hintText: '0.00',
                    ),
                  ),
                ],
              ),
            ),
            // Recibo con IGV: base + IGV = total (verde si cuadra, ámbar si no).
            if (p != null && p.subtotal != null && p.igv != null) ...[
              const SizedBox(height: MatixSpacing.m),
              _CuadreIgv(p: p),
            ],
            for (final a in (p?.avisos ?? const <String>[]).where(
              (a) => !a.contains('IGV'),
            )) ...[
              const SizedBox(height: MatixSpacing.m),
              _AvisoBanner(mensaje: a),
            ],
            const SizedBox(height: MatixSpacing.xl),
            _Campo(
              titulo: esCaptura ? 'A quién' : 'Comercio',
              estado: p?.comercio != null
                  ? const _EstadoDato.leido()
                  : const _EstadoDato.opcional(),
              child: TextField(
                controller: _nota,
                minLines: 1,
                maxLines: 3,
                decoration: InputDecoration(
                  hintText: esCaptura ? 'Persona' : 'Comercio o nota',
                  isDense: true,
                ),
              ),
            ),
            _Campo(
              titulo: 'Cuándo',
              estado: leiFecha
                  ? const _EstadoDato.leido()
                  : const _EstadoDato.opcional('Hoy'),
              child: _FilaFecha(
                fecha: _fecha,
                hora: p?.hora,
                onTap: _elegirFecha,
              ),
            ),
            // En una transferencia no hay categoría: se guarda como
            // "Transferencia".
            if (!_esTransferencia)
              _Campo(
                titulo: 'Categoría',
                estado: sugerida
                    ? const _EstadoDato.sugerida()
                    : const _EstadoDato.opcional(),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    TextField(
                      controller: _categoria,
                      textCapitalization: TextCapitalization.sentences,
                      onChanged: (_) => _categoriaId = null,
                      decoration: const InputDecoration(
                        hintText: 'Comida, Transporte…',
                        isDense: true,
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
                            selected:
                                normalizarTexto(_categoria.text) ==
                                normalizarTexto(c),
                            onSelected: (_) => setState(() {
                              _categoria.text = c;
                              _categoriaId = arbol.buscar(c, _tipo)?.id;
                            }),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            if (cuentas.isNotEmpty)
              _Campo(
                titulo: _esTransferencia ? 'Sale de' : 'Cuenta',
                estado: leiCuenta
                    ? const _EstadoDato.leido()
                    : _cuentaId == null
                    ? (_esTransferencia
                          ? const _EstadoDato.escribelo('Elígela')
                          : const _EstadoDato.opcional('La última que usaste'))
                    : const _EstadoDato.opcional('Elegida'),
                child: Wrap(
                  spacing: MatixSpacing.m,
                  runSpacing: MatixSpacing.s,
                  children: [
                    for (final c in cuentas)
                      ChoiceChip(
                        label: Text(c.nombre),
                        selected: _cuentaId == c.id,
                        onSelected: (sel) => setState(() {
                          _cuentaId = sel ? c.id : null;
                          if (_cuentaDestinoId == _cuentaId) {
                            _cuentaDestinoId = null;
                          }
                        }),
                      ),
                  ],
                ),
              ),
            if (cuentas.isNotEmpty && _esTransferencia)
              _Campo(
                titulo: 'Entra a',
                estado: _cuentaDestinoId == null
                    ? const _EstadoDato.escribelo('Elígela')
                    : const _EstadoDato.opcional('Elegida'),
                child: Wrap(
                  spacing: MatixSpacing.m,
                  runSpacing: MatixSpacing.s,
                  children: [
                    for (final c in cuentas.where((c) => c.id != _cuentaId))
                      ChoiceChip(
                        label: Text(c.nombre),
                        selected: _cuentaDestinoId == c.id,
                        onSelected: (sel) => setState(
                          () => _cuentaDestinoId = sel ? c.id : null,
                        ),
                      ),
                  ],
                ),
              ),
            if (p != null && !p.vacia && p.ruc != null) ...[
              Text(
                'RUC ${p.ruc}',
                style: TextStyle(fontSize: 12, color: MatixColors.muted),
              ),
              const SizedBox(height: MatixSpacing.m),
            ],
            if (error != null) ...[
              const SizedBox(height: MatixSpacing.m),
              Text(error, style: TextStyle(color: MatixColors.red)),
            ],
            const SizedBox(height: MatixSpacing.xl),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: guardando
                        ? null
                        : () {
                            // Cierra la revisión y el texto leído, y vuelve
                            // a abrir la cámara en su lugar.
                            final nav = Navigator.of(context);
                            nav.pop();
                            nav.pushReplacement(
                              MaterialPageRoute(
                                builder: (_) => const CapturaCamaraScreen(),
                              ),
                            );
                          },
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 14),
                    ),
                    child: const Text('Volver a tomar'),
                  ),
                ),
                const SizedBox(width: MatixSpacing.m),
                Expanded(
                  child: FilledButton(
                    onPressed: guardando ? null : _guardar,
                    style: MatixButtonStyles.primarioMedio,
                    child: Text(
                      guardando
                          ? 'Guardando…'
                          : _esTransferencia
                          ? 'Guardar transferencia'
                          : _tipo.esIngreso
                          ? 'Guardar ingreso'
                          : 'Guardar gasto',
                    ),
                  ),
                ),
              ],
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

/// Recibo con IGV: base + IGV contra el total. Verde si cuadra, ámbar si no.
class _CuadreIgv extends StatelessWidget {
  const _CuadreIgv({required this.p});
  final ReciboPropuesto p;

  @override
  Widget build(BuildContext context) {
    String s(double v) => 'S/ ${v.toStringAsFixed(2)}';
    final cuadra = p.cuadra != false;
    final color = cuadra ? MatixColors.green : MatixColors.amber;
    return Container(
      padding: const EdgeInsets.all(MatixSpacing.l),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        border: Border.all(color: color.withValues(alpha: 0.4)),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            cuadra ? Icons.check_circle_outline : Icons.info_outline,
            size: 18,
            color: color,
          ),
          const SizedBox(width: MatixSpacing.m),
          Expanded(
            child: Text(
              cuadra
                  ? 'Base ${s(p.subtotal!)} + IGV ${s(p.igv!)}: cuadra con '
                        'el total.'
                  : 'Base ${s(p.subtotal!)} + IGV ${s(p.igv!)} = '
                        '${s(p.subtotal! + p.igv!)}, no cuadra con el total. '
                        'Revisa el monto.',
              style: TextStyle(fontSize: 13, color: MatixColors.text),
            ),
          ),
        ],
      ),
    );
  }
}

/// Un dato de la revisión: título, su estado a la derecha y el campo.
class _Campo extends StatelessWidget {
  const _Campo({
    required this.titulo,
    required this.estado,
    required this.child,
  });
  final String titulo;
  final _EstadoDato estado;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: MatixSpacing.xl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                titulo,
                style: TextStyle(fontSize: 12, color: MatixColors.muted),
              ),
              const Spacer(),
              estado,
            ],
          ),
          const SizedBox(height: MatixSpacing.s),
          child,
        ],
      ),
    );
  }
}

enum _TipoEstado { leido, sugerida, opcional, escribelo }

/// Etiqueta chica: Leído (verde), Sugerida (violeta), Opcional (gris) o
/// Escríbelo (ámbar, cuando no se leyó el monto).
class _EstadoDato extends StatelessWidget {
  const _EstadoDato.leido([this.texto = 'Leído']) : tipo = _TipoEstado.leido;
  const _EstadoDato.sugerida()
    : texto = 'Sugerida',
      tipo = _TipoEstado.sugerida;
  const _EstadoDato.opcional([this.texto = 'Opcional'])
    : tipo = _TipoEstado.opcional;
  const _EstadoDato.escribelo([this.texto = 'Escríbelo'])
    : tipo = _TipoEstado.escribelo;

  final String texto;
  final _TipoEstado tipo;

  @override
  Widget build(BuildContext context) {
    final color = switch (tipo) {
      _TipoEstado.leido => MatixColors.green,
      _TipoEstado.sugerida => MatixColors.purple,
      _TipoEstado.opcional => MatixColors.muted,
      _TipoEstado.escribelo => MatixColors.amber,
    };
    return Text(
      texto,
      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: color),
    );
  }
}

class _FilaFecha extends StatelessWidget {
  const _FilaFecha({required this.fecha, required this.onTap, this.hora});
  final DateTime fecha;
  final String? hora;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final dia = DateFormat("d 'de' MMMM yyyy", 'es').format(fecha);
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
            Icon(
              Icons.calendar_today_outlined,
              size: 18,
              color: MatixColors.muted,
            ),
            const SizedBox(width: MatixSpacing.l),
            Text(
              hora == null ? dia : '$dia, $hora',
              style: TextStyle(fontSize: 14, color: MatixColors.text),
            ),
            const Spacer(),
            Text(
              'Cambiar',
              style: TextStyle(fontSize: 12, color: MatixColors.accent),
            ),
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
            child: Text(
              mensaje,
              style: TextStyle(
                fontSize: 13,
                color: MatixColors.text,
                height: 1.4,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
