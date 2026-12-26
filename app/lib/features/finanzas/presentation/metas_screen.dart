import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../widgets/refresco_matix.dart';
import 'package:intl/intl.dart';

import '../../../core/movimiento.dart' show Aparecer, Tacto;
import '../../../theme/matix_colors.dart';
import '../../../theme/matix_spacing.dart';
import '../../../widgets/animados.dart';
import '../../../widgets/estados.dart';
import '../../../widgets/matix_personaje.dart';
import '../application/metas_acciones.dart';
import '../domain/captura_rapida.dart' show montoDeCampo;
import '../domain/catalogo_finanzas.dart';
import '../domain/metas.dart';
import '../domain/movimiento.dart';
import '../providers/movimientos_providers.dart';
import 'captura_rapida_finanzas.dart' show hoyLima;
import 'formato_finanzas.dart';
import '../../metas/presentation/porques_ligados.dart';

/// Verde del boceto "Meta de compra" (degradado de la tarjeta).
const _verdeOscuro = Color(0xFF17703A);
const _verdeClaro = Color(0xFF2FA463);

/// Color del ritmo de una meta.
Color colorRitmo(RitmoMeta r) => switch (r) {
  RitmoMeta.lista || RitmoMeta.comprada => MatixColors.green,
  RitmoMeta.atrasada => MatixColors.amber,
  RitmoMeta.vencida => MatixColors.red,
  _ => MatixColors.accent,
};

String _soles(num v) => montoSoles(v.toDouble());

/// Lo libre de la cuenta de [m] para apartar: saldo − lo apartado ahí. null
/// si la meta no tiene cuenta o los saldos aún no cargan.
double? libreParaMeta(WidgetRef ref, MetaCompra m) {
  final id = m.cuentaId;
  if (id == null) return null;
  final saldo = ref.read(saldosSolesProvider)[id];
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
    // Saldos y apartados vivos para validar lo libre al apartar.
    ref.watch(saldosCuentasProvider);
    ref.watch(apartadoCuentasProvider);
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
              ejemplo: 'Por ejemplo: laptop nueva, S/ 3,500 para marzo.',
              accion: 'Crear mi primera meta',
              onAccion: () => editarMeta(context, ref),
            );
          }
          final activas = metas.where((m) => m.activa).toList();
          final otras = metas.where((m) => !m.activa).toList();
          return RefrescoMatix(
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
                  Text('Compradas o en pausa',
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

void abrirMeta(BuildContext context, MetaCompra m) => Navigator.of(context)
    .push(MaterialPageRoute(builder: (_) => MetaDetalleScreen(metaId: m.id)));

class TarjetaMeta extends ConsumerWidget {
  const TarjetaMeta({super.key, required this.meta, required this.hoy});
  final MetaCompra meta;
  final DateTime hoy;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final m = meta;
    final p = progresoMeta(m, hoy);
    final color = colorRitmo(p.ritmo);
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => abrirMeta(context, m),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  AnilloAnimado(
                    valor: p.fraccion,
                    color: color,
                    size: 64,
                    grosor: 7,
                    child: Text('${(p.fraccion * 100).floor()} %',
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
                        if (m.fechaMeta != null)
                          Text('para el ${fechaMetaCorta(m.fechaMeta!)}',
                              style: TextStyle(
                                  fontSize: 12, color: MatixColors.muted)),
                        const SizedBox(height: 4),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.baseline,
                          textBaseline: TextBaseline.alphabetic,
                          children: [
                            ContadorAnimado(
                                valor: m.apartado,
                                formato: _soles,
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
                    : FilledButton.tonal(
                        onPressed: () => aportar(context, ref, m),
                        child: const Text('Apartar'),
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FilaMetaCerrada extends StatelessWidget {
  const _FilaMetaCerrada({required this.meta});
  final MetaCompra meta;

  @override
  Widget build(BuildContext context) {
    final comprada = meta.estado == EstadoMeta.comprada;
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: Icon(
        comprada ? Icons.check_circle : Icons.pause_circle_outline,
        color: comprada ? MatixColors.green : MatixColors.muted,
      ),
      title: Text(meta.nombre),
      subtitle: Text(comprada ? 'Comprada' : 'En pausa'),
      trailing: Text(montoSoles(meta.monto)),
      onTap: () => abrirMeta(context, meta),
    );
  }
}

// ── Detalle (boceto "Meta de compra", fila 6) ─────────────────────────────

class MetaDetalleScreen extends ConsumerWidget {
  const MetaDetalleScreen({super.key, required this.metaId});
  final String metaId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(metasCompraProvider);
    ref.watch(saldosCuentasProvider);
    ref.watch(apartadoCuentasProvider);
    final metas = async.valueOrNull;
    MetaCompra? m;
    for (final x in metas ?? const <MetaCompra>[]) {
      if (x.id == metaId) m = x;
    }
    if (m == null) {
      return Scaffold(
        appBar: AppBar(),
        body: async.isLoading
            ? const Esqueleto(filas: 3)
            : async.hasError
                ? EstadoError(
                    texto: 'No pude cargar la meta. Revisa tu internet.',
                    onReintentar: () => ref.invalidate(metasCompraProvider),
                  )
                : const Center(child: Text('Esa meta ya no existe.')),
      );
    }
    final meta = m;
    final hoy = hoyLima();
    final p = progresoMeta(meta, hoy);
    final cuentas = ref.watch(cuentasFinProvider).valueOrNull ?? const <Cuenta>[];
    String nombreCuenta = 'Ninguna en especial';
    for (final c in cuentas) {
      if (c.id == meta.cuentaId) nombreCuenta = c.nombre;
    }
    final aviso = switch (p.ritmo) {
      RitmoMeta.bien || RitmoMeta.atrasada => 'Cada semana',
      RitmoMeta.sinFecha => 'Cuando juntes todo',
      RitmoMeta.vencida || RitmoMeta.lista => 'Ya te avisé',
      _ => 'No',
    };
    final ultimos = meta.aportes.reversed.take(6).toList();
    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(meta.nombre),
            Text(
              meta.fechaMeta == null
                  ? 'Meta de compra'
                  : 'Meta de compra · para el ${fechaMetaCorta(meta.fechaMeta!)}',
              style: TextStyle(fontSize: 12, color: MatixColors.muted),
            ),
          ],
        ),
        actions: [
          PopupMenuButton<String>(
            tooltip: 'Más',
            onSelected: (a) => _accion(context, ref, meta, a),
            itemBuilder: (_) => [
              if (meta.activa) ...[
                const PopupMenuItem(value: 'editar', child: Text('Editar')),
                if (meta.apartado > 0)
                  const PopupMenuItem(value: 'sacar', child: Text('Sacar de la meta')),
                const PopupMenuItem(value: 'comprar', child: Text('Ya la compré')),
                const PopupMenuItem(value: 'dejar', child: Text('Ponerla en pausa')),
              ] else if (meta.estado == EstadoMeta.archivada)
                const PopupMenuItem(value: 'retomar', child: Text('Retomarla')),
              const PopupMenuItem(value: 'borrar', child: Text('Borrar meta')),
            ],
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
        children: [
          Aparecer(
            child: Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(22),
                gradient: const LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [_verdeOscuro, _verdeClaro],
                ),
                boxShadow: [
                  BoxShadow(
                    color: _verdeOscuro.withValues(alpha: 0.25),
                    blurRadius: 24,
                    offset: const Offset(0, 10),
                  ),
                ],
              ),
              // merge: hereda la letra de la app (un DefaultTextStyle con un
              // TextStyle suelto la reemplaza por la del sistema).
              child: DefaultTextStyle.merge(
                style: const TextStyle(color: Colors.white),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Llevas apartado',
                        style: TextStyle(fontSize: 13, color: Colors.white70)),
                    const SizedBox(height: 2),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.baseline,
                      textBaseline: TextBaseline.alphabetic,
                      children: [
                        ContadorAnimado(
                          valor: meta.apartado,
                          formato: _soles,
                          style: const TextStyle(
                              fontSize: 34,
                              fontWeight: FontWeight.w700,
                              letterSpacing: -1,
                              color: Colors.white),
                        ),
                        const SizedBox(width: 6),
                        Text('de ${montoSoles(meta.monto)}',
                            style: const TextStyle(
                                fontSize: 15, color: Colors.white70)),
                      ],
                    ),
                    const SizedBox(height: 10),
                    BarraAnimada(
                      valor: p.fraccion,
                      color: Colors.white,
                      fondo: Colors.white24,
                      alto: 10,
                    ),
                    const SizedBox(height: 10),
                    Text(_ritmoLargo(meta, p),
                        style: const TextStyle(fontSize: 14, color: Colors.white)),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 14),
          if (p.ritmo == RitmoMeta.lista)
            FilledButton.icon(
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
              onPressed: () => comprar(context, ref, meta),
              icon: const Icon(Icons.shopping_bag_outlined),
              label: const Text('Ya la compré'),
            )
          else if (meta.activa) ...[
            Aparecer(
              orden: 1,
              child: Row(
                children: [
                  for (final n in const [50, 100, 200]) ...[
                    if (n != 50) const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton(
                        key: Key('meta-aporte-$n'),
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size.fromHeight(48),
                          foregroundColor: _verdeOscuro,
                          backgroundColor: _verdeOscuro.withValues(alpha: 0.08),
                          side: BorderSide(color: _verdeOscuro.withValues(alpha: 0.3)),
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14)),
                          textStyle: const TextStyle(
                              fontSize: 15, fontWeight: FontWeight.w700),
                        ),
                        onPressed: () => aportarMonto(context, ref, meta, n.toDouble()),
                        child: Text('+ S/ $n'),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 4),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  onPressed: () =>
                      aportar(context, ref, meta, origen: OrigenAporte.ahorro),
                  child: const Text('Me ahorré algo'),
                ),
                TextButton(
                  onPressed: () => aportar(context, ref, meta),
                  child: const Text('Otro monto'),
                ),
              ],
            ),
          ],
          const SizedBox(height: 8),
          Card(
            child: Column(
              children: [
                _FilaDato('Por qué la quiero',
                    meta.nota.isEmpty ? 'Ponle un motivo' : meta.nota,
                    onTap: () => editarMeta(context, ref, actual: meta)),
                const Divider(height: 1),
                _FilaDato('Se aparta en', nombreCuenta,
                    onTap: () => editarMeta(context, ref, actual: meta)),
                const Divider(height: 1),
                _FilaDato('Te aviso', aviso),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Text('ÚLTIMOS APORTES',
              style: TextStyle(
                  fontSize: 12,
                  letterSpacing: 0.6,
                  fontWeight: FontWeight.w600,
                  color: MatixColors.muted)),
          const SizedBox(height: 8),
          if (ultimos.isEmpty)
            Text('Todavía nada. Empieza con lo que puedas, hasta S/ 10 suma.',
                style: TextStyle(color: MatixColors.muted))
          else
            Card(
              child: Column(
                children: [
                  for (final (i, a) in ultimos.indexed) ...[
                    if (i > 0) const Divider(height: 1),
                    _FilaAporte(aporte: a, cuenta: nombreCuenta),
                  ],
                ],
              ),
            ),
          const SizedBox(height: 20),
          // Mis porqués ligados a esta meta y los de la plata (METAS).
          PorquesLigados(finMetaId: meta.id),
        ],
      ),
    );
  }
}

String _ritmoLargo(MetaCompra m, ProgresoMeta p) => switch (p.ritmo) {
  RitmoMeta.bien || RitmoMeta.atrasada =>
    'Te faltan ${montoSoles(m.falta)}. Apartando ${montoSoles(p.porSemana!)} '
        'por semana llegas a tiempo.',
  RitmoMeta.lista => 'Llegaste a tu meta. A disfrutarla.',
  RitmoMeta.comprada => 'Ya la compraste.',
  RitmoMeta.archivada => 'En pausa. Lo apartado quedó libre.',
  RitmoMeta.vencida =>
    'Se pasó la fecha y te faltan ${montoSoles(m.falta)}. Ponle otra fecha.',
  RitmoMeta.sinFecha =>
    'Te faltan ${montoSoles(m.falta)}. Ponle fecha y te digo cuánto por semana.',
};

class _FilaDato extends StatelessWidget {
  const _FilaDato(this.etiqueta, this.valor, {this.onTap});
  final String etiqueta;
  final String valor;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              Expanded(
                child: Text(etiqueta,
                    style: TextStyle(fontSize: 14, color: MatixColors.muted)),
              ),
              Flexible(
                child: Text(valor,
                    textAlign: TextAlign.end,
                    style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FilaAporte extends StatelessWidget {
  const _FilaAporte({required this.aporte, required this.cuenta});
  final AporteMeta aporte;
  final String cuenta;

  @override
  Widget build(BuildContext context) {
    final a = aporte;
    final dia = toBeginningOfSentenceCase(
        DateFormat('EEE d MMM', 'es').format(a.fecha).replaceAll('.', ''));
    final que = a.origen == OrigenAporte.ahorro
        ? (a.nota.isEmpty ? 'Algo que no compraste' : a.nota)
        : (a.monto < 0 ? 'Sacaste' : cuenta);
    final saca = a.monto < 0;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Row(
        children: [
          Expanded(child: Text('$dia · $que', style: const TextStyle(fontSize: 14))),
          Text(
            '${saca ? '−' : '+'} ${montoSoles(a.monto.abs())}',
            style: TextStyle(
                fontWeight: FontWeight.w700,
                color: saca ? MatixColors.muted : MatixColors.green),
          ),
        ],
      ),
    );
  }
}

// ── Acciones ────────────────────────────────────────────────────────────────

void _avisar(ScaffoldMessengerState m, String t) =>
    m.showSnackBar(SnackBar(content: Text(t)));

Future<void> _accion(
    BuildContext context, WidgetRef ref, MetaCompra m, String accion) async {
  final repo = ref.read(metasRepoProvider);
  final messenger = ScaffoldMessenger.of(context);
  final nav = Navigator.of(context);
  try {
    switch (accion) {
      case 'sacar':
        return await aportar(context, ref, m, sacar: true);
      case 'comprar':
        return await comprar(context, ref, m);
      case 'editar':
        return await editarMeta(context, ref, actual: m);
      case 'dejar':
        await repo.actualizar(m.id, {'estado': EstadoMeta.archivada.name});
        _avisar(messenger, 'En pausa. Lo apartado quedó libre en tu cuenta.');
      case 'retomar':
        await repo.actualizar(m.id, {'estado': EstadoMeta.activa.name});
      case 'borrar':
        final ok = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: Text('¿Borrar la meta ${m.nombre}?'),
            content: Text(m.estado == EstadoMeta.comprada
                ? 'El gasto de la compra se queda en tus movimientos.'
                : 'Se borra con lo que apartaste. Tus saldos no cambian: '
                    'apartar nunca movió plata.'),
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
        Tacto.fuerte();
        if (nav.canPop()) nav.pop();
    }
  } catch (e) {
    _avisar(messenger, errorLegible(e));
  }
  ref.invalidate(metasCompraProvider);
}

/// Guarda un aporte (positivo) o una sacada (negativo, [sacar]) ya validado
/// y celebra si llegó. Es lo que usan los botones rápidos +50/+100/+200.
Future<void> aportarMonto(
  BuildContext context,
  WidgetRef ref,
  MetaCompra m,
  double valor, {
  OrigenAporte origen = OrigenAporte.cuenta,
  String nota = '',
  bool sacar = false,
}) async {
  final messenger = ScaffoldMessenger.of(context);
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
          nota: nota,
        );
  } catch (e) {
    _avisar(messenger, errorLegible(e));
    return;
  }
  ref.invalidate(metasCompraProvider);
  final total = m.apartado + monto;
  if (!sacar && total >= m.monto - 0.001) {
    if (context.mounted) {
      celebrar(context,
          texto: 'Lo lograste: juntaste ${montoSoles(m.monto)} para ${m.nombre}.');
    }
    return;
  }
  Tacto.exito();
  _avisar(
      messenger,
      sacar
          ? 'Listo, sacaste ${montoSoles(valor)} de ${m.nombre}.'
          : 'Bien ahí: +${montoSoles(valor)}. Vas '
              '${(total / m.monto * 100).floor()} % del camino.');
}

/// Apartar (o sacar) con monto a elección: el sugerido para ir al día ya
/// viene escrito. [origen] ahorro = un gasto que no hiciste.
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
                  const InputDecoration(hintText: 'No pedí delivery, un taxi…'),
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
  final valor = montoDeCampo(ctrl.text);
  if (valor == null) {
    _avisar(ScaffoldMessenger.of(context), 'Pon un monto mayor que 0.');
    return;
  }
  await aportarMonto(context, ref, m, valor,
      origen: origen, nota: nota.text.trim(), sacar: sacar);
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
    celebrar(context,
        texto: 'Disfruta ${m.nombre}. Anoté ${montoSoles(precio)} como gasto.');
  }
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
  late final _porque = TextEditingController(text: widget.actual?.nota ?? '');
  late DateTime? _fecha = widget.actual?.fechaMeta;
  late String? _cuentaId = widget.actual?.cuentaId;
  String? _error;

  @override
  void dispose() {
    _nombre.dispose();
    _monto.dispose();
    _porque.dispose();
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
        nota: _porque.text,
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
            TextField(
              controller: _porque,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                  labelText: '¿Para qué la quieres? (opcional)'),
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

/// Resumen chico para la pantalla principal de Plata: las metas activas con
/// su anillo. Sin metas, invita a crear una.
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
    return Card(
      child: Column(
        children: [
          for (final m in metas.take(3))
            InkWell(
              onTap: () => abrirMeta(context, m),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                child: Builder(builder: (_) {
                  final p = progresoMeta(m, hoy);
                  return Row(
                    children: [
                      AnilloAnimado(
                        valor: p.fraccion,
                        color: colorRitmo(p.ritmo),
                        size: 44,
                        grosor: 5,
                        child: Text('${(p.fraccion * 100).floor()}',
                            style: const TextStyle(
                                fontSize: 12, fontWeight: FontWeight.w700)),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(m.nombre,
                                style: const TextStyle(fontWeight: FontWeight.w600)),
                            Text(textoRitmo(m, p, montoSoles),
                                style: TextStyle(
                                    fontSize: 12, color: colorRitmo(p.ritmo))),
                          ],
                        ),
                      ),
                    ],
                  );
                }),
              ),
            ),
          if (metas.length > 3)
            TextButton(onPressed: abrir, child: Text('Ver las ${metas.length}')),
        ],
      ),
    );
  }
}
