import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../theme/matix_colors.dart';
import '../../../theme/matix_spacing.dart';
import '../../cursos/domain/curso.dart';
import '../../cursos/domain/sesion_clase.dart';
import '../../evaluaciones/domain/evaluacion.dart';
import '../domain/resumen_universidad.dart';
import '../../matix/presentation/manos_libres_screen.dart';
import '../providers/universidad_providers.dart';
import 'detalle_curso_screen.dart';
import 'evaluacion_acciones.dart';
import 'horario_semanal_screen.dart';
import 'nuevo_curso_screen.dart';
import '../../../config.dart';
import '../../../core/error_amable.dart';
import '../../../widgets/refresco_matix.dart';

class UniversidadScreen extends ConsumerWidget {
  const UniversidadScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cursos = ref.watch(cursosListProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Universidad'),
        actions: [
          // Sesión de estudio por voz (Capa 3 Paso 3). Abre manos
          // libres con un seed que pone a Matix en modo "tutor de
          // sesión": empieza preguntando qué repasar.
          if (MatixConfig.cerebroActivo)
            IconButton(
              tooltip: 'Repasar (sesión de estudio)',
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => const ManosLibresScreen(
                    seedMensaje:
                        'Quiero una sesión de estudio. Pregúntame de qué '
                        'apunte quieres tomarme examen.',
                  ),
                ),
              ),
              icon: const Icon(Icons.psychology_alt_outlined),
            ),
          IconButton(
            tooltip: 'Horario de la semana',
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const HorarioSemanalScreen()),
            ),
            icon: const Icon(Icons.view_week_outlined),
          ),
          IconButton(
            tooltip: 'Nuevo curso',
            onPressed: () => Navigator.of(
              context,
            ).push(MaterialPageRoute(builder: (_) => const NuevoCursoScreen())),
            icon: const Icon(Icons.add),
          ),
        ],
      ),
      body: cursos.when(
        loading: () =>
            Center(child: CircularProgressIndicator(color: MatixColors.accent)),
        error: (e, _) => Center(child: Text(explicarError(e))),
        data: (lista) => lista.isEmpty
            ? Center(
                child: Padding(
                  padding: EdgeInsets.all(32),
                  child: Text(
                    'No tienes cursos registrados.\nUsa el + para añadir el primero.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: MatixColors.muted),
                  ),
                ),
              )
            : RefrescoMatix(
                                onRefresh: () async {
                  ref.invalidate(cursosListProvider);
                  ref.invalidate(evaluacionesListProvider);
                  ref.invalidate(sesionesClaseProvider);
                },
                child: _Panel(cursos: lista),
              ),
      ),
    );
  }
}

/// Panel diario: clases de hoy, lo que se viene, lo que falta calificar y
/// los cursos con su próxima evaluación y su promedio.
class _Panel extends ConsumerWidget {
  const _Panel({required this.cursos});
  final List<Curso> cursos;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ahora = DateTime.now();
    final evs =
        ref.watch(evaluacionesListProvider).valueOrNull ?? const <Evaluacion>[];
    final hoy = ref.watch(sesionesDelDiaProvider(ahora));
    final cursoDe = {for (final c in cursos) c.id: c};
    final proximas = proximasEvaluaciones(evs, ahora);
    final porNota = pendientesDeNota(evs, ahora);

    return ListView(
      padding: EdgeInsets.fromLTRB(
        16,
        8,
        16,
        MatixLayout.bottomNavGuard(context),
      ),
      children: [
        const _Titulo('Hoy'),
        if (hoy.isEmpty)
          const _Vacio('Hoy no tienes clases.')
        else
          for (final (s, c) in hoy)
            _ClaseHoy(sesion: s, curso: c, ahora: ahora),
        const _Titulo('Se viene (3 semanas)'),
        if (proximas.isEmpty)
          const _Vacio('Nada pendiente en las próximas 3 semanas.')
        else
          for (final e in proximas.take(8))
            _EvalTile(eval: e, curso: cursoDe[e.cursoId], ahora: ahora),
        if (porNota.isNotEmpty) ...[
          const _Titulo('¿Cómo te fue? Pon la nota'),
          for (final e in porNota.take(5))
            _EvalTile(eval: e, curso: cursoDe[e.cursoId], ahora: ahora),
        ],
        const _Titulo('Cursos'),
        for (final c in cursos)
          _CursoCard(
            curso: c,
            evs: evs.where((e) => e.cursoId == c.id).toList(),
            ahora: ahora,
          ),
      ],
    );
  }
}

class _Titulo extends StatelessWidget {
  const _Titulo(this.t);
  final String t;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(6, 16, 6, 6),
    child: Text(
      t.toUpperCase(),
      style: TextStyle(
        fontSize: 11.5,
        fontWeight: FontWeight.w700,
        letterSpacing: 1,
        color: MatixColors.muted,
      ),
    ),
  );
}

class _Vacio extends StatelessWidget {
  const _Vacio(this.t);
  final String t;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(6, 0, 6, 4),
    child: Text(t, style: TextStyle(color: MatixColors.muted)),
  );
}

class _ClaseHoy extends StatelessWidget {
  const _ClaseHoy({
    required this.sesion,
    required this.curso,
    required this.ahora,
  });
  final SesionClase sesion;
  final Curso? curso;
  final DateTime ahora;

  @override
  Widget build(BuildContext context) {
    final ini = sesion.inicioEn(ahora);
    final fin = sesion.finEn(ahora);
    final enCurso = !ahora.isBefore(ini) && ahora.isBefore(fin);
    final paso = !ahora.isBefore(fin);
    final color = _colorCurso(curso?.color);
    return Opacity(
      opacity: paso ? 0.5 : 1,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 3),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: MatixColors.card,
          borderRadius: BorderRadius.circular(12),
          border: Border(left: BorderSide(color: color, width: 4)),
        ),
        child: Row(
          children: [
            Text(
              '${sesion.horaInicio.substring(0, 5)} – ${sesion.horaFin.substring(0, 5)}',
              style: TextStyle(
                fontWeight: FontWeight.w700,
                color: MatixColors.text,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                [
                  curso?.nombre ?? 'Clase',
                  if (sesion.ubicacion != null) sesion.ubicacion!,
                ].join(' · '),
                style: TextStyle(color: MatixColors.text),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            if (enCurso)
              Text(
                'Ahora',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: MatixColors.accent,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _EvalTile extends ConsumerWidget {
  const _EvalTile({
    required this.eval,
    required this.curso,
    required this.ahora,
  });
  final Evaluacion eval;
  final Curso? curso;
  final DateTime ahora;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final dias = diasHasta(eval.fecha, ahora);
    final color = dias < 0
        ? MatixColors.muted
        : dias <= 2
        ? MatixColors.red
        : dias <= 7
        ? MatixColors.amber
        : MatixColors.accent;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Material(
        color: MatixColors.card,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () => mostrarAccionesEvaluacion(context, ref, eval),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Row(
              children: [
                Container(
                  width: 74,
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    cuandoLegible(eval.fecha, ahora),
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: color,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        eval.titulo,
                        style: TextStyle(
                          fontWeight: FontWeight.w600,
                          color: MatixColors.text,
                        ),
                      ),
                      Text(
                        '${eval.tipo.label} · ${curso?.nombre ?? ''}',
                        style: TextStyle(
                          fontSize: 12,
                          color: MatixColors.muted,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
                if (dias < 0)
                  Icon(
                    Icons.grade_outlined,
                    color: MatixColors.accent,
                    size: 20,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _CursoCard extends StatelessWidget {
  const _CursoCard({
    required this.curso,
    required this.evs,
    required this.ahora,
  });
  final Curso curso;
  final List<Evaluacion> evs;
  final DateTime ahora;
  @override
  Widget build(BuildContext context) {
    final color = _colorCurso(curso.color);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Material(
        color: MatixColors.card,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => DetalleCursoScreen(cursoId: curso.id),
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.16),
                    border: Border.all(color: color.withValues(alpha: 0.4)),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    curso.nombre.isEmpty ? '?' : curso.nombre[0].toUpperCase(),
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      color: color,
                    ),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        curso.nombre,
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: MatixColors.text,
                        ),
                      ),
                      Text(
                        _resumenCurso(curso, evs, ahora),
                        style: TextStyle(
                          fontSize: 12,
                          color: MatixColors.muted,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
                Icon(Icons.chevron_right, color: MatixColors.muted),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// "Promedio 14.5 · Parcial en 3 días", o el profesor si no hay nada. Puro.
String _resumenCurso(Curso c, List<Evaluacion> evs, DateTime ahora) {
  final partes = <String>[];
  final prom = promedioSobre20(evs);
  if (prom != null) partes.add('Promedio ${prom.toStringAsFixed(1)}');
  final prox = proximasEvaluaciones(evs, ahora, dias: 365);
  if (prox.isNotEmpty) {
    partes.add(
      '${prox.first.titulo} ${cuandoLegible(prox.first.fecha, ahora).toLowerCase()}',
    );
  }
  if (partes.isEmpty) return c.profesor ?? 'Sin evaluaciones aún';
  return partes.join(' · ');
}

Color _colorCurso(String? hex) {
  if (hex == null || hex.length != 7) return MatixColors.accent;
  final v = int.tryParse(hex.substring(1), radix: 16);
  return v == null
      ? MatixColors.accent
      : MatixColors.legible(Color(0xFF000000 | v));
}
