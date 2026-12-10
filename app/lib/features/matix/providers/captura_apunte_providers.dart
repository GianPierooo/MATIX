import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers.dart';
import '../../apuntes/providers/apuntes_providers.dart';
import '../data/captura_apunte_repository.dart';
import '../../../config.dart';

/// Repo de la captura rápida por voz de Inicio. Usa el `MatixClient`
/// compartido (mismo timeout largo de `/matix/...`).
///
/// Sin cerebro (por defecto) la captura es local: guarda el texto como
/// apunte general en Supabase, sin clasificar con IA.
final capturaApunteRepoProvider = Provider<CapturaApunteRepository>((ref) {
  if (!MatixConfig.cerebroActivo) {
    return CapturaApunteLocal(ref.watch(apuntesRepoProvider));
  }
  return CapturaApunteRepository(ref.watch(matixClientProvider));
});
