/// Bloques de la nueva Hoy (docs/Revision_Apartados.md §1): la franja
/// "Lo importante hoy" y "Tu día en números".
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/areas_visibles.dart';
import '../../../core/movimiento.dart';
import '../../../core/notificaciones_service.dart';
import '../../../theme/area_colors.dart';
import '../../../theme/matix_colors.dart';
import '../../../widgets/animados.dart';
import '../../avisos/presentation/bandeja_screen.dart';
import '../../cuerpo/presentation/cuerpo_screen.dart';
import '../../ejercicio/providers/ejercicio_providers.dart';
import '../domain/hoy.dart' show gastadoHoy;
import '../../finanzas/presentation/finanzas_screen.dart';
import '../../finanzas/presentation/formato_finanzas.dart';
import '../../finanzas/providers/movimientos_providers.dart';
import '../../nutricion/domain/registro.dart';
import '../../nutricion/providers/nutricion_providers.dart';
import '../domain/aviso_hoy.dart';
import '../providers/avisos_hoy_providers.dart';

/// Color e ícono de cada área de aviso.
extension AreaAvisoEstilo on AreaAviso {
  Color get color => switch (this) {
    AreaAviso.tareas || AreaAviso.agenda => AreaMatix.tareas.fg,
    AreaAviso.plata => AreaMatix.finanzas.fg,
    AreaAviso.comida => AreaMatix.nutricion.fg,
    AreaAviso.entreno => colorEntreno,
    AreaAviso.sueno => MatixColors.purple,
    AreaAviso.metas => MatixColors.moradoFuerte,
  };

  IconData get icono => switch (this) {
    AreaAviso.tareas => Icons.check_circle_outline,
    AreaAviso.agenda => Icons.calendar_today_outlined,
    AreaAviso.plata => Icons.account_balance_wallet_outlined,
    AreaAviso.comida => Icons.restaurant_outlined,
    AreaAviso.entreno => Icons.fitness_center_outlined,
    AreaAviso.sueno => Icons.bedtime_outlined,
    AreaAviso.metas => Icons.flag_outlined,
  };
}

BoxDecoration _cajaSuave() => BoxDecoration(
  color: MatixColors.card,
  borderRadius: BorderRadius.circular(16),
  border: Border.all(color: MatixColors.hairline),
  boxShadow: MatixColors.esOscuro
      ? null
      : [
          BoxShadow(
            color: MatixColors.shadowSoft,
            blurRadius: 14,
            offset: const Offset(0, 4),
          ),
        ],
);

/// Corre la acción de un aviso: la del área, o abrir su ruta.
Future<void> accionarAviso(
  BuildContext context,
  WidgetRef ref,
  AvisoHoy a,
) async {
  Tacto.ligero();
  final f = a.alAccionar;
  if (f == null) {
    ref.read(notificacionesServiceProvider).abrirPayload(a.ruta ?? 'hoy');
    return;
  }
  try {
    await f();
    Tacto.exito();
  } catch (_) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No pude hacerlo. Intenta de nuevo.')),
      );
    }
  }
  ref.invalidate(avisosHoyProvider);
}

/// "Lo importante hoy": hasta 3 avisos con acción en un toque. Si no hay
/// ninguno, no ocupa lugar.
class LoImportanteHoy extends ConsumerWidget {
  const LoImportanteHoy({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Filtra también aquí: el descarte es inmediato (el Dismissible debe
    // salir del árbol ya), mientras la lista completa se recalcula.
    final fuera = ref.watch(descartadosHoyProvider).valueOrNull ?? const {};
    final avisos = [
      for (final a in ref.watch(avisosHoyProvider).valueOrNull ?? const [])
        if (!(a.descartable && fuera.contains(a.id))) a,
    ];
    if (avisos.isEmpty) return const SizedBox.shrink();
    final visibles = avisos.take(kMaxAvisosHoy).toList();
    final mas = avisos.length - visibles.length;
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 8, left: 2),
            child: Text(
              'LO IMPORTANTE HOY',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.8,
                color: MatixColors.muted,
              ),
            ),
          ),
          Container(
            decoration: _cajaSuave(),
            clipBehavior: Clip.antiAlias,
            child: AnimatedSize(
              duration: duracionMov(context, MovMatix.media),
              curve: MovMatix.curva,
              alignment: Alignment.topCenter,
              child: Column(
                children: [
                  for (final (i, a) in visibles.indexed)
                    Aparecer(
                      key: ValueKey(a.id),
                      orden: i,
                      child: _FilaAviso(
                        aviso: a,
                        ultima: i == visibles.length - 1 && mas <= 0,
                      ),
                    ),
                  if (mas > 0)
                    InkWell(
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => const BandejaAvisosScreen(),
                        ),
                      ),
                      child: Container(
                        constraints: const BoxConstraints(minHeight: 44),
                        alignment: Alignment.centerLeft,
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        child: Text(
                          mas == 1 ? 'y 1 más' : 'y $mas más',
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                            color: MatixColors.accent,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _FilaAviso extends ConsumerWidget {
  const _FilaAviso({required this.aviso, required this.ultima});
  final AvisoHoy aviso;
  final bool ultima;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final a = aviso;
    final c = a.area.color;
    final fila = InkWell(
      onTap: () {
        Tacto.ligero();
        ref.read(notificacionesServiceProvider).abrirPayload(a.ruta ?? 'hoy');
      },
      child: Container(
        constraints: const BoxConstraints(minHeight: 56),
        padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
        decoration: BoxDecoration(
          border: ultima
              ? null
              : Border(bottom: BorderSide(color: MatixColors.hairline)),
        ),
        child: Row(
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: c.withValues(alpha: MatixColors.esOscuro ? 0.2 : 0.12),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(a.area.icono, size: 18, color: c),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    a.titulo,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w600,
                      color: MatixColors.text,
                    ),
                  ),
                  if (a.detalle.isNotEmpty)
                    Text(
                      a.detalle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12.5,
                        color: MatixColors.muted,
                      ),
                    ),
                ],
              ),
            ),
            if (a.accion != null) ...[
              const SizedBox(width: 8),
              FilledButton.tonal(
                onPressed: () => accionarAviso(context, ref, a),
                style: FilledButton.styleFrom(
                  minimumSize: const Size(0, 40),
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  backgroundColor: c.withValues(
                    alpha: MatixColors.esOscuro ? 0.22 : 0.14,
                  ),
                  foregroundColor: MatixColors.esOscuro
                      ? MatixColors.text
                      : Color.lerp(c, Colors.black, 0.25),
                  textStyle: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                child: Text(a.accion!),
              ),
            ],
          ],
        ),
      ),
    );
    if (!a.descartable) return fila;
    return Dismissible(
      key: ValueKey('descartar:${a.id}'),
      direction: DismissDirection.endToStart,
      background: Container(
        color: MatixColors.hairline,
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 18),
        child: Text(
          'Por hoy no',
          style: TextStyle(fontSize: 13, color: MatixColors.muted),
        ),
      ),
      onDismissed: (_) {
        final n = ref.read(descartadosHoyProvider.notifier);
        unawaited(n.descartar(a.id));
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              content: const Text('Listo, hoy no te lo muestro.'),
              action: SnackBarAction(
                label: 'Deshacer',
                onPressed: () => unawaited(n.deshacer(a.id)),
              ),
            ),
          );
      },
      child: fila,
    );
  }
}

/// "Tu día en números": Gastaste, Comida y Entreno, tocables.
class TuDiaEnNumeros extends ConsumerWidget {
  const TuDiaEnNumeros({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ocultas = ref.watch(areasOcultasProvider);
    final hoy = hoyLima();
    final movs = ocultas.contains(AreaMatix.finanzas)
        ? null
        : ref.watch(movimientosListProvider).valueOrNull;
    final comida = ocultas.contains(AreaMatix.nutricion)
        ? null
        : ref.watch(resumenDiaProvider(hoy)).valueOrNull;
    final entreno = ref.watch(entrenoDeHoyProvider).valueOrNull;

    void abrir(Widget w) =>
        Navigator.of(context).push(rutaDesdeTarjeta<void>(context, w));

    final cajas = <Widget>[
      if (movs != null)
        _Cajita(
          color: AreaMatix.finanzas.fg,
          icono: Icons.account_balance_wallet_outlined,
          titulo: 'Gastaste',
          numero: gastadoHoy(movs, hoy),
          formato: (v) => montoSoles(v.toDouble()),
          onTap: () => abrir(const FinanzasScreen()),
        ),
      if (comida != null)
        _Cajita(
          color: AreaMatix.nutricion.fg,
          icono: Icons.restaurant_outlined,
          titulo: 'Comida',
          numero: comida.total.kcal,
          formato: (v) =>
              '${NumberFormat.decimalPattern('es').format(v.round())} kcal',
          pie: '${(comida.aguaMl / 1000).toStringAsFixed(1)} L de agua',
          onTap: () => abrir(const CuerpoScreen(pestana: PestanaCuerpo.comida)),
          extra: _MasVaso(dia: hoy),
        ),
      if (entreno != null)
        _Cajita(
          color: colorEntreno,
          icono: Icons.fitness_center_outlined,
          titulo: 'Entreno',
          texto: entreno.hecho
              ? 'Hecho'
              : (entreno.toca ? 'Pendiente' : 'Descanso'),
          pie: entreno.hecho || !entreno.toca ? null : entreno.textoCorto,
          onTap: () =>
              abrir(const CuerpoScreen(pestana: PestanaCuerpo.entreno)),
        ),
    ];
    if (cajas.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 8, left: 2),
            child: Text(
              'TU DÍA EN NÚMEROS',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.8,
                color: MatixColors.muted,
              ),
            ),
          ),
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var i = 0; i < cajas.length; i++) ...[
                  if (i > 0) const SizedBox(width: 8),
                  Expanded(child: cajas[i]),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Cajita extends StatelessWidget {
  const _Cajita({
    required this.color,
    required this.icono,
    required this.titulo,
    required this.onTap,
    this.numero,
    this.formato,
    this.texto,
    this.pie,
    this.extra,
  });
  final Color color;
  final IconData icono;
  final String titulo;
  final VoidCallback onTap;
  final num? numero;
  final String Function(num)? formato;
  final String? texto;
  final String? pie;
  final Widget? extra;

  @override
  Widget build(BuildContext context) {
    final estilo = TextStyle(
      fontSize: 16,
      fontWeight: FontWeight.w700,
      color: color,
    );
    return Material(
      color: Colors.transparent,
      child: Ink(
        decoration: _cajaSuave().copyWith(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            stops: const [0, 0.7],
            colors: [
              color.withValues(alpha: MatixColors.esOscuro ? 0.16 : 0.10),
              MatixColors.card,
            ],
          ),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(icono, size: 15, color: color),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Text(
                        titulo,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          color: MatixColors.muted,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: numero != null
                      ? ContadorAnimado(
                          valor: numero!,
                          formato: formato!,
                          style: estilo,
                        )
                      : Text(texto ?? '', style: estilo),
                ),
                if (pie != null || extra != null) const Spacer(),
                if (pie != null || extra != null)
                  Row(
                    children: [
                      if (pie != null)
                        Expanded(
                          child: Text(
                            pie!,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11,
                              color: MatixColors.muted,
                            ),
                          ),
                        ),
                      if (extra != null) extra!,
                    ],
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// "+1 vaso" en un toque (el vaso del perfil de Nutrición).
class _MasVaso extends ConsumerWidget {
  const _MasVaso({required this.dia});
  final DateTime dia;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final vasoMl =
        ref.watch(perfilNutricionProvider).valueOrNull?.vasoMl ?? 250;
    return SizedBox(
      width: 36,
      height: 36,
      child: IconButton(
        tooltip: 'Sumar un vaso de agua',
        padding: EdgeInsets.zero,
        iconSize: 18,
        style: IconButton.styleFrom(
          backgroundColor: AreaMatix.nutricion.bg,
          foregroundColor: AreaMatix.nutricion.fg,
        ),
        icon: const Icon(Icons.add),
        onPressed: () async {
          Tacto.ligero();
          try {
            await ref
                .read(nutricionRepoProvider)
                .agregarAgua(
                  vasoMl,
                  instanteParaRegistro(
                    Comida.snack,
                    dia,
                    DateTime.now().toUtc(),
                  ),
                );
            refrescarDia(ref, dia);
          } catch (_) {
            if (context.mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('No pude sumar el vaso.')),
              );
            }
          }
        },
      ),
    );
  }
}
