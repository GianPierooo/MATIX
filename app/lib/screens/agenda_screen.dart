import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../features/eventos/presentation/calendario_screen.dart';
import '../features/tareas/presentation/tareas_list_screen.dart';
import '../theme/matix_colors.dart';

/// Qué parte de la Agenda se ve. La cáscara lo cambia cuando el chat pide
/// "llévame a tareas" o "al calendario".
enum VistaAgenda { tareas, calendario }

final vistaAgendaProvider = StateProvider<VistaAgenda>(
  (_) => VistaAgenda.tareas,
);

/// Agenda: ¿cuándo? Tareas y Calendario en una sola pestaña.
class AgendaScreen extends ConsumerWidget {
  const AgendaScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final vista = ref.watch(vistaAgendaProvider);
    return Scaffold(
      body: Column(
        children: [
          SafeArea(
            bottom: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
              child: SizedBox(
                width: double.infinity,
                child: SegmentedButton<VistaAgenda>(
                  showSelectedIcon: false,
                  segments: const [
                    ButtonSegment(
                      value: VistaAgenda.tareas,
                      label: Text('Tareas'),
                    ),
                    ButtonSegment(
                      value: VistaAgenda.calendario,
                      label: Text('Calendario'),
                    ),
                  ],
                  selected: {vista},
                  onSelectionChanged: (s) =>
                      ref.read(vistaAgendaProvider.notifier).state = s.first,
                  style: SegmentedButton.styleFrom(
                    selectedBackgroundColor: MatixColors.accent.withValues(
                      alpha: 0.14,
                    ),
                    selectedForegroundColor: MatixColors.accent,
                  ),
                ),
              ),
            ),
          ),
          Expanded(
            child: MediaQuery.removePadding(
              context: context,
              removeTop: true,
              child: IndexedStack(
                index: vista.index,
                children: const [TareasListScreen(), CalendarioScreen()],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
