import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/supabase/supabase_base.dart';
import '../data/atajos_repository.dart';
import '../domain/atajo.dart';

/// Una sola instancia: el chat y Ajustes comparten la copia local.
final atajosRepoProvider = Provider<AtajosRepository>(
  (ref) => AtajosRepository(
    remoto: AtajosRemotoSupabase(() => ref.read(supabaseClientProvider)),
  ),
);

final atajosListProvider = FutureProvider.autoDispose<List<Atajo>>(
  (ref) => ref.watch(atajosRepoProvider).listar(),
);
