import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../widgets/estados.dart';

import '../../../core/movimiento.dart' show Aparecer, Tacto;
import 'package:intl/intl.dart';

import '../../../theme/matix_colors.dart';
import '../../../theme/matix_spacing.dart';
import '../domain/catalogo_finanzas.dart';
import '../domain/deudas.dart';
import '../providers/movimientos_providers.dart';
import 'captura_rapida_finanzas.dart' show hoyLima;
import 'formato_finanzas.dart';
import '../domain/captura_rapida.dart' show montoDeCampo;

/// Deudas (bloque E): quién te debe y a quién le debes, con abonos.
class DeudasScreen extends ConsumerWidget {
  const DeudasScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(deudasProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Deudas')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _nueva(context, ref),
        icon: const Icon(Icons.add),
        label: const Text('Nueva'),
      ),
      body: async.when(
        loading: () => const Esqueleto(filas: 4),
        error: (_, _) => EstadoError(
          texto: 'No pude cargar tus deudas. Revisa tu internet.',
          onReintentar: () => ref.invalidate(deudasProvider),
        ),
        data: (lista) {
          if (lista.isEmpty) {
            return EstadoVacio(
              texto: 'Anota lo que prestas o te prestan para no olvidarlo.',
              ejemplo: 'Por ejemplo: le presté S/ 50 a Juan.',
              accion: 'Anotar una deuda',
              onAccion: () => _nueva(context, ref),
            );
          }
          final t = totalesDeudas(lista);
          final abiertas = lista.where((d) => !d.cerrada).toList();
          final cerradas = lista.where((d) => d.cerrada).toList();
          return ListView(
            padding: const EdgeInsets.fromLTRB(
                MatixSpacing.xl, MatixSpacing.l, MatixSpacing.xl, 96),
            children: [
              Row(
                children: [
                  Expanded(child: _Total('Te deben', t.meDeben, MatixColors.green)),
                  const SizedBox(width: 12),
                  Expanded(child: _Total('Debes', t.debo, MatixColors.red)),
                ],
              ),
              const SizedBox(height: MatixSpacing.l),
              for (final (i, d) in abiertas.indexed)
                Aparecer(orden: i < 8 ? i : 8, child: _DeudaTile(deuda: d)),
              if (cerradas.isNotEmpty) ...[
                const SizedBox(height: MatixSpacing.l),
                Text('Saldadas',
                    style: TextStyle(fontSize: 12, color: MatixColors.muted)),
                const SizedBox(height: 6),
                for (final d in cerradas.take(20)) _DeudaTile(deuda: d),
              ],
            ],
          );
        },
      ),
    );
  }
}

class _Total extends StatelessWidget {
  const _Total(this.titulo, this.monto, this.color);
  final String titulo;
  final double monto;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: MatixColors.card,
      borderRadius: BorderRadius.circular(12),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(titulo, style: TextStyle(fontSize: 12, color: MatixColors.muted)),
        Text(montoSoles(monto),
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: color)),
      ],
    ),
  );
}

class _DeudaTile extends ConsumerWidget {
  const _DeudaTile({required this.deuda});
  final Deuda deuda;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final d = deuda;
    final meDeben = d.direccion == DireccionDeuda.meDeben;
    final color = d.cerrada ? MatixColors.muted : (meDeben ? MatixColors.green : MatixColors.red);
    final hoy = hoyLima();
    final vencida = !d.cerrada && d.vence != null && d.vence!.isBefore(hoy);
    final sub = [
      meDeben ? 'Te debe' : 'Le debes',
      if (d.abonado > 0) 'abonó ${montoSoles(d.abonado)} de ${montoSoles(d.monto)}',
      DateFormat('d MMM', 'es').format(d.fecha),
      if (d.vence != null && !d.cerrada)
        vencida ? 'venció el ${DateFormat('d MMM', 'es').format(d.vence!)}'
                : 'vence el ${DateFormat('d MMM', 'es').format(d.vence!)}',
      if (d.nota.isNotEmpty) d.nota,
    ].join(' · ');
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        title: Text(d.persona, style: const TextStyle(fontWeight: FontWeight.w600)),
        subtitle: Text(sub,
            style: TextStyle(fontSize: 12, color: vencida ? MatixColors.red : MatixColors.muted)),
        trailing: Text(
          d.cerrada ? 'Saldada' : montoSoles(d.pendiente),
          style: TextStyle(fontWeight: FontWeight.w700, color: color),
        ),
        onTap: () {
          Tacto.ligero();
          _detalle(context, ref, d);
        },
      ),
    );
  }
}

Future<double?> _pedirMonto(BuildContext context, String titulo, {double? sugerido}) async {
  final ctrl = TextEditingController(text: sugerido?.toStringAsFixed(2) ?? '');
  final r = await showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(titulo),
      content: TextField(
        controller: ctrl,
        autofocus: true,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
        decoration: const InputDecoration(prefixText: 'S/ '),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar')),
        FilledButton(onPressed: () => Navigator.pop(ctx, ctrl.text), child: const Text('Listo')),
      ],
    ),
  );
  if (r == null) return null;
  return montoDeCampo(r);
}

/// Abre el detalle de una deuda (lo usa la búsqueda global).
Future<void> abrirDetalleDeuda(BuildContext context, WidgetRef ref, Deuda d) =>
    _detalle(context, ref, d);

Future<void> _detalle(BuildContext context, WidgetRef ref, Deuda d) async {
  final accion = await showModalBottomSheet<String>(
    context: context,
    builder: (ctx) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            title: Text(d.persona, style: const TextStyle(fontWeight: FontWeight.w700)),
            subtitle: Text('${d.direccion.label}: ${montoSoles(d.monto)}'
                '${d.abonos.isEmpty ? '' : ' · queda ${montoSoles(d.pendiente)}'}'),
          ),
          for (final a in d.abonos)
            ListTile(
              dense: true,
              leading: const Icon(Icons.subdirectory_arrow_right, size: 18),
              title: Text('Abono de ${montoSoles(a.monto)}'),
              subtitle: Text(DateFormat('d MMM y', 'es').format(a.fecha)),
              trailing: IconButton(
                tooltip: 'Quitar abono',
                icon: const Icon(Icons.close, size: 18),
                onPressed: () => Navigator.pop(ctx, 'quitar:${a.id}'),
              ),
            ),
          if (!d.cerrada) ...[
            ListTile(
              leading: const Icon(Icons.payments_outlined),
              title: Text(d.direccion == DireccionDeuda.meDeben
                  ? 'Me devolvió una parte'
                  : 'Le devolví una parte'),
              onTap: () => Navigator.pop(ctx, 'abonar'),
            ),
            ListTile(
              leading: const Icon(Icons.done_all),
              title: Text('Saldar todo (${montoSoles(d.pendiente)})'),
              onTap: () => Navigator.pop(ctx, 'saldar'),
            ),
          ],
          ListTile(
            leading: Icon(Icons.delete_outline, color: MatixColors.red),
            title: Text('Borrar deuda', style: TextStyle(color: MatixColors.red)),
            onTap: () => Navigator.pop(ctx, 'borrar'),
          ),
        ],
      ),
    ),
  );
  if (accion == null || !context.mounted) return;
  final repo = ref.read(deudasRepoProvider);
  final messenger = ScaffoldMessenger.of(context);
  try {
    if (accion == 'abonar') {
      final m = await _pedirMonto(context, '¿Cuánto?');
      if (m == null) return;
      // Más de lo que falta movería el saldo de la cuenta por plata que no
      // es de esta deuda.
      if (m > d.pendiente + 0.001) {
        messenger.showSnackBar(SnackBar(
            content: Text('Solo falta ${montoSoles(d.pendiente)}. Pon ese monto '
                'o menos, o usa «Saldar todo».')));
        return;
      }
      await repo.abonar(d.id, monto: m, fecha: hoyLima(), cuentaId: d.cuentaId);
    } else if (accion == 'saldar') {
      await repo.abonar(d.id, monto: d.pendiente, fecha: hoyLima(), cuentaId: d.cuentaId);
    } else if (accion.startsWith('quitar:')) {
      await repo.borrarAbono(accion.substring('quitar:'.length));
    } else if (accion == 'borrar') {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text('¿Borrar la deuda con ${d.persona}?'),
          content: const Text('Se borran también sus abonos. No se puede deshacer.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Borrar')),
          ],
        ),
      );
      if (ok != true) return;
      await repo.borrar(d.id);
    }
  } catch (_) {
    messenger.showSnackBar(const SnackBar(content: Text('No pude guardarlo. Revisa tu internet.')));
  }
  ref.invalidate(deudasProvider);
}

Future<void> _nueva(BuildContext context, WidgetRef ref) async {
  final persona = TextEditingController();
  final monto = TextEditingController();
  var dir = DireccionDeuda.meDeben;
  String? cuentaId;
  DateTime? vence;
  final cuentas = (ref.read(cuentasFinProvider).valueOrNull ?? const <Cuenta>[])
      .where((c) => !c.archivada)
      .toList();
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, set) => AlertDialog(
        title: const Text('Nueva deuda'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SegmentedButton<DireccionDeuda>(
                segments: const [
                  ButtonSegment(value: DireccionDeuda.meDeben, label: Text('Yo presté')),
                  ButtonSegment(value: DireccionDeuda.debo, label: Text('Me prestaron')),
                ],
                selected: {dir},
                onSelectionChanged: (s) => set(() => dir = s.first),
              ),
              TextField(
                controller: persona,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(labelText: '¿Quién?'),
              ),
              TextField(
                controller: monto,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
                decoration: const InputDecoration(labelText: 'Monto', prefixText: 'S/ '),
              ),
              if (cuentas.isNotEmpty)
                DropdownButtonFormField<String?>(
                  initialValue: cuentaId,
                  decoration: InputDecoration(
                      labelText: dir == DireccionDeuda.meDeben ? 'Salió de' : 'Entró a'),
                  items: [
                    const DropdownMenuItem<String?>(value: null, child: Text('No mover saldo')),
                    for (final c in cuentas)
                      DropdownMenuItem<String?>(value: c.id, child: Text(c.nombre)),
                  ],
                  onChanged: (v) => set(() => cuentaId = v),
                ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(vence == null
                    ? 'Sin fecha para devolver'
                    : 'Devolver el ${DateFormat('d MMM', 'es').format(vence!)}'),
                trailing: const Icon(Icons.event),
                onTap: () async {
                  final f = await showDatePicker(
                    context: ctx,
                    initialDate: hoyLima().add(const Duration(days: 7)),
                    firstDate: DateTime(2020),
                    lastDate: DateTime(2100),
                  );
                  if (f != null) set(() => vence = f);
                },
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Guardar')),
        ],
      ),
    ),
  );
  final quien = persona.text.trim();
  final m = montoDeCampo(monto.text);
  if (ok != true || !context.mounted) return;
  final messenger = ScaffoldMessenger.of(context);
  if (quien.isEmpty || m == null || m <= 0) {
    messenger.showSnackBar(const SnackBar(content: Text('Falta quién o el monto.')));
    return;
  }
  try {
    await ref.read(deudasRepoProvider).crear(
          persona: quien,
          direccion: dir,
          monto: m,
          fecha: hoyLima(),
          vence: vence,
          cuentaId: cuentaId,
        );
    ref.invalidate(deudasProvider);
  } catch (_) {
    messenger.showSnackBar(const SnackBar(content: Text('No pude guardarla. Revisa tu internet.')));
  }
}
