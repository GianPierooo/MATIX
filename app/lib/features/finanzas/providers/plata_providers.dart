import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/comandos/fechas_es.dart' show ahoraLima;
import '../application/plata_prefs.dart';
import '../application/tipo_cambio.dart';
import '../domain/apartar_cobro.dart';
import '../domain/avisos_cargos.dart';
import '../domain/catalogo_finanzas.dart';
import '../domain/coincidencias_pago.dart';
import '../domain/disponible_hoy.dart';
import '../domain/gastos_anuales.dart';
import '../domain/resumen_semana.dart';
import '../domain/revision_dia.dart';
import '../domain/tarjetas.dart';
import 'captura_auto_providers.dart';
import 'movimientos_providers.dart';

/// Estado de cada tarjeta de crédito activa (deuda, a pagar, vence).
final estadosTarjetasProvider = Provider<List<EstadoTarjeta>>((ref) {
  final cuentas = ref.watch(cuentasFinProvider).valueOrNull ?? const <Cuenta>[];
  final movs = ref.watch(movimientosListProvider).valueOrNull ?? const [];
  final saldos = ref.watch(saldosCuentasProvider);
  final hoy = ahoraLima();
  return [
    for (final c in cuentas)
      if (c.esTarjeta && !c.archivada)
        estadoTarjeta(c, movs, hoy, saldoHoy: saldos[c.id]),
  ];
});

/// Cuánto puedes gastar hoy. Null mientras carga o si aún no tienes
/// cuentas (sin cuentas el número saldría mentiroso).
final disponibleHoyProvider = Provider<DisponibleHoy?>((ref) {
  final cuentas = ref.watch(cuentasFinProvider).valueOrNull;
  final movs = ref.watch(movimientosListProvider).valueOrNull;
  final programados = ref.watch(programadosProvider).valueOrNull;
  if (cuentas == null || movs == null || programados == null) return null;
  if (!cuentas.any((c) => !c.archivada && !c.esTarjeta)) return null;
  if (ref.watch(faltanSaldosProvider)) return null;
  return disponibleHoy(
    cuentas: cuentas,
    saldos: ref.watch(saldosSolesProvider),
    apartado: ref.watch(apartadoCuentasProvider),
    apartadoSinCuenta: ref.watch(apartadoSinCuentaProvider),
    programados: programados,
    pagos: ref.watch(pagosPrevistosProvider),
    tarjetas: ref.watch(estadosTarjetasProvider),
    movimientos: movs,
    hoy: ahoraLima(),
    diaCobro: ref.watch(prefsPlataProvider).diaPago,
    diaCobro2: ref.watch(prefsPlataProvider).diaPago2,
    tipoCambio: ref.watch(tipoCambioProvider).valor,
  );
});

/// Tienes cuentas pero aún sin saldo: en vez de «S/ 0.00» se invita a
/// ponerlo.
final faltanSaldosProvider = Provider<bool>((ref) {
  final cuentas = ref.watch(cuentasFinProvider).valueOrNull;
  if (cuentas == null) return false;
  return faltanSaldos(cuentas, ref.watch(saldosCuentasProvider));
});

/// Pagos, tarjetas e ingresos de los próximos 30 días con tu plata libre
/// proyectada.
final calendarioPlataProvider = Provider<List<EventoPlata>>((ref) {
  final d = ref.watch(disponibleHoyProvider);
  return calendarioPlata(
    programados: ref.watch(programadosProvider).valueOrNull ?? const [],
    pagos: ref.watch(pagosPrevistosProvider),
    tarjetas: ref.watch(estadosTarjetasProvider),
    liquido: d?.liquido ?? 0,
    hoy: ahoraLima(),
    tipoCambio: ref.watch(tipoCambioProvider).valor,
  );
});

/// Lo que entró solo y conviene revisar en el Cierre del día.
final revisionDelDiaProvider = Provider<RevisionDelDia>((ref) {
  final capturas = ref.watch(capturasProvider).valueOrNull ?? const [];
  final movs = ref.watch(movimientosListProvider).valueOrNull ?? const [];
  return revisionDelDia(capturas, movs, ahoraLima());
});

/// Gastos que parecen un pago por hacer («¿esto es tu luz?»).
final coincidenciasPagoProvider = Provider<List<CoincidenciaPago>>((ref) {
  final movs = ref.watch(movimientosListProvider).valueOrNull ?? const [];
  return coincidenciasPago(
    movimientos: movs,
    pagos: ref.watch(pagosPrevistosProvider),
    hoy: ahoraLima(),
    descartadas: ref.watch(descartesPlataProvider),
  );
});

/// «Te entró tu sueldo: ¿apartas para tus metas?».
final sugerenciaApartarProvider = Provider<SugerenciaApartar?>((ref) {
  final movs = ref.watch(movimientosListProvider).valueOrNull;
  final metas = ref.watch(metasCompraProvider).valueOrNull;
  if (movs == null || metas == null) return null;
  final saldos = ref.watch(saldosSolesProvider);
  final apartado = ref.watch(apartadoCuentasProvider);
  return sugerirApartar(
    movimientos: movs,
    metas: metas,
    librePorCuenta: {
      for (final e in saldos.entries) e.key: e.value - (apartado[e.key] ?? 0),
    },
    hoy: ahoraLima(),
    descartadas: ref.watch(descartesPlataProvider),
  );
});

/// Suscripción nueva, subida de precio y cobro duplicado (sin IA).
final avisosCargosProvider = Provider<List<AvisoCargo>>((ref) {
  final movs = ref.watch(movimientosListProvider).valueOrNull ?? const [];
  return avisosCargos(
    movimientos: movs,
    programados: ref.watch(programadosProvider).valueOrNull ?? const [],
    hoy: ahoraLima(),
    descartadas: ref.watch(descartesPlataProvider),
  );
});

/// SOAT, regalos de diciembre…: los pagos que llegan de golpe, en cuotas.
final gastosAnualesProvider = Provider<List<GastoAnual>>(
  (ref) => gastosAnuales(
    programados: ref.watch(programadosProvider).valueOrNull ?? const [],
    metas: ref.watch(metasCompraProvider).valueOrNull ?? const [],
    hoy: ahoraLima(),
  ),
);

/// El resumen de la semana (domingo y lunes), si no lo descartaste.
final resumenSemanaProvider = Provider<ResumenSemana?>((ref) {
  final movs = ref.watch(movimientosListProvider).valueOrNull;
  if (movs == null) return null;
  final r = resumenSemana(movs, ahoraLima());
  if (r == null || r.vacio) return null;
  if (ref.watch(descartesPlataProvider).contains(r.clave)) return null;
  return r;
});
