import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/supabase/supabase_base.dart';
import 'aprendizaje_repository.dart';

/// Una sola instancia: el chat y Ajustes comparten la copia local.
final aprendizajeRepoProvider = Provider<AprendizajeRepository>(
  (ref) => AprendizajeRepository(
    remoto: AprendizajeRemotoSupabase(() => ref.read(supabaseClientProvider)),
  ),
);

final aliasAprendidosProvider =
    FutureProvider.autoDispose<List<AliasAprendido>>(
      (ref) => ref.watch(aprendizajeRepoProvider).listar(),
    );
