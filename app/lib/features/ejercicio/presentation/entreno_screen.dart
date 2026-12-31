import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/comandos/fechas_es.dart' show ahoraLima;
import '../../../core/movimiento.dart';
import '../../../theme/matix_colors.dart';
import '../../../widgets/animados.dart';
import '../../../widgets/estados.dart';
import '../../cuerpo/presentation/piezas_cuerpo.dart';
import '../application/acciones_entreno.dart';
import '../domain/entrenador.dart';
import '../domain/entreno_hoy.dart';
import '../domain/historial.dart';
import '../domain/plan_semanal.dart';
import '../domain/planes_listos.dart';
import '../domain/plantillas.dart';
import '../domain/progresiones.dart';
import '../domain/rutina.dart';
import '../providers/ejercicio_providers.dart';
import 'box_screen.dart';
import 'entreno_vivo_screen.dart';
import 'historial_screen.dart';
import 'hoy_entreno.dart';
import 'plan_screen.dart';
import 'progresiones_screen.dart';
import 'rutina_editor_screen.dart';
import 'tarjeta_entrenador.dart';
import 'widgets_entreno.dart';

/// Entreno suelto, con su barra (desde Mis metas, un aviso o la hoja Matix).
class EntrenoScreen extends StatelessWidget {
  const EntrenoScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Entreno')),
      body: const EntrenoTab(),
    );
  }
}

/// La pestaña Entreno de Cuerpo (sin Scaffold): qué haces hoy y cómo va tu
/// semana. Planes, rutinas e historial viven en [MasEntrenoScreen].
class EntrenoTab extends ConsumerStatefulWidget {
  const EntrenoTab({super.key});

  @override
  ConsumerState<EntrenoTab> createState() => _EntrenoTabState();
}

class _EntrenoTabState extends ConsumerState<EntrenoTab>
    with WidgetsBindingObserver {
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

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // La propuesta depende de la hora y del día: al volver, se recalcula.
    if (state == AppLifecycleState.resumed) {
      ref.read(ajustesHoyProvider.notifier).revisarDia();
      ref.invalidate(propuestaHoyProvider);
    }
  }

  @override
  Widget build(BuildContext context) {
    final hoy = ref.watch(propuestaHoyProvider);
    // Mantiene al día los avisos de "Hoy toca".
    ref.watch(entrenoDeHoyProvider);
    return RefreshIndicator(
      onRefresh: () async {
        refrescarEntreno(ref);
        await ref
            .read(propuestaHoyProvider.future)
            .then<void>((_) {}, onError: (_) {});
      },
      child: hoy.when(
        skipLoadingOnReload: true,
        loading: () => const Padding(
          padding: EdgeInsets.fromLTRB(16, 16, 16, 0),
          child: Esqueleto(filas: 3, alto: 150),
        ),
        error: (e, _) => ListView(
          children: [
            const SizedBox(height: 80),
            EstadoError(
              texto: 'No pude cargar tu entreno.',
              onReintentar: () => refrescarEntreno(ref),
            ),
          ],
        ),
        data: (h) {
          final p = h.propuesta;
          final hecho = h.hecha != null;
          return ListView(
            padding: EdgeInsets.fromLTRB(16, 16, 16, finDeLista(context)),
            children: [
              for (final (i, w) in [
                HeroeEntreno(h),
                if (!hecho && !p.descanso) const AjustesDeHoy(),
                if (!hecho && p.ejercicios.isNotEmpty) LoQueHaras(p),
                const TarjetaEntrenador(),
                TuSemana(h),
                const _MasEntreno(),
              ].indexed)
                Padding(
                  // El aviso del entrenador trae su propio aire: casi
                  // nunca aparece y no debe dejar un hueco.
                  padding: EdgeInsets.only(
                    top: i == 0 || w is TarjetaEntrenador ? 0 : 12,
                  ),
                  child: Aparecer(orden: i, child: w),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _MasEntreno extends ConsumerWidget {
  const _MasEntreno();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    void abrir(Widget w) =>
        Navigator.of(context).push<void>(MaterialPageRoute(builder: (_) => w));
    return Column(
      children: [
        FilaAcceso(
          icono: Icons.stairs_outlined,
          titulo: 'Tus metas y progresiones',
          detalle: 'Muscle-up, front lever, pino y lo que lleva a ellos',
          onTap: () => abrir(const ProgresionesScreen()),
        ),
        FilaAcceso(
          icono: Icons.insights_outlined,
          titulo: 'Historial y récords',
          onTap: () => abrir(const HistorialScreen()),
        ),
        FilaAcceso(
          icono: Icons.tune_rounded,
          titulo: 'Plan, rutinas y ajustes',
          detalle: 'Si prefieres armar tu semana a mano',
          onTap: () => abrir(const MasEntrenoScreen()),
        ),
      ],
    );
  }
}

/// Lo que no hace falta cada día: plan semanal fijo (opcional), rutinas,
/// tus números y ajustes.
class MasEntrenoScreen extends ConsumerWidget {
  const MasEntrenoScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final rutinas = ref.watch(rutinasProvider);
    final sinPlan =
        ref.watch(planSemanalProvider).valueOrNull?.vacioDeEntrenos ?? false;
    return Scaffold(
      appBar: AppBar(title: const Text('Plan, rutinas y ajustes')),
      body: rutinas.when(
        loading: () => const Esqueleto(filas: 5, alto: 72),
        error: (e, _) => EstadoError(
          texto: 'No pude cargar tus rutinas.',
          onReintentar: () => refrescarEntreno(ref),
        ),
        data: (rs) => ListView(
          padding: EdgeInsets.fromLTRB(16, 12, 16, finDeLista(context)),
          children: [
            if (sinPlan)
              const Aparecer(child: _PlanesListos())
            else
              const Aparecer(child: _Semana()),
            const TituloSeccion('Tus progresiones'),
            const Aparecer(orden: 1, child: _TarjetaProgresiones()),
            const SizedBox(height: 12),
            const Aparecer(orden: 2, child: _Accesos()),
            const SizedBox(height: 12),
            const Aparecer(orden: 3, child: _Numeros()),
            TituloSeccion(
              'Tus rutinas',
              accion: 'Nueva',
              onAccion: () => _nuevaRutina(context, ref),
            ),
            if (rs.isEmpty)
              Text(
                'Aún no tienes rutinas. Elige una plantilla o arma la tuya.',
                style: TextStyle(color: MatixColors.muted),
              ),
            for (final (i, r) in rs.indexed)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Aparecer(orden: 4 + i, child: _FilaRutina(r)),
              ),
            const TituloSeccion('Ajustes de Entreno'),
            const AjustesEntreno(),
          ],
        ),
      ),
    );
  }
}

Future<void> _nuevaRutina(BuildContext context, WidgetRef ref) async {
  final r = await Navigator.of(
    context,
  ).push<bool>(MaterialPageRoute(builder: (_) => const PlantillasScreen()));
  if (r == true) refrescarEntreno(ref);
}

/// Empieza el entreno de [rutina] (resuelve los niveles primero). En semana
/// suave sale con la mitad de series.
Future<void> empezarRutina(
  BuildContext context,
  WidgetRef ref,
  Rutina rutina,
) async {
  final suave = await ref
      .read(semanaSuaveProvider.future)
      .catchError((_) => false);
  if (!context.mounted) return;
  final niveles = await ref
      .read(nivelesProvider.future)
      .catchError((_) => <String, int>{});
  if (!context.mounted) return;
  if (rutina.ejercicios.isEmpty) {
    avisar(
      context,
      'Esta rutina no tiene ejercicios. Agrégale alguno primero.',
    );
    return;
  }
  final xs = ejerciciosResueltos(rutina, niveles);
  await Navigator.of(context).push(
    MaterialPageRoute(
      fullscreenDialog: true,
      builder: (_) => EntrenoVivoScreen(
        titulo: suave ? '${rutina.nombre} (suave)' : rutina.nombre,
        rutinaId: rutina.id,
        ejercicios: suave ? versionSuave(xs) : xs,
        enfoque: rutina.enfoque,
      ),
    ),
  );
}

/// Abre lo de hoy: el box del plan o la propuesta. Si ya entrenaste o toca
/// descansar, deja elegir.
Future<void> empezarLoDeHoy(BuildContext context, WidgetRef ref) async {
  final hoy = await ref.read(entrenoDeHoyProvider.future);
  if (!context.mounted) return;
  if (hoy.tipo == TipoEntreno.box && !hoy.hecho) {
    await Navigator.of(
      context,
    ).push(MaterialPageRoute(builder: (_) => const BoxScreen()));
    return;
  }
  EntrenoHoy? h;
  try {
    h = await ref.read(propuestaHoyProvider.future);
  } catch (_) {}
  if (!context.mounted) return;
  if (h != null && h.hecha == null && !h.propuesta.descanso) {
    await empezarPropuesta(context, h.propuesta);
    return;
  }
  await elegirYEmpezar(context, ref);
}

Future<void> elegirYEmpezar(BuildContext context, WidgetRef ref) async {
  final rutinas = await ref.read(rutinasProvider.future);
  final conBox = await ref.read(boxActivoProvider.future);
  if (!context.mounted) return;
  final elegida = await showModalBottomSheet<Object>(
    context: context,
    showDragHandle: true,
    builder: (ctx) => SafeArea(
      child: ListView(
        shrinkWrap: true,
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(20, 0, 20, 8),
            child: Text(
              '¿Qué entrenas?',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
            ),
          ),
          for (final r in rutinas)
            ListTile(
              leading: Icon(Icons.fitness_center, color: colorEntreno),
              title: Text(r.nombre),
              subtitle: Text(
                '${r.ejercicios.length} ejercicios · unos ${r.minutosEstimados} min',
              ),
              onTap: () => Navigator.pop(ctx, r),
            ),
          if (conBox)
            ListTile(
              leading: Icon(Icons.sports_mma_outlined, color: colorEntreno),
              title: const Text('Box'),
              subtitle: const Text('Temporizador de rounds'),
              onTap: () => Navigator.pop(ctx, 'box'),
            ),
          if (rutinas.isEmpty)
            ListTile(
              leading: const Icon(Icons.add),
              title: const Text('Elegir una plantilla'),
              onTap: () => Navigator.pop(ctx, 'plantillas'),
            ),
        ],
      ),
    ),
  );
  if (!context.mounted || elegida == null) return;
  if (elegida is Rutina) {
    await empezarRutina(context, ref, elegida);
  } else if (elegida == 'box') {
    await Navigator.of(
      context,
    ).push(MaterialPageRoute(builder: (_) => const BoxScreen()));
  } else if (elegida == 'plantillas') {
    await _nuevaRutina(context, ref);
  }
}

const _ambarOscuro = Color(0xFFB45309);

/// Sin plan: planes de calistenia listos según el nivel guardado. Cada uno
/// se activa con un toque y se cambia después en Plan semanal.
class _PlanesListos extends ConsumerStatefulWidget {
  const _PlanesListos();

  @override
  ConsumerState<_PlanesListos> createState() => _PlanesListosState();
}

class _PlanesListosState extends ConsumerState<_PlanesListos> {
  String? _activando;

  Future<void> _usar(PlanListo p) async {
    setState(() => _activando = p.clave);
    try {
      await usarPlanListo(ref, p);
      if (mounted) celebrar(context, texto: 'Tu semana quedó lista');
    } catch (e) {
      if (mounted) avisarError(context, e);
    } finally {
      if (mounted) setState(() => _activando = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cfg = ref.watch(configEjercicioProvider).valueOrNull;
    final planes = planesParaNivel(cfg?.bloque);
    return TarjetaEntreno(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Si prefieres un plan fijo',
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w700,
              color: MatixColors.text,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            cfg?.nivelTexto != null
                ? 'Es opcional: sin plan, cada día te propongo algo. Para tu nivel: ${cfg!.nivelTexto}'
                : 'Es opcional: sin plan, cada día te propongo algo distinto.',
            style: TextStyle(color: MatixColors.muted),
          ),
          for (final (i, p) in planes.indexed) ...[
            const SizedBox(height: 10),
            _OpcionPlan(
              plan: p,
              recomendado: i == 0,
              ocupado: _activando != null,
              activando: _activando == p.clave,
              onUsar: () => _usar(p),
            ),
          ],
          const SizedBox(height: 8),
          Wrap(
            spacing: 4,
            children: [
              TextButton(
                onPressed: _activando != null
                    ? null
                    : () => Navigator.of(context).push(
                        MaterialPageRoute(builder: (_) => const PlanScreen()),
                      ),
                child: const Text('Armar mi semana a mano'),
              ),
              TextButton(
                onPressed: _activando != null
                    ? null
                    : () => Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => const PlantillasScreen(),
                        ),
                      ),
                child: const Text('Ver plantillas'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _OpcionPlan extends StatelessWidget {
  const _OpcionPlan({
    required this.plan,
    required this.recomendado,
    required this.ocupado,
    required this.activando,
    required this.onUsar,
  });
  final PlanListo plan;
  final bool recomendado;
  final bool ocupado;
  final bool activando;
  final VoidCallback onUsar;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: recomendado
              ? colorEntreno
              : MatixColors.muted.withValues(alpha: 0.3),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (recomendado)
            Text(
              'PARA TU NIVEL',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.6,
                color: colorEntreno,
              ),
            ),
          Text(
            '${plan.nombre} · ${plan.diasPorSemana} días',
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: MatixColors.text,
            ),
          ),
          const SizedBox(height: 2),
          Text(plan.detalle, style: TextStyle(color: MatixColors.muted)),
          Text(
            plan.cuando,
            style: TextStyle(fontSize: 12, color: MatixColors.muted),
          ),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: recomendado
                ? FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: colorEntreno,
                    ),
                    onPressed: ocupado ? null : onUsar,
                    child: Text(activando ? 'Armando…' : 'Usar este plan'),
                  )
                : OutlinedButton(
                    onPressed: ocupado ? null : onUsar,
                    child: Text(activando ? 'Armando…' : 'Usar este plan'),
                  ),
          ),
        ],
      ),
    );
  }
}

class _Semana extends ConsumerWidget {
  const _Semana();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final plan =
        ref.watch(planSemanalProvider).valueOrNull ?? PlanSemanal.vacio;
    final dias = ref.watch(diasEntrenadosProvider).valueOrNull ?? const {};
    final rutinas = ref.watch(rutinasProvider).valueOrNull ?? const <Rutina>[];
    final hoy = diaDe(ahoraLima());
    final lunes = lunesDe(hoy);
    final desde = ref.watch(planDesdeProvider).valueOrNull;
    // Antes de activar el plan, el día no estaba planificado (no "faltó").
    bool antesDelPlan(DateTime d) => desde != null && d.isBefore(desde);
    final meta = plan.diasPorSemana == 0 ? 3 : plan.diasPorSemana;
    final semanas = semanasCumplidas(dias, meta, hoy);
    String? etiqueta(DiaPlan? d) {
      if (d == null) return null;
      Rutina? r;
      for (final x in rutinas) {
        if (x.id == d.rutinaId) r = x;
      }
      return etiquetaCortaDia(d, r?.nombre, r?.enfoque.name);
    }

    return TarjetaEntreno(
      onTap: () => Navigator.of(
        context,
      ).push(MaterialPageRoute(builder: (_) => const PlanScreen())),
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  plan.vacioDeEntrenos
                      ? 'Esta semana: sin plan'
                      : 'Esta semana',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: MatixColors.text,
                  ),
                ),
              ),
              Text(
                semanas > 0
                    ? 'Racha: $semanas ${semanas == 1 ? 'semana' : 'semanas'}'
                    : 'Editar plan',
                style: TextStyle(fontSize: 13, color: MatixColors.muted),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              for (var i = 0; i < 7; i++)
                _DiaCuadro(
                  inicial: inicialesDias[i],
                  hecho: dias.contains(lunes.add(Duration(days: i))),
                  planificado:
                      plan.delDia(i + 1) != null &&
                      !antesDelPlan(lunes.add(Duration(days: i))),
                  esHoy: i + 1 == hoy.weekday,
                  pasado: lunes.add(Duration(days: i)).isBefore(hoy),
                  etiqueta: etiqueta(plan.delDia(i + 1)),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _DiaCuadro extends StatelessWidget {
  const _DiaCuadro({
    required this.inicial,
    required this.hecho,
    required this.planificado,
    required this.esHoy,
    required this.pasado,
    this.etiqueta,
  });
  final String inicial;
  final bool hecho;
  final bool planificado;
  final bool esHoy;
  final bool pasado;
  final String? etiqueta;

  @override
  Widget build(BuildContext context) {
    final c = colorEntreno;
    final falto = pasado && planificado && !hecho;
    final fondo = hecho
        ? c
        : planificado
        ? fondoEntreno
        : MatixColors.cardHi;
    final tinta = hecho
        ? MatixColors.tintaSobre(c)
        : (falto ? MatixColors.muted : c);
    return Semantics(
      label:
          '$inicial: ${hecho
              ? 'entrenado'
              : planificado
              ? 'toca ${etiqueta ?? 'entreno'}${falto ? ', faltó' : ''}'
              : 'libre'}',
      excludeSemantics: true,
      child: Column(
        children: [
          Text(
            inicial,
            style: TextStyle(
              fontSize: 11,
              fontWeight: esHoy ? FontWeight.w800 : FontWeight.w400,
              color: esHoy ? c : MatixColors.muted,
            ),
          ),
          const SizedBox(height: 4),
          AnimatedContainer(
            duration: duracionMov(context, MovMatix.media),
            width: 38,
            height: 38,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: fondo,
              borderRadius: BorderRadius.circular(10),
              border: esHoy ? Border.all(color: c, width: 2) : null,
            ),
            child: hecho && (etiqueta == null || etiqueta!.isEmpty)
                ? Icon(Icons.check, size: 18, color: tinta)
                : FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 2),
                      child: Text(
                        etiqueta ?? '',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          color: tinta,
                          decoration: falto ? TextDecoration.lineThrough : null,
                        ),
                      ),
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

class _Numeros extends ConsumerWidget {
  const _Numeros();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final racha = ref.watch(rachaEntrenoProvider).valueOrNull ?? 0;
    final plan =
        ref.watch(planSemanalProvider).valueOrNull ?? PlanSemanal.vacio;
    final dias = ref.watch(diasEntrenadosProvider).valueOrNull ?? const {};
    final sesiones = ref.watch(sesionesProvider).valueOrNull ?? const [];
    final semana = entrenosDeLaSemana(dias, ahoraLima());
    final meta = plan.diasPorSemana == 0 ? 3 : plan.diasPorSemana;
    final nRecords = records(sesiones).length;
    Widget caja(Widget arriba, String abajo) => Expanded(
      child: TarjetaEntreno(
        onTap: () => Navigator.of(
          context,
        ).push(MaterialPageRoute(builder: (_) => const HistorialScreen())),
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
        child: Column(
          children: [
            SizedBox(height: 56, child: Center(child: arriba)),
            const SizedBox(height: 6),
            Text(
              abajo,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12, color: MatixColors.muted),
            ),
          ],
        ),
      ),
    );
    final grande = TextStyle(
      fontSize: 28,
      fontWeight: FontWeight.w800,
      color: MatixColors.text,
    );
    return Row(
      children: [
        caja(
          ContadorAnimado(valor: racha, style: grande),
          racha == 1 ? 'entreno de racha' : 'entrenos de racha',
        ),
        const SizedBox(width: 8),
        caja(
          AnilloAnimado(
            valor: semana / meta,
            size: 56,
            grosor: 7,
            color: colorEntreno,
            child: Text(
              '$semana/$meta',
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
          'esta semana',
        ),
        const SizedBox(width: 8),
        caja(
          ContadorAnimado(valor: nRecords, style: grande),
          'ejercicios con récord',
        ),
      ],
    );
  }
}

class _FilaRutina extends ConsumerWidget {
  const _FilaRutina(this.r);
  final Rutina r;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return TarjetaEntreno(
      onTap: () async {
        await Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => RutinaEditorScreen(rutina: r)),
        );
      },
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: fondoEntreno,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(_iconoEnfoque(r.enfoque), color: colorEntreno),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  r.nombre,
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: MatixColors.text,
                  ),
                ),
                Text(
                  '${r.enfoque.etiqueta} · ${r.ejercicios.length} ejercicios · '
                  'unos ${r.minutosEstimados} min',
                  style: TextStyle(fontSize: 12, color: MatixColors.muted),
                ),
              ],
            ),
          ),
          IconButton.filledTonal(
            tooltip: 'Empezar ${r.nombre}',
            onPressed: () => empezarRutina(context, ref, r),
            icon: const Icon(Icons.play_arrow_rounded),
          ),
        ],
      ),
    );
  }
}

IconData _iconoEnfoque(Enfoque e) => switch (e) {
  Enfoque.empuje => Icons.front_hand_outlined,
  Enfoque.tiron => Icons.back_hand_outlined,
  Enfoque.piernas => Icons.directions_run,
  Enfoque.core => Icons.accessibility_new,
  Enfoque.completo => Icons.fitness_center,
  Enfoque.otro => Icons.sports_gymnastics,
};

class _TarjetaProgresiones extends ConsumerWidget {
  const _TarjetaProgresiones();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final niveles = ref.watch(nivelesProvider).valueOrNull ?? const {};
    final sesiones = ref.watch(sesionesProvider).valueOrNull ?? const [];
    final avances = [
      for (final p in progresiones)
        if (niveles.containsKey(p.clave))
          avanceProgresion(p, niveles[p.clave]!, sesiones),
    ];
    // Primero las que están por subir: son las que motivan.
    int peso(AvanceProgresion a) => switch (a.estado) {
      EstadoProgresion.listo => 0,
      EstadoProgresion.casiSubes => 1,
      EstadoProgresion.enCamino => 2,
      EstadoProgresion.sinDatos => 3,
      EstadoProgresion.maximo => 4,
    };
    avances.sort((a, b) => peso(a).compareTo(peso(b)));
    final mostradas = avances.take(3).toList();
    void abrir() => Navigator.of(
      context,
    ).push(MaterialPageRoute(builder: (_) => const ProgresionesScreen()));
    if (mostradas.isEmpty) {
      return TarjetaEntreno(
        onTap: abrir,
        child: Text(
          'Marca en qué nivel vas de flexiones, dominadas, fondos y más. '
          'Cuando cumplas la meta, te digo cuándo subir.',
          style: TextStyle(color: MatixColors.muted),
        ),
      );
    }
    return TarjetaEntreno(
      onTap: abrir,
      padding: EdgeInsets.zero,
      child: Column(
        children: [
          for (final (i, a) in mostradas.indexed) ...[
            if (i > 0) Divider(height: 1, color: MatixColors.hairline),
            _FilaProgresion(a),
          ],
        ],
      ),
    );
  }
}

class _FilaProgresion extends StatelessWidget {
  const _FilaProgresion(this.a);
  final AvanceProgresion a;

  @override
  Widget build(BuildContext context) {
    final c = switch (a.estado) {
      EstadoProgresion.listo => MatixColors.legible(_ambarOscuro),
      EstadoProgresion.casiSubes => MatixColors.green,
      EstadoProgresion.maximo => MatixColors.green,
      _ => MatixColors.accent,
    };
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      a.progresion.nombre,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: MatixColors.text,
                      ),
                    ),
                    Text(
                      a.detalle,
                      style: TextStyle(fontSize: 12, color: MatixColors.muted),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                height: 24,
                padding: const EdgeInsets.symmetric(horizontal: 9),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: c.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  a.etiqueta,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: c,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          BarraAnimada(valor: a.valor, color: c, alto: 6),
        ],
      ),
    );
  }
}

/// Accesos a Box y Rutinas (boceto: dos tarjetas lado a lado). Con "Entreno
/// box" apagado, solo Rutinas.
class _Accesos extends ConsumerWidget {
  const _Accesos();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cfg = ref.watch(configEjercicioProvider).valueOrNull;
    final c = cfg?.rounds;
    final conBox = cfg?.boxActivo ?? false;
    final nRutinas = ref.watch(rutinasProvider).valueOrNull?.length ?? 0;
    Widget acceso(
      IconData icono,
      String titulo,
      String sub,
      VoidCallback onTap,
    ) => Expanded(
      child: TarjetaEntreno(
        onTap: onTap,
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            Icon(icono, color: colorEntreno),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    titulo,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: MatixColors.text,
                    ),
                  ),
                  Text(
                    sub,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 12, color: MatixColors.muted),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
    return Row(
      children: [
        if (conBox) ...[
          acceso(
            Icons.sports_mma_outlined,
            'Box',
            c == null
                ? 'Rounds y saco'
                : '${c.rounds} rounds de ${c.roundSeg ~/ 60} min',
            () => Navigator.of(
              context,
            ).push(MaterialPageRoute(builder: (_) => const BoxScreen())),
          ),
          const SizedBox(width: 8),
        ],
        acceso(
          Icons.list_alt_rounded,
          'Rutinas',
          nRutinas == 0
              ? '${todasLasPlantillas.length} plantillas'
              : '$nRutinas tuyas · plantillas',
          () => Navigator.of(
            context,
          ).push(MaterialPageRoute(builder: (_) => const PlantillasScreen())),
        ),
      ],
    );
  }
}

/// Ajustes de Entreno. Por ahora: el interruptor "Entreno box" (apagado de
/// fábrica). Apagado, box no sale en Entreno, el plan, el entreno rápido,
/// los avisos ni los textos; el historial sí muestra las sesiones viejas.
class AjustesEntreno extends ConsumerStatefulWidget {
  const AjustesEntreno({super.key});

  @override
  ConsumerState<AjustesEntreno> createState() => _AjustesEntrenoState();
}

class _AjustesEntrenoState extends ConsumerState<AjustesEntreno> {
  bool? _local;

  Future<void> _cambiar(bool v) async {
    setState(() => _local = v);
    try {
      await ref.read(ejercicioRepoProvider).ponerBoxActivo(v);
      refrescarEntreno(ref);
    } catch (e) {
      if (!mounted) return;
      setState(() => _local = !v);
      avisarError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final activo = _local ?? ref.watch(boxActivoProvider).valueOrNull ?? false;
    return TarjetaEntreno(
      padding: EdgeInsets.zero,
      child: SwitchListTile(
        value: activo,
        onChanged: _cambiar,
        title: const Text('Entreno box'),
        subtitle: Text(
          activo
              ? 'Box sale en tu plan, en el entreno rápido y con su temporizador de rounds.'
              : 'Apagado: no verás box en tu plan ni en los avisos. Tu historial queda igual.',
        ),
      ),
    );
  }
}
