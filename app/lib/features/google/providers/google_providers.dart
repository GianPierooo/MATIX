import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/supabase/supabase_base.dart';
import '../data/google_repository.dart';

/// Google Calendar: Edge Function de Supabase.
final googleRepositoryProvider = Provider<GoogleRepository>((ref) {
  return GoogleRepositorySupabase(() => ref.read(supabaseClientProvider));
});

/// Estado actual de la conexión Google. La pantalla Ajustes lo
/// `watch`-ea y muestra "Conectar" o "Conectado · email" según.
/// Invalidar este provider tras autorizar refresca el UI.
final googleStatusProvider = FutureProvider<GoogleStatus>((ref) async {
  return ref.watch(googleRepositoryProvider).status();
});
