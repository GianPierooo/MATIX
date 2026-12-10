import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/comandos/fechas_es.dart';
import '../../../core/supabase/supabase_base.dart';
import '../data/nutricion_repository.dart';
import '../domain/ajuste.dart';
import '../domain/alimento.dart';
import '../domain/consejos.dart';
import '../domain/guardada.dart';
import '../domain/perfil.dart';
import '../domain/plan.dart';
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

/// El catálogo por id (para las etiquetas de lo registrado).
final catalogoPorIdProvider = FutureProvider<Map<String, Alimento>>((
  ref,
) async {
  final cat = await ref.watch(catalogoNutricionProvider.future);
  return {for (final a in cat) a.id: a};
});

/// La nota de un día (N3): qué tal te fue y una sugerencia para mañana.
final notaDiaProvider = FutureProvider.family<NotaDia, DateTime>((
  ref,
  dia,
) async {
  final r = await ref.watch(resumenDiaProvider(soloDia(dia)).future);
  final metas = await ref.watch(metasNutricionProvider.future);
  final cat = await ref.watch(catalogoPorIdProvider.future);
  return notaDelDia(r, metas, cat);
});

/// El tip de hoy, según lo que más te falló en los últimos 7 días (sin
/// contar hoy, que aún no termina).
final tipDelDiaProvider = FutureProvider<Tip>((ref) async {
  final hoy = hoyLima();
  final historial = await ref.watch(historialNutricionProvider.future);
  final metas = await ref.watch(metasNutricionProvider.future);
  final cat = await ref.watch(catalogoPorIdProvider.future);
  final porDia = <DateTime, List<RegistroComida>>{};
  for (final r in historial) {
    final d = soloDia(ahoraLima(r.comidoEn));
    if (!d.isBefore(hoy) || hoy.difference(d).inDays > 7) continue;
    (porDia[d] ??= []).add(r);
  }
  final fallas = [
    for (final e in porDia.entries)
      fallasDelDia(
        ResumenDia(dia: e.key, registros: e.value, agua: const []),
        metas,
        cat,
        conAgua: false,
      ),
  ];
  return tipDelDia(hoy, fallaDeLaSemana(fallas));
});

/// El plan de la semana que empieza en el lunes dado (clave: el lunes).
final planSemanaProvider = FutureProvider.family<List<ItemPlan>, DateTime>((
  ref,
  lunes,
) {
  return ref
      .watch(nutricionRepoProvider)
      .planEntre(lunes, lunes.add(const Duration(days: 6)));
});

/// Para Inicio: la próxima comida del plan de hoy, si hay plan.
final proximaDelPlanProvider =
    FutureProvider<({Comida comida, List<ItemPlan> items})?>((ref) async {
      final hoy = hoyLima();
      final plan = await ref.watch(planSemanaProvider(lunesDe(hoy)).future);
      return proximaDelPlan(
        plan.where((i) => i.fecha == hoy).toList(),
        ahoraLima(),
      );
    });

/// La propuesta de ajuste semanal de la meta (null si no toca).
final propuestaAjusteProvider = FutureProvider<PropuestaAjuste?>((ref) async {
  final perfil = await ref.watch(perfilNutricionProvider.future);
  final pesos = await ref.watch(pesosProvider.future);
  return proponerAjuste(pesos: pesos, perfil: perfil, hoy: hoyLima());
});

/// Hoy en Lima, sin hora.
DateTime hoyLima() => soloDia(ahoraLima());

/// Refresca lo que cambia al registrar comida o agua.
void refrescarDia(WidgetRef ref, DateTime dia) {
  ref.invalidate(resumenDiaProvider(soloDia(dia)));
  ref.invalidate(historialNutricionProvider);
  ref.invalidate(notaDiaProvider(soloDia(dia)));
}
