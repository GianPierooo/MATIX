import '../../../core/movimiento.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../theme/matix_colors.dart';
import '../domain/habito.dart';
import '../domain/motivo_error.dart';
import '../providers/nutricion_providers.dart';
import 'widgets_nutricion.dart';

/// Hábitos de nutrición del día [dia] con check de un toque. Un toque suma
/// una vez (2/3, 3/3); uno más lo vuelve a cero. Mantener presionado: quitar.
class TarjetaHabitos extends ConsumerWidget {
  const TarjetaHabitos({super.key, required this.dia});
  final DateTime dia;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hoy = hoyLima();
    final habitosAsync = ref.watch(habitosNutriProvider);
    final checks =
        ref.watch(checksHabitosProvider(hoy)).valueOrNull ?? const [];

    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: TarjetaNutri(
        child: habitosAsync.when(
          loading: () => const SizedBox(height: 24),
          error: (e, _) => Row(
            children: [
              Expanded(
                child: Text(
                  'No pude cargar tus hábitos. ${motivoError(e)}',
                  style: TextStyle(fontSize: 12, color: MatixColors.muted),
                ),
              ),
              TextButton(
                onPressed: () => ref.invalidate(habitosNutriProvider),
                child: const Text('Reintentar'),
              ),
            ],
          ),
          data: (habitos) {
            final deHoy = habitos.where((h) => h.dias.aplica(dia)).toList();
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'Tus hábitos',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                    TextButton.icon(
                      onPressed: () => crearHabito(context, ref),
                      icon: const Icon(Icons.add, size: 18),
                      label: const Text('Hábito'),
                    ),
                  ],
                ),
                if (habitos.isEmpty)
                  Text(
                    'Ponte una meta de hábito, por ejemplo «3 comidas caseras '
                    'al día» o «sin gaseosa entre semana». Lo marcas con un '
                    'toque.',
                    style: TextStyle(
                      fontSize: 12,
                      color: MatixColors.muted,
                      height: 1.3,
                    ),
                  )
                else if (deHoy.isEmpty)
                  Text(
                    'Hoy no te toca ninguno.',
                    style: TextStyle(fontSize: 12, color: MatixColors.muted),
                  ),
                for (final h in deHoy)
                  _FilaHabito(
                    habito: h,
                    veces: vecesDe(h, checks, dia),
                    racha: rachaHabito(h, checks, hoy),
                    dia: dia,
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _FilaHabito extends ConsumerWidget {
  const _FilaHabito({
    required this.habito,
    required this.veces,
    required this.racha,
    required this.dia,
  });
  final HabitoNutri habito;
  final int veces;
  final int racha;
  final DateTime dia;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final listo = veces >= habito.vecesDia;
    final detalle = [
      if (habito.vecesDia > 1) '$veces de ${habito.vecesDia}',
      if (habito.dias != DiasHabito.diario) habito.dias.etiqueta.toLowerCase(),
      if (racha >= 2) '$racha días seguidos',
    ].join(' · ');
    return ListTile(
      contentPadding: EdgeInsets.zero,
      dense: true,
      onTap: () => _tocar(context, ref),
      onLongPress: () => _quitar(context, ref),
      leading: AnimatedSwitcher(
        duration: duracionMov(context, const Duration(milliseconds: 200)),
        transitionBuilder: (c, a) => ScaleTransition(scale: a, child: c),
        child: Icon(
          listo
              ? Icons.check_circle
              : (veces > 0 ? Icons.timelapse : Icons.radio_button_unchecked),
          key: ValueKey('$listo-$veces'),
          color: listo ? MatixColors.green : MatixColors.accent,
        ),
      ),
      title: Text(
        habito.nombre,
        style: TextStyle(
          decoration: listo ? TextDecoration.lineThrough : null,
          color: listo ? MatixColors.muted : null,
        ),
      ),
      subtitle: detalle.isEmpty
          ? null
          : Text(detalle, style: TextStyle(color: MatixColors.muted)),
    );
  }

  Future<void> _tocar(BuildContext context, WidgetRef ref) async {
    try {
      await ref
          .read(nutricionRepoProvider)
          .marcarHabito(habito.id, dia, siguienteVeces(veces, habito.vecesDia));
      ref.invalidate(checksHabitosProvider(hoyLima()));
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('No pude marcarlo. ${motivoError(e)}')),
      );
    }
  }

  Future<void> _quitar(BuildContext context, WidgetRef ref) async {
    final ok = await showModalBottomSheet<bool>(
      context: context,
      backgroundColor: MatixColors.card,
      builder: (ctx) => SafeArea(
        child: ListTile(
          leading: Icon(Icons.archive_outlined, color: MatixColors.red),
          title: Text('Quitar «${habito.nombre}» de tus hábitos'),
          subtitle: const Text('Tus días marcados no se borran.'),
          onTap: () => Navigator.pop(ctx, true),
        ),
      ),
    );
    if (ok != true) return;
    try {
      await ref.read(nutricionRepoProvider).archivarHabito(habito.id);
      ref.invalidate(habitosNutriProvider);
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('No pude quitarlo. ${motivoError(e)}')),
      );
    }
  }
}

/// Hoja para crear un hábito: ideas de un toque o uno propio.
Future<void> crearHabito(BuildContext context, WidgetRef ref) async {
  final fila = await showModalBottomSheet<Map<String, dynamic>>(
    context: context,
    isScrollControlled: true,
    backgroundColor: MatixColors.card,
    builder: (_) => const _HojaHabito(),
  );
  if (fila == null) return;
  try {
    await ref.read(nutricionRepoProvider).crearHabito(fila);
    ref.invalidate(habitosNutriProvider);
  } catch (e) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('No pude crear el hábito. ${motivoError(e)}')),
    );
  }
}

class _HojaHabito extends StatefulWidget {
  const _HojaHabito();

  @override
  State<_HojaHabito> createState() => _HojaHabitoState();
}

class _HojaHabitoState extends State<_HojaHabito> {
  final _nombre = TextEditingController();
  int _veces = 1;
  DiasHabito _dias = DiasHabito.diario;

  @override
  void dispose() {
    _nombre.dispose();
    super.dispose();
  }

  void _guardar() {
    final n = _nombre.text.trim();
    if (n.isEmpty) return;
    Navigator.pop(
      context,
      filaHabito(nombre: n, vecesDia: _veces, dias: _dias),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
        16,
        16,
        16,
        16 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Nuevo hábito',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final s in habitosSugeridos)
                ActionChip(
                  label: Text(s.nombre),
                  onPressed: () => setState(() {
                    _nombre.text = s.nombre;
                    _veces = s.veces;
                    _dias = s.dias;
                  }),
                ),
            ],
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _nombre,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(labelText: 'Hábito'),
            onSubmitted: (_) => _guardar(),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              const Text('Veces al día'),
              const Spacer(),
              IconButton(
                tooltip: 'Menos',
                onPressed: _veces > 1 ? () => setState(() => _veces--) : null,
                icon: const Icon(Icons.remove_circle_outline),
              ),
              Text(
                '$_veces',
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              IconButton(
                tooltip: 'Más',
                onPressed: _veces < 10 ? () => setState(() => _veces++) : null,
                icon: const Icon(Icons.add_circle_outline),
              ),
            ],
          ),
          SegmentedButton<DiasHabito>(
            segments: [
              for (final d in DiasHabito.values)
                ButtonSegment(value: d, label: Text(d.etiqueta)),
            ],
            selected: {_dias},
            onSelectionChanged: (s) => setState(() => _dias = s.first),
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: _guardar,
              child: const Text('Guardar hábito'),
            ),
          ),
        ],
      ),
    );
  }
}
