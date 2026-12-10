import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/comandos/fechas_es.dart';
import '../../../core/supabase/supabase_base.dart';
import '../data/nutricion_repository.dart';
import '../domain/alimento.dart';
import '../domain/guardada.dart';
import '../domain/perfil.dart';
import '../domain/registro.dart';
import '../domain/resumen_dia.dart';

final nutricionRepoProvider = Provider<NutricionRepository>(
  (ref) => NutricionRepositorySupabase(() => ref.read(supabaseClientProvider)),
);

/// El catálogo completo (unos cientos de filas como mucho): se carga una vez y
/// se filtra en el teléfono.
final catalogoNutricionProvider = FutureProvider<List<Alimento>>(
  (ref) => ref.watch(nutricionRepoProvider).catalogo(),
);

/// Resumen de un día de Lima (la clave es la fecha sin hora).
final resumenDiaProvider = FutureProvider.family<ResumenDia, DateTime>((
  ref,
  dia,
) async {
  final repo = ref.watch(nutricionRepoProvider);
  final r = rangoDiaLima(dia);
  final datos = await Future.wait([
    repo.registrosEntre(r.desde, r.hasta),
    repo.aguaEntre(r.desde, r.hasta),
  ]);
  return ResumenDia(
    dia: soloDia(dia),
    registros: datos[0] as List<RegistroComida>,
    agua: datos[1] as List<RegistroAgua>,
  );
});

/// Lo registrado en los últimos 30 días: alimenta Recientes y la porción por
/// defecto.
final historialNutricionProvider = FutureProvider<List<RegistroComida>>((ref) {
  final ahora = DateTime.now().toUtc();
  return ref
      .watch(nutricionRepoProvider)
      .registrosEntre(
        ahora.subtract(const Duration(days: 30)),
        ahora.add(const Duration(days: 1)),
      );
});

final guardadasProvider = FutureProvider<List<ComidaGuardada>>(
  (ref) => ref.watch(nutricionRepoProvider).guardadas(),
);

final pesosProvider = FutureProvider<List<RegistroPeso>>(
  (ref) => ref.watch(nutricionRepoProvider).pesos(),
);

final perfilNutricionProvider = FutureProvider<PerfilNutricion>(
  (ref) => ref.watch(nutricionRepoProvider).perfil(),
);

/// Metas del día con el perfil y el último peso.
final metasNutricionProvider = FutureProvider<MetasNutricion>((ref) async {
  final perfil = await ref.watch(perfilNutricionProvider.future);
  final pesos = await ref.watch(pesosProvider.future);
  return calcularMetas(
    perfil,
    pesoKg: pesos.isEmpty ? null : pesos.first.kg,
    hoy: ahoraLima(),
  );
});

/// Hoy en Lima, sin hora.
DateTime hoyLima() => soloDia(ahoraLima());

/// Refresca lo que cambia al registrar comida o agua.
void refrescarDia(WidgetRef ref, DateTime dia) {
  ref.invalidate(resumenDiaProvider(soloDia(dia)));
  ref.invalidate(historialNutricionProvider);
}
