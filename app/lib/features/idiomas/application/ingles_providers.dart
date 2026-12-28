import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/supabase/supabase_base.dart';
import '../../matix/data/dictado_nativo_service.dart';
import '../../matix/data/tts_service.dart';
import '../../metas/domain/meta.dart';
import '../../metas/providers/metas_providers.dart';
import '../data/idiomas_repository.dart';
import '../domain/repaso.dart';

const String kClaveIngles = 'ingles';

final idiomasRepositoryProvider = Provider<IdiomasRepository>(
  (ref) => IdiomasRepositorySupabase(ref.watch(supabaseClientProvider)),
);

final tarjetasInglesProvider = FutureProvider<List<Tarjeta>>(
  (ref) => ref.watch(idiomasRepositoryProvider).tarjetas(),
);

final practicasInglesProvider = FutureProvider<List<Practica>>(
  (ref) => ref.watch(idiomasRepositoryProvider).practicas(),
);

final fuentesInglesProvider = FutureProvider<List<Fuente>>(
  (ref) => ref.watch(idiomasRepositoryProvider).fuentes(),
);

/// La meta diaria de inglés; null si aún no empezó.
final metaInglesProvider = FutureProvider<MetaCompleta?>((ref) async {
  final l = await ref.watch(metasProvider.future);
  for (final m in l) {
    if (m.meta.clave == kClaveIngles) return m;
  }
  return null;
});

/// Lee en inglés con la voz del teléfono.
abstract class VozIngles {
  /// `false` si el teléfono no tiene voz en inglés.
  Future<bool> decir(String texto, {bool lento});
  Future<void> callar();
}

class _VozTelefono implements VozIngles {
  final _v = VozDispositivoFlutterTts();
  @override
  Future<bool> decir(String texto, {bool lento = false}) =>
      _v.hablarEn(texto, 'en-US', velocidad: lento ? 0.3 : 0.48);
  @override
  Future<void> callar() => _v.detener();
}

final vozInglesProvider = Provider<VozIngles>((ref) {
  final v = _VozTelefono();
  ref.onDispose(v.callar);
  return v;
});

/// El oído en inglés; elige la versión que más se parece a la frase.
typedef CrearOido =
    DictadoNativoService Function(String Function(List<String>) elegir);

final oidoInglesProvider = Provider<CrearOido>(
  (ref) =>
      (elegir) => DictadoNativoService(
        otroIdioma: 'en_US',
        unaFrase: true,
        calla: const Duration(seconds: 2),
        elegir: elegir,
      ),
);

/// Crea la meta diaria: con ella vienen la racha y los avisos.
Future<void> empezarIngles(
  WidgetRef ref, {
  required String despuesDe,
  required int avisoMinuto,
  String? porque,
}) async {
  final hoy = hoyMetas();
  final fila = {
    ...Meta.fila(
      titulo: 'Inglés, 10 minutos al día',
      tipo: TipoMeta.habito,
      porque: porque,
      inicio: hoy,
      fechaLimite: DateTime.utc(hoy.year, hoy.month, hoy.day + kDiasPlan - 1),
      vecesSemana: 7,
      diasSemana: const [1, 2, 3, 4, 5, 6, 7],
      despuesDe: despuesDe,
      versionMinima: '$kMinimoFrases frases',
      avisoMinuto: avisoMinuto,
    ),
    'clave': kClaveIngles,
  };
  await ref.read(metasRepositoryProvider).crear(fila);
  ref.invalidate(metasProvider);
}

/// Suma el día a la meta (una vez por día) y anota la práctica.
Future<void> anotarDiaIngles(
  ProviderContainer c,
  TipoPractica tipo, {
  int cuenta = 0,
  String? tema,
  String? notas,
  String? archivo,
  bool cuentaElDia = true,
}) async {
  final hoy = hoyMetas();
  await c
      .read(idiomasRepositoryProvider)
      .anotarPractica(
        tipo,
        hoy,
        cuenta: cuenta,
        tema: tema,
        notas: notas,
        archivo: archivo,
      );
  c.invalidate(practicasInglesProvider);
  if (!cuentaElDia) return;
  final mc = await c.read(metaInglesProvider.future);
  if (mc == null ||
      !mc.meta.activa ||
      mc.avances.any((a) => soloDiaMeta(a.fecha) == hoy)) {
    return;
  }
  await c.read(metasRepositoryProvider).registrarAvance(mc.meta.id, dia: hoy);
  c.invalidate(metasProvider);
}
