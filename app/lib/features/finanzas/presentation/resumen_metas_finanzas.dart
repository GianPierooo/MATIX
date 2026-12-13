import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/comandos/fechas_es.dart' show ahoraLima;
import '../../metas/domain/resumen_meta.dart';
import '../application/metas_resumen.dart';
import '../domain/pagos.dart';
import '../providers/movimientos_providers.dart';
import 'formato_finanzas.dart';
import 'metas_screen.dart';
import 'programados_screen.dart';

/// Metas de compra + pagos del mes para "Mis metas" (contrato de METAS en
/// `features/metas/providers/fuentes_metas.dart`). Si algo no carga, lanza
/// y "Mis metas" muestra un aviso chico para Finanzas.
final resumenMetasCompraProvider = FutureProvider<List<ResumenMeta>>((ref) async {
  final l = ahoraLima();
  final hoy = DateTime(l.year, l.month, l.day);
  final metas = await ref.watch(metasCompraProvider.future);
  final programados = await ref.watch(programadosProvider.future);
  final deudas = await ref.watch(deudasProvider.future);
  final movimientos = await ref.watch(movimientosListProvider.future);
  final pagos = pagosPrevistos(
    programados: programados,
    deudas: deudas,
    desde: DateTime(hoy.year, hoy.month, 1),
    hasta: DateTime(hoy.year, hoy.month + 1, 0),
    hoy: hoy,
  );
  return [
    for (final m in metas)
      resumenDeMetaCompra(m, hoy,
          soles: montoSoles, abrir: (_) => const MetasScreen()),
    ?resumenDePagosMes(
      pagos: pagos,
      movimientos: movimientos,
      hoy: hoy,
      soles: montoSoles,
      abrir: (_) => const ProgramadosScreen(),
    ),
  ];
});
