import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/notificaciones_service.dart';
import '../../../theme/matix_colors.dart';
import '../../../theme/matix_spacing.dart';
import '../../../widgets/estados.dart';
import '../application/avisos_programados.dart';
import '../domain/catalogo_finanzas.dart';
import '../domain/movimiento.dart';
import '../domain/planificacion.dart';
import '../providers/movimientos_providers.dart';
import 'captura_rapida_finanzas.dart' show hoyLima;
import 'formato_finanzas.dart';
import 'pagos_widgets.dart';
import 'iconos_finanzas.dart';
import 'selector_categoria.dart';
import '../domain/captura_rapida.dart' show montoDeCampo;

/// Marca un pago programado como hecho (registra el movimiento y avanza) o lo
/// salta. Avisa con un SnackBar. Reusado por la lista y la tarjeta «Por
/// pagar».
Future<void> resolverProgramado(
  BuildContext context,
  WidgetRef ref,
  Programado p, {
  required bool pagar,
}) async {
  final messenger = ScaffoldMessenger.of(context);
  final repo = ref.read(planificacionRepoProvider);
  try {
    if (pagar) {
      final arbol = ref.read(arbolCategoriasProvider);
      final id = await repo.registrarProgramado(
        p,
        categoriaTexto: textoCategoriaPrincipal(
          p.categoriaId,
          arbol,
          porDefecto: p.tipo.esIngreso ? 'Otros ingresos' : 'Otros',
        ),
      );
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            id == null
                ? 'Ese pago ya estaba registrado.'
                : '${p.nombre}: ${montoSoles(p.monto)} anotado.',
          ),
        ),
      );
    } else {
      await repo.saltarProgramado(p);
      messenger.showSnackBar(
        SnackBar(content: Text('${p.nombre}: lo salté esta vez.')),
      );
    }
  } catch (_) {
    messenger.showSnackBar(
      const SnackBar(content: Text('No pude guardarlo. Revisa tu internet.')),
    );
  }
  ref.invalidate(programadosProvider);
  ref.invalidate(movimientosListProvider);
}

String fechaCorta(DateTime f, DateTime hoy) {
  final d = DateTime(f.year, f.month, f.day);
  final dif = d.difference(DateTime(hoy.year, hoy.month, hoy.day)).inDays;
  if (dif == 0) return 'hoy';
  if (dif == 1) return 'mañana';
  if (dif == -1) return 'ayer';
  if (dif < 0) return 'hace ${-dif} días';
  if (dif < 7) return DateFormat.EEEE('es').format(d);
  return DateFormat('d MMM', 'es').format(d);
}

/// Pagos programados (bloque C): alquiler, Netflix, sueldo… con aviso.
class ProgramadosScreen extends ConsumerWidget {
  const ProgramadosScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(programadosProvider);
    final hoy = hoyLima();
    return Scaffold(
      appBar: AppBar(title: const Text('Pagos por hacer')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => abrirEditorProgramado(context),
        icon: const Icon(Icons.add),
        label: const Text('Nuevo'),
      ),
      body: async.when(
        loading: () => const Esqueleto(),
        error: (_, _) => EstadoError(
          texto: 'No pude cargar tus pagos. Revisa tu internet.',
          onReintentar: () => ref.invalidate(programadosProvider),
        ),
        data: (lista) {
          if (lista.isEmpty && ref.watch(pagosPrevistosProvider).isEmpty) {
            return EstadoVacio(
              texto: 'Agrega lo que pagas seguido: recibos, cuotas, servicios, '
                  'suscripciones. Te aviso antes y lo marcas pagado de un toque.',
              ejemplo: 'Por ejemplo: luz, S/ 80, cada mes el 20.',
              accion: 'Agregar un pago',
              onAccion: () => abrirEditorProgramado(context),
            );
          }
          final activos = lista.where((p) => p.activo).toList();
          final inactivos = lista.where((p) => !p.activo).toList();
          final total30 = activos
              .where((p) => p.tipo.esGasto)
              .expand((p) => p
                  .fechasHasta(DateTime(hoy.year, hoy.month, hoy.day + 30))
                  .map((_) => p.monto))
              .fold<double>(0, (s, v) => s + v);
          return ListView(
            padding: const EdgeInsets.fromLTRB(
                MatixSpacing.xl, MatixSpacing.l, MatixSpacing.xl, 96),
            children: [
              const PagosPorHacerCabecera(),
              const SizedBox(height: MatixSpacing.xl),
              Text(
                'Tus pagos fijos · próximos 30 días: ${montoSoles(total30)}',
                style: TextStyle(color: MatixColors.muted, fontSize: 13),
              ),
              const SizedBox(height: MatixSpacing.m),
              for (final p in activos) TileProgramado(programado: p),
              if (inactivos.isNotEmpty) ...[
                const SizedBox(height: MatixSpacing.xl),
                Text('Terminados o pausados',
                    style: TextStyle(color: MatixColors.muted, fontSize: 12)),
                for (final p in inactivos) TileProgramado(programado: p),
              ],
            ],
          );
        },
      ),
    );
  }
}

class TileProgramado extends ConsumerWidget {
  const TileProgramado({super.key, required this.programado, this.compacta = false});
  final Programado programado;
  final bool compacta;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = programado;
    final hoy = hoyLima();
    final arbol = ref.watch(arbolCategoriasProvider);
    final cat = arbol.porId(p.categoriaId);
    final estado = estadoPago(p, hoy);
    final urgente = p.activo && estado != EstadoPago.despues;
    final colorFecha = !p.activo
        ? MatixColors.muted
        : estado == EstadoPago.vencido
        ? MatixColors.red
        : estado == EstadoPago.hoy
        ? MatixColors.amber
        : MatixColors.muted;
    final icono = cat?.icono ?? arbol.principalDe(cat?.id)?.icono;
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => abrirEditorProgramado(context, actual: p),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    p.tipo.esTransferencia
                        ? Icons.swap_horiz
                        : iconoCategoria(icono),
                    size: 20,
                    color: MatixColors.muted,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(p.nombre,
                            style: const TextStyle(fontWeight: FontWeight.w600)),
                        Text(
                          p.activo
                              ? '${fechaCorta(p.proximaFecha, hoy)} · '
                                  '${p.frecuencia.label(p.cada)}'
                              : p.frecuencia.label(p.cada),
                          style: TextStyle(fontSize: 12, color: colorFecha),
                        ),
                      ],
                    ),
                  ),
                  Text(
                    montoConSigno(p.monto, esIngreso: p.tipo.esIngreso),
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      color: p.tipo.esIngreso
                          ? MatixColors.green
                          : p.tipo.esTransferencia
                          ? MatixColors.muted
                          : MatixColors.text,
                    ),
                  ),
                ],
              ),
              if (urgente || (!compacta && p.activo))
                Align(
                  alignment: Alignment.centerRight,
                  child: Wrap(
                    spacing: 4,
                    children: [
                      TextButton(
                        onPressed: () =>
                            resolverProgramado(context, ref, p, pagar: false),
                        child: const Text('Saltar'),
                      ),
                      FilledButton.tonal(
                        onPressed: () =>
                            resolverProgramado(context, ref, p, pagar: true),
                        child: Text(p.tipo.esIngreso ? 'Recibido' : 'Pagado'),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

Future<void> abrirEditorProgramado(BuildContext context, {Programado? actual}) =>
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => EditorProgramadoScreen(actual: actual)),
    );

class EditorProgramadoScreen extends ConsumerStatefulWidget {
  const EditorProgramadoScreen({super.key, this.actual});
  final Programado? actual;

  @override
  ConsumerState<EditorProgramadoScreen> createState() =>
      _EditorProgramadoScreenState();
}

class _EditorProgramadoScreenState extends ConsumerState<EditorProgramadoScreen> {
  final _nombre = TextEditingController();
  final _monto = TextEditingController();
  TipoMovimiento _tipo = TipoMovimiento.gasto;
  String? _categoriaId;
  String? _cuentaId;
  String? _destinoId;
  Frecuencia _frec = Frecuencia.mensual;
  int _cada = 1;
  int _aviso = 1;
  late DateTime _fecha;
  bool _activo = true;
  bool _guardando = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final a = widget.actual;
    _fecha = hoyLima();
    if (a != null) {
      _nombre.text = a.nombre;
      _monto.text = a.monto.toStringAsFixed(2);
      _tipo = a.tipo;
      _categoriaId = a.categoriaId;
      _cuentaId = a.cuentaId;
      _destinoId = a.cuentaDestinoId;
      _frec = a.frecuencia;
      _cada = a.cada;
      _aviso = a.avisarDiasAntes;
      _fecha = a.proximaFecha;
      _activo = a.activo;
    }
  }

  @override
  void dispose() {
    _nombre.dispose();
    _monto.dispose();
    super.dispose();
  }

  Future<void> _guardar() async {
    final monto = montoDeCampo(_monto.text);
    if (_nombre.text.trim().isEmpty) {
      setState(() => _error = 'Ponle un nombre (por ejemplo «Netflix»).');
      return;
    }
    if (monto == null || monto <= 0) {
      setState(() => _error = 'Pon un monto mayor que 0.');
      return;
    }
    if (_tipo.esTransferencia &&
        (_cuentaId == null || _destinoId == null || _cuentaId == _destinoId)) {
      setState(() => _error = 'Elige dos cuentas distintas.');
      return;
    }
    setState(() {
      _guardando = true;
      _error = null;
    });
    final fila = filaProgramado(
      nombre: _nombre.text,
      tipo: _tipo,
      monto: monto,
      proximaFecha: _fecha,
      categoriaId: _categoriaId,
      cuentaId: _cuentaId,
      cuentaDestinoId: _destinoId,
      frecuencia: _frec,
      cada: _cada,
      avisarDiasAntes: _aviso,
      activo: _activo,
    );
    // Al editar se conserva el día ancla original salvo que cambie la fecha.
    final a = widget.actual;
    if (a != null && a.proximaFecha == _fecha) fila['dia_ancla'] = a.diaAncla;
    try {
      final g = await ref
          .read(planificacionRepoProvider)
          .guardarProgramado(fila, id: widget.actual?.id);
      await aplicarAvisosProgramados(
        ref.read(notificacionesServiceProvider),
        [g],
        soles: montoSoles,
      );
      ref.invalidate(programadosProvider);
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      setState(() {
        _guardando = false;
        _error = 'No pude guardarlo. Revisa tu internet.';
      });
    }
  }

  Future<void> _borrar() async {
    final a = widget.actual;
    if (a == null) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('¿Borrar este pago programado?'),
        content: const Text(
            'Lo que ya registraste se queda en tus movimientos.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancelar')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Borrar')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await ref.read(planificacionRepoProvider).borrarProgramado(a.id);
      await cancelarAvisosProgramado(ref.read(notificacionesServiceProvider), a.id);
      ref.invalidate(programadosProvider);
      if (mounted) Navigator.of(context).pop();
    } catch (_) {
      setState(() => _error = 'No pude borrarlo.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final arbol = ref.watch(arbolCategoriasProvider);
    final cuentas = (ref.watch(cuentasFinProvider).valueOrNull ?? const <Cuenta>[])
        .where((c) => !c.archivada || c.id == _cuentaId || c.id == _destinoId)
        .toList();
    final nombreCat = arbol.nombreCompleto(_categoriaId);
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.actual == null ? 'Nuevo pago programado' : 'Pago programado'),
        actions: [
          if (widget.actual != null)
            IconButton(
              tooltip: 'Borrar',
              onPressed: _borrar,
              icon: const Icon(Icons.delete_outline),
            ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(MatixSpacing.xl),
        children: [
          SegmentedButton<TipoMovimiento>(
            segments: const [
              ButtonSegment(value: TipoMovimiento.gasto, label: Text('Pago')),
              ButtonSegment(value: TipoMovimiento.ingreso, label: Text('Ingreso')),
              ButtonSegment(value: TipoMovimiento.transferencia, label: Text('Transferir')),
            ],
            selected: {_tipo},
            onSelectionChanged: (s) => setState(() {
              _tipo = s.first;
              _categoriaId = null;
            }),
          ),
          const SizedBox(height: MatixSpacing.l),
          TextField(
            controller: _nombre,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(labelText: 'Nombre (Netflix, alquiler…)'),
          ),
          const SizedBox(height: MatixSpacing.m),
          TextField(
            controller: _monto,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
            decoration: const InputDecoration(labelText: 'Monto', prefixText: 'S/ '),
          ),
          const SizedBox(height: MatixSpacing.m),
          if (!_tipo.esTransferencia)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(iconoCategoria(arbol.porId(_categoriaId)?.icono)),
              title: Text(nombreCat.isEmpty ? 'Elegir categoría' : nombreCat),
              trailing: const Icon(Icons.chevron_right),
              onTap: () async {
                final id = await elegirCategoria(context,
                    arbol: arbol, tipo: _tipo, actualId: _categoriaId);
                if (id != null) setState(() => _categoriaId = id);
              },
            ),
          DropdownButtonFormField<String?>(
            initialValue: _cuentaId,
            decoration: InputDecoration(
                labelText: _tipo.esTransferencia ? 'Sale de' : 'Cuenta'),
            items: [
              if (!_tipo.esTransferencia)
                const DropdownMenuItem<String?>(value: null, child: Text('Sin cuenta')),
              for (final c in cuentas)
                DropdownMenuItem<String?>(value: c.id, child: Text(c.nombre)),
            ],
            onChanged: (v) => setState(() => _cuentaId = v),
          ),
          if (_tipo.esTransferencia) ...[
            const SizedBox(height: MatixSpacing.m),
            DropdownButtonFormField<String?>(
              initialValue: _destinoId,
              decoration: const InputDecoration(labelText: 'Entra a'),
              items: [
                for (final c in cuentas)
                  DropdownMenuItem<String?>(value: c.id, child: Text(c.nombre)),
              ],
              onChanged: (v) => setState(() => _destinoId = v),
            ),
          ],
          const SizedBox(height: MatixSpacing.l),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.event),
            title: Text(widget.actual == null ? 'Primera fecha' : 'Próxima fecha'),
            subtitle: Text(DateFormat("EEEE d 'de' MMMM", 'es').format(_fecha)),
            onTap: () async {
              final f = await showDatePicker(
                context: context,
                initialDate: _fecha,
                firstDate: DateTime(2020),
                lastDate: DateTime(2100),
              );
              if (f != null) setState(() => _fecha = f);
            },
          ),
          Row(
            children: [
              Expanded(
                child: DropdownButtonFormField<Frecuencia>(
                  initialValue: _frec,
                  decoration: const InputDecoration(labelText: 'Se repite'),
                  items: [
                    for (final f in Frecuencia.values)
                      DropdownMenuItem(value: f, child: Text(f.label(1))),
                  ],
                  onChanged: (v) => setState(() => _frec = v ?? _frec),
                ),
              ),
              if (_frec != Frecuencia.unica) ...[
                const SizedBox(width: 12),
                SizedBox(
                  width: 110,
                  child: DropdownButtonFormField<int>(
                    initialValue: _cada,
                    decoration: const InputDecoration(labelText: 'Cada'),
                    items: [
                      for (final n in [1, 2, 3, 4, 6, 12])
                        DropdownMenuItem(value: n, child: Text('$n')),
                    ],
                    onChanged: (v) => setState(() => _cada = v ?? 1),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: MatixSpacing.m),
          DropdownButtonFormField<int>(
            initialValue: _aviso,
            decoration: const InputDecoration(labelText: 'Avisarme'),
            items: const [
              DropdownMenuItem(value: 0, child: Text('El mismo día')),
              DropdownMenuItem(value: 1, child: Text('Un día antes y el día')),
              DropdownMenuItem(value: 2, child: Text('Dos días antes y el día')),
              DropdownMenuItem(value: 3, child: Text('Tres días antes y el día')),
              DropdownMenuItem(value: 7, child: Text('Una semana antes y el día')),
            ],
            onChanged: (v) => setState(() => _aviso = v ?? 1),
          ),
          if (widget.actual != null)
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Activo'),
              value: _activo,
              onChanged: (v) => setState(() => _activo = v),
            ),
          if (_error != null) ...[
            const SizedBox(height: MatixSpacing.m),
            Text(_error!, style: TextStyle(color: MatixColors.red)),
          ],
          const SizedBox(height: MatixSpacing.xl),
          FilledButton(
            onPressed: _guardando ? null : _guardar,
            child: Text(_guardando ? 'Guardando…' : 'Guardar'),
          ),
        ],
      ),
    );
  }
}

/// «Por pagar» en Finanzas e Inicio: lo vencido, lo de hoy y lo que está
/// dentro de su aviso, con «Pagado» de un toque. Nada si no hay.
class PorPagarCard extends ConsumerWidget {
  const PorPagarCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lista = ref.watch(programadosProvider).valueOrNull ?? const [];
    final urgentes = porPagar(lista, hoyLima());
    if (urgentes.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Por pagar',
            style: TextStyle(fontSize: 12, color: MatixColors.muted)),
        const SizedBox(height: 6),
        for (final p in urgentes.take(3)) TileProgramado(programado: p, compacta: true),
      ],
    );
  }
}
