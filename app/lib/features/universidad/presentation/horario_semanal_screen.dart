import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../theme/matix_colors.dart';
import '../../../theme/matix_spacing.dart';
import '../../cursos/domain/curso.dart';
import '../../cursos/domain/sesion_clase.dart';
import '../providers/universidad_providers.dart';
import 'detalle_curso_screen.dart';
import '../../../core/error_amable.dart';
import '../../../widgets/estados.dart' show Esqueleto;

const _nombresDia = [
  'Lunes',
  'Martes',
  'Miércoles',
  'Jueves',
  'Viernes',
  'Sábado',
  'Domingo',
];

/// Agrupa las sesiones por día de la semana (0=lunes), cada día ordenado por
/// hora. Solo devuelve los días que tienen clase. Puro.
List<(int, List<SesionClase>)> horarioPorDia(List<SesionClase> sesiones) {
  final por = <int, List<SesionClase>>{};
  for (final s in sesiones) {
    (por[s.diaSemana] ??= []).add(s);
  }
  return [
    for (var d = 0; d < 7; d++)
      if (por[d] != null)
        (d, por[d]!..sort((a, b) => a.horaInicio.compareTo(b.horaInicio))),
  ];
}

/// Horario de clases de toda la semana, con el día de hoy marcado.
class HorarioSemanalScreen extends ConsumerWidget {
  const HorarioSemanalScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(sesionesClaseProvider);
    final cursos = ref.watch(cursosListProvider).valueOrNull ?? const <Curso>[];
    final cursoDe = {for (final c in cursos) c.id: c};
    final hoy = DateTime.now().weekday - 1;

    return Scaffold(
      appBar: AppBar(title: const Text('Horario de la semana')),
      body: async.when(
        loading: () => const Esqueleto(filas: 5),
        error: (e, _) => Center(child: Text(explicarError(e))),
        data: (sesiones) {
          final dias = horarioPorDia(sesiones);
          if (dias.isEmpty) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Text(
                  'Aún no tienes clases en el horario. Entra a un curso y '
                  'añade sus sesiones.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: MatixColors.muted),
                ),
              ),
            );
          }
          return ListView(
            padding: EdgeInsets.fromLTRB(
              16,
              8,
              16,
              MatixLayout.bottomNavGuard(context),
            ),
            children: [
              for (final (d, lista) in dias) ...[
                Padding(
                  padding: const EdgeInsets.fromLTRB(6, 16, 6, 6),
                  child: Text(
                    d == hoy
                        ? '${_nombresDia[d].toUpperCase()} · HOY'
                        : _nombresDia[d].toUpperCase(),
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 1,
                      color: d == hoy ? MatixColors.accent : MatixColors.muted,
                    ),
                  ),
                ),
                for (final s in lista)
                  _Fila(sesion: s, curso: cursoDe[s.cursoId]),
              ],
            ],
          );
        },
      ),
    );
  }
}

class _Fila extends StatelessWidget {
  const _Fila({required this.sesion, required this.curso});
  final SesionClase sesion;
  final Curso? curso;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Material(
        color: MatixColors.card,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: curso == null
              ? null
              : () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => DetalleCursoScreen(cursoId: curso!.id),
                  ),
                ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
            child: Row(
              children: [
                SizedBox(
                  width: 96,
                  child: Text(
                    '${sesion.horaInicio.substring(0, 5)} – '
                    '${sesion.horaFin.substring(0, 5)}',
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      color: MatixColors.text,
                    ),
                  ),
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        curso?.nombre ?? 'Clase',
                        style: TextStyle(color: MatixColors.text),
                      ),
                      if (sesion.ubicacion != null)
                        Text(
                          sesion.ubicacion!,
                          style: TextStyle(
                            fontSize: 12,
                            color: MatixColors.muted,
                          ),
                        ),
                    ],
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
