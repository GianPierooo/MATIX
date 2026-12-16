import 'package:flutter_test/flutter_test.dart';
import 'package:matix/features/finanzas/domain/avisos_hoy_plata.dart';
import 'package:matix/features/finanzas/domain/catalogo_finanzas.dart';
import 'package:matix/features/finanzas/domain/disponible_hoy.dart';
import 'package:matix/features/finanzas/domain/movimiento.dart';
import 'package:matix/features/finanzas/domain/pagos.dart';
import 'package:matix/features/finanzas/domain/planificacion.dart';
import 'package:matix/features/finanzas/domain/tarjetas.dart';

// Ejemplos inventados.
int _n = 0;
Movimiento _m(
  TipoMovimiento tipo,
  double monto,
  DateTime fecha, {
  String? cuenta,
  String? destino,
}) => Movimiento(
  id: 'm${_n++}',
  tipo: tipo,
  monto: monto,
  categoria: 'X',
  fecha: fecha,
  creadoEn: fecha,
  actualizadoEn: fecha,
  cuentaId: cuenta,
  cuentaDestinoId: destino,
);

const _visa = Cuenta(
  id: 'visa',
  nombre: 'Visa demo',
  tipo: TipoCuenta.tarjeta,
  diaCierre: 20,
  diaPago: 5,
  lineaCredito: 3000,
);
const _banco = Cuenta(
  id: 'banco',
  nombre: 'Banco',
  tipo: TipoCuenta.banco,
  saldoInicial: 2000,
);

void main() {
  group('fechas de la tarjeta', () {
    test('día 31 en un mes corto cae en el último día', () {
      expect(fechaEnMes(2027, 2, 31), DateTime(2027, 2, 28));
    });
    test('último cierre: hoy incluido, si no el del mes pasado', () {
      expect(ultimoCierre(20, DateTime(2026, 12, 20)), DateTime(2026, 12, 20));
      expect(ultimoCierre(20, DateTime(2026, 12, 15)), DateTime(2026, 11, 20));
      expect(ultimoCierre(20, DateTime(2027, 1, 3)), DateTime(2026, 12, 20));
    });
    test('pago del cierre: el primer día de pago después', () {
      expect(pagoDelCierre(5, DateTime(2026, 11, 20)), DateTime(2026, 12, 5));
      expect(pagoDelCierre(28, DateTime(2026, 11, 20)), DateTime(2026, 11, 28));
    });
  });

  group('estado de la tarjeta', () {
    final movs = [
      _m(TipoMovimiento.gasto, 300, DateTime(2026, 11, 10), cuenta: 'visa'),
      _m(TipoMovimiento.gasto, 200, DateTime(2026, 11, 18), cuenta: 'visa'),
      // Después del cierre del 20/11: va al siguiente estado.
      _m(TipoMovimiento.gasto, 100, DateTime(2026, 11, 25), cuenta: 'visa'),
      // Pago parcial del estado de cuenta (transferencia, no gasto).
      _m(
        TipoMovimiento.transferencia,
        150,
        DateTime(2026, 11, 28),
        cuenta: 'banco',
        destino: 'visa',
      ),
    ];

    test('a pagar = facturado al cierre menos lo pagado después', () {
      final e = estadoTarjeta(_visa, movs, DateTime(2026, 12, 1));
      expect(e.deuda, 450);
      expect(e.aPagar, 350);
      expect(e.vence, DateTime(2026, 12, 5));
      expect(e.atrasada, isFalse);
      expect(e.disponibleLinea, 2550);
      expect(e.proximoCierre, DateTime(2026, 12, 20));
      expect(e.siCompraHoyPagas, DateTime(2027, 1, 5));
      expect(e.mejorDiaParaComprar, 21);
    });

    test('pasado el vencimiento sin pagar todo: atrasada', () {
      final e = estadoTarjeta(_visa, movs, DateTime(2026, 12, 8));
      expect(e.atrasada, isTrue);
    });

    test('pagada completa: nada que pagar, vence el próximo', () {
      final pagada = [
        ...movs,
        _m(
          TipoMovimiento.transferencia,
          350,
          DateTime(2026, 12, 2),
          cuenta: 'banco',
          destino: 'visa',
        ),
      ];
      final e = estadoTarjeta(_visa, pagada, DateTime(2026, 12, 3));
      expect(e.aPagar, 0);
      expect(e.atrasada, isFalse);
      expect(e.vence, DateTime(2027, 1, 5));
    });

    test('sin días configurados solo da la deuda', () {
      const simple = Cuenta(id: 'visa', nombre: 'V', tipo: TipoCuenta.tarjeta);
      final e = estadoTarjeta(simple, movs, DateTime(2026, 12, 1));
      expect(e.configurada, isFalse);
      expect(e.deuda, 450);
      expect(e.vence, isNull);
    });
  });

  group('disponible hoy', () {
    final hoy = DateTime(2026, 12, 10);
    final sueldo = Programado(
      id: 's',
      nombre: 'Sueldo',
      tipo: TipoMovimiento.ingreso,
      monto: 2500,
      proximaFecha: DateTime(2026, 12, 30),
      diaAncla: 30,
    );
    final luz = Programado(
      id: 'l',
      nombre: 'Luz',
      tipo: TipoMovimiento.gasto,
      monto: 100,
      proximaFecha: DateTime(2026, 12, 15),
      diaAncla: 15,
    );

    test('próximo cobro es el ingreso programado', () {
      expect(proximoCobro([sueldo, luz], hoy)?.fecha, DateTime(2026, 12, 30));
      expect(proximoCobro([luz], hoy), isNull);
    });

    test('resta pagos, tarjeta y metas, y reparte por día', () {
      final pagos = pagosPrevistos(
        programados: [luz],
        deudas: const [],
        desde: hoy,
        hasta: DateTime(2026, 12, 30),
        hoy: hoy,
      );
      final tarjeta = estadoTarjeta(_visa, [
        _m(TipoMovimiento.gasto, 400, DateTime(2026, 12, 1), cuenta: 'visa'),
      ], DateTime(2026, 12, 21));
      final d = disponibleHoy(
        cuentas: const [_banco, _visa],
        saldos: const {'banco': 2000, 'visa': -400},
        apartado: const {'banco': 100},
        programados: [sueldo, luz],
        pagos: pagos,
        tarjetas: [tarjeta],
        movimientos: [
          _m(TipoMovimiento.gasto, 20, hoy, cuenta: 'banco'),
          _m(TipoMovimiento.gasto, 30, hoy, cuenta: 'visa'),
        ],
        hoy: hoy,
      );
      // Tarjeta: vence el 5/1, después del cobro: no se resta.
      expect(d.liquido, 1900);
      expect(d.comprometido, 100);
      expect(d.libre, 1800);
      expect(d.dias, 20);
      expect(d.cobro, DateTime(2026, 12, 30));
      expect(d.nombreCobro, 'Sueldo');
      // (1800 + 20) / 20 − 50 = 41.
      expect(d.porDia, 41);
      expect(d.faltaAntesDelCobro, 0);
    });

    test('sin sueldo programado usa el fin de mes; si no alcanza, avisa', () {
      final d = disponibleHoy(
        cuentas: const [_banco],
        saldos: const {'banco': 50},
        apartado: const {},
        programados: const [],
        pagos: [
          PagoPrevisto(
            origen: OrigenPago.programado,
            id: 'x',
            nombre: 'Alquiler',
            monto: 80,
            fecha: DateTime(2026, 12, 20),
            atrasado: false,
          ),
        ],
        tarjetas: const [],
        movimientos: const [],
        hoy: hoy,
      );
      expect(d.tieneCobro, isFalse);
      expect(d.cobro, DateTime(2026, 12, 31));
      expect(d.faltaAntesDelCobro, 30);
      expect(d.porDia, lessThan(0));
    });

    test('sin sueldo programado pero con día de pago: ese día', () {
      final d = disponibleHoy(
        cuentas: const [_banco],
        saldos: const {'banco': 300},
        apartado: const {},
        programados: const [],
        pagos: const [],
        tarjetas: const [],
        movimientos: const [],
        hoy: hoy,
        diaCobro: 15,
      );
      expect(d.cobro, DateTime(2026, 12, 15));
      expect(d.dias, 5);
      expect(d.porDia, 60);
      expect(proximoDiaDelMes(5, hoy), DateTime(2027, 1, 5));
    });
  });

  test('calendario de 30 días con saldo proyectado', () {
    final hoy = DateTime(2026, 12, 10);
    final cal = calendarioPlata(
      programados: [
        Programado(
          id: 's',
          nombre: 'Sueldo',
          tipo: TipoMovimiento.ingreso,
          monto: 1000,
          proximaFecha: DateTime(2026, 12, 30),
          diaAncla: 30,
        ),
      ],
      pagos: [
        PagoPrevisto(
          origen: OrigenPago.programado,
          id: 'a',
          nombre: 'Atrasado',
          monto: 50,
          fecha: DateTime(2026, 12, 1),
          atrasado: true,
        ),
        PagoPrevisto(
          origen: OrigenPago.programado,
          id: 'l',
          nombre: 'Luz',
          monto: 100,
          fecha: DateTime(2026, 12, 15),
          atrasado: false,
        ),
      ],
      tarjetas: const [],
      liquido: 500,
      hoy: hoy,
    );
    expect(cal.map((e) => e.nombre), ['Atrasado', 'Luz', 'Sueldo']);
    expect(cal.first.fecha, hoy);
    expect(cal.map((e) => e.saldoDespues), [450, 350, 1350]);
  });

  test('avisos de Hoy: tarjeta por vencer y falta antes del sueldo', () {
    final hoy = DateTime(2026, 12, 4);
    final t = estadoTarjeta(_visa, [
      _m(TipoMovimiento.gasto, 300, DateTime(2026, 11, 10), cuenta: 'visa'),
    ], hoy);
    final avisos = avisosHoyPlata(
      pagos: const [],
      hoy: hoy,
      tarjetas: [t],
      disponible: DisponibleHoy(
        porDia: -5,
        libre: -40,
        liquido: 60,
        comprometido: 100,
        cobro: DateTime(2026, 12, 30),
        dias: 26,
        gastadoHoy: 0,
        nombreCobro: 'Sueldo',
      ),
      soles: (v) => 'S/ ${v.toStringAsFixed(2)}',
    );
    expect(avisos.map((a) => a.titulo), [
      'Tu Visa demo vence mañana',
      'Te faltan S/ 40.00 antes de tu sueldo',
    ]);
    expect(avisos.first.detalle, 'S/ 300.00');
  });
}
