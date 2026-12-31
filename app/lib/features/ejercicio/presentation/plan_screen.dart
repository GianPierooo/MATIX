import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../cuerpo/presentation/piezas_cuerpo.dart' show finDeLista;
import '../../../core/movimiento.dart';
import '../../../theme/matix_colors.dart';
import '../../../widgets/estados.dart';
import '../domain/plan_semanal.dart';
import '../domain/rutina.dart';
import '../providers/ejercicio_providers.dart';
import 'widgets_entreno.dart';

/// Plan semanal: qué días entrenas, a qué hora y qué toca.
class PlanScreen extends ConsumerStatefulWidget {
  const PlanScreen({super.key});

  @override
  ConsumerState<PlanScreen> createState() => _PlanScreenState();
}

class _PlanScreenState extends ConsumerState<PlanScreen> {
  List<DiaPlan>? _dias;
  bool _guardando = false;

  void _cargar(PlanSemanal p) {
    _dias ??= [
      for (var d = 1; d <= 7; d++)
        p.dias.where((x) => x.dia == d).firstOrNull ??
            DiaPlan(dia: d, activo: false),
    ];
  }

  void _poner(int i, DiaPlan d) => setState(() => _dias![i] = d);

  Future<void> _guardar() async {
    setState(() => _guardando = true);
    try {
      await ref.read(ejercicioRepoProvider).guardarPlan(_dias!);
      refrescarEntreno(ref);
      if (!mounted) return;
      avisar(context, 'Plan guardado. Te aviso a la hora de cada entreno.');
      Navigator.of(context).pop();
    } catch (e) {
      if (mounted) avisarError(context, e);
    } finally {
      if (mounted) setState(() => _guardando = false);
    }
  }

  Future<void> _hora(int i) async {
    final d = _dias![i];
    final t = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: d.hora ?? 7, minute: d.minuto),
      helpText: 'Hora del entreno (Lima)',
    );
    if (t == null) return;
    _poner(i, d.copyWith(hora: t.hour, minuto: t.minute));
  }

  @override
  Widget build(BuildContext context) {
    final plan = ref.watch(planGuardadoProvider);
    final conBox = ref.watch(boxActivoProvider).valueOrNull ?? false;
    final rutinas = ref.watch(rutinasProvider).valueOrNull ?? const <Rutina>[];
    return Scaffold(
      appBar: AppBar(
        title: const Text('Plan semanal'),
        actions: [
          TextButton(
            onPressed: _dias == null || _guardando ? null : _guardar,
            child: const Text('Guardar'),
          ),
        ],
      ),
      body: plan.when(
        loading: () => const Esqueleto(filas: 7),
        error: (e, _) => EstadoError(
          onReintentar: () => ref.invalidate(planGuardadoProvider),
        ),
        data: (p) {
          _cargar(p);
          final activos = _dias!.where((d) => d.activo).length;
          return ListView(
            padding: EdgeInsets.fromLTRB(16, 8, 16, finDeLista(context)),
            children: [
              Text(
                activos == 0
                    ? 'Prende los días que entrenas.'
                    : 'Entrenas $activos ${activos == 1 ? 'día' : 'días'} por semana. '
                          'Esa es tu meta en Mis metas.',
                style: TextStyle(color: MatixColors.muted),
              ),
              const SizedBox(height: 12),
              for (var i = 0; i < 7; i++) ...[
                Aparecer(
                  orden: i + 1,
                  child: _FilaDia(
                    d: _dias![i],
                    rutinas: rutinas,
                    conBox: conBox,
                    cambiar: (d) => _poner(i, d),
                    elegirHora: () => _hora(i),
                  ),
                ),
                const SizedBox(height: 8),
              ],
            ],
          );
        },
      ),
    );
  }
}

class _FilaDia extends StatelessWidget {
  const _FilaDia({
    required this.d,
    required this.rutinas,
    required this.conBox,
    required this.cambiar,
    required this.elegirHora,
  });
  final DiaPlan d;
  final List<Rutina> rutinas;

  /// "Entreno box" encendido. Apagado, el día solo ofrece calistenia (si ya
  /// era de box, se deja elegir para poder cambiarlo).
  final bool conBox;
  final ValueChanged<DiaPlan> cambiar;
  final VoidCallback elegirHora;

  @override
  Widget build(BuildContext context) {
    final rutinaValida = rutinas.any((r) => r.id == d.rutinaId);
    return TarjetaEntreno(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  nombresDias[d.dia - 1],
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: d.activo ? MatixColors.text : MatixColors.muted,
                  ),
                ),
              ),
              Switch(
                value: d.activo,
                onChanged: (v) => cambiar(
                  d.copyWith(
                    activo: v,
                    hora: v && d.hora == null ? 7 : null,
                    rutinaId: v && !rutinaValida && rutinas.isNotEmpty
                        ? rutinas.first.id
                        : null,
                  ),
                ),
              ),
            ],
          ),
          if (d.activo) ...[
            if (conBox || d.tipo == TipoDia.box) ...[
              SegmentedButton<TipoDia>(
                segments: const [
                  ButtonSegment(
                    value: TipoDia.rutina,
                    label: Text('Calistenia'),
                    icon: Icon(Icons.fitness_center),
                  ),
                  ButtonSegment(
                    value: TipoDia.box,
                    label: Text('Box'),
                    icon: Icon(Icons.sports_mma_outlined),
                  ),
                ],
                selected: {d.tipo},
                onSelectionChanged: (s) => cambiar(d.copyWith(tipo: s.first)),
              ),
              const SizedBox(height: 8),
            ],
            Row(
              children: [
                if (d.tipo == TipoDia.rutina)
                  Expanded(
                    child: rutinas.isEmpty
                        ? Text(
                            'Crea una rutina primero',
                            style: TextStyle(color: MatixColors.muted),
                          )
                        : DropdownButton<String>(
                            isExpanded: true,
                            value: rutinaValida ? d.rutinaId : null,
                            hint: const Text('Elige rutina'),
                            items: [
                              for (final r in rutinas)
                                DropdownMenuItem(
                                  value: r.id,
                                  child: Text(r.nombre),
                                ),
                            ],
                            onChanged: (id) =>
                                cambiar(d.copyWith(rutinaId: id)),
                          ),
                  )
                else
                  const Expanded(child: Text('Rounds de box')),
                const SizedBox(width: 8),
                ActionChip(
                  avatar: const Icon(Icons.schedule, size: 18),
                  label: Text(d.horaTexto ?? 'Sin hora'),
                  onPressed: elegirHora,
                ),
                if (d.hora != null)
                  IconButton(
                    tooltip: 'Quitar hora',
                    onPressed: () => cambiar(d.copyWith(quitarHora: true)),
                    icon: const Icon(Icons.close, size: 18),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
