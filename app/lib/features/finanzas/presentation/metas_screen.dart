import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../theme/matix_colors.dart';
import '../../../theme/matix_spacing.dart';
import '../../../core/movimiento.dart' show Aparecer;
import '../../../widgets/estados.dart';
import '../../../widgets/matix_personaje.dart';
import '../application/metas_acciones.dart';
import '../domain/captura_rapida.dart' show montoDeCampo;
import '../domain/catalogo_finanzas.dart';
import '../domain/metas.dart';
import '../domain/movimiento.dart';
import '../providers/movimientos_providers.dart';
import 'animados_finanzas.dart';
import 'captura_rapida_finanzas.dart' show hoyLima;
import 'formato_finanzas.dart';

/// Color del ritmo de una meta.
Color colorRitmo(RitmoMeta r) => switch (r) {
  RitmoMeta.lista || RitmoMeta.comprada => MatixColors.green,
  RitmoMeta.atrasada => MatixColors.amber,
  RitmoMeta.vencida => MatixColors.red,
  _ => MatixColors.accent,
};

/// Lo libre de la cuenta de [m] para apartar: saldo − lo apartado ahí. null
/// si la meta no tiene cuenta o los saldos aún no cargan.
double? libreParaMeta(WidgetRef ref, MetaCompra m) {
  final id = m.cuentaId;
  if (id == null) return null;
  final saldo = ref.read(saldosCuentasProvider)[id];
  if (saldo == null) return null;
  final apartado = ref.read(apartadoCuentasProvider)[id] ?? 0;
  return ((saldo - apartado) * 100).roundToDouble() / 100;
}

/// Metas de compra: "quiero comprar X por S/ N para tal fecha".
class MetasScreen extends ConsumerWidget {
  const MetasScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(metasCompraProvider);
    final hoy = hoyLima();
    return Scaffold(
      appBar: AppBar(title: const Text('Metas de compra')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => editarMeta(context, ref),
        icon: const Icon(Icons.add),
        label: const Text('Nueva meta'),
      ),
      body: async.when(
        loading: () => const Esqueleto(filas: 3, alto: 120),
        error: (_, _) => EstadoError(
          texto: 'No pude cargar tus metas. Revisa tu internet.',
          onReintentar: () => ref.invalidate(metasCompraProvider),
        ),
        data: (metas) {
          if (metas.isEmpty) {
            return EstadoVacio(
              gesto: GestoMatix.feliz,
              texto: '¿Qué quieres comprarte? Ponle precio y fecha, y te digo '
                  'cuánto apartar cada semana.',
              ejemplo: 'Por ejemplo: celular nuevo, S/ 1,200 para marzo.',
              accion: 'Crear mi primera meta',
              onAccion: () => editarMeta(context, ref),
            );
          }
          final activas = metas.where((m) => m.activa).toList();
          final otras = metas.where((m) => !m.activa).toList();
          return RefreshIndicator(
            onRefresh: () async => ref.invalidate(metasCompraProvider),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(
                  MatixSpacing.xl, MatixSpacing.l, MatixSpacing.xl, 96),
              children: [
                for (final (i, m) in activas.indexed)
                  Aparecer(orden: i, child: TarjetaMeta(meta: m, hoy: hoy)),
                if (activas.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 24),
                    child: Text('Sin metas activas. Crea otra con +.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: MatixColors.muted)),
                  ),
                if (otras.isNotEmpty) ...[
                  const SizedBox(height: MatixSpacing.xl),
                  Text('Compradas o dejadas',
                      style: TextStyle(fontSize: 12, color: MatixColors.muted)),
                  const SizedBox(height: 6),
                  for (final m in otras) _FilaMetaCerrada(meta: m),
                ],
              ],
            ),
          );
        },
      ),
    );
  }
}

class TarjetaMeta extends ConsumerWidget {
  const TarjetaMeta({super.key, required this.meta, required this.hoy});
  final MetaCompra meta;
  final DateTime hoy;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final m = meta;
    final p = progresoMeta(m, hoy);
    final color = colorRitmo(p.ritmo);
    final cuentas = ref.watch(cuentasFinProvider).valueOrNull ?? const <Cuenta>[];
    String? nombreCuenta;
    for (final c in cuentas) {
      if (c.id == m.cuentaId) nombreCuenta = c.nombre;
    }
    final sub = [
      if (m.fechaMeta != null) 'para el ${fechaMetaCorta(m.fechaMeta!)}',
      if (nombreCuenta != null) 'en $nombreCuenta',
    ].join(' · ');
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => _acciones(context, ref, m),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  AnilloAnimado(
                    fraccion: p.fraccion,
                    color: color,
                    centro: Text('${(p.fraccion * 100).floor()} %',
                        style: const TextStyle(
                            fontSize: 13, fontWeight: FontWeight.w700)),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(m.nombre,
                            style: const TextStyle(
                                fontSize: 16, fontWeight: FontWeight.w700)),
                        if (sub.isNotEmpty)
                          Text(sub,
                              style: TextStyle(
                                  fontSize: 12, color: MatixColors.muted)),
                        const SizedBox(height: 4),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.baseline,
                          textBaseline: TextBaseline.alphabetic,
                          children: [
                            MontoAnimado(m.apartado,
                                style: const TextStyle(
                                    fontSize: 18, fontWeight: FontWeight.w800)),
                            const SizedBox(width: 4),
                            Text('de ${montoSoles(m.monto)}',
                                style: TextStyle(
                                    fontSize: 12, color: MatixColors.muted)),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Text(textoRitmo(m, p, montoSoles),
                  style: TextStyle(fontSize: 13, color: color)),
              const SizedBox(height: 6),
              Align(
                alignment: Alignment.centerRight,
                child: p.ritmo == RitmoMeta.lista
                    ? FilledButton.icon(
                        onPressed: () => comprar(context, ref, m),
                        icon: const Icon(Icons.shopping_bag_outlined),
                        label: const Text('Ya la compré'),
                      )
                    : Wrap(
                        spacing: 4,
                        children: [
                          TextButton(
                            onPressed: () => aportar(context, ref, m,
                                origen: OrigenAporte.ahorro),
                            child: const Text('Me ahorré algo'),
                          ),
                          FilledButton.tonal(
                            onPressed: () => aportar(context, ref, m),
                            child: const Text('Apartar'),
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

class _FilaMetaCerrada extends ConsumerWidget {
  const _FilaMetaCerrada({required this.meta});
  final MetaCompra meta;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final comprada = meta.estado == EstadoMeta.comprada;
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: Icon(
        comprada ? Icons.check_circle : Icons.pause_circle_outline,
        color: comprada ? MatixColors.green : MatixColors.muted,
      ),
      title: Text(meta.nombre),
      subtitle: Text(comprada ? 'Comprada' : 'La dejaste'),
      trailing: Text(montoSoles(meta.monto)),
      onTap: () => _acciones(context, ref, meta),
    );
  }
}

// ── Acciones ────────────────────────────────────────────────────────────────

void _avisar(ScaffoldMessengerState m, String t) =>
    m.showSnackBar(SnackBar(content: Text(t)));

Future<void> _acciones(BuildContext context, WidgetRef ref, MetaCompra m) async {
  final accion = await showModalBottomSheet<String>(
    context: context,
    builder: (ctx) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            title: Text(m.nombre,
                style: const TextStyle(fontWeight: FontWeight.w700)),
            subtitle: Text('${montoSoles(m.apartado)} apartados de '
                '${montoSoles(m.monto)}'),
          ),
          if (m.activa) ...[
            ListTile(
              leading: const Icon(Icons.savings_outlined),
              title: const Text('Apartar'),
              onTap: () => Navigator.pop(ctx, 'apartar'),
            ),
            if (m.apartado > 0)
              ListTile(
                leading: const Icon(Icons.undo),
                title: const Text('Sacar de la meta'),
                onTap: () => Navigator.pop(ctx, 'sacar'),
              ),
            ListTile(
              leading: const Icon(Icons.shopping_bag_outlined),
              title: const Text('Ya la compré'),
              onTap: () => Navigator.pop(ctx, 'comprar'),
            ),
            ListTile(
              leading: const Icon(Icons.edit_outlined),
              title: const Text('Editar'),
              onTap: () => Navigator.pop(ctx, 'editar'),
            ),
            ListTile(
              leading: const Icon(Icons.pause_circle_outline),
              title: const Text('Dejarla por ahora'),
              subtitle: const Text('Lo apartado vuelve a estar libre.'),
              onTap: () => Navigator.pop(ctx, 'dejar'),
            ),
          ] else if (m.estado == EstadoMeta.archivada)
            ListTile(
              leading: const Icon(Icons.play_circle_outline),
              title: const Text('Retomarla'),
              onTap: () => Navigator.pop(ctx, 'retomar'),
            ),
          ListTile(
            leading: Icon(Icons.delete_outline, color: MatixColors.red),
            title: Text('Borrar meta', style: TextStyle(color: MatixColors.red)),
            subtitle: m.estado == EstadoMeta.comprada
                ? const Text('El gasto de la compra se queda en tus movimientos.')
                : null,
            onTap: () => Navigator.pop(ctx, 'borrar'),
          ),
        ],
      ),
    ),
  );
  if (accion == null || !context.mounted) return;
  final repo = ref.read(metasRepoProvider);
  final messenger = ScaffoldMessenger.of(context);
  try {
    switch (accion) {
      case 'apartar':
        return await aportar(context, ref, m);
      case 'sacar':
        return await aportar(context, ref, m, sacar: true);
      case 'comprar':
        return await comprar(context, ref, m);
      case 'editar':
        return await editarMeta(context, ref, actual: m);
      case 'dejar':
        await repo.actualizar(m.id, {'estado': EstadoMeta.archivada.name});
      case 'retomar':
        await repo.actualizar(m.id, {'estado': EstadoMeta.activa.name});
      case 'borrar':
        final ok = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: Text('¿Borrar la meta ${m.nombre}?'),
            content: const Text('Se borra con lo que apartaste. Tus saldos no '
                'cambian: apartar nunca movió plata.'),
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
        await repo.borrar(m.id);
    }
  } catch (e) {
    _avisar(messenger, errorLegible(e));
  }
  ref.invalidate(metasCompraProvider);
}

/// Apartar (o sacar) en un toque: el monto sugerido para ir al día ya viene
/// escrito. [origen] ahorro = un gasto que no hiciste.
Future<void> aportar(
  BuildContext context,
  WidgetRef ref,
  MetaCompra m, {
  OrigenAporte origen = OrigenAporte.cuenta,
  bool sacar = false,
}) async {
  final p = progresoMeta(m, hoyLima());
  final sugerido = sacar ? null : (p.porSemana ?? (m.falta < 50 ? m.falta : null));
  final ctrl = TextEditingController(
      text: sugerido == null ? '' : sugerido.toStringAsFixed(2));
  final nota = TextEditingController();
  final titulo = sacar
      ? 'Sacar de ${m.nombre}'
      : origen == OrigenAporte.ahorro
          ? '¿Qué no compraste?'
          : 'Apartar para ${m.nombre}';
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(titulo),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (origen == OrigenAporte.ahorro) ...[
            TextField(
              controller: nota,
              autofocus: true,
              textCapitalization: TextCapitalization.sentences,
              decoration:
                  const InputDecoration(hintText: 'Un café, un taxi, un antojo…'),
            ),
            const SizedBox(height: 8),
          ],
          TextField(
            controller: ctrl,
            autofocus: origen != OrigenAporte.ahorro,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
            decoration: const InputDecoration(prefixText: 'S/ '),
          ),
          if (!sacar && p.porSemana != null) ...[
            const SizedBox(height: 8),
            Text('Para ir al día: ${montoSoles(p.porSemana!)} por semana.',
                style: TextStyle(fontSize: 12, color: MatixColors.muted)),
          ],
        ],
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar')),
        FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(sacar ? 'Sacar' : 'Apartar')),
      ],
    ),
  );
  if (ok != true || !context.mounted) return;
  final messenger = ScaffoldMessenger.of(context);
  final valor = montoDeCampo(ctrl.text);
  if (valor == null) {
    _avisar(messenger, 'Pon un monto mayor que 0.');
    return;
  }
  final monto = sacar ? -valor : valor;
  final error = validarAporte(m, monto,
      libreCuenta: sacar ? null : libreParaMeta(ref, m), soles: montoSoles);
  if (error != null) {
    _avisar(messenger, error);
    return;
  }
  try {
    await ref.read(metasRepoProvider).aportar(
          m.id,
          monto: monto,
          fecha: hoyLima(),
          origen: origen,
          nota: nota.text,
        );
  } catch (e) {
    _avisar(messenger, errorLegible(e));
    return;
  }
  ref.invalidate(metasCompraProvider);
  HapticFeedback.lightImpact();
  final llego = !sacar && m.apartado + valor >= m.monto - 0.001;
  if (llego && context.mounted) {
    await celebrar(context,
        titulo: '¡Lo lograste!',
        texto: 'Juntaste ${montoSoles(m.monto)} para ${m.nombre}. '
            'Cuando lo compres, márcalo y se anota el gasto.');
  } else {
    _avisar(
        messenger,
        sacar
            ? 'Listo, sacaste ${montoSoles(valor)} de ${m.nombre}.'
            : 'Apartaste ${montoSoles(valor)} para ${m.nombre}.');
  }
}

/// «Ya la compré»: un gasto por lo que pagaste y la meta queda comprada.
Future<void> comprar(BuildContext context, WidgetRef ref, MetaCompra m) async {
  final ctrl = TextEditingController(text: m.monto.toStringAsFixed(2));
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text('¿Cuánto pagaste por ${m.nombre}?'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            controller: ctrl,
            autofocus: true,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
            decoration: const InputDecoration(prefixText: 'S/ '),
          ),
          const SizedBox(height: 8),
          Text('Se anota como un gasto de hoy y lo apartado se libera.',
              style: TextStyle(fontSize: 12, color: MatixColors.muted)),
        ],
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar')),
        FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Anotar compra')),
      ],
    ),
  );
  if (ok != true || !context.mounted) return;
  final messenger = ScaffoldMessenger.of(context);
  final precio = montoDeCampo(ctrl.text);
  if (precio == null) {
    _avisar(messenger, 'Pon un monto mayor que 0.');
    return;
  }
  final arbol = ref.read(arbolCategoriasProvider);
  final cat = arbol.buscar('Compras', TipoMovimiento.gasto) ??
      arbol.buscar('Otros', TipoMovimiento.gasto);
  try {
    await comprarMeta(
      movimientos: ref.read(movimientosRepoProvider),
      metas: ref.read(metasRepoProvider),
      meta: m,
      precio: precio,
      fecha: hoyLima(),
      categoriaTexto: textoCategoriaPrincipal(cat?.id, arbol),
      categoriaId: cat?.id,
    );
  } catch (e) {
    _avisar(messenger, errorLegible(e));
    return;
  }
  ref.invalidate(metasCompraProvider);
  ref.invalidate(movimientosListProvider);
  if (context.mounted) {
    await celebrar(context,
        titulo: 'Disfrútalo',
        texto: 'Anoté ${montoSoles(precio)} por ${m.nombre}. Te lo ganaste.');
  }
}

/// Celebración corta con la mascota.
Future<void> celebrar(
  BuildContext context, {
  required String titulo,
  required String texto,
}) {
  HapticFeedback.mediumImpact();
  return showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TweenAnimationBuilder<double>(
            tween: Tween(begin: 0.4, end: 1),
            duration: const Duration(milliseconds: 700),
            curve: Curves.elasticOut,
            builder: (_, s, child) => Transform.scale(scale: s, child: child),
            child: const MatixPersonaje(gesto: GestoMatix.celebra, size: 96),
          ),
          const SizedBox(height: 12),
          Text(titulo,
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
          const SizedBox(height: 6),
          Text(texto, textAlign: TextAlign.center),
        ],
      ),
      actions: [
        FilledButton(
            onPressed: () => Navigator.pop(ctx), child: const Text('Genial')),
      ],
    ),
  );
}

/// Crear o editar una meta.
Future<void> editarMeta(BuildContext context, WidgetRef ref,
    {MetaCompra? actual}) async {
  final r = await showDialog<Map<String, dynamic>>(
    context: context,
    builder: (_) => _DialogoMeta(actual: actual),
  );
  if (r == null || !context.mounted) return;
  final messenger = ScaffoldMessenger.of(context);
  final repo = ref.read(metasRepoProvider);
  try {
    if (actual == null) {
      await repo.crear(r);
    } else {
      await repo.actualizar(actual.id, r);
    }
  } catch (e) {
    _avisar(messenger, errorLegible(e, accion: 'guardarla'));
    return;
  }
  ref.invalidate(metasCompraProvider);
}

class _DialogoMeta extends ConsumerStatefulWidget {
  const _DialogoMeta({this.actual});
  final MetaCompra? actual;

  @override
  ConsumerState<_DialogoMeta> createState() => _DialogoMetaState();
}

class _DialogoMetaState extends ConsumerState<_DialogoMeta> {
  late final _nombre = TextEditingController(text: widget.actual?.nombre ?? '');
  late final _monto = TextEditingController(
      text: widget.actual == null ? '' : widget.actual!.monto.toStringAsFixed(2));
  late DateTime? _fecha = widget.actual?.fechaMeta;
  late String? _cuentaId = widget.actual?.cuentaId;
  String? _error;

  @override
  void dispose() {
    _nombre.dispose();
    _monto.dispose();
    super.dispose();
  }

  void _listo() {
    final monto = montoDeCampo(_monto.text);
    if (_nombre.text.trim().isEmpty || monto == null) {
      setState(() => _error = 'Pon qué quieres comprar y cuánto cuesta.');
      return;
    }
    Navigator.pop(
      context,
      filaMeta(
        nombre: _nombre.text,
        monto: monto,
        fechaMeta: _fecha,
        cuentaId: _cuentaId,
        icono: widget.actual?.icono ?? 'meta',
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cuentas = (ref.watch(cuentasFinProvider).valueOrNull ?? const <Cuenta>[])
        .where((c) => !c.archivada || c.id == _cuentaId)
        .toList();
    final hoy = hoyLima();
    return AlertDialog(
      title: Text(widget.actual == null ? 'Nueva meta de compra' : 'Editar meta'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: _nombre,
              autofocus: widget.actual == null,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(labelText: '¿Qué quieres comprar?'),
            ),
            TextField(
              controller: _monto,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
              decoration:
                  const InputDecoration(labelText: '¿Cuánto cuesta?', prefixText: 'S/ '),
            ),
            const SizedBox(height: 8),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.event),
              title: Text(_fecha == null
                  ? 'Sin fecha'
                  : 'Para el ${fechaMetaCorta(_fecha!)} de ${_fecha!.year}'),
              trailing: _fecha == null
                  ? null
                  : IconButton(
                      tooltip: 'Quitar fecha',
                      icon: const Icon(Icons.close),
                      onPressed: () => setState(() => _fecha = null),
                    ),
              onTap: () async {
                final f = await showDatePicker(
                  context: context,
                  initialDate: _fecha ?? DateTime(hoy.year, hoy.month + 3, hoy.day),
                  firstDate: hoy,
                  lastDate: DateTime(hoy.year + 10),
                );
                if (f != null) setState(() => _fecha = f);
              },
            ),
            DropdownButtonFormField<String?>(
              initialValue: _cuentaId,
              decoration: const InputDecoration(
                  labelText: '¿Dónde lo guardas?',
                  helperText: 'Lo apartado sigue en esa cuenta; solo se reserva.'),
              items: [
                const DropdownMenuItem(value: null, child: Text('En ninguna en especial')),
                for (final c in cuentas)
                  DropdownMenuItem(value: c.id, child: Text(c.nombre)),
              ],
              onChanged: (v) => setState(() => _cuentaId = v),
            ),
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(_error!, style: TextStyle(color: MatixColors.red)),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context), child: const Text('Cancelar')),
        FilledButton(onPressed: _listo, child: const Text('Guardar')),
      ],
    );
  }
}

/// Resumen chico para Finanzas: la meta más cercana a cumplirse.
class MetasResumenCard extends ConsumerWidget {
  const MetasResumenCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final metas = (ref.watch(metasCompraProvider).valueOrNull ?? const <MetaCompra>[])
        .where((m) => m.activa)
        .toList();
    void abrir() => Navigator.of(context)
        .push(MaterialPageRoute(builder: (_) => const MetasScreen()));
    if (metas.isEmpty) {
      return Card(
        child: ListTile(
          leading: const Icon(Icons.flag_outlined),
          title: const Text('Metas de compra'),
          subtitle: const Text('Ahorra para algo que quieres, a tu ritmo.'),
          trailing: const Icon(Icons.chevron_right),
          onTap: abrir,
        ),
      );
    }
    final hoy = hoyLima();
    metas.sort((a, b) =>
        progresoMeta(b, hoy).fraccion.compareTo(progresoMeta(a, hoy).fraccion));
    final m = metas.first;
    final p = progresoMeta(m, hoy);
    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: abrir,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              AnilloAnimado(
                fraccion: p.fraccion,
                color: colorRitmo(p.ritmo),
                size: 44,
                grosor: 5,
                centro: Text('${(p.fraccion * 100).floor()}',
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                        metas.length == 1
                            ? m.nombre
                            : '${m.nombre} y ${metas.length - 1} más',
                        style: const TextStyle(fontWeight: FontWeight.w600)),
                    Text(textoRitmo(m, p, montoSoles),
                        style: TextStyle(fontSize: 12, color: colorRitmo(p.ritmo))),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right),
            ],
          ),
        ),
      ),
    );
  }
}
