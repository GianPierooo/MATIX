import '../../../core/aprender/aprender_providers.dart';
import '../../../core/aprender/motor.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/supabase/supabase_base.dart';
import 'aprendizaje_repository.dart';

/// Una sola instancia: el chat y Ajustes comparten la copia local.
final aprendizajeRepoProvider = Provider<AprendizajeRepository>(
  (ref) => AprendizajeRepository(
    remoto: AprendizajeRemotoSupabase(() => ref.read(supabaseClientProvider)),
    // La pausa general de esa pantalla avisa que "lo del chat va aparte".
    enPausa: () => ref
        .read(memoriaAprenderProvider)
        .pausadas
        .contains(AreaAprender.chat),
  ),
);

final aliasAprendidosProvider =
    FutureProvider.autoDispose<List<AliasAprendido>>(
      (ref) => ref.watch(aprendizajeRepoProvider).listar(),
    );
