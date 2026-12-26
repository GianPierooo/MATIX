import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/supabase/supabase_base.dart';
import '../data/apuntes_repository.dart';
import '../domain/apunte.dart';

final apuntesRepoProvider = Provider<ApuntesRepository>((ref) {
  return ApuntesRepositorySupabase(ref.watch(supabaseClientProvider));
});

final apuntesListProvider = FutureProvider<List<Apunte>>(
  (ref) => ref.watch(apuntesRepoProvider).listar(),
);
