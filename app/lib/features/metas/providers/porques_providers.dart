import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/supabase/supabase_base.dart';
import '../data/porques_repository.dart';
import '../domain/motivacion.dart';
import 'metas_providers.dart' show hoyMetas;

final porquesRepositoryProvider = Provider<PorquesRepository>(
  (ref) => PorquesRepository(ref.watch(supabaseClientProvider)),
);

/// "Mis porqués", en orden de creación.
final porquesProvider = FutureProvider<List<Porque>>(
  (ref) => ref.watch(porquesRepositoryProvider).listar(),
);

/// La motivación de hoy (Lima). Sin red o sin porqués, una del banco: Hoy
/// nunca queda vacío por esto.
final motivacionHoyProvider = Provider<MotivacionDelDia>((ref) {
  final propios = ref.watch(porquesProvider).valueOrNull ?? const <Porque>[];
  return motivacionDelDia(propios, hoyMetas());
});

/// Los porqués de una meta general.
final porquesDeMetaProvider = Provider.family<List<Porque>, String>((ref, id) {
  final l = ref.watch(porquesProvider).valueOrNull ?? const <Porque>[];
  return porquesDeMeta(l, metaId: id);
});

/// Los porqués de una meta de plata (de compra): los ligados a ella y los
/// que son sobre la plata.
final porquesDeMetaPlataProvider = Provider.family<List<Porque>, String>((
  ref,
  finMetaId,
) {
  final l = ref.watch(porquesProvider).valueOrNull ?? const <Porque>[];
  return porquesDeMeta(l, finMetaId: finMetaId, esPlata: true);
});

/// Motivación en el resumen de la mañana: apagada de fábrica (el texto es
/// muy personal y la notificación se ve con el teléfono bloqueado).
class PrefMotivacionManana {
  static const clave = 'matix.metas.motivacion_manana';

  static Future<bool> leer() async {
    try {
      final p = await SharedPreferences.getInstance();
      return p.getBool(clave) ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<void> guardar(bool v) async {
    final p = await SharedPreferences.getInstance();
    await p.setBool(clave, v);
  }
}

final motivacionMananaProvider = FutureProvider<bool>(
  (ref) => PrefMotivacionManana.leer(),
);
