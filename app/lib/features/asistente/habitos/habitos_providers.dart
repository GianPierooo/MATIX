import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../metas/providers/metas_providers.dart';
import 'habitos_voz.dart';

/// Los hábitos diarios dichos, para el chat y la hoja de anotar.
final habitosVozProvider = Provider<HabitosVoz>(
  (ref) => HabitosVoz(
    metas: () => ref.read(metasProvider.future),
    repo: () => ref.read(metasRepositoryProvider),
    alCambiar: () => ref.invalidate(metasProvider),
  ),
);
