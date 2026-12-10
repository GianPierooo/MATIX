import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../config.dart';
import '../../../core/providers.dart';
import '../../../core/supabase/supabase_base.dart';
import '../data/apuntes_repository.dart';
import '../domain/apunte.dart';

final apuntesRepoProvider = Provider<ApuntesRepository>((ref) {
  if (MatixConfig.usaSupabase('apuntes')) {
    return ApuntesRepositorySupabase(ref.watch(supabaseClientProvider));
  }
  return ApuntesRepositoryCerebro(ref.watch(matixClientProvider));
});

final apuntesListProvider = FutureProvider<List<Apunte>>(
  (ref) => ref.watch(apuntesRepoProvider).listar(),
);
