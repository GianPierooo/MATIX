import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/areas_visibles.dart';
import '../../../core/movimiento.dart';
import '../../../core/undo_snackbar.dart';
import '../../../screens/pestana_provider.dart';
import '../../../theme/area_colors.dart';
import '../../../theme/matix_colors.dart';
import '../../../theme/matix_spacing.dart';
import '../../captura/presentation/captura_sheet.dart';
import '../../../widgets/hoja_posponer.dart';
import '../../../widgets/matix_personaje.dart';
import '../../avisos/presentation/bandeja_screen.dart';
import '../../busqueda/presentation/busqueda_screen.dart';
import '../../cierre/presentation/cierre_dia_screen.dart';
import '../../eventos/domain/evento.dart';
import '../../eventos/providers/eventos_providers.dart';
import '../../finanzas/domain/movimiento.dart';
import '../../finanzas/domain/planificacion.dart';
import '../../finanzas/presentation/formato_finanzas.dart';
import '../../finanzas/presentation/programados_screen.dart';
import '../../finanzas/providers/movimientos_providers.dart';
import '../../nutricion/domain/perfil.dart';
import '../../nutricion/presentation/acciones_nutricion.dart';
import '../../nutricion/providers/nutricion_providers.dart';
import '../../proyectos/presentation/detalle_proyecto_screen.dart';
import '../../proyectos/providers/proyectos_providers.dart';
import '../../tareas/domain/mover_tareas.dart';
import '../../tareas/domain/tarea.dart';
import '../../tareas/presentation/nueva_tarea_screen.dart';
import '../../tareas/presentation/revision_vencidas_screen.dart';
import '../../tareas/presentation/widgets/captura_tarea_rapida.dart';
import '../../tareas/presentation/widgets/deslizar_tarea.dart';
import '../../tareas/providers/tareas_providers.dart';
import '../../perfil/presentation/perfil_screen.dart' show nombrePerfilProvider;
import '../domain/hoy.dart';
import '../../../widgets/refresco_matix.dart';
import '../../../widgets/animados.dart';
import '../../../widgets/tarjeta_matix.dart';

/// Hoy simple: ¿qué hago ahora? Saludo, la tarjeta AHORA con Hecho y
/// Después, lo que queda para luego hoy, cuánto gastaste y comiste, lo
/// atrasado plegado, lo pendiente por área (solo si hay algo), de noche el
/// cierre del día, y abajo la barra "Anota algo" siempre a mano.
class HoyScreen extends ConsumerWidget {
  const HoyScreen({super.key});

  /// Máximo de tareas de hoy a la vista; el resto, en "Ver todas".
  static const maxTareas = 5;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ahora = DateTime.now();
    final abajo = MatixLayout.scrollBottom(context);
    return Scaffold(
      body: FondoMatix(
        color: MatixColors.purple,
        child: SafeArea(
          bottom: false,
          child: Stack(
            children: [
              RefrescoMatix(
                onRefresh: () async {
                  ref.invalidate(tareasProvider);
                  ref.invalidate(eventosProvider);
                  ref.invalidate(programadosProvider);
                  ref.invalidate(proyectosListProvider);
                  ref.invalidate(resumenDiaProvider(hoyLima()));
                  ref.invalidate(movimientosListProvider);
                },
                child: ListView(
                  padding: EdgeInsets.fromLTRB(20, 12, 20, abajo + 64),
                  children: [
                    _Cabecera(ahora: ahora),
                    const SizedBox(height: 16),
                    const Aparecer(child: _TarjetaAhora()),
                    const Aparecer(orden: 1, child: _TareasDeHoy()),
                    const _ResumenChico(),
                    const _Atrasadas(),
                    const _PendientePorArea(),
                    if (esNoche(ahora)) const _CierreDelDia(),
                  ],
                ),
              ),
              Positioned(
                left: 16,
                right: 16,
                bottom: abajo - MatixLayout.holgura + 8,
                child: _BarraAnota(onTap: () => abrirCaptura(context)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Eventos de hoy (Lima) como lista; vacía mientras carga.
List<Evento> _eventosHoy(WidgetRef ref) {
  final l = pared(DateTime.now());
  return ref
          .watch(eventosDelDiaProvider(DateTime(l.year, l.month, l.day)))
          .valueOrNull ??
      const <Evento>[];
}

class _Cabecera extends ConsumerWidget {
  const _Cabecera({required this.ahora});
  final DateTime ahora;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tareas = ref.watch(tareasProvider).valueOrNull;
    final nombre = ref.watch(nombrePerfilProvider).valueOrNull?.trim() ?? '';
    final todoHecho =
        tareas != null &&
        tareasParaHoy(tareas, ahora).isEmpty &&
        completadasHoy(tareas, ahora) > 0;
    // Cerraste lo último de hoy: fiesta (una vez, al pasar de 1 a 0).
    ref.listen(tareasProvider, (antes, ahoraT) {
      final a = antes?.valueOrNull;
      final b = ahoraT.valueOrNull;
      if (a == null || b == null) return;
      final t = DateTime.now();
      if (tareasParaHoy(a, t).isNotEmpty &&
          tareasParaHoy(b, t).isEmpty &&
          completadasHoy(b, t) > completadasHoy(a, t)) {
        celebrar(context, texto: 'Todo lo de hoy, listo');
      }
    });
    final gesto = todoHecho
        ? GestoMatix.celebra
        : (esHoraDeDormir(ahora) ? GestoMatix.duerme : GestoMatix.feliz);
    final fecha = DateFormat("EEEE d 'de' MMMM", 'es').format(pared(ahora));
    return Row(
      children: [
        Rebote(
          clave: gesto,
          child: MatixPersonaje(gesto: gesto, size: 52),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                fecha[0].toUpperCase() + fecha.substring(1),
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                  color: MatixColors.muted,
                ),
              ),
              Text(
                nombre.isEmpty ? saludo(ahora) : '${saludo(ahora)}, $nombre',
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.4,
                  color: MatixColors.text,
                ),
              ),
            ],
          ),
        ),
        IconButton.outlined(
          tooltip: 'Avisos',
          icon: const Icon(Icons.notifications_none_rounded),
          onPressed: () => Navigator.of(context).push(
            MaterialPageRoute(builder: (_) => const BandejaAvisosScreen()),
          ),
        ),
        const SizedBox(width: 8),
        IconButton.outlined(
          tooltip: 'Buscar',
          icon: const Icon(Icons.search),
          onPressed: () => Navigator.of(
            context,
          ).push(MaterialPageRoute(builder: (_) => const BusquedaScreen())),
        ),
      ],
    );
  }
}

/// Tarjeta AHORA: lo que toca, con Hecho y Después de un toque. Si es un
/// evento, solo lo muestra (tocar abre la Agenda).
class _TarjetaAhora extends ConsumerWidget {
  const _TarjetaAhora();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ahora = DateTime.now();
    final tareas = ref.watch(tareasProvider).valueOrNull ?? const <Tarea>[];
    final hoy = tareasParaHoy(tareas, ahora);
    final s = siguienteDeHoy(_eventosHoy(ref), hoy, ahora);
    final tarea = tareaAhora(s, hoy);
    if (s == null && tarea == null) return const SizedBox.shrink();
    final enCurso = s?.enCurso(ahora) ?? true;
    final titulo = s?.titulo ?? tarea!.titulo;
    final sub = s == null
        ? 'Cuando puedas hoy'
        : '${s.franja} · ${s.cuanto(ahora)}';
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: DecoratedBox(
        // Degradado morado con brillo arriba a la izquierda y sombra del
        // mismo tono: la tarjeta principal del día se siente viva.
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Color(0xFF8466F2),
              MatixColors.moradoFuerte,
              Color(0xFF4F38B8),
            ],
          ),
          boxShadow: [
            BoxShadow(
              color: MatixColors.moradoFuerte.withValues(alpha: 0.35),
              blurRadius: 22,
              offset: const Offset(0, 10),
            ),
          ],
        ),
        child: Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(20),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () {
              if (tarea != null) {
                Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => NuevaTareaScreen(tareaId: tarea.id),
                  ),
                );
              } else {
                ref.read(pestanaProvider.notifier).state = Pestana.agenda;
              }
            },
            child: Padding(
              padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    enCurso ? 'AHORA' : 'SIGUIENTE',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 0.6,
                      color: Color(0xE6FFFFFF),
                    ),
                  ),
                  const SizedBox(height: 6),
                  AnimatedSwitcher(
                    duration: duracionMov(context, MovMatix.media),
                    child: Text(
                      titulo,
                      key: ValueKey(titulo),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 21,
                        fontWeight: FontWeight.w700,
                        height: 1.25,
                        color: Colors.white,
                      ),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    sub,
                    style: const TextStyle(fontSize: 14, color: Colors.white),
                  ),
                  if (tarea != null) ...[
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        Expanded(
                          child: FilledButton.icon(
                            style: FilledButton.styleFrom(
                              backgroundColor: Colors.white,
                              foregroundColor: MatixColors.moradoFuerte,
                              minimumSize: const Size(0, 44),
                            ),
                            icon: const Icon(Icons.check_rounded, size: 18),
                            label: const Text('Hecho'),
                            onPressed: () {
                              Tacto.exito();
                              completarConDeshacer(context, ref, tarea);
                            },
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: OutlinedButton(
                            style: OutlinedButton.styleFrom(
                              foregroundColor: Colors.white,
                              side: const BorderSide(color: Colors.white70),
                              minimumSize: const Size(0, 44),
                            ),
                            onPressed: () =>
                                posponerConHoja(context, ref, tarea),
                            child: const Text('Después'),
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Abre la hoja Posponer y mueve la tarea a la hora elegida, con deshacer.
Future<void> posponerConHoja(
  BuildContext context,
  WidgetRef ref,
  Tarea t,
) async {
  final cuando = await elegirPosponer(context, titulo: t.titulo);
  if (cuando == null || !context.mounted) return;
  final messenger = ScaffoldMessenger.of(context);
  final repo = ref.read(tareasRepositoryProvider);
  try {
    await repo.actualizar(t.id, cambiosPosponerA(t, cuando));
  } catch (_) {
    messenger
      ..clearSnackBars()
      ..showSnackBar(
        const SnackBar(content: Text('No pude moverla. Revisa tu conexión.')),
      );
    return;
  }
  ref.invalidate(tareasProvider);
  if (!context.mounted) return;
  final l = pared(cuando);
  mostrarSnackbarDeshacer(
    context,
    mensaje: 'Pasó a ${DateFormat("EEE d, HH:mm", 'es').format(l)}',
    onUndo: () async {
      await repo.actualizar(t.id, cambiosDeshacerMover(t));
      ref.invalidate(tareasProvider);
    },
  );
}

/// "Gastaste hoy" y "Comiste" en dos cajitas; solo si las áreas se ven.
class _ResumenChico extends ConsumerWidget {
  const _ResumenChico();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ocultas = ref.watch(areasOcultasProvider);
    final hoy = hoyLima();
    final movs = ocultas.contains(AreaMatix.finanzas)
        ? null
        : ref.watch(movimientosListProvider).valueOrNull;
    final r = ocultas.contains(AreaMatix.nutricion)
        ? null
        : ref.watch(resumenDiaProvider(hoy)).valueOrNull;
    final cajas = [
      if (movs != null)
        _Cajita(
          area: AreaMatix.finanzas,
          titulo: 'Gastaste hoy',
          numero: gastadoHoy(movs, hoy),
          formato: (v) => montoSoles(v.toDouble()),
        ),
      if (r != null)
        _Cajita(
          area: AreaMatix.nutricion,
          titulo: 'Comiste',
          numero: r.total.kcal,
          formato: (v) =>
              '${NumberFormat.decimalPattern('es').format(v.round())} kcal',
        ),
    ];
    if (cajas.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Row(
        children: [
          for (var i = 0; i < cajas.length; i++) ...[
            if (i > 0) const SizedBox(width: 10),
            Expanded(child: cajas[i]),
          ],
        ],
      ),
    );
  }
}

class _Cajita extends StatelessWidget {
  const _Cajita({
    required this.area,
    required this.titulo,
    required this.numero,
    required this.formato,
  });
  final AreaMatix area;
  final String titulo;
  final num numero;
  final String Function(num) formato;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
      decoration: _caja(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            titulo,
            style: TextStyle(fontSize: 12, color: MatixColors.muted),
          ),
          const SizedBox(height: 2),
          ContadorAnimado(
            valor: numero,
            formato: formato,
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w700,
              color: area.fg,
            ),
          ),
        ],
      ),
    );
  }
}

/// Barra fija de abajo: "Anota algo…" abre la captura en una línea.
class _BarraAnota extends StatelessWidget {
  const _BarraAnota({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: MatixColors.card,
      elevation: 3,
      shadowColor: Colors.black26,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: MatixColors.hairline),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () {
          Tacto.ligero();
          onTap();
        },
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 6, 6, 6),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  'Anota algo…',
                  style: TextStyle(fontSize: 15, color: MatixColors.muted),
                ),
              ),
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: MatixColors.purple,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(Icons.add, color: Colors.white),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Titulo extends StatelessWidget {
  const _Titulo(this.texto, {this.accion, this.onAccion});
  final String texto;
  final String? accion;
  final VoidCallback? onAccion;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          Expanded(
            child: Text(
              texto,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                letterSpacing: 0.6,
                color: MatixColors.muted,
              ),
            ),
          ),
          if (accion != null)
            InkWell(
              onTap: onAccion,
              borderRadius: BorderRadius.circular(8),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 8,
                  vertical: 14,
                ),
                child: Text(
                  accion!,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: MatixColors.purple,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

BoxDecoration _caja() => BoxDecoration(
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

void abrirNuevaTarea(BuildContext context) {
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: MatixColors.bg,
    builder: (ctx) => Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(ctx).viewInsets.bottom + 12,
        top: 12,
      ),
      child: CapturaTareaRapida(
        autofocus: true,
        onCreada: () => Navigator.of(ctx).pop(),
      ),
    ),
  );
}

class _TareasDeHoy extends ConsumerWidget {
  const _TareasDeHoy();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ahora = DateTime.now();
    final async = ref.watch(tareasProvider);
    void verAgenda() =>
        ref.read(pestanaProvider.notifier).state = Pestana.agenda;

    Widget cuerpo;
    var titulo = 'LUEGO HOY';
    if (async.isLoading && !async.hasValue) {
      cuerpo = const Padding(
        padding: EdgeInsets.all(16),
        child: LinearProgressIndicator(minHeight: 3),
      );
    } else if (async.hasError && !async.hasValue) {
      cuerpo = _FilaMensaje(
        texto: 'No pude cargar tus tareas.',
        accion: 'Reintentar',
        onAccion: () => ref.invalidate(tareasProvider),
      );
    } else {
      final todas = async.value!;
      final paraHoy = tareasParaHoy(todas, ahora);
      // La de AHORA ya está arriba; aquí va el resto.
      final enAhora = tareaAhora(
        siguienteDeHoy(_eventosHoy(ref), paraHoy, ahora),
        paraHoy,
      );
      final hoy = [
        for (final t in paraHoy)
          if (t.id != enAhora?.id) t,
      ];
      if (hoy.isEmpty && enAhora != null) return const SizedBox.shrink();
      if (hoy.isNotEmpty) titulo = 'LUEGO HOY · ${hoy.length}';
      final hechas = completadasHoy(todas, ahora);
      cuerpo = Column(
        children: [
          if (hoy.isEmpty)
            hechas > 0
                ? const _TodoHecho()
                : const _FilaMensaje(texto: 'Nada para hoy. Anota algo abajo.'),
          for (final (i, t) in hoy.take(HoyScreen.maxTareas).indexed)
            Aparecer(
              key: ValueKey(t.id),
              orden: i + 1,
              child: DeslizarTarea(
                tarea: t,
                child: FilaTareaCheck(t: t),
              ),
            ),
          if (hoy.length > HoyScreen.maxTareas)
            _FilaMensaje(
              texto: 'Y ${hoy.length - HoyScreen.maxTareas} más para hoy',
              accion: 'Ver todas',
              onAccion: verAgenda,
            ),
        ],
      );
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _Titulo(titulo, accion: 'Ver agenda', onAccion: verAgenda),
          if (titulo != 'LUEGO HOY')
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(
                'Desliza: derecha hecho, izquierda después',
                style: TextStyle(fontSize: 12.5, color: MatixColors.muted),
              ),
            ),
          Container(
            decoration: _caja(),
            clipBehavior: Clip.antiAlias,
            child: cuerpo,
          ),
        ],
      ),
    );
  }
}

class FilaTareaCheck extends ConsumerStatefulWidget {
  const FilaTareaCheck({super.key, required this.t});
  final Tarea t;

  @override
  ConsumerState<FilaTareaCheck> createState() => _FilaTareaCheckState();
}

class _FilaTareaCheckState extends ConsumerState<FilaTareaCheck> {
  /// Marcada en pantalla antes de que responda la base (se ve al instante).
  bool _hecha = false;

  Tarea get t => widget.t;

  Future<void> _completar() async {
    if (_hecha) return;
    Tacto.exito();
    setState(() => _hecha = true);
    // Deja ver el check y el tachado antes de que la fila se vaya.
    await Future<void>.delayed(
      duracionMov(context, MovMatix.media + MovMatix.corta),
    );
    if (!mounted) return;
    final repo = ref.read(tareasRepositoryProvider);
    try {
      await repo.marcarCompletada(t.id, completada: true);
      ref.invalidate(tareasProvider);
      if (!mounted) return;
      mostrarSnackbarDeshacer(
        context,
        mensaje: 'Hecha: ${t.titulo}',
        onUndo: () async {
          await repo.marcarCompletada(t.id, completada: false);
          ref.invalidate(tareasProvider);
        },
      );
    } catch (_) {
      if (!mounted) return;
      setState(() => _hecha = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No pude marcarla. Intenta de nuevo.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final conHora = tareaTieneHora(t);
    final color = AreaMatix.tareas.fg;
    final d = duracionMov(context, MovMatix.corta);
    final pasada = conHora && t.plazoEfectivo!.isBefore(DateTime.now());
    return InkWell(
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => NuevaTareaScreen(tareaId: t.id)),
      ),
      child: Container(
        constraints: const BoxConstraints(minHeight: 48),
        padding: const EdgeInsets.fromLTRB(4, 2, 14, 2),
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: MatixColors.hairline)),
        ),
        child: Row(
          children: [
            Semantics(
              button: true,
              checked: _hecha,
              label: 'Marcar hecha',
              child: InkResponse(
                onTap: _completar,
                radius: 22,
                child: SizedBox(
                  width: 44,
                  height: 44,
                  child: Center(
                    child: AnimatedScale(
                      scale: _hecha ? 1.12 : 1,
                      duration: d,
                      curve: MovMatix.resorte,
                      child: AnimatedContainer(
                        duration: d,
                        width: 22,
                        height: 22,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: _hecha ? color : Colors.transparent,
                          border: Border.all(color: color, width: 2),
                        ),
                        child: AnimatedSwitcher(
                          duration: d,
                          transitionBuilder: (c, a) =>
                              ScaleTransition(scale: a, child: c),
                          child: _hecha
                              ? Icon(
                                  Icons.check_rounded,
                                  key: const ValueKey(true),
                                  size: 15,
                                  color: MatixColors.tintaSobre(color),
                                )
                              : const SizedBox.shrink(),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            Expanded(
              child: AnimatedDefaultTextStyle(
                duration: d,
                style: TextStyle(
                  fontSize: 15,
                  color: _hecha ? MatixColors.muted : MatixColors.text,
                  decoration: _hecha
                      ? TextDecoration.lineThrough
                      : TextDecoration.none,
                  decorationColor: MatixColors.muted,
                ),
                child: Text(
                  t.titulo,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ),
            if (conHora)
              Text(
                horaCorta(t.plazoEfectivo!),
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                  color: pasada ? MatixColors.red : MatixColors.muted,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _FilaMensaje extends StatelessWidget {
  const _FilaMensaje({required this.texto, this.accion, this.onAccion});
  final String texto;
  final String? accion;
  final VoidCallback? onAccion;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: MatixColors.hairline)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              texto,
              style: TextStyle(fontSize: 14, color: MatixColors.muted),
            ),
          ),
          if (accion != null)
            TextButton(onPressed: onAccion, child: Text(accion!)),
        ],
      ),
    );
  }
}

class _TodoHecho extends StatelessWidget {
  const _TodoHecho();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(10, 10, 14, 10),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: MatixColors.hairline)),
      ),
      child: Row(
        children: [
          const MatixPersonaje(gesto: GestoMatix.celebra, size: 44),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'Terminaste todo lo de hoy. Bien ahí.',
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: MatixColors.text,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Atrasadas en UNA fila gris plegada. Al abrirla muestra las de esta
/// semana (deslizar = hoy / mañana) y los atajos de revisión.
class _Atrasadas extends ConsumerStatefulWidget {
  const _Atrasadas();

  @override
  ConsumerState<_Atrasadas> createState() => _AtrasadasState();
}

class _AtrasadasState extends ConsumerState<_Atrasadas> {
  bool _abierta = false;

  @override
  Widget build(BuildContext context) {
    final todas = ref.watch(tareasProvider).valueOrNull;
    if (todas == null) return const SizedBox.shrink();
    final a = atrasadas(todas, DateTime.now());
    if (a.vacio) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: MatixColors.hairline),
          color: MatixColors.tinte.withValues(alpha: 0.02),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          children: [
            InkWell(
              onTap: () => setState(() => _abierta = !_abierta),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Atrasadas: ${a.texto}',
                        style: TextStyle(
                          fontSize: 14,
                          color: MatixColors.muted,
                        ),
                      ),
                    ),
                    Icon(
                      _abierta ? Icons.expand_less : Icons.expand_more,
                      color: MatixColors.muted,
                    ),
                  ],
                ),
              ),
            ),
            if (_abierta) ...[
              for (final t in a.semana.take(8))
                DeslizarTarea(
                  tarea: t,
                  child: FilaTareaCheck(t: t),
                ),
              Padding(
                padding: const EdgeInsets.fromLTRB(6, 0, 6, 4),
                child: Wrap(
                  spacing: 4,
                  children: [
                    if (a.semana.isNotEmpty)
                      TextButton(
                        onPressed: () =>
                            moverVariasAHoy(context, ref, a.semana),
                        child: Text(
                          a.semana.length == 1
                              ? 'Pasarla a hoy'
                              : 'Todas a hoy',
                        ),
                      ),
                    TextButton(
                      onPressed: () => Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => const RevisionVencidasScreen(dias: 0),
                        ),
                      ),
                      child: const Text('Revisar una por una'),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Una línea por área SOLO si tiene algo pendiente.
class _PendientePorArea extends ConsumerWidget {
  const _PendientePorArea();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final filas = <Widget>[];

    // Nutrición: lo que falta de calorías y agua hoy.
    final hoy = hoyLima();
    final r = ref.watch(resumenDiaProvider(hoy)).valueOrNull;
    final metas =
        ref.watch(metasNutricionProvider).valueOrNull ??
        MetasNutricion.porDefecto;
    final vasoMl =
        ref.watch(perfilNutricionProvider).valueOrNull?.vasoMl ?? 250;
    if (r != null) {
      final faltaKcal = (metas.kcal - r.total.kcal).round();
      final vasos = vasoMl <= 0 ? 0 : r.aguaMl ~/ vasoMl;
      final metaVasos = vasoMl <= 0 ? 0 : (metas.aguaMl / vasoMl).round();
      final partes = [
        if (faltaKcal > 0) 'Te faltan $faltaKcal kcal',
        if (vasos < metaVasos) '$vasos de $metaVasos vasos',
      ];
      if (partes.isNotEmpty) {
        filas.add(
          _FilaArea(
            area: AreaMatix.nutricion,
            titulo: 'Nutrición',
            detalle: partes.join(' · '),
            accion: vasos < metaVasos ? '+ vaso' : 'Registrar',
            onAccion: () => vasos < metaVasos
                ? agregarVaso(context, ref, hoy)
                : registrarComida(context, ref, dia: hoy),
          ),
        );
      }
    }

    // Finanzas: el pago más cercano que ya toca (vencido, hoy o en aviso).
    final prog = ref.watch(programadosProvider).valueOrNull ?? const [];
    final urgentes = porPagar(prog, hoyLima());
    if (urgentes.isNotEmpty) {
      final p = urgentes.first;
      final mas = urgentes.length > 1 ? ' · y ${urgentes.length - 1} más' : '';
      filas.add(
        _FilaArea(
          area: AreaMatix.finanzas,
          titulo: 'Finanzas',
          detalle:
              '${p.nombre} ${fechaCorta(p.proximaFecha, hoyLima()).toLowerCase()}'
              ' · ${montoSoles(p.monto)}$mas',
          accion: p.tipo.esIngreso ? 'Recibido' : 'Pagado',
          onAccion: () => resolverProgramado(context, ref, p, pagar: true),
        ),
      );
    }

    // Proyectos activos sin paso siguiente.
    final proys = ref.watch(proyectosListProvider).valueOrNull ?? const [];
    final sinPaso = proyectosSinPaso(proys);
    if (sinPaso.isNotEmpty) {
      final p = sinPaso.first;
      final mas = sinPaso.length > 1 ? ' (y ${sinPaso.length - 1} más)' : '';
      filas.add(
        _FilaArea(
          area: AreaMatix.proyectos,
          titulo: 'Proyectos',
          detalle: '${p.nombre} no tiene paso siguiente$mas',
          accion: 'Definir',
          onAccion: () => Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => DetalleProyectoScreen(proyectoId: p.id),
            ),
          ),
        ),
      );
    }

    final ocultas = ref.watch(areasOcultasProvider);
    filas.removeWhere((w) => w is _FilaArea && ocultas.contains(w.area));
    if (filas.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const _Titulo('PENDIENTE POR ÁREA'),
          Container(
            decoration: _caja(),
            clipBehavior: Clip.antiAlias,
            child: Column(children: filas),
          ),
        ],
      ),
    );
  }
}

class _FilaArea extends StatelessWidget {
  const _FilaArea({
    required this.area,
    required this.titulo,
    required this.detalle,
    required this.accion,
    required this.onAccion,
  });
  final AreaMatix area;
  final String titulo;
  final String detalle;
  final String accion;
  final VoidCallback onAccion;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: MatixColors.hairline)),
      ),
      child: Row(
        children: [
          IconoArea(area, size: 32),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  titulo,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: MatixColors.text,
                  ),
                ),
                Text(
                  detalle,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 13, color: MatixColors.muted),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          TextButton(
            onPressed: onAccion,
            style: TextButton.styleFrom(
              backgroundColor: area.bg,
              foregroundColor: area.fg,
              minimumSize: const Size(0, 36),
              padding: const EdgeInsets.symmetric(horizontal: 12),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            child: Text(
              accion,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }
}

class _CierreDelDia extends StatelessWidget {
  const _CierreDelDia();

  @override
  Widget build(BuildContext context) {
    return Material(
      color: MatixColors.card,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: MatixColors.hairline),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => Navigator.of(
          context,
        ).push(MaterialPageRoute(builder: (_) => const CierreDiaScreen())),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(10, 10, 14, 10),
          child: Row(
            children: [
              const MatixPersonaje(gesto: GestoMatix.duerme, size: 48),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Cierre del día',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: MatixColors.text,
                      ),
                    ),
                    Text(
                      'Lo que sí hiciste hoy y lo que te da vueltas.',
                      style: TextStyle(fontSize: 13, color: MatixColors.muted),
                    ),
                  ],
                ),
              ),
              Icon(Icons.chevron_right, color: MatixColors.muted),
            ],
          ),
        ),
      ),
    );
  }
}
