import 'widgets/captura_tarea_rapida.dart';
import 'widgets/deslizar_tarea.dart';
import 'widgets/mover_hueco.dart';
import 'archivadas_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/errores_legibles.dart';
import '../../../core/movimiento.dart';
import '../../../core/hub_refresh.dart';
import '../../../core/undo_snackbar.dart';
import '../../../theme/matix_colors.dart';
import '../../../theme/matix_spacing.dart';
import '../../captura_camara/presentation/boton_camara.dart';
import '../domain/grupos_tareas.dart';
import '../domain/mover_tareas.dart';
import '../domain/selectores.dart';
import '../domain/vencidas_viejas.dart';
import 'revision_vencidas_screen.dart';
import '../domain/tarea.dart';
import '../providers/tareas_providers.dart';
import 'nueva_tarea_screen.dart';
import 'widgets/filtros_sheet.dart';
import 'widgets/tarea_tile.dart';
import '../../../widgets/estados.dart';
import '../../../widgets/matix_personaje.dart';
import '../../../widgets/refresco_matix.dart';

class TareasListScreen extends ConsumerWidget {
  const TareasListScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final filtros = ref.watch(filtrosTareasProvider);
    final vista = ref.watch(vistaTareasProvider);
    final filtradas = ref.watch(tareasFiltradasProvider);
    final todas = ref.watch(tareasProvider).valueOrNull ?? const <Tarea>[];
    final pendientes = todas.where((t) => !t.completada).length;
    final viejas = vencidasViejas(todas, DateTime.now()).length;

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              pendientes == 1 ? '1 pendiente' : '$pendientes pendientes',
              style: TextStyle(
                fontSize: 12,
                color: MatixColors.muted,
                fontWeight: FontWeight.w500,
              ),
            ),
            Text(
              'Tareas',
              style: TextStyle(
                fontSize: 26,
                fontWeight: FontWeight.w700,
                color: MatixColors.text,
                letterSpacing: -0.5,
              ),
            ),
          ],
        ),
        actions: [
          const BotonCamara(),
          IconButton(
            tooltip: 'Archivadas',
            onPressed: () => Navigator.of(
              context,
            ).push(MaterialPageRoute(builder: (_) => const ArchivadasScreen())),
            icon: const Icon(Icons.archive_outlined),
          ),
          IconButton(
            tooltip: 'Filtros',
            onPressed: () => _abrirFiltros(context),
            icon: Stack(
              clipBehavior: Clip.none,
              children: [
                const Icon(Icons.tune),
                if (filtros.activos > 0)
                  Positioned(
                    top: -2,
                    right: -4,
                    child: Container(
                      width: 16,
                      height: 16,
                      decoration: BoxDecoration(
                        color: MatixColors.accent,
                        shape: BoxShape.circle,
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        '${filtros.activos}',
                        style: const TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Nueva tarea',
            onPressed: () => _abrirNueva(context),
            icon: const Icon(Icons.add),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: Column(
        children: [
          SizedBox(
            height: 50,
            child: ListView.separated(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
              scrollDirection: Axis.horizontal,
              itemCount: VistaTareas.values.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (_, i) {
                final v = VistaTareas.values[i];
                final activo = v == vista;
                return InkWell(
                  borderRadius: BorderRadius.circular(99),
                  onTap: () {
                    if (v == vista) return;
                    Tacto.ligero();
                    ref.read(vistaTareasProvider.notifier).set(v);
                  },
                  child: AnimatedContainer(
                    duration: menosMovimiento(context)
                        ? Duration.zero
                        : MovMatix.corta,
                    curve: MovMatix.curva,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: activo ? MatixColors.accent : MatixColors.card,
                      borderRadius: BorderRadius.circular(99),
                      boxShadow: activo
                          ? [
                              BoxShadow(
                                color: MatixColors.accent.withValues(
                                  alpha: 0.35,
                                ),
                                blurRadius: 14,
                                offset: const Offset(0, 4),
                              ),
                            ]
                          : null,
                    ),
                    child: Center(
                      child: Text(
                        v.label,
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: activo
                              ? FontWeight.w600
                              : FontWeight.w500,
                          color: activo ? Colors.white : MatixColors.muted,
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
          // Crear una tarea en segundos, sin salir de la lista.
          const CapturaTareaRapida(margen: EdgeInsets.fromLTRB(16, 0, 16, 6)),
          Expanded(
            child: filtradas.when(
              loading: () => const Esqueleto(),
              error: (e, _) => _Error(
                mensaje: textoDeError(e),
                onRetry: () => ref.invalidate(tareasProvider),
              ),
              data: (lista) => lista.isEmpty
                  ? _Vacio(vista: vista, onNueva: () => _abrirNueva(context))
                  : RefrescoMatix(
                      onRefresh: () async => ref.invalidate(tareasProvider),
                      child: vista == VistaTareas.porCurso
                          ? _ListaPorCurso(tareas: lista)
                          : vista == VistaTareas.completadas
                          ? _ListaPlana(tareas: lista)
                          : _ListaAgrupada(
                              grupos: agruparTareas(lista, DateTime.now()),
                              viejas: vista == VistaTareas.todas ? viejas : 0,
                            ),
                    ),
            ),
          ),
        ],
      ),
      // El botón "Nueva tarea" vive en el AppBar (igual que "Nuevo
      // evento" y "Nuevo proyecto"). NO usamos un FAB acá: esta pantalla
      // vive en el HomeShell con `extendBody`, así que un FAB queda
      // tapado detrás de la barra de navegación elevada (el botón de
      // Matix) y se vuelve invisible e intocable.
    );
  }

  void _abrirFiltros(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: MatixColors.cardHi,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (_) => const FiltrosSheet(),
    );
  }

  void _abrirNueva(BuildContext context) {
    Navigator.of(
      context,
    ).push(MaterialPageRoute(builder: (_) => const NuevaTareaScreen()));
  }

  // Capa 7-A: por ahora solo abre la pantalla de captura + OCR
  // on-device. Convertir ese texto en tareas es 7-B.
}

class _ListaPlana extends StatelessWidget {
  const _ListaPlana({required this.tareas});
  final List<Tarea> tareas;

  @override
  Widget build(BuildContext context) {
    return ListView.builder(
      padding: EdgeInsets.fromLTRB(
        0,
        4,
        0,
        MatixLayout.bottomNavGuard(context),
      ),
      itemCount: tareas.length,
      itemBuilder: (_, i) => Aparecer(
        key: ValueKey(tareas[i].id),
        orden: i <= 8 ? i : 0,
        child: _FilaTarea(tarea: tareas[i]),
      ),
    );
  }
}

/// Las pendientes en grupos (Atrasadas, Hoy, Próximo, Algún día) y, al
/// final, la fila de las viejas que abre Limpiar atrasadas. Las atrasadas
/// van resaltadas, con "Todo a hoy" y "Con el planificador".
class _ListaAgrupada extends StatelessWidget {
  const _ListaAgrupada({required this.grupos, required this.viejas});
  final List<GrupoTareas> grupos;
  final int viejas;

  @override
  Widget build(BuildContext context) {
    // Perezosa: cada cabecera y cada tarea es una fila del builder, así con
    // cientos de tareas solo se construyen las que se ven.
    final filas = <Widget Function()>[
      for (final g in grupos) ...[
        if (g.esAtrasadas)
          () => _CabeceraAtrasadas(tareas: g.tareas)
        else
          () => Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 4),
            child: Text(
              g.titulo,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                letterSpacing: 0.6,
                color: MatixColors.muted,
              ),
            ),
          ),
        for (final t in g.tareas)
          () => _FilaTarea(key: ValueKey(t.id), tarea: t),
      ],
      if (viejas > 0) () => _FilaLimpiar(viejas: viejas),
    ];
    return ListView.builder(
      padding: EdgeInsets.fromLTRB(
        0,
        4,
        0,
        MatixLayout.bottomNavGuard(context),
      ),
      itemCount: filas.length,
      itemBuilder: (_, i) => Aparecer(orden: i <= 8 ? i : 0, child: filas[i]()),
    );
  }
}

/// Atrasadas resaltadas: cuántas son, el aviso honesto si se arrastra
/// mucho, y dos salidas de un toque (con deshacer).
class _CabeceraAtrasadas extends ConsumerWidget {
  const _CabeceraAtrasadas({required this.tareas});
  final List<Tarea> tareas;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final n = tareas.length;
    final aviso = avisoArrastre(tareas);
    final rojo = MatixColors.red;
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 6),
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
      decoration: BoxDecoration(
        color: rojo.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: rojo.withValues(alpha: 0.25)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            n == 1 ? '1 ATRASADA' : '$n ATRASADAS',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.6,
              color: rojo,
            ),
          ),
          if (aviso != null) ...[
            const SizedBox(height: 4),
            Text(
              aviso,
              style: TextStyle(fontSize: 13, color: MatixColors.text),
            ),
          ],
          Wrap(
            spacing: 4,
            children: [
              TextButton.icon(
                onPressed: () => moverVariasAHoy(context, ref, tareas),
                icon: const Icon(Icons.today_outlined, size: 18),
                label: const Text('Todo a hoy'),
              ),
              TextButton.icon(
                onPressed: () =>
                    moverVariasAlPlanificador(context, ref, tareas),
                icon: const Icon(Icons.event_available, size: 18),
                label: const Text('Con el planificador'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _FilaLimpiar extends StatelessWidget {
  const _FilaLimpiar({required this.viejas});
  final int viejas;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
      child: Material(
        color: MatixColors.hairline,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute(builder: (_) => const RevisionVencidasScreen()),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    viejas == 1
                        ? '1 tarea vieja sin hacer'
                        : '$viejas tareas viejas sin hacer',
                    style: TextStyle(fontSize: 14, color: MatixColors.text),
                  ),
                ),
                Text(
                  'Limpiar',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: MatixColors.accent,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _FilaTarea extends ConsumerStatefulWidget {
  const _FilaTarea({super.key, required this.tarea});
  final Tarea tarea;

  @override
  ConsumerState<_FilaTarea> createState() => _FilaTareaState();
}

/// Al marcarla (o desmarcarla en Completadas) la fila se va de esa vista:
/// se desvanece y se cierra en vez de desaparecer de golpe. Si falla el
/// guardado, vuelve.
class _FilaTareaState extends ConsumerState<_FilaTarea> {
  bool _saliendo = false;

  @override
  void didUpdateWidget(_FilaTarea old) {
    super.didUpdateWidget(old);
    if (old.tarea.completada != widget.tarea.completada) _saliendo = false;
  }

  @override
  Widget build(BuildContext context) {
    final fila = _fila(context);
    if (menosMovimiento(context)) return fila;
    return TweenAnimationBuilder<double>(
      tween: Tween(end: _saliendo ? 0 : 1),
      duration: MovMatix.media,
      curve: MovMatix.salida,
      child: fila,
      builder: (_, v, child) => ClipRect(
        child: Align(
          alignment: Alignment.topCenter,
          heightFactor: v,
          child: Opacity(opacity: v, child: child),
        ),
      ),
    );
  }

  Widget _fila(BuildContext context) {
    final tarea = widget.tarea;
    final cursos = ref.watch(cursosProvider).valueOrNull ?? const <CursoRef>[];
    final cats =
        ref.watch(categoriasProvider).valueOrNull ?? const <CategoriaRef>[];
    final repo = ref.watch(tareasRepositoryProvider);
    final t = tarea;
    final meta = _metaSecundaria(t, cursos, cats);
    return DeslizarTarea(
      tarea: t,
      child: TareaTile(
        tarea: t,
        metaSecundaria: meta,
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => NuevaTareaScreen(tareaId: t.id)),
        ),
        onToggleCompletada: (v) async {
          if (v != t.completada) setState(() => _saliendo = true);
          try {
            await repo.marcarCompletada(t.id, completada: v);
          } catch (_) {
            if (mounted) setState(() => _saliendo = false);
            rethrow;
          }
          // Una tarea es UNA entidad: completarla acá tiene que reflejarse
          // también en "Tu día" y en el rollover.
          invalidarHub(ref);
          // Solo ofrecemos deshacer al completar.
          if (v && context.mounted) {
            final refrescar = invalidadorHub(context);
            mostrarSnackbarDeshacer(
              context,
              mensaje: '«${t.titulo}» completada',
              onUndo: () async {
                await repo.marcarCompletada(t.id, completada: false);
                refrescar();
              },
            );
          }
        },
      ),
    );
  }
}

class _ListaPorCurso extends ConsumerWidget {
  const _ListaPorCurso({required this.tareas});
  final List<Tarea> tareas;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cursos = ref.watch(cursosProvider).valueOrNull ?? const <CursoRef>[];
    final cats =
        ref.watch(categoriasProvider).valueOrNull ?? const <CategoriaRef>[];
    final repo = ref.watch(tareasRepositoryProvider);

    final mapaCursos = {for (final c in cursos) c.id: c};
    final grupos = <String, List<Tarea>>{};
    for (final t in tareas) {
      grupos.putIfAbsent(t.cursoId ?? '__sin__', () => []).add(t);
    }
    final keysOrdenadas = grupos.keys.toList()
      ..sort((a, b) {
        final na = mapaCursos[a]?.nombre ?? 'zzz';
        final nb = mapaCursos[b]?.nombre ?? 'zzz';
        return na.compareTo(nb);
      });

    return ListView.builder(
      padding: EdgeInsets.fromLTRB(
        0,
        4,
        0,
        MatixLayout.bottomNavGuard(context),
      ),
      itemCount: keysOrdenadas.length,
      itemBuilder: (_, i) {
        final k = keysOrdenadas[i];
        final curso = mapaCursos[k];
        final lista = grupos[k]!;
        return Aparecer(
          orden: i <= 8 ? i : 0,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 4),
                child: Text(
                  (curso?.nombre ?? 'Sin curso').toUpperCase(),
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1.0,
                    color: curso?.colorOrAccent ?? MatixColors.muted,
                  ),
                ),
              ),
              ...lista.map(
                (t) => TareaTile(
                  tarea: t,
                  metaSecundaria: _metaSecundaria(t, cursos, cats),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => NuevaTareaScreen(tareaId: t.id),
                    ),
                  ),
                  onToggleCompletada: (v) async {
                    await repo.marcarCompletada(t.id, completada: v);
                    invalidarHub(ref);
                  },
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

String? _metaSecundaria(
  Tarea t,
  List<CursoRef> cursos,
  List<CategoriaRef> cats,
) {
  if (t.cursoId != null) {
    final c = cursos.firstWhere(
      (e) => e.id == t.cursoId,
      orElse: () => const CursoRef(id: '', nombre: 'Curso'),
    );
    return c.nombre;
  }
  if (t.categoriaId != null) {
    final c = cats.firstWhere(
      (e) => e.id == t.categoriaId,
      orElse: () => const CategoriaRef(id: '', nombre: 'Categoría'),
    );
    return c.nombre;
  }
  return null;
}

class _Vacio extends StatelessWidget {
  const _Vacio({required this.vista, required this.onNueva});
  final VistaTareas vista;

  /// Abre Nueva tarea: el vacío invita a la primera acción.
  final VoidCallback onNueva;
  @override
  Widget build(BuildContext context) {
    final (msg, gesto) = switch (vista) {
      VistaTareas.hoy => ('Nada para hoy. Vas al día.', GestoMatix.feliz),
      VistaTareas.proximo => (
        'Nada con fecha más adelante.',
        GestoMatix.normal,
      ),
      VistaTareas.algunDia => (
        'Nada guardado para algún día.',
        GestoMatix.normal,
      ),
      VistaTareas.todas => (
        'Aún no has creado ninguna tarea.',
        GestoMatix.duerme,
      ),
      VistaTareas.completadas => (
        'No hay tareas completadas todavía.',
        GestoMatix.duerme,
      ),
      VistaTareas.porCurso => (
        'Ninguna tarea asociada a un curso.',
        GestoMatix.normal,
      ),
    };
    // Completadas y Por curso no se llenan creando una tarea nueva.
    final invita =
        vista != VistaTareas.completadas && vista != VistaTareas.porCurso;
    return EstadoVacio(
      texto: msg,
      gesto: gesto,
      accion: invita ? 'Nueva tarea' : null,
      onAccion: invita ? onNueva : null,
    );
  }
}

class _Error extends StatelessWidget {
  const _Error({required this.mensaje, required this.onRetry});
  final String mensaje;
  final VoidCallback onRetry;
  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.error_outline, color: MatixColors.red, size: 40),
            const SizedBox(height: 12),
            Text(
              'No se pudieron cargar las tareas',
              style: TextStyle(fontSize: 16, color: MatixColors.text),
            ),
            const SizedBox(height: 6),
            Text(
              mensaje,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12, color: MatixColors.muted),
            ),
            const SizedBox(height: 16),
            FilledButton(onPressed: onRetry, child: const Text('Reintentar')),
          ],
        ),
      ),
    );
  }
}
