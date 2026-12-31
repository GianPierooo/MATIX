import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/comandos/fechas_es.dart';
import '../../../core/supabase/supabase_base.dart';
import '../data/nutricion_repository.dart';
import '../../ejercicio/domain/entreno_hoy.dart';
import '../../ejercicio/providers/ejercicio_providers.dart';
import '../../hoy/domain/aviso_hoy.dart';
import '../domain/ajuste.dart';
import '../domain/ajuste_entreno.dart';
import '../domain/avisos_nutricion.dart';
import '../domain/alimento.dart';
import '../domain/consejos.dart';
import '../domain/guardada.dart';
import '../domain/habito.dart';
import '../domain/perfil.dart';
import '../domain/plan.dart';
import '../domain/recomendar_comida.dart';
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

/// Gustos por conteo. Nunca falla: sin ellos, el orden es el de siempre.
final gustosComidaProvider = FutureProvider<Map<String, Gusto>>((ref) async {
  try {
    return await ref.watch(nutricionRepoProvider).gustos();
  } catch (_) {
    return const {};
  }
});

/// Lo que pasaste hoy con "Dame otra" (clave: día y momento). Vive mientras
/// la app está abierta; el conteo sí queda guardado.
final pasadasHoyProvider =
    StateProvider.family<List<String>, (DateTime, Momento)>((_, _) => const []);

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

/// El ajuste de hoy si entrenas (EJERCICIO). Nunca falla: sin datos de
/// entreno, null.
final ajusteEntrenoHoyProvider = FutureProvider<AjusteEntreno?>((ref) async {
  final metas = await ref.watch(metasNutricionProvider.future);
  EntrenoDeHoy e;
  try {
    e = await ref.watch(entrenoDeHoyProvider.future);
  } catch (_) {
    return null;
  }
  return ajusteEntreno(
    entrena: e.entrena,
    metas: metas,
    minutos: e.minutosEstimados,
    intenso: e.tipo == TipoEntreno.box,
    titulo: e.titulo,
  );
});

/// Las metas de HOY: las del perfil más el ajuste si hoy entrenas. Los días
/// pasados usan [metasNutricionProvider] (sin ajuste).
final metasDeHoyProvider = FutureProvider<MetasNutricion>((ref) async {
  final metas = await ref.watch(metasNutricionProvider.future);
  final a = await ref.watch(ajusteEntrenoHoyProvider.future);
  return metasConEntreno(metas, a);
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

/// El tip del día [hoy] (clave: el día de Lima, así cambia a medianoche),
/// según lo que más te falló en los 7 días anteriores (sin contar hoy, que
/// aún no termina).
final tipDelDiaProvider = FutureProvider.family<Tip, DateTime>((
  ref,
  hoy,
) async {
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

/// Para Inicio: la próxima comida del plan de hoy, si hay plan. Se calcula
/// al dibujar con la hora de ese momento (el plan de la semana sí queda en
/// caché): así a la 1 pm ya muestra el almuerzo y no el desayuno de la
/// mañana.
({Comida comida, List<ItemPlan> items})? proximaDelPlanAhora(WidgetRef ref) {
  final ahora = ahoraLima();
  final hoy = soloDia(ahora);
  final plan = ref.watch(planSemanaProvider(lunesDe(hoy))).valueOrNull;
  if (plan == null) return null;
  return proximaDelPlan(plan.where((i) => i.fecha == hoy).toList(), ahora);
}

/// La propuesta de ajuste semanal de la meta (null si no toca).
final propuestaAjusteProvider = FutureProvider<PropuestaAjuste?>((ref) async {
  final perfil = await ref.watch(perfilNutricionProvider.future);
  final pesos = await ref.watch(pesosProvider.future);
  return proponerAjuste(pesos: pesos, perfil: perfil, hoy: hoyLima());
});

/// Hábitos de nutrición activos.
final habitosNutriProvider = FutureProvider<List<HabitoNutri>>(
  (ref) => ref.watch(nutricionRepoProvider).habitos(),
);

/// Checks de hábitos de los 90 días que terminan en [hoy] (clave: el día de
/// Lima, así cambia a medianoche). Alcanza para la racha.
final checksHabitosProvider =
    FutureProvider.family<List<CheckHabito>, DateTime>(
      (ref, hoy) => ref
          .watch(nutricionRepoProvider)
          .checksHabitos(hoy.subtract(const Duration(days: 90)), hoy),
    );

/// Hoy en Lima, sin hora.
DateTime hoyLima() => soloDia(ahoraLima());

/// Refresca lo que cambia al registrar comida o agua.
void refrescarDia(WidgetRef ref, DateTime dia) =>
    _refrescarDia(ref.invalidate, dia);

/// Igual que [refrescarDia] con el contenedor de la app (el Deshacer, que
/// corre con la pantalla ya cerrada).
void refrescarDiaEn(ProviderContainer app, DateTime dia) =>
    _refrescarDia(app.invalidate, dia);

void _refrescarDia(void Function(ProviderOrFamily) invalidar, DateTime dia) {
  invalidar(resumenDiaProvider(soloDia(dia)));
  invalidar(historialNutricionProvider);
  invalidar(notaDiaProvider(soloDia(dia)));
}

/// "Lo importante hoy" de Comida (Revision_Apartados §1): agua baja por la
/// tarde (con +1 vaso en un toque) y proteína pendiente por la noche. Si
/// falla la carga, lista vacía: Hoy no se rompe.
final avisosHoyNutricionProvider = FutureProvider<List<AvisoHoy>>((ref) async {
  try {
    final hoy = hoyLima();
    final resumen = await ref.watch(resumenDiaProvider(hoy).future);
    final metas = await ref.watch(metasDeHoyProvider.future);
    final perfil = await ref.watch(perfilNutricionProvider.future);
    final ahora = DateTime.now().toUtc();
    final aguaSemana = resumen.aguaMl > 0
        ? null
        : await ref
              .read(nutricionRepoProvider)
              .aguaEntre(ahora.subtract(const Duration(days: 7)), ahora);
    final avisos = avisosNutricion(
      ahoraLima: ahoraLima(),
      metas: metas,
      aguaMl: resumen.aguaMl,
      proteina: resumen.total.proteina,
      vasoMl: perfil.vasoMl,
      registraAgua: aguaSemana == null || aguaSemana.isNotEmpty,
    );
    return [
      for (final a in avisos)
        a.id == 'comida:agua'
            ? a.copyWith(
                alAccionar: () async {
                  await ref
                      .read(nutricionRepoProvider)
                      .agregarAgua(perfil.vasoMl, DateTime.now().toUtc());
                  ref.invalidate(resumenDiaProvider(hoy));
                },
              )
            : a,
    ];
  } catch (_) {
    return const [];
  }
});
