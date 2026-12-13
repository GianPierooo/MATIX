/// Enchufes de las otras áreas para "Mis metas".
///
/// FINANZAS, NUTRICIÓN, EJERCICIO y SUEÑO: expongan en SU carpeta un provider que devuelva
/// `Future<List<ResumenMeta>>` (ver `../domain/resumen_meta.dart`) y cambien
/// SOLO el cuerpo del provider de su área aquí abajo por
/// `ref.watch(suProvider.future)`. Es la única línea que tocan fuera de su
/// carpeta. Mientras no lo hagan, su área aporta una lista vacía.
///
/// Reglas del contrato:
/// - `id` único dentro del área; `area` = la suya.
/// - `progreso` de 0 a 1; `estado` según su propio ritmo (en riesgo,
///   atrasada, al día, sin fecha, adelantada, cumplida, en pausa).
/// - `detalle`: una línea en tú peruano, sin emojis ni markdown.
/// - `abrir`: la pantalla de la meta (o la del área).
/// - Si falla la carga, que el provider lance: "Mis metas" muestra las demás
///   y un aviso chico para esa área.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../ejercicio/providers/ejercicio_providers.dart';
import '../../finanzas/presentation/resumen_metas_finanzas.dart';
import '../../nutricion/application/metas_nutricion_vida.dart';
import '../../sueno/providers/sueno_providers.dart' show metasSuenoProvider;
import '../domain/resumen_meta.dart';

/// Metas de compra y pagos (dueño: FINANZAS).
final resumenMetasFinanzasProvider = FutureProvider<List<ResumenMeta>>(
  (ref) => ref.watch(resumenMetasCompraProvider.future),
);

/// Metas de nutrición (dueño: NUTRICIÓN).
final resumenMetasNutricionProvider = FutureProvider<List<ResumenMeta>>(
  (ref) => ref.watch(resumenMetasDeNutricionProvider.future),
);

/// Metas de entreno (dueño: EJERCICIO).
final resumenMetasEjercicioProvider = FutureProvider<List<ResumenMeta>>(
  (ref) => ref.watch(resumenMetaEjercicioProvider.future),
);

/// Meta de sueño (dueño: SUEÑO).
final resumenMetasSuenoProvider = FutureProvider<List<ResumenMeta>>(
  (ref) => ref.watch(metasSuenoProvider.future),
);
