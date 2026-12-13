import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/comandos/fechas_es.dart' show ahoraLima;
import '../../../core/movimiento.dart';
import '../../../theme/matix_colors.dart';
import '../../../widgets/animados.dart';
import '../../../widgets/estados.dart';
import '../application/acciones_entreno.dart';
import '../domain/entreno_hoy.dart';
import '../domain/historial.dart';
import '../domain/plan_semanal.dart';
import '../domain/progresiones.dart';
import '../domain/rutina.dart';
import '../providers/ejercicio_providers.dart';
import 'box_screen.dart';
import 'entreno_vivo_screen.dart';
import 'historial_screen.dart';
import 'plan_screen.dart';
import 'progresiones_screen.dart';
import 'rutina_editor_screen.dart';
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

/// La pestaña Entreno de Cuerpo (sin Scaffold: la carcasa es de REDISEÑO).
class EntrenoTab extends ConsumerWidget {
  const EntrenoTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final rutinas = ref.watch(rutinasProvider);
    return RefreshIndicator(
      onRefresh: () async {
        refrescarEntreno(ref);
        await ref.read(entrenoDeHoyProvider.future);
      },
      child: rutinas.when(
        loading: () => const Esqueleto(filas: 5, alto: 72),
        error: (e, _) => ListView(
          children: [
            const SizedBox(height: 80),
            EstadoError(
              texto: 'No pude cargar tu entreno.',
              onReintentar: () => refrescarEntreno(ref),
            ),
          ],
        ),
        data: (rs) => ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 120),
          children: [
            const Aparecer(child: _TarjetaHoy()),
            if (rs.isEmpty) ...[
              const SizedBox(height: 12),
              const Aparecer(orden: 1, child: _PrimerUso()),
            ],
            const SizedBox(height: 12),
            const Aparecer(orden: 1, child: _Semana()),
            const SizedBox(height: 12),
            const Aparecer(orden: 2, child: _Numeros()),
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
                child: Aparecer(orden: 3 + i, child: _FilaRutina(r)),
              ),
            const TituloSeccion('Progresiones'),
            const _TarjetaProgresiones(),
            const TituloSeccion('Box'),
            const _TarjetaBox(),
            const TituloSeccion('Historial'),
            TarjetaEntreno(
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const HistorialScreen()),
              ),
              child: Row(
                children: [
                  Icon(Icons.insights_outlined, color: colorEntreno),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Text('Días entrenados, volumen y récords'),
                  ),
                  Icon(Icons.chevron_right, color: MatixColors.muted),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

Future<void> _nuevaRutina(BuildContext context, WidgetRef ref) async {
  final r = await Navigator.of(context).push<bool>(
    MaterialPageRoute(builder: (_) => const PlantillasScreen()),
  );
  if (r == true) refrescarEntreno(ref);
}

/// Empieza el entreno de [rutina] (resuelve los niveles primero).
Future<void> empezarRutina(
  BuildContext context,
  WidgetRef ref,
  Rutina rutina,
) async {
  final niveles = await ref
      .read(nivelesProvider.future)
      .catchError((_) => <String, int>{});
  if (!context.mounted) return;
  if (rutina.ejercicios.isEmpty) {
    avisar(context, 'Esta rutina no tiene ejercicios. Agrégale alguno primero.');
    return;
  }
  await Navigator.of(context).push(
    MaterialPageRoute(
      fullscreenDialog: true,
      builder: (_) => EntrenoVivoScreen(
        titulo: rutina.nombre,
        rutinaId: rutina.id,
        ejercicios: ejerciciosResueltos(rutina, niveles),
      ),
    ),
  );
}

/// Abre lo que toca hoy: la rutina del plan o el box. Si no hay plan, deja
/// elegir.
Future<void> empezarLoDeHoy(BuildContext context, WidgetRef ref) async {
  final hoy = await ref.read(entrenoDeHoyProvider.future);
  if (!context.mounted) return;
  if (hoy.tipo == TipoEntreno.box && !hoy.hecho) {
    await Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const BoxScreen()),
    );
    return;
  }
  final rutinas = await ref.read(rutinasProvider.future);
  if (!context.mounted) return;
  final r = rutinas.where((x) => x.id == hoy.rutinaId).firstOrNull;
  if (r != null && !hoy.hecho) {
    await empezarRutina(context, ref, r);
    return;
  }
  await elegirYEmpezar(context, ref);
}

Future<void> elegirYEmpezar(BuildContext context, WidgetRef ref) async {
  final rutinas = await ref.read(rutinasProvider.future);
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
    await Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const BoxScreen()),
    );
  } else if (elegida == 'plantillas') {
    await _nuevaRutina(context, ref);
  }
}

class _TarjetaHoy extends ConsumerWidget {
  const _TarjetaHoy();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hoy = ref.watch(entrenoDeHoyProvider).valueOrNull;
    if (hoy == null) {
      return const SizedBox(height: 120, child: Esqueleto(filas: 1, alto: 110));
    }
    final c = colorEntreno;
    final String titulo;
    final String detalle;
    if (hoy.hecho) {
      titulo = 'Entreno hecho';
      detalle =
          '${hoy.titulo ?? 'Entreno'}${hoy.minutosEstimados > 0 ? ' · ${hoy.minutosEstimados} min' : ''}. Bien ahí.';
    } else if (hoy.toca) {
      titulo = 'Hoy toca ${hoy.titulo ?? 'entreno'}';
      detalle = [
        if (hoy.horaTexto != null) hoy.horaTexto!,
        'unos ${hoy.minutosEstimados} min',
      ].join(' · ');
    } else {
      titulo = 'Hoy descansas';
      detalle = 'Descansar también es entrenar. Si te provoca, dale igual.';
    }
    return TarjetaEntreno(
      color: hoy.hecho ? MatixColors.green.withValues(alpha: 0.12) : fondoEntreno,
      padding: const EdgeInsets.all(18),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  titulo,
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                    color: MatixColors.text,
                  ),
                ),
                const SizedBox(height: 4),
                Text(detalle, style: TextStyle(color: MatixColors.muted)),
                const SizedBox(height: 14),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    if (!hoy.hecho)
                      FilledButton.icon(
                        style: FilledButton.styleFrom(backgroundColor: c),
                        onPressed: () => hoy.toca
                            ? empezarLoDeHoy(context, ref)
                            : elegirYEmpezar(context, ref),
                        icon: const Icon(Icons.play_arrow_rounded),
                        label: Text(hoy.toca ? 'Empezar' : 'Entrenar igual'),
                      ),
                    if (hoy.pendiente)
                      OutlinedButton(
                        onPressed: () => _yaLoHice(context, ref, hoy),
                        child: const Text('Ya lo hice'),
                      ),
                    if (hoy.hecho)
                      OutlinedButton(
                        onPressed: () => elegirYEmpezar(context, ref),
                        child: const Text('Entrenar otra vez'),
                      ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Pulso(
            activo: hoy.pendiente,
            child: Icon(
              hoy.hecho
                  ? Icons.check_circle_rounded
                  : hoy.tipo == TipoEntreno.box
                  ? Icons.sports_mma
                  : Icons.fitness_center_rounded,
              size: 52,
              color: hoy.hecho ? MatixColors.green : c,
            ),
          ),
        ],
      ),
    );
  }
}

Future<void> _yaLoHice(
  BuildContext context,
  WidgetRef ref,
  EntrenoDeHoy hoy,
) async {
  try {
    await registrarRapido(
      ref,
      titulo: hoy.titulo ?? 'Entreno',
      minutos: hoy.minutosEstimados,
      rutinaId: hoy.rutinaId,
    );
    if (context.mounted) celebrar(context, texto: 'Entreno registrado');
  } catch (e) {
    if (context.mounted) avisarError(context, e);
  }
}

class _PrimerUso extends ConsumerStatefulWidget {
  const _PrimerUso();

  @override
  ConsumerState<_PrimerUso> createState() => _PrimerUsoState();
}

class _PrimerUsoState extends ConsumerState<_PrimerUso> {
  bool _ocupado = false;

  Future<void> _bloque2() async {
    setState(() => _ocupado = true);
    try {
      await usarBloque2(ref);
      if (mounted) celebrar(context, texto: 'Tu semana quedó lista');
    } catch (e) {
      if (mounted) avisarError(context, e);
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cfg = ref.watch(configEjercicioProvider).valueOrNull;
    return TarjetaEntreno(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Arranquemos tu plan',
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w700,
              color: MatixColors.text,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            cfg?.nivelTexto != null
                ? 'Calistenia pasó a Entreno. Ibas en: ${cfg!.nivelTexto}'
                : 'Elige cómo empezar. Después lo cambias cuando quieras.',
            style: TextStyle(color: MatixColors.muted),
          ),
          const SizedBox(height: 12),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: colorEntreno),
            onPressed: _ocupado ? null : _bloque2,
            child: Text(
              _ocupado ? 'Armando…' : 'Seguir con el Bloque 2 (lun a sáb, 7:00 am)',
            ),
          ),
          const SizedBox(height: 6),
          OutlinedButton(
            onPressed: _ocupado
                ? null
                : () => Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const PlantillasScreen()),
                  ),
            child: const Text('Elegir plantillas en casa'),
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
    final plan = ref.watch(planSemanalProvider).valueOrNull ?? PlanSemanal.vacio;
    final dias = ref.watch(diasEntrenadosProvider).valueOrNull ?? const {};
    final rutinas = ref.watch(rutinasProvider).valueOrNull ?? const [];
    final hoy = diaDe(ahoraLima());
    final lunes = lunesDe(hoy);
    return TarjetaEntreno(
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => const PlanScreen()),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  plan.vacioDeEntrenos
                      ? 'Plan semanal: aún sin días'
                      : 'Plan semanal: ${plan.diasPorSemana} días',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: MatixColors.text,
                  ),
                ),
              ),
              Text('Editar', style: TextStyle(color: colorEntreno)),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              for (var i = 0; i < 7; i++)
                _DiaCirculo(
                  inicial: inicialesDias[i],
                  hecho: dias.contains(lunes.add(Duration(days: i))),
                  planificado: plan.delDia(i + 1),
                  esHoy: i + 1 == hoy.weekday,
                  pasado: lunes.add(Duration(days: i)).isBefore(hoy),
                  nombre: plan.delDia(i + 1) == null
                      ? null
                      : nombreDiaPlan(plan.delDia(i + 1)!, rutinas),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _DiaCirculo extends StatelessWidget {
  const _DiaCirculo({
    required this.inicial,
    required this.hecho,
    required this.planificado,
    required this.esHoy,
    required this.pasado,
    this.nombre,
  });
  final String inicial;
  final bool hecho;
  final DiaPlan? planificado;
  final bool esHoy;
  final bool pasado;
  final String? nombre;

  @override
  Widget build(BuildContext context) {
    final c = colorEntreno;
    final falto = pasado && planificado != null && !hecho;
    return Semantics(
      label:
          '$inicial: ${hecho ? 'entrenado' : planificado != null ? 'toca ${nombre ?? 'entreno'}' : 'libre'}',
      child: Column(
        children: [
          AnimatedContainer(
            duration: duracionMov(context, MovMatix.media),
            width: 36,
            height: 36,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: hecho ? c : Colors.transparent,
              border: Border.all(
                color: hecho
                    ? c
                    : planificado != null
                    ? (falto ? MatixColors.amber : c)
                    : MatixColors.hairline,
                width: esHoy ? 3 : 1.5,
              ),
            ),
            child: hecho
                ? Icon(Icons.check, size: 18, color: MatixColors.tintaSobre(c))
                : Text(
                    inicial,
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      color: planificado != null ? c : MatixColors.muted,
                    ),
                  ),
          ),
          const SizedBox(height: 4),
          SizedBox(
            width: 44,
            child: Text(
              planificado == null
                  ? ''
                  : planificado!.tipo == TipoDia.box
                  ? 'Box'
                  : (nombre ?? ''),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 10, color: MatixColors.muted),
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
    final plan = ref.watch(planSemanalProvider).valueOrNull ?? PlanSemanal.vacio;
    final dias = ref.watch(diasEntrenadosProvider).valueOrNull ?? const {};
    final sesiones = ref.watch(sesionesProvider).valueOrNull ?? const [];
    final semana = entrenosDeLaSemana(dias, ahoraLima());
    final meta = plan.diasPorSemana == 0 ? 3 : plan.diasPorSemana;
    final nRecords = records(sesiones).length;
    Widget caja(Widget arriba, String abajo) => Expanded(
      child: TarjetaEntreno(
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => const HistorialScreen()),
        ),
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
    final mostradas = progresiones
        .where((p) => niveles.containsKey(p.clave))
        .take(4)
        .toList();
    return TarjetaEntreno(
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => const ProgresionesScreen()),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (mostradas.isEmpty)
            Text(
              'Marca en qué nivel vas de flexiones, dominadas, fondos y más. '
              'Cuando cumplas la meta, te digo cuándo subir.',
              style: TextStyle(color: MatixColors.muted),
            ),
          for (final p in mostradas) ...[
            Row(
              children: [
                Expanded(
                  child: Text(
                    p.nombre,
                    style: TextStyle(color: MatixColors.muted, fontSize: 13),
                  ),
                ),
                Text(
                  p.nivel(niveles[p.clave]!).nombre,
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    color: MatixColors.text,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            BarraAnimada(
              valor: (niveles[p.clave]! + 1) / p.niveles.length,
              color: colorEntreno,
              alto: 6,
            ),
            const SizedBox(height: 10),
          ],
          Align(
            alignment: Alignment.centerRight,
            child: Text(
              'Ver todas',
              style: TextStyle(color: colorEntreno, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }
}

class _TarjetaBox extends ConsumerWidget {
  const _TarjetaBox();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = ref.watch(configEjercicioProvider).valueOrNull?.rounds;
    final texto = c == null
        ? 'Rounds con campana'
        : '${c.rounds} rounds de ${c.roundSeg ~/ 60} min, ${c.descansoSeg} s de descanso';
    return TarjetaEntreno(
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => const BoxScreen()),
      ),
      child: Row(
        children: [
          Icon(Icons.sports_mma_outlined, color: colorEntreno),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Temporizador de rounds',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
                Text(
                  texto,
                  style: TextStyle(fontSize: 12, color: MatixColors.muted),
                ),
              ],
            ),
          ),
          Icon(Icons.chevron_right, color: MatixColors.muted),
        ],
      ),
    );
  }
}
