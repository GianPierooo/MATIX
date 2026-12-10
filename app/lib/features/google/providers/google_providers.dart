import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../config.dart';
import '../../../core/providers.dart';
import '../../../core/supabase/supabase_base.dart';
import '../data/google_repository.dart';

/// Google Calendar: Edge Function de Supabase (por defecto) o el cerebro si
/// se compila con `--dart-define MATIX_CEREBRO_SECCIONES=calendario`.
final googleRepositoryProvider = Provider<GoogleRepository>((ref) {
  if (MatixConfig.usaSupabase('calendario')) {
    return GoogleRepositorySupabase(() => ref.read(supabaseClientProvider));
  }
  return GoogleRepositoryCerebro(ref.watch(matixClientProvider));
});

/// Estado actual de la conexión Google. La pantalla Ajustes lo
/// `watch`-ea y muestra "Conectar" o "Conectado · email" según.
/// Invalidar este provider tras autorizar refresca el UI.
final googleStatusProvider = FutureProvider<GoogleStatus>((ref) async {
  return ref.watch(googleRepositoryProvider).status();
});
