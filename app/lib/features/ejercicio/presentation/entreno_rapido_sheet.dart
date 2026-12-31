import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../theme/matix_colors.dart';
import '../../../widgets/animados.dart';
import '../application/acciones_entreno.dart';
import '../domain/rutina.dart';
import '../providers/ejercicio_providers.dart';
import 'box_screen.dart';
import 'entreno_screen.dart' show empezarLoDeHoy;
import 'widgets_entreno.dart';

/// "Entreno" de la hoja Matix: empezar lo de hoy, registrar en un toque un
/// entreno que ya hiciste, o abrir el box (solo con "Entreno box" prendido).
Future<void> mostrarEntrenoRapido(BuildContext context) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => const _EntrenoRapido(),
    );

class _EntrenoRapido extends ConsumerStatefulWidget {
  const _EntrenoRapido();

  @override
  ConsumerState<_EntrenoRapido> createState() => _EntrenoRapidoState();
}

class _EntrenoRapidoState extends ConsumerState<_EntrenoRapido> {
  String? _titulo;
  String? _rutinaId;
  int _minutos = 45;
  bool _guardando = false;

  Future<void> _guardar() async {
    setState(() => _guardando = true);
    try {
      await registrarRapido(
        ref,
        titulo: _titulo ?? 'Entreno',
        minutos: _minutos,
        rutinaId: _rutinaId,
      );
      if (!mounted) return;
      final nav = Navigator.of(context);
      celebrar(context, texto: 'Entreno registrado');
      nav.pop();
    } catch (e) {
      if (mounted) avisarError(context, e);
    } finally {
      if (mounted) setState(() => _guardando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final hoy = ref.watch(entrenoDeHoyProvider).valueOrNull;
    final propuesta = hoy?.sinPlan == true && !hoy!.hecho
        ? ref.watch(propuestaHoyProvider).valueOrNull?.propuesta
        : null;
    final rutinas = ref.watch(rutinasProvider).valueOrNull ?? const <Rutina>[];
    final conBox = ref.watch(boxActivoProvider).valueOrNull ?? false;
    _titulo ??=
        hoy?.titulo ?? (rutinas.isEmpty ? 'Entreno' : rutinas.first.nombre);
    final opciones = {
      for (final r in rutinas) r.nombre,
      'Calistenia libre',
      'Cardio',
      ?_titulo,
    }.toList();
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Entreno',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
            ),
            if (hoy != null)
              Text(
                propuesta == null
                    ? hoy.textoCorto
                    : propuesta.descanso
                    ? 'Hoy toca descansar'
                    : 'Hoy: ${propuesta.titulo}, ${propuesta.minutos} min',
                style: TextStyle(color: MatixColors.muted),
              ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: colorEntreno,
                    ),
                    onPressed: () {
                      final nav = Navigator.of(context);
                      final ctx = nav.context;
                      nav.pop();
                      empezarLoDeHoy(ctx, ref);
                    },
                    icon: const Icon(Icons.play_arrow_rounded),
                    label: Text(
                      hoy?.pendiente == true
                          ? 'Empezar ${hoy!.titulo}'
                          : 'Empezar',
                    ),
                  ),
                ),
                if (conBox) ...[
                  const SizedBox(width: 8),
                  OutlinedButton.icon(
                    onPressed: () {
                      final nav = Navigator.of(context);
                      nav.pop();
                      nav.push(
                        MaterialPageRoute(builder: (_) => const BoxScreen()),
                      );
                    },
                    icon: const Icon(Icons.sports_mma_outlined),
                    label: const Text('Box'),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 18),
            Text(
              'O anota uno que ya hiciste',
              style: TextStyle(
                fontWeight: FontWeight.w700,
                color: MatixColors.text,
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final o in opciones)
                  ChoiceChip(
                    label: Text(o),
                    selected: o == _titulo,
                    onSelected: (_) => setState(() {
                      _titulo = o;
                      final r = rutinas.where((x) => x.nombre == o).firstOrNull;
                      _rutinaId = r?.id;
                      if (r != null) _minutos = r.minutosEstimados;
                    }),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                const Expanded(child: Text('Duración')),
                IconButton(
                  tooltip: 'Menos',
                  onPressed: () =>
                      setState(() => _minutos = (_minutos - 5).clamp(5, 240)),
                  icon: const Icon(Icons.remove_circle_outline),
                ),
                Text(
                  '$_minutos min',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                IconButton(
                  tooltip: 'Más',
                  onPressed: () =>
                      setState(() => _minutos = (_minutos + 5).clamp(5, 240)),
                  icon: const Icon(Icons.add_circle_outline),
                ),
              ],
            ),
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton(
                onPressed: _guardando ? null : _guardar,
                child: const Text('Ya lo hice, anotar'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
