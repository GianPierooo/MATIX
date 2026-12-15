import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/supabase/supabase_base.dart';
import '../data/captura_auto_repository.dart';
import '../data/lector_avisos.dart';
import '../domain/captura_auto.dart';
import 'movimientos_providers.dart';

final capturaAutoRepoProvider = Provider<CapturaAutoRepository>(
  (ref) =>
      CapturaAutoRepositorySupabase(() => ref.read(supabaseClientProvider)),
);

final lectorAvisosProvider = Provider<LectorAvisos>(
  (_) => const LectorAvisos(),
);

final capturasProvider = FutureProvider<List<Captura>>(
  (ref) => ref.watch(capturaAutoRepoProvider).listar(),
);

final configCapturaProvider = FutureProvider<ConfigCaptura>(
  (ref) => ref.watch(capturaAutoRepoProvider).config(),
);

final fuentesCapturaProvider = FutureProvider<Map<String, String?>>(
  (ref) => ref.watch(capturaAutoRepoProvider).fuentes(),
);

final reglasCapturaProvider = FutureProvider<List<ReglaCaptura>>(
  (ref) => ref.watch(capturaAutoRepoProvider).reglas(),
);

/// Estado del lector de avisos (se pide de nuevo al volver a la pantalla).
final estadoLectorProvider = FutureProvider.autoDispose<EstadoLector>(
  (ref) => ref.watch(lectorAvisosProvider).estado(),
);

/// Lo pendiente para la tarjeta de Plata: por revisar, sin categoría y no
/// entendido.
final pendientesCapturaProvider =
    Provider<
      ({
        List<Captura> porRevisar,
        List<Captura> sinCategoria,
        List<Captura> noEntendido,
      })
    >((ref) {
      final capturas = ref.watch(capturasProvider).valueOrNull ?? const [];
      final movs = ref.watch(movimientosListProvider).valueOrNull ?? const [];
      return (
        porRevisar: [
          for (final c in capturas)
            if (c.estado == EstadoCaptura.porRevisar) c,
        ],
        sinCategoria: sinCategoria(capturas, movs),
        noEntendido: [
          for (final c in capturas)
            if (c.estado == EstadoCaptura.noEntendido) c,
        ],
      );
    });

const _claveLector = 'plata_lector_avisos_activo';

/// Si el dueño prendió el lector de avisos en este teléfono (local: es por
/// teléfono, no por cuenta).
final lectorActivoProvider = FutureProvider<bool>((ref) async {
  final p = await SharedPreferences.getInstance();
  final activo = p.getBool(_claveLector) ?? false;
  // Cada arranque le recuerda al lado nativo la URL y la clave vigentes.
  await ref.read(lectorAvisosProvider).configurar(activo: activo);
  return activo;
});

Future<void> fijarLectorActivo(WidgetRef ref, bool activo) async {
  final p = await SharedPreferences.getInstance();
  await p.setBool(_claveLector, activo);
  await ref.read(lectorAvisosProvider).configurar(activo: activo);
  ref.invalidate(lectorActivoProvider);
  ref.invalidate(estadoLectorProvider);
}

/// Tras guardar o descartar: refresca la bandeja y los movimientos.
void refrescarCapturas(WidgetRef ref) {
  ref.invalidate(capturasProvider);
  ref.invalidate(movimientosListProvider);
}
