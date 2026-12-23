import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../theme/matix_colors.dart';
import '../../cursos/domain/curso.dart';
import '../../cursos/domain/sesion_clase.dart';
import '../../evaluaciones/domain/evaluacion.dart';
import '../domain/resumen_universidad.dart';
import '../providers/universidad_providers.dart';
import 'evaluacion_acciones.dart';
import 'nueva_evaluacion_screen.dart';
import 'nuevo_curso_screen.dart';
import 'sesion_clase_dialog.dart';
import '../../../core/error_amable.dart';
import '../../../widgets/estados.dart' show Esqueleto;

class DetalleCursoScreen extends ConsumerWidget {
  const DetalleCursoScreen({super.key, required this.cursoId});
  final String cursoId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cursos = ref.watch(cursosListProvider);
    final evs = ref.watch(evaluacionesDeCursoProvider(cursoId));

    final curso = cursos.maybeWhen(
      data: (xs) => xs.firstWhere(
        (c) => c.id == cursoId,
        orElse: () => Curso(
          id: cursoId,
          nombre: 'Curso',
          creadoEn: DateTime.now(),
          actualizadoEn: DateTime.now(),
        ),
      ),
      orElse: () => Curso(
        id: cursoId,
        nombre: 'Curso',
        creadoEn: DateTime.now(),
        actualizadoEn: DateTime.now(),
      ),
    );

    return Scaffold(
      appBar: AppBar(
        title: Text(curso.nombre),
        actions: [
          IconButton(
            tooltip: 'Nueva evaluación',
            icon: const Icon(Icons.add),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => NuevaEvaluacionScreen(cursoId: cursoId),
              ),
            ),
          ),
          PopupMenuButton<String>(
            tooltip: 'Más',
            onSelected: (v) async {
              if (v == 'editar') {
                await Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => NuevoCursoScreen(curso: curso),
                  ),
                );
              } else if (v == 'borrar') {
                await _borrarCurso(context, ref, curso);
              }
            },
            itemBuilder: (_) => [
              const PopupMenuItem(value: 'editar', child: Text('Editar curso')),
              PopupMenuItem(
                value: 'borrar',
                child: Text(
                  'Borrar curso',
                  style: TextStyle(color: MatixColors.red),
                ),
              ),
            ],
          ),
        ],
      ),
      body: evs.when(
        loading: () => const Esqueleto(filas: 5),
        error: (e, _) => Center(child: Text(explicarError(e))),
        data: (lista) {
          final ahora = DateTime.now();
          final promedio = promedioSobre20(lista);
          final necesaria = notaNecesaria(lista);
          final proximas = lista
              .where((e) => !e.tieneNota && diasHasta(e.fecha, ahora) >= 0)
              .toList();
          final porCalificar =
              lista
                  .where((e) => !e.tieneNota && diasHasta(e.fecha, ahora) < 0)
                  .toList()
                ..sort((a, b) => b.fecha.compareTo(a.fecha));
          final pasadas = lista.where((e) => e.tieneNota).toList()
            ..sort((a, b) => b.fecha.compareTo(a.fecha));
          final sesiones = ref.watch(sesionesDeCursoProvider(cursoId));
          return ListView(
            padding: const EdgeInsets.fromLTRB(0, 12, 0, 24),
            children: [
              if (curso.profesor != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                  child: Text(
                    'Profesor/a · ${curso.profesor}',
                    style: TextStyle(color: MatixColors.muted),
                  ),
                ),

              _SeccionHorario(cursoId: cursoId, sesiones: sesiones),
              if (promedio != null)
                Container(
                  margin: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: MatixColors.card,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.star_rate_rounded, color: MatixColors.amber),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'PROMEDIO ACTUAL',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: MatixColors.muted,
                                letterSpacing: 1.0,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              '${promedio.toStringAsFixed(2)} / 20',
                              style: TextStyle(
                                fontSize: 24,
                                fontWeight: FontWeight.w700,
                                color: promedio >= notaAprobatoria
                                    ? MatixColors.text
                                    : MatixColors.red,
                              ),
                            ),
                            if (necesaria != null) ...[
                              const SizedBox(height: 6),
                              Text(
                                necesaria.frase(),
                                style: TextStyle(
                                  fontSize: 13,
                                  height: 1.35,
                                  color: MatixColors.muted,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                ),

              if (proximas.isNotEmpty) const _Section('Próximas evaluaciones'),
              ...proximas.map((e) => _EvalRow(eval: e)),

              if (porCalificar.isNotEmpty)
                const _Section('Por calificar (toca para poner la nota)'),
              ...porCalificar.map((e) => _EvalRow(eval: e)),

              if (pasadas.isNotEmpty) const _Section('Calificadas'),
              ...pasadas.map((e) => _EvalRow(eval: e)),

              if (lista.isEmpty)
                Padding(
                  padding: EdgeInsets.all(32),
                  child: Text(
                    'Aún no hay evaluaciones para este curso.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: MatixColors.muted),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _SeccionHorario extends ConsumerWidget {
  const _SeccionHorario({required this.cursoId, required this.sesiones});
  final String cursoId;
  final List<SesionClase> sesiones;

  static const _dias = ['Lun', 'Mar', 'Mié', 'Jue', 'Vie', 'Sáb', 'Dom'];

  Future<void> _agregar(BuildContext context) async {
    await showDialog<void>(
      context: context,
      builder: (_) => SesionClaseDialog(cursoId: cursoId),
    );
  }

  Future<void> _editar(BuildContext context, SesionClase s) async {
    await showDialog<void>(
      context: context,
      builder: (_) => SesionClaseDialog(cursoId: cursoId, sesion: s),
    );
  }

  Future<void> _borrar(WidgetRef ref, String sesionId) async {
    await ref.read(cursosRepoProvider).borrarSesion(sesionId);
    ref.invalidate(sesionesClaseProvider);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(22, 16, 22, 6),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  'HORARIO',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1.0,
                    color: MatixColors.muted,
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Añadir sesión',
                onPressed: () => _agregar(context),
                icon: const Icon(Icons.add, size: 20),
              ),
            ],
          ),
        ),
        if (sesiones.isEmpty)
          Padding(
            padding: EdgeInsets.fromLTRB(22, 0, 22, 12),
            child: Text(
              'Sin sesiones recurrentes. Añade una para que aparezca '
              'en el calendario automáticamente.',
              style: TextStyle(
                fontSize: 12.5,
                color: MatixColors.muted,
                height: 1.4,
              ),
            ),
          ),
        ...sesiones.map(
          (s) => Padding(
            padding: const EdgeInsets.fromLTRB(16, 3, 16, 3),
            child: InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: () => _editar(context, s),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: MatixColors.card,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        color: MatixColors.accent.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        _dias[s.diaSemana],
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          color: MatixColors.accent,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${s.horaInicio.substring(0, 5)} – ${s.horaFin.substring(0, 5)}',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: MatixColors.text,
                            ),
                          ),
                          if (s.ubicacion != null)
                            Text(
                              s.ubicacion!,
                              style: TextStyle(
                                fontSize: 12,
                                color: MatixColors.muted,
                              ),
                            ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'Borrar',
                      icon: Icon(
                        Icons.delete_outline,
                        color: MatixColors.red,
                        size: 20,
                      ),
                      onPressed: () => _borrar(ref, s.id),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _Section extends StatelessWidget {
  const _Section(this.t);
  final String t;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(22, 18, 22, 8),
    child: Text(
      t.toUpperCase(),
      style: TextStyle(
        fontSize: 11.5,
        fontWeight: FontWeight.w700,
        letterSpacing: 1.0,
        color: MatixColors.muted,
      ),
    ),
  );
}

class _EvalRow extends ConsumerWidget {
  const _EvalRow({required this.eval});
  final Evaluacion eval;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final fecha = DateFormat(
      "EEE d MMM HH:mm",
      'es',
    ).format(eval.fecha.toLocal());
    final ahora = DateTime.now();
    final dias = diasHasta(eval.fecha, ahora);
    final esVencida = !eval.tieneNota && dias < 0;
    final urgente = !eval.tieneNota && dias >= 0 && dias <= 2;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => mostrarAccionesEvaluacion(context, ref, eval),
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: MatixColors.card,
            borderRadius: BorderRadius.circular(12),
            border: esVencida
                ? Border.all(color: MatixColors.red.withValues(alpha: 0.4))
                : null,
          ),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: MatixColors.accent.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  eval.tipo.label,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: MatixColors.accent,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      eval.titulo,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: MatixColors.text,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      eval.tieneNota
                          ? fecha
                          : '$fecha · ${cuandoLegible(eval.fecha, ahora)}',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: urgente ? FontWeight.w700 : null,
                        color: esVencida
                            ? MatixColors.red
                            : urgente
                            ? MatixColors.amber
                            : MatixColors.muted,
                      ),
                    ),
                  ],
                ),
              ),
              if (eval.tieneNota)
                Text(
                  '${eval.notaObtenida!.toStringAsFixed(1)}'
                  ' / ${(eval.notaMaxima ?? 20).toStringAsFixed(0)}',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: MatixColors.green,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

Future<void> _borrarCurso(
  BuildContext context,
  WidgetRef ref,
  Curso curso,
) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Borrar curso'),
      content: Text(
        'Se borra «${curso.nombre}» junto con sus evaluaciones, notas y '
        'horario. No se puede deshacer.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: MatixColors.red),
          onPressed: () => Navigator.pop(ctx, true),
          child: const Text('Borrar'),
        ),
      ],
    ),
  );
  if (ok != true || !context.mounted) return;
  await ref.read(cursosRepoProvider).borrar(curso.id);
  ref.invalidate(cursosListProvider);
  ref.invalidate(evaluacionesListProvider);
  ref.invalidate(sesionesClaseProvider);
  if (context.mounted) Navigator.of(context).pop();
}
