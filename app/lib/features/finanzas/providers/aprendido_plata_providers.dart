import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/aprender/aprender_providers.dart';
import '../../../core/aprender/motor.dart';
import '../../../core/aprender/sabido.dart';
import '../domain/aprendido_plata.dart';
import '../domain/catalogo_finanzas.dart';
import '../domain/movimiento.dart';
import 'movimientos_providers.dart';

/// Se cuenta una vez por cambio en tus movimientos, no en cada tecla.
final senalesPlataProvider = Provider<Map<String, List<Senal>>>(
  (ref) => senalesPlata(
    ref.watch(movimientosListProvider).valueOrNull ?? const <Movimiento>[],
  ),
);

final sabidoPlataProvider = Provider<List<Sabido>>(
  (ref) => sabidoPlata(
    ref.watch(senalesPlataProvider),
    memoria: ref.watch(memoriaAprenderProvider),
    ahora: DateTime.now(),
    arbol: ref.watch(arbolCategoriasProvider),
    cuentas: ref.watch(cuentasFinProvider).valueOrNull ?? const <Cuenta>[],
  ),
);
