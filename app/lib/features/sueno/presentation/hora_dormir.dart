import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/movimiento.dart';
import '../../../theme/matix_colors.dart';
import '../application/acciones_sueno.dart';
import '../domain/completar_noche.dart';
import '../domain/estimar_dormido.dart';
import '../domain/horario_sueno.dart';
import '../domain/registro_sueno.dart';

const _dias = [
  'lunes',
  'martes',
  'miércoles',
  'jueves',
  'viernes',
  'sábado',
  'domingo',
];

/// "Noche del domingo 21".
String nombreNoche(DateTime noche) =>
    'Noche del ${_dias[noche.weekday - 1]} ${noche.day}';

/// "¿A qué hora te dormiste?" para una noche que solo tiene la hora de
/// levantarse: 2 o 3 horas de un toque, Otra hora y No me acuerdo. Solo
/// cuenta la hora que él toca.
class PreguntaHoraDormir extends ConsumerStatefulWidget {
  const PreguntaHoraDormir({
    super.key,
    required this.noche,
    required this.horario,
    required this.noches,
    this.conNombre = false,
    this.alTerminar,
  });

  final NocheSueno noche;
  final HorarioSueno horario;
  final List<NocheSueno> noches;

  /// Decir de qué noche se trata (para las noches viejas).
  final bool conNombre;

  /// Se llama al guardar o al omitir (p. ej. para cerrar la hoja).
  final VoidCallback? alTerminar;

  @override
  ConsumerState<PreguntaHoraDormir> createState() => _PreguntaHoraDormirState();
}

class _PreguntaHoraDormirState extends ConsumerState<PreguntaHoraDormir> {
  DateTime? _porTelefono;
  bool _guardando = false;

  @override
  void initState() {
    super.initState();
    ref.read(accionesSuenoProvider).dormirPorTelefono(widget.noche).then((t) {
      if (mounted && t != null) setState(() => _porTelefono = t);
    });
  }

  void _aviso(String texto) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(texto)));
  }

  Future<void> _guardar(DateTime en) async {
    setState(() => _guardando = true);
    try {
      await ref.read(accionesSuenoProvider).completarDormir(widget.noche, en);
      Tacto.exito();
      final d = widget.noche.despertado!.difference(en);
      _aviso(
        'Listo: te dormiste a las ${horaAmPm(minutoLima(en))}, '
        'dormiste ${duracionTexto(d)}.',
      );
      widget.alTerminar?.call();
    } catch (_) {
      _aviso('No pude guardarlo. Intenta otra vez.');
    } finally {
      if (mounted) setState(() => _guardando = false);
    }
  }

  Future<void> _otraHora() async {
    final inicio = minutoLima(
      widget.horario.nocheDe(widget.noche.noche).inicio,
    );
    final t = await showTimePicker(
      context: context,
      helpText: '¿A qué hora te dormiste?',
      initialTime: TimeOfDay(hour: inicio ~/ 60, minute: inicio % 60),
    );
    if (t == null) return;
    final en = instanteDeNoche(widget.noche.noche, t.hour * 60 + t.minute);
    if (!horaDormirValida(widget.noche, en)) {
      _aviso(
        'Esa hora no cuadra con la noche: tiene que ser antes de que te '
        'levantaras.',
      );
      return;
    }
    await _guardar(en);
  }

  Future<void> _noRecuerdo() async {
    await ref.read(accionesSuenoProvider).omitirNoche(widget.noche.noche);
    _aviso('Listo, esa noche la dejo sin horas.');
    widget.alTerminar?.call();
  }

  @override
  Widget build(BuildContext context) {
    final n = widget.noche;
    final opciones = opcionesHoraDormir(
      noche: n,
      horario: widget.horario,
      noches: widget.noches,
      porTelefono: _porTelefono,
    );
    final levanto = horaAmPm(minutoLima(n.despertado!));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          widget.conNombre
              ? '${nombreNoche(n.noche)}: te levantaste a las $levanto. '
                    '¿A qué hora te dormiste?'
              : 'Te levantaste a las $levanto. ¿A qué hora te dormiste?',
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final o in opciones)
              ActionChip(
                onPressed: _guardando ? null : () => _guardar(o.en),
                label: Text('${horaAmPm(minutoLima(o.en))} · ${o.origen}'),
              ),
            ActionChip(
              onPressed: _guardando ? null : _otraHora,
              avatar: const Icon(Icons.schedule, size: 18),
              label: const Text('Otra hora'),
            ),
          ],
        ),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton(
            onPressed: _guardando ? null : _noRecuerdo,
            child: Text(
              'No me acuerdo',
              style: TextStyle(color: MatixColors.muted),
            ),
          ),
        ),
      ],
    );
  }
}

/// La misma pregunta en una hoja (al tocar "Ya estoy despierto" sin haber
/// marcado "Me voy a dormir", o desde "Completar" en Anoche).
Future<void> mostrarPreguntaHoraDormir(
  BuildContext context, {
  required NocheSueno noche,
  required HorarioSueno horario,
  required List<NocheSueno> noches,
}) => showModalBottomSheet<void>(
  context: context,
  showDragHandle: true,
  builder: (ctx) => SafeArea(
    child: Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Falta tu hora de dormir',
            style: Theme.of(ctx).textTheme.titleMedium,
          ),
          const SizedBox(height: 4),
          Text(
            'Sin ella no puedo contar tus horas. Toca la que se acerque.',
            style: TextStyle(color: MatixColors.muted),
          ),
          const SizedBox(height: 12),
          PreguntaHoraDormir(
            noche: noche,
            horario: horario,
            noches: noches,
            alTerminar: () => Navigator.of(ctx).maybePop(),
          ),
        ],
      ),
    ),
  ),
);
