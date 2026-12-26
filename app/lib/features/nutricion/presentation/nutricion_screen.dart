import '../../../widgets/estados.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/comandos/fechas_es.dart';
import '../../../core/movimiento.dart';
import '../../../theme/matix_colors.dart';
import '../../../widgets/pantalla_scroll.dart';
import '../domain/motivo_error.dart';
import '../domain/ayuda_metas.dart';
import '../domain/metas_dia.dart';
import '../domain/perfil.dart';
import '../domain/peso.dart';
import '../domain/registro.dart';
import '../domain/resumen_dia.dart';
import '../providers/nutricion_providers.dart';
import 'acciones_nutricion.dart';
import 'ajuste_card.dart';
import 'atajos_comida.dart';
import 'celebracion_nutricion.dart';
import 'habitos_nutricion.dart';
import 'nota_dia.dart';
import 'peso_screen.dart';
import 'plan_screen.dart';
import 'perfil_nutricion_screen.dart';
import 'widgets_nutricion.dart';

/// Nutrición — "Hoy" (docs/Nutricion.md, fase N1): kcal y macros contra la
/// meta, agua en vasos y las 4 comidas del día con su "+". Se puede ir a días
/// anteriores para revisar o corregir.
class NutricionScreen extends ConsumerStatefulWidget {
  const NutricionScreen({super.key, this.diaInicial});

  /// Día que se abre (día de Lima, como `hoyLima`); null = hoy. Lo usa la
  /// búsqueda para abrir el día de una comida.
  final DateTime? diaInicial;

  @override
  ConsumerState<NutricionScreen> createState() => _NutricionScreenState();
}

class _NutricionScreenState extends ConsumerState<NutricionScreen>
    with WidgetsBindingObserver {
  /// null = "hoy": sigue al día de Lima aunque la pantalla quede abierta
  /// pasada la medianoche (si no, lo de la mañana caía en el día de ayer).
  late DateTime? _diaElegido =
      widget.diaInicial == null || widget.diaInicial == hoyLima()
      ? null
      : widget.diaInicial;

  DateTime get _dia => _diaElegido ?? hoyLima();

  bool get _esHoy => _dia == hoyLima();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// Al volver a la app se redibuja: si cambió el día, "Hoy" ya es el nuevo.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) setState(() {});
  }

  void _moverDia(int delta) {
    final hoy = hoyLima();
    final nuevo = _dia.add(Duration(days: delta));
    if (nuevo.isAfter(hoy)) return;
    setState(() => _diaElegido = nuevo == hoy ? null : nuevo);
  }

  String _tituloDia() {
    final hoy = hoyLima();
    if (_dia == hoy) return 'Hoy';
    if (_dia == hoy.subtract(const Duration(days: 1))) return 'Ayer';
    return DateFormat('EEE d MMM', 'es').format(_dia);
  }

  Future<void> _refrescar() async {
    refrescarDia(ref, _dia);
    ref.invalidate(metasNutricionProvider);
    ref.invalidate(metasDeHoyProvider);
    await ref.read(resumenDiaProvider(_dia).future);
  }

  @override
  Widget build(BuildContext context) {
    final resumenAsync = ref.watch(resumenDiaProvider(_dia));
    final metas =
        ref
            .watch(_esHoy ? metasDeHoyProvider : metasNutricionProvider)
            .valueOrNull ??
        MetasNutricion.porDefecto;
    final perfil = ref.watch(perfilNutricionProvider).valueOrNull;

    return PantallaScroll(
      appBar: AppBar(
        title: const Text('Nutrición'),
        actions: [
          IconButton(
            tooltip: 'Plan de comidas',
            icon: const Icon(Icons.calendar_view_week),
            onPressed: () => Navigator.of(
              context,
            ).push(MaterialPageRoute(builder: (_) => const PlanScreen())),
          ),
          IconButton(
            tooltip: 'Peso',
            icon: const Icon(Icons.monitor_weight_outlined),
            onPressed: () => Navigator.of(
              context,
            ).push(MaterialPageRoute(builder: (_) => const PesoScreen())),
          ),
          IconButton(
            tooltip: 'Perfil y metas',
            icon: const Icon(Icons.tune),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const PerfilNutricionScreen()),
            ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => registrarComida(context, ref, dia: _dia),
        icon: const Icon(Icons.add),
        label: const Text('Registrar'),
      ),
      onRefresh: _refrescar,
      children: [
        Row(
          children: [
            IconButton(
              tooltip: 'Día anterior',
              icon: const Icon(Icons.chevron_left),
              onPressed: () => _moverDia(-1),
            ),
            Expanded(
              child: Text(
                _tituloDia(),
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            IconButton(
              tooltip: 'Día siguiente',
              icon: const Icon(Icons.chevron_right),
              onPressed: _esHoy ? null : () => _moverDia(1),
            ),
          ],
        ),
        if (perfil != null && !metas.calculada)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: TarjetaNutri(
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => const PerfilNutricionScreen(),
                ),
              ),
              child: Row(
                children: [
                  Icon(Icons.info_outline, color: MatixColors.accent),
                  SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'Completa tu perfil y tu peso para calcular tu meta real. '
                      'Mientras tanto uso una meta de referencia.',
                      style: TextStyle(fontSize: 13, height: 1.3),
                    ),
                  ),
                  Icon(Icons.chevron_right, color: MatixColors.muted),
                ],
              ),
            ),
          ),
        if (_esHoy) AtajosComida(dia: _dia),
        if (_esHoy) const TarjetaAjusteSemanal(),
        if (_esHoy) const _TarjetaPesarse(),
        resumenAsync.when(
          loading: () => const Padding(
            padding: EdgeInsets.only(top: 16),
            child: SizedBox(
              height: 4 * 84 + 16,
              child: Esqueleto(filas: 4, alto: 72),
            ),
          ),
          error: (e, _) => Padding(
            padding: const EdgeInsets.only(top: 60),
            child: Column(
              children: [
                Icon(Icons.error_outline, color: MatixColors.red, size: 40),
                const SizedBox(height: 12),
                Text(
                  'No pude cargar tu día. ${motivoError(e)}',
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 12),
                FilledButton(
                  onPressed: _refrescar,
                  child: const Text('Reintentar'),
                ),
              ],
            ),
          ),
          data: (r) => _Dia(resumen: r, metas: metas, dia: _dia),
        ),
      ],
    );
  }
}

class _Dia extends ConsumerWidget {
  const _Dia({required this.resumen, required this.metas, required this.dia});
  final ResumenDia resumen;
  final MetasNutricion metas;
  final DateTime dia;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = resumen.total;
    final vaso = ref.watch(perfilNutricionProvider).valueOrNull?.vasoMl ?? 250;
    final vasos = (resumen.aguaMl / vaso).floor();
    final metaVasos = (metas.aguaMl / vaso).ceil();
    final ajuste = dia == hoyLima()
        ? ref.watch(ajusteEntrenoHoyProvider).valueOrNull
        : null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TarjetaNutri(
          child: Column(
            children: [
              Row(
                children: [
                  AnilloKcal(kcal: t.kcal, meta: metas.kcal),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      children: [
                        BarraMeta(
                          etiqueta: 'Proteína',
                          valor: t.proteina,
                          meta: metas.proteina,
                          unidad: 'g',
                          color: MatixColors.purple,
                        ),
                        const SizedBox(height: 10),
                        BarraMeta(
                          etiqueta: 'Carbos',
                          valor: t.carbos,
                          meta: metas.carbos,
                          unidad: 'g',
                          color: MatixColors.teal,
                        ),
                        const SizedBox(height: 10),
                        BarraMeta(
                          etiqueta: 'Grasa',
                          valor: t.grasa,
                          meta: metas.grasa,
                          unidad: 'g',
                          color: MatixColors.pink,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  _textoKcal(t.kcal, metas.kcal),
                  style: TextStyle(fontSize: 12, color: MatixColors.muted),
                ),
              ),
              if (ajuste != null) ...[
                const SizedBox(height: 4),
                Row(
                  children: [
                    Icon(
                      Icons.fitness_center,
                      size: 14,
                      color: MatixColors.accent,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        ajuste.texto,
                        style: TextStyle(
                          fontSize: 12,
                          color: MatixColors.muted,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 12),
        _MetasDelDia(resumen: resumen, metas: metas, dia: dia),
        const SizedBox(height: 12),
        // Agua con un toque: toda la tarjeta suma un vaso.
        TarjetaNutri(
          onTap: () => agregarVaso(context, ref, dia),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Agua: ${resumen.aguaMl} de ${metas.aguaMl} ml',
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    Text(
                      '$vasos de $metaVasos vasos de $vaso ml',
                      style: TextStyle(fontSize: 12, color: MatixColors.muted),
                    ),
                    const SizedBox(height: 6),
                    VasosAgua(vasos: vasos, meta: metaVasos),
                  ],
                ),
              ),
              FilledButton.tonalIcon(
                onPressed: () => agregarVaso(context, ref, dia),
                icon: const Icon(Icons.add),
                label: Text('$vaso ml'),
              ),
            ],
          ),
        ),
        TarjetaHabitos(dia: dia),
        TarjetaNotaDia(dia: dia),
        const SizedBox(height: 8),
        for (final c in Comida.values)
          _SeccionComida(comida: c, resumen: resumen, dia: dia),
      ],
    );
  }

  String _textoKcal(double kcal, int meta) {
    final falta = meta - kcal;
    return switch (estadoKcal(kcal, meta)) {
      EstadoKcal.enRango => 'Vas en tu rango del día.',
      EstadoKcal.pasado => 'Te pasaste ${(-falta).round()} kcal de tu meta.',
      EstadoKcal.faltaMucho => 'Te faltan ${falta.round()} kcal.',
    };
  }
}

/// Menú de un registro (tocar o mantener presionado): borrar con deshacer.
Future<void> _opciones(
  BuildContext context,
  WidgetRef ref,
  RegistroComida r,
) async {
  final borrar = await showModalBottomSheet<bool>(
    context: context,
    backgroundColor: MatixColors.card,
    builder: (ctx) => SafeArea(
      child: ListTile(
        leading: Icon(Icons.delete_outline, color: MatixColors.red),
        title: Text('Borrar ${r.nombre}'),
        onTap: () => Navigator.pop(ctx, true),
      ),
    ),
  );
  if (borrar == true && context.mounted) {
    await borrarRegistroConDeshacer(
      context,
      ref,
      r,
      soloDia(ahoraLima(r.comidoEn)),
    );
  }
}

class _SeccionComida extends ConsumerWidget {
  const _SeccionComida({
    required this.comida,
    required this.resumen,
    required this.dia,
  });
  final Comida comida;
  final ResumenDia resumen;
  final DateTime dia;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final items = resumen.de(comida);
    final total = resumen.totalDe(comida);
    // "Lo mismo que ayer": solo si esta comida está vacía y ayer tuvo algo.
    final ayer = items.isEmpty
        ? ref
                  .watch(
                    resumenDiaProvider(dia.subtract(const Duration(days: 1))),
                  )
                  .valueOrNull
                  ?.de(comida) ??
              const <RegistroComida>[]
        : const <RegistroComida>[];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 14, 0, 2),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Text(
                comida.etiqueta.toUpperCase(),
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: MatixColors.muted,
                  letterSpacing: 0.8,
                ),
              ),
              const SizedBox(width: 8),
              if (items.isNotEmpty)
                Text(
                  '${total.kcal.round()} kcal · ${gTxt(total.proteina)} prot.',
                  style: TextStyle(fontSize: 12, color: MatixColors.muted),
                ),
              const Spacer(),
              if (items.isNotEmpty)
                PopupMenuButton<String>(
                  tooltip: 'Más opciones',
                  icon: Icon(Icons.more_horiz, color: MatixColors.muted),
                  onSelected: (_) => guardarComoComida(
                    context,
                    ref,
                    registros: items,
                    comida: comida,
                  ),
                  itemBuilder: (_) => const [
                    PopupMenuItem(
                      value: 'guardar',
                      child: Text('Guardar como comida'),
                    ),
                  ],
                ),
              IconButton(
                tooltip: 'Registrar en ${comida.etiqueta.toLowerCase()}',
                icon: Icon(Icons.add_circle_outline, color: MatixColors.accent),
                onPressed: () =>
                    registrarComida(context, ref, dia: dia, comida: comida),
              ),
            ],
          ),
        ),
        if (items.isEmpty && ayer.isNotEmpty)
          Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton.icon(
              onPressed: () => copiarRegistros(
                context,
                ref,
                origen: ayer,
                comida: comida,
                dia: dia,
              ),
              icon: const Icon(Icons.replay),
              label: Text(
                'Lo mismo que ayer: ${_resumenCorto(ayer)}',
                overflow: TextOverflow.ellipsis,
              ),
            ),
          )
        else if (items.isEmpty)
          // Vacío que invita: anotar esta comida en un toque.
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: () =>
                  registrarComida(context, ref, dia: dia, comida: comida),
              icon: const Icon(Icons.add),
              label: Text('Anotar ${comida.etiqueta.toLowerCase()}'),
            ),
          )
        else
          Material(
            color: MatixColors.card,
            borderRadius: BorderRadius.circular(12),
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                for (final (i, r) in items.indexed)
                  Aparecer(
                    orden: i,
                    child: ListTile(
                      dense: true,
                      onTap: () => _opciones(context, ref, r),
                      onLongPress: () => _opciones(context, ref, r),
                      title: Text(r.nombre),
                      subtitle: r.descripcionPorcion.isEmpty
                          ? null
                          : Text(
                              r.descripcionPorcion,
                              style: TextStyle(color: MatixColors.muted),
                            ),
                      trailing: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(
                            '${r.macros.kcal.round()} kcal',
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                          Text(
                            '${gTxt(r.macros.proteina)} prot.',
                            style: TextStyle(
                              fontSize: 11,
                              color: MatixColors.muted,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

/// "Avena, plátano (420 kcal)".
String _resumenCorto(List<RegistroComida> rs) {
  final nombres = rs.map((r) => r.nombre.split(' ').first).take(3).join(', ');
  final mas = rs.length > 3 ? '...' : '';
  final kcal = rs.fold<double>(0, (a, r) => a + r.macros.kcal).round();
  return '$nombres$mas ($kcal kcal)';
}

/// "Hoy toca pesarte" (lunes o 7 días sin pesarte), con un toque.
class _TarjetaPesarse extends ConsumerWidget {
  const _TarjetaPesarse();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pesos = ref.watch(pesosProvider).valueOrNull;
    if (pesos == null || !tocaPesarse(pesos, hoyLima())) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TarjetaNutri(
        onTap: () => registrarPeso(context, ref),
        child: Row(
          children: [
            Icon(Icons.monitor_weight_outlined, color: MatixColors.accent),
            const SizedBox(width: 12),
            const Expanded(
              child: Text(
                'Hoy toca pesarte. Mejor en la mañana, en ayunas.',
                style: TextStyle(fontSize: 13, height: 1.3),
              ),
            ),
            FilledButton.tonal(
              onPressed: () => registrarPeso(context, ref),
              child: const Text('Anotar'),
            ),
          ],
        ),
      ),
    );
  }
}

/// Metas del día en anillos (proteína, agua y verduras si las sigues), la
/// racha y, cuando cumples todo, la mascota celebrando.
class _MetasDelDia extends ConsumerWidget {
  const _MetasDelDia({
    required this.resumen,
    required this.metas,
    required this.dia,
  });
  final ResumenDia resumen;
  final MetasNutricion metas;
  final DateTime dia;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final perfil = ref.watch(perfilNutricionProvider).valueOrNull;
    final cat = ref.watch(catalogoPorIdProvider).valueOrNull ?? const {};
    final metaVerduras = perfil?.metaVerduras;
    final t = resumen.total;
    final c = cumplimientoDia(resumen, metas, cat, metaVerduras: metaVerduras);
    final esHoy = dia == hoyLima();
    final historial = esHoy
        ? ref.watch(historialNutricionProvider).valueOrNull
        : null;
    // Los días pasados se miden con la meta base (sin el ajuste de entreno
    // de hoy).
    final base = ref.watch(metasNutricionProvider).valueOrNull ?? metas;
    final racha = historial == null
        ? null
        : textoRacha(rachaNutricion(historial, base, dia));
    if (esHoy && c.todo) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (context.mounted) celebrarMetasDeHoy(context, dia);
      });
    }
    final catalogo = ref.watch(catalogoNutricionProvider).valueOrNull;
    final sugerencia = !esHoy || historial == null || catalogo == null
        ? null
        : sugerenciaProteina(
            proteinaHoy: t.proteina,
            metaProteina: metas.proteina,
            historial: historial,
            catalogo: catalogo,
            ahora: DateTime.now().toUtc(),
          );
    final semana = historial == null
        ? null
        : resumenSemana(historial, base, dia);

    return TarjetaNutri(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              AnilloMeta(
                etiqueta: 'Proteína',
                valor: t.proteina,
                meta: metas.proteina,
                texto: '${t.proteina.round()} g',
                color: MatixColors.purple,
              ),
              AnilloMeta(
                etiqueta: 'Agua',
                valor: resumen.aguaMl.toDouble(),
                meta: metas.aguaMl,
                texto: litros(resumen.aguaMl),
                color: MatixColors.accent,
              ),
              if (metaVerduras != null)
                AnilloMeta(
                  etiqueta: 'Verduras',
                  valor: verdurasDelDia(resumen.registros, cat).toDouble(),
                  meta: metaVerduras,
                  texto:
                      '${verdurasDelDia(resumen.registros, cat)}/$metaVerduras',
                  color: MatixColors.green,
                ),
            ],
          ),
          if (sugerencia != null) ...[
            const SizedBox(height: 10),
            Text(sugerencia.texto, style: const TextStyle(height: 1.3)),
            if (sugerencia.ideas.isNotEmpty)
              Wrap(
                spacing: 6,
                children: [
                  for (final i in sugerencia.ideas)
                    ActionChip(
                      avatar: Icon(
                        Icons.add,
                        size: 16,
                        color: MatixColors.accent,
                      ),
                      label: Text(i.atajo.alimento.nombre),
                      onPressed: () => usarAtajo(
                        context,
                        ref,
                        atajo: i.atajo,
                        comida: comidaPorHora(ahoraLima()),
                        dia: dia,
                      ),
                    ),
                ],
              ),
          ],
          if (racha != null) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                Icon(
                  Icons.local_fire_department_outlined,
                  size: 16,
                  color: MatixColors.amber,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    racha,
                    style: TextStyle(fontSize: 12, color: MatixColors.muted),
                  ),
                ),
              ],
            ),
          ],
          if (historial != null) ...[
            const SizedBox(height: 10),
            _PuntosSemana(puntos: puntosSemana(historial, base, dia)),
          ],
          if (semana != null) ...[
            const SizedBox(height: 6),
            Text(
              semana.texto(metas),
              style: TextStyle(fontSize: 12, color: MatixColors.muted),
            ),
          ],
        ],
      ),
    );
  }
}

/// Siete puntos, uno por día: verde si cumpliste, contorno si registraste
/// sin cumplir, tenue si no registraste.
class _PuntosSemana extends StatelessWidget {
  const _PuntosSemana({required this.puntos});
  final List<({DateTime dia, bool? cumplido})> puntos;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        for (final (i, p) in puntos.indexed)
          Column(
            children: [
              TweenAnimationBuilder<double>(
                tween: Tween(begin: 0, end: 1),
                duration: duracionMov(
                  context,
                  MovMatix.media + MovMatix.escalon * i,
                ),
                curve: MovMatix.resorte,
                builder: (_, v, child) =>
                    Transform.scale(scale: v, child: child),
                child: Container(
                  width: 14,
                  height: 14,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: p.cumplido == true ? MatixColors.green : null,
                    border: Border.all(
                      width: 2,
                      color: p.cumplido == null
                          ? MatixColors.muted.withValues(alpha: 0.35)
                          : MatixColors.green,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                inicialDia(p.dia),
                style: TextStyle(fontSize: 10, color: MatixColors.muted),
              ),
            ],
          ),
      ],
    );
  }
}
