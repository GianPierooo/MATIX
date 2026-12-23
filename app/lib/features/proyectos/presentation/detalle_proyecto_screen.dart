import 'package:matix/core/formatos.dart';
import 'package:matix/core/comandos/fechas_es.dart' show ahoraLima;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../api/matix_client.dart';
import '../../../core/errores_legibles.dart';
import '../../../theme/matix_colors.dart';
import '../../../theme/area_colors.dart';
import '../../../widgets/estados.dart';
import '../../apuntes/presentation/editor_apunte_screen.dart';
import '../../apuntes/providers/apuntes_providers.dart';
import '../../tareas/presentation/nueva_tarea_screen.dart';
import '../../tareas/presentation/widgets/captura_tarea_rapida.dart';
import '../../tareas/providers/tareas_providers.dart';
import '../domain/bloque_protegido.dart';
import '../domain/orden_proyectos.dart';
import '../domain/proyecto.dart';
import '../providers/proyectos_providers.dart';
import 'selector_accion_siguiente.dart';
import 'widgets/arbol_editable.dart';
import '../../../core/error_amable.dart';
import '../../../widgets/refresco_matix.dart';
import '../../../widgets/animados.dart';

class DetalleProyectoScreen extends ConsumerWidget {
  const DetalleProyectoScreen({super.key, required this.proyectoId});
  final String proyectoId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = ref.watch(proyectoProvider(proyectoId));
    // Fiesta corta cuando el plan llega al 100 % (no al abrir uno que ya
    // estaba completo: solo en el paso de menos de 100 a 100).
    ref.listen(proyectoProvider(proyectoId), (antes, ahora) {
      final a = antes?.valueOrNull?.avance;
      final d = ahora.valueOrNull?.avance;
      if (a != null && a < 100 && d != null && d >= 100) {
        celebrar(context, texto: 'Plan completo. Bien hecho.');
      }
    });

    return Scaffold(
      appBar: AppBar(
        title: const Text('Proyecto'),
        actions: [
          IconButton(
            tooltip: 'Borrar',
            icon: Icon(Icons.delete_outline, color: MatixColors.red),
            onPressed: () => _confirmarBorrar(context, ref),
          ),
        ],
      ),
      body: p.when(
        loading: () => const Esqueleto(filas: 6),
        error: (e, _) => EstadoError(
          texto: textoDeError(e),
          onReintentar: () => ref.invalidate(proyectoProvider(proyectoId)),
        ),
        data: (proy) => RefrescoMatix(
          onRefresh: () async {
            ref.invalidate(arbolProyectoProvider(proyectoId));
            ref.invalidate(tareasProvider);
            ref.invalidate(apuntesListProvider);
            await ref
                .refresh(proyectoProvider(proyectoId).future)
                .catchError((_) => proy);
          },
          child: _Cuerpo(proyecto: proy),
        ),
      ),
    );
  }

  Future<void> _confirmarBorrar(BuildContext context, WidgetRef ref) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Borrar proyecto'),
        content: const Text(
          'Las tareas, apuntes y eventos asociados se quedan sin proyecto '
          '(no se borran). ¿Continuar?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: MatixColors.red),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Borrar'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await ref.read(proyectosRepositoryProvider).borrar(proyectoId);
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(textoDeError(e))));
      }
      return;
    }
    ref.invalidate(proyectosListProvider);
    if (context.mounted) Navigator.of(context).pop();
  }
}

/// Prioridad del proyecto activo (#1, #2, #3) con "Cambiar": elige el
/// lugar y los demás se corren (RPC `proyectos_ordenar`, sin choques).
class _Prioridad extends ConsumerWidget {
  const _Prioridad({required this.proyecto});
  final Proyecto proyecto;

  Future<void> _cambiar(
    BuildContext context,
    WidgetRef ref,
    List<Proyecto> activos,
  ) async {
    final actual = activos.indexWhere((p) => p.id == proyecto.id);
    final pos = await showModalBottomSheet<int>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Text(
                'Elige su lugar; los demás se corren.',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
              ),
            ),
            for (var i = 0; i < activos.length; i++)
              ListTile(
                leading: CircleAvatar(
                  radius: 14,
                  child: Text('${i + 1}', style: const TextStyle(fontSize: 13)),
                ),
                title: Text(
                  i == actual ? '${activos[i].nombre} (este)' : activos[i].nombre,
                ),
                selected: i == actual,
                onTap: () => Navigator.pop(ctx, i),
              ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (pos == null || pos == actual) return;
    try {
      await ref
          .read(proyectosRepositoryProvider)
          .ordenar(ordenConMovido(activos, proyecto.id, pos));
      ref.invalidate(proyectosListProvider);
      ref.invalidate(proyectoProvider(proyecto.id));
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(textoDeError(e))));
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final todos = ref.watch(proyectosListProvider).valueOrNull;
    final activos = todos == null ? null : activosEnOrden(todos);
    final n = proyecto.prioridad;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      child: Row(
        children: [
          Text(
            n == null ? 'Sin número de prioridad' : 'Prioridad #$n',
            style: TextStyle(fontSize: 14, color: MatixColors.text),
          ),
          const Spacer(),
          TextButton(
            onPressed: activos == null || activos.length < 2
                ? null
                : () => _cambiar(context, ref, activos),
            child: const Text('Cambiar'),
          ),
        ],
      ),
    );
  }
}

class _Cuerpo extends ConsumerWidget {
  const _Cuerpo({required this.proyecto});
  final Proyecto proyecto;

  Future<void> _cambiarEstado(
    BuildContext context,
    WidgetRef ref,
    EstadoProyecto nuevo,
  ) async {
    final repo = ref.read(proyectosRepositoryProvider);
    try {
      // Reactivar uno pausado cuyo número ya tiene otro activo: la base lo
      // rechazaría. En vez de un error, se ofrece dónde ponerlo.
      if (nuevo == EstadoProyecto.activo) {
        final todos = await ref.read(proyectosListProvider.future);
        final otro = chocaAlReactivar(proyecto, todos);
        if (otro != null) {
          if (!context.mounted) return;
          final activos = activosEnOrden(todos);
          final pos = await _preguntarPosicion(context, otro, activos.length);
          if (pos == null) return;
          await repo.actualizar(proyecto.id, {
            'estado': EstadoProyecto.activo.toJson(),
            'prioridad': null,
          });
          await repo.ordenar(ordenConMovido(activos, proyecto.id, pos));
          ref.invalidate(proyectosListProvider);
          ref.invalidate(proyectoProvider(proyecto.id));
          return;
        }
      }
      await repo.cambiarEstado(proyecto.id, nuevo);
      ref.invalidate(proyectosListProvider);
      ref.invalidate(proyectoProvider(proyecto.id));
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(textoDeError(e))));
      }
    }
  }

  /// "El #N ya lo tiene X": primero o al final. Null = cancelar.
  Future<int?> _preguntarPosicion(
    BuildContext context,
    Proyecto otro,
    int activos,
  ) => showDialog<int>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('¿Dónde lo pongo?'),
      content: Text(
        'El número ${proyecto.prioridad} ya lo tiene «${otro.nombre}». '
        'Puedo ponerlo primero y correr los demás, o al final.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: const Text('Cancelar'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(ctx, activos),
          child: const Text('Al final'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(ctx, 0),
          child: const Text('Primero'),
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final calorColor = proyecto.enRiesgo
        ? MatixColors.amber
        : proyecto.sinActividad
        ? MatixColors.muted
        : MatixColors.green;
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(0, 12, 0, 24),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                proyecto.nombre,
                style: TextStyle(
                  fontSize: 28,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.7,
                  color: MatixColors.text,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                '${proyecto.estado.label} · ${proyecto.etiquetaEstado}',
                style: TextStyle(fontSize: 13, color: calorColor),
              ),
              if (proyecto.descripcion != null) ...[
                const SizedBox(height: 6),
                Text(
                  proyecto.descripcion!,
                  style: TextStyle(
                    fontSize: 14,
                    color: MatixColors.muted,
                    height: 1.5,
                  ),
                ),
              ],
            ],
          ),
        ),

        if (proyecto.estado == EstadoProyecto.activo && !proyecto.esSkill)
          _Prioridad(proyecto: proyecto),

        _BloqueAccionSiguiente(proyecto: proyecto),

        _TarjetaMeta(proyecto: proyecto),

        // Plan (árbol): fases → pasos, editable a mano o desde plantilla.
        ArbolEditable(proyectoId: proyecto.id),

        _FechaMeta(proyecto: proyecto),

        _NotasYTareas(proyectoId: proyecto.id),

        _BloqueInfo(
          titulo: 'ÚLTIMA ACTIVIDAD',
          cuerpo: fechaYHoraMatix(
            ahoraLima(proyecto.ultimaActividadEn),
            "EEEE d 'de' MMMM",
            union: ' a las ',
          ),
        ),

        if (proyecto.inactivoDesde != null)
          _BloqueInfo(
            titulo: 'INACTIVO DESDE',
            cuerpo: DateFormat(
              "d MMM yyyy",
              'es',
            ).format(ahoraLima(proyecto.inactivoDesde!)),
            color: MatixColors.amber,
          ),

        // Bloque protegido: ventana de tiempo semanal que el usuario
        // reserva para este proyecto. Si está definido lo mostramos
        // como referencia visible (la BD lo guarda en JSONB).
        if (BloqueProtegido.parse(proyecto.bloqueProtegido) != null)
          _BloqueInfo(
            titulo: 'BLOQUE PROTEGIDO',
            cuerpo: BloqueProtegido.parse(proyecto.bloqueProtegido)!.legible(),
            color: MatixColors.accent,
          ),

        // Acciones de estado
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
          child: Row(
            children: [
              if (proyecto.estado != EstadoProyecto.activo)
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () =>
                        _cambiarEstado(context, ref, EstadoProyecto.activo),
                    icon: Icon(
                      Icons.play_arrow_rounded,
                      color: MatixColors.green,
                    ),
                    label: const Text('Activar'),
                  ),
                ),
              if (proyecto.estado == EstadoProyecto.activo) ...[
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () =>
                        _cambiarEstado(context, ref, EstadoProyecto.aparcado),
                    icon: Icon(
                      Icons.pause_circle_outline,
                      color: MatixColors.amber,
                    ),
                    label: const Text('Pausar'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () =>
                        _cambiarEstado(context, ref, EstadoProyecto.terminado),
                    icon: Icon(
                      Icons.check_circle_outline,
                      color: MatixColors.green,
                    ),
                    label: const Text('Terminar'),
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

/// Bloque destacado de "Acción siguiente" del proyecto.
///
/// - Si el proyecto tiene `tarea_siguiente_id`: muestra la tarea y
///   ofrece dos acciones: "Marcar hecha → ¿siguiente?" y "Cambiar".
/// - Si no la tiene: muestra un botón grande "Definir acción
///   siguiente" que abre el selector.
class _BloqueAccionSiguiente extends ConsumerWidget {
  const _BloqueAccionSiguiente({required this.proyecto});
  final Proyecto proyecto;

  Future<void> _abrirSelector(BuildContext context, WidgetRef ref) async {
    final res = await showModalBottomSheet<String?>(
      context: context,
      isScrollControlled: true,
      backgroundColor: MatixColors.cardHi,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (_) => SelectorAccionSiguiente(proyectoId: proyecto.id),
    );
    if (res == null) return;
    // res == '' significa "quitar"; res no vacío = id de tarea.
    final repo = ref.read(proyectosRepositoryProvider);
    try {
      await repo.actualizar(proyecto.id, {
        'tarea_siguiente_id': res.isEmpty ? null : res,
      });
      ref.invalidate(proyectosListProvider);
      ref.invalidate(proyectoProvider(proyecto.id));
    } on MatixApiException catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(e.message)));
      }
    }
  }

  Future<void> _marcarHecha(BuildContext context, WidgetRef ref) async {
    final tareaId = proyecto.tareaSiguienteId;
    if (tareaId == null) return;
    final tareasRepo = ref.read(tareasRepositoryProvider);
    try {
      await tareasRepo.marcarCompletada(tareaId, completada: true);
      ref.invalidate(tareasProvider);
      // Limpiar la acción siguiente del proyecto y abrir el selector
      // para que el usuario elija la próxima.
      await ref.read(proyectosRepositoryProvider).actualizar(proyecto.id, {
        'tarea_siguiente_id': null,
      });
      ref.invalidate(proyectoProvider(proyecto.id));
      ref.invalidate(proyectosListProvider);
      if (context.mounted) {
        await _abrirSelector(context, ref);
      }
    } on MatixApiException catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(e.message)));
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tareaId = proyecto.tareaSiguienteId;
    final tarea = tareaId == null
        ? null
        : ref.watch(tareaPorIdProvider(tareaId));
    final accentColor = proyecto.esActivo
        ? MatixColors.accent
        : MatixColors.muted;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 6),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: tarea == null
              ? MatixColors.card
              : accentColor.withValues(alpha: 0.10),
          borderRadius: BorderRadius.circular(14),
          border: tarea == null
              ? Border.all(color: MatixColors.tinte.withValues(alpha: 0.04))
              : Border.all(color: accentColor.withValues(alpha: 0.30)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'ACCIÓN SIGUIENTE',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                letterSpacing: 1.0,
                color: tarea == null ? MatixColors.muted : accentColor,
              ),
            ),
            const SizedBox(height: 8),
            if (tarea == null)
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: () => _abrirSelector(context, ref),
                  icon: const Icon(Icons.add),
                  label: const Text('Definir acción siguiente'),
                ),
              )
            else ...[
              Row(
                children: [
                  Container(
                    width: 18,
                    height: 18,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: accentColor.withValues(alpha: 0.55),
                        width: 1.8,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      tarea.titulo,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: MatixColors.text,
                        height: 1.3,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    flex: 2,
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: accentColor,
                        foregroundColor: Colors.white,
                      ),
                      onPressed: () => _marcarHecha(context, ref),
                      icon: const Icon(Icons.check, size: 18),
                      label: const Text('Marcar hecha'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => _abrirSelector(context, ref),
                      child: const Text('Cambiar'),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _BloqueInfo extends StatelessWidget {
  const _BloqueInfo({required this.titulo, required this.cuerpo, this.color});
  final String titulo;
  final String cuerpo;
  final Color? color;
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 6),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: MatixColors.card,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              titulo,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                letterSpacing: 1.0,
                color: color ?? MatixColors.muted,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              cuerpo,
              style: TextStyle(
                fontSize: 14,
                color: MatixColors.text,
                height: 1.5,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Fecha meta opcional. Con fecha meta, 14 días sin actividad lo ponen en
/// riesgo (rojo); sin ella, solo se marca en gris.
class _FechaMeta extends ConsumerWidget {
  const _FechaMeta({required this.proyecto});
  final Proyecto proyecto;

  Future<void> _guardar(
    BuildContext context,
    WidgetRef ref,
    DateTime? fecha,
  ) async {
    try {
      await ref.read(proyectosRepositoryProvider).actualizar(proyecto.id, {
        'fecha_meta': fecha == null
            ? null
            : DateFormat('yyyy-MM-dd').format(fecha),
      });
      ref.invalidate(proyectoProvider(proyecto.id));
      ref.invalidate(proyectosListProvider);
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('No pude guardar la fecha meta. ${explicarError(e)}'),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final f = proyecto.fechaMeta;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 6),
      child: Material(
        color: MatixColors.card,
        borderRadius: BorderRadius.circular(14),
        child: ListTile(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          leading: const Icon(Icons.flag_outlined),
          title: Text(
            f == null
                ? 'Sin fecha meta'
                : 'Meta: ${DateFormat("d 'de' MMMM 'de' y", 'es').format(f)}',
          ),
          subtitle: const Text(
            'Con fecha meta, 14 días sin avanzar lo marcan en riesgo.',
          ),
          trailing: f == null
              ? null
              : IconButton(
                  tooltip: 'Quitar fecha meta',
                  icon: const Icon(Icons.close),
                  onPressed: () => _guardar(context, ref, null),
                ),
          onTap: () async {
            final hoy = DateTime.now();
            final inicial = f ?? hoy.add(const Duration(days: 30));
            // El rango incluye siempre la fecha guardada: una meta vieja
            // (antes del año pasado) no debe tumbar el selector.
            final primera = DateTime(hoy.year - 1);
            final ultima = DateTime(hoy.year + 10);
            final elegida = await showDatePicker(
              context: context,
              initialDate: inicial,
              firstDate: inicial.isBefore(primera) ? inicial : primera,
              lastDate: inicial.isAfter(ultima) ? inicial : ultima,
            );
            if (elegida != null && context.mounted) {
              await _guardar(context, ref, elegida);
            }
          },
        ),
      ),
    );
  }
}

/// La meta con su fecha, la barra y cuántos pasos van.
class _TarjetaMeta extends ConsumerWidget {
  const _TarjetaMeta({required this.proyecto});
  final Proyecto proyecto;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final nodos =
        ref.watch(arbolProyectoProvider(proyecto.id)).valueOrNull ??
        const <NodoArbol>[];
    final hijos = nodos.where((n) => !n.esRaiz).toList();
    final pasos = hijos.isEmpty ? nodos : hijos;
    final hechos = pasos.where((n) => n.hecho).length;
    final f = proyecto.fechaMeta;
    final hoy = DateTime.now();
    final faltan = f == null
        ? null
        : DateTime(
            f.year,
            f.month,
            f.day,
          ).difference(DateTime(hoy.year, hoy.month, hoy.day)).inDays;
    final naranja = AreaMatix.proyectos.fg;
    final linea = [
      if (pasos.isNotEmpty) '$hechos de ${pasos.length} pasos',
      if (faltan != null)
        faltan > 1
            ? 'faltan $faltan días'
            : faltan == 1
            ? 'falta 1 día'
            : faltan == 0
            ? 'es hoy'
            : 'la fecha ya pasó',
    ].join(' · ');
    if (proyecto.lineaMeta == null && f == null && proyecto.avance == null) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 6),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AreaMatix.proyectos.bg,
          borderRadius: BorderRadius.circular(18),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              f == null
                  ? 'META'
                  : 'META · ${DateFormat("d 'de' MMMM", 'es').format(f).toUpperCase()}',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: naranja,
              ),
            ),
            if (proyecto.lineaMeta != null) ...[
              const SizedBox(height: 6),
              Text(
                proyecto.lineaMeta!,
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                  color: MatixColors.text,
                ),
              ),
            ],
            if (proyecto.avance != null) ...[
              const SizedBox(height: 10),
              BarraAnimada(
                valor: proyecto.avance! / 100,
                alto: 8,
                color: naranja,
                fondo: MatixColors.card,
              ),
            ],
            if (linea.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                linea,
                style: TextStyle(fontSize: 13, color: MatixColors.text),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Apuntes y tareas pendientes del proyecto, cada uno con su lista.
class _NotasYTareas extends ConsumerWidget {
  const _NotasYTareas({required this.proyectoId});
  final String proyectoId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final apuntes = (ref.watch(apuntesListProvider).valueOrNull ?? const [])
        .where((a) => a.proyectoId == proyectoId)
        .toList();
    final tareas = (ref.watch(tareasProvider).valueOrNull ?? const [])
        .where((t) => t.proyectoId == proyectoId && !t.completada)
        .toList();
    Widget fila(String texto, List<(String, Widget)> items, String vacio) =>
        ListTile(
          title: Text(texto),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => Scaffold(
                appBar: AppBar(title: Text(texto)),
                body: items.isEmpty
                    ? EstadoVacio(texto: vacio)
                    : ListView(
                        children: [
                          for (final (t, destino) in items)
                            ListTile(
                              title: Text(t),
                              trailing: const Icon(Icons.chevron_right),
                              onTap: () => Navigator.of(context).push(
                                MaterialPageRoute(builder: (_) => destino),
                              ),
                            ),
                        ],
                      ),
              ),
            ),
          ),
        );
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(left: 4, bottom: 8),
            child: Text(
              'NOTAS Y TAREAS DEL PROYECTO',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                letterSpacing: 0.6,
                color: MatixColors.muted,
              ),
            ),
          ),
          Material(
            color: MatixColors.card,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: BorderSide(color: MatixColors.hairline),
            ),
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                fila(
                  apuntes.length == 1
                      ? '1 apunte'
                      : '${apuntes.length} apuntes',
                  [
                    for (final a in apuntes)
                      (a.titulo, EditorApunteScreen(apunteId: a.id)),
                  ],
                  'Este proyecto aún no tiene apuntes.',
                ),
                Divider(height: 1, color: MatixColors.hairline),
                fila(
                  tareas.length == 1
                      ? '1 tarea pendiente'
                      : '${tareas.length} tareas pendientes',
                  [
                    for (final t in tareas)
                      (t.titulo, NuevaTareaScreen(tareaId: t.id)),
                  ],
                  'No hay tareas pendientes en este proyecto.',
                ),
              ],
            ),
          ),
          // Una tarea del proyecto en una línea, con su fecha si la dices.
          CapturaTareaRapida(
            proyectoId: proyectoId,
            margen: const EdgeInsets.only(top: 8),
            pista: 'Tarea del proyecto: avance el lunes',
          ),
        ],
      ),
    );
  }
}
