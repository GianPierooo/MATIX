import 'package:flutter_test/flutter_test.dart';
import 'package:matix/features/finanzas/application/registro_rapido.dart';
import 'package:matix/features/finanzas/data/catalogo_finanzas_repository.dart';
import 'package:matix/features/finanzas/data/movimientos_repository.dart';
import 'package:matix/features/finanzas/domain/captura_rapida.dart';
import 'package:matix/features/finanzas/domain/catalogo_finanzas.dart';
import 'package:matix/features/finanzas/domain/disponible_hoy.dart';
import 'package:matix/features/finanzas/domain/movimiento.dart';
import 'package:matix/features/finanzas/domain/tarjetas.dart';

// Bloque 4 de Plata: dólares con tipo de cambio. Datos inventados.

const _soles = Cuenta(id: 'sol', nombre: 'Banco soles', tipo: TipoCuenta.banco);
const _dolar = Cuenta(
  id: 'usd',
  nombre: 'Ahorro dólares',
  tipo: TipoCuenta.banco,
  saldoInicial: 100,
  moneda: Moneda.usd,
);
const _visaUsd = Cuenta(
  id: 'visa',
  nombre: 'Visa dólares',
  tipo: TipoCuenta.tarjeta,
  moneda: Moneda.usd,
  diaCierre: 5,
  diaPago: 20,
);

Movimiento _mov(
  String id,
  TipoMovimiento tipo,
  double soles, {
  String? cuenta,
  String? destino,
  double? usd,
  double? tc,
  DateTime? fecha,
}) => Movimiento(
  id: id,
  tipo: tipo,
  monto: soles,
  categoria: 'Otros',
  fecha: fecha ?? DateTime(2031, 3, 10),
  creadoEn: DateTime(2031, 3, 10),
  actualizadoEn: DateTime(2031, 3, 10),
  cuentaId: cuenta,
  cuentaDestinoId: destino,
  moneda: usd == null ? Moneda.pen : Moneda.usd,
  montoOriginal: usd,
  tipoCambio: tc,
);

void main() {
  group('tipo de cambio', () {
    test('lee las dos fuentes gratis y descarta valores rotos', () {
      expect(
        leerTipoCambio({
          'result': 'success',
          'rates': {'PEN': 3.712, 'USD': 1},
        }),
        3.712,
      );
      expect(
        leerTipoCambio({
          'usd': {'pen': 3.7},
        }),
        3.7,
      );
      expect(leerTipoCambio({'rates': {'PEN': 0.2}}), isNull);
      expect(leerTipoCambio('nada'), isNull);
    });

    test('de hoy, guardado (con aviso) o de referencia', () {
      final hoy = DateTime(2031, 3, 10, 9);
      final deHoy = tipoCambioVigente(
        guardado: 3.7,
        fechaGuardado: DateTime(2031, 3, 10),
        hoy: hoy,
      );
      expect(deHoy.fuente, FuenteCambio.hoy);
      expect(deHoy.aviso, isNull);

      final viejo = tipoCambioVigente(
        guardado: 3.68,
        fechaGuardado: DateTime(2031, 3, 8),
        hoy: hoy,
      );
      expect(viejo.fuente, FuenteCambio.guardado);
      expect(viejo.aviso, contains('8 mar'));
      expect(viejo.aviso, contains('3.680'));

      final nunca = tipoCambioVigente(
        guardado: null,
        fechaGuardado: null,
        hoy: hoy,
      );
      expect(nunca.fuente, FuenteCambio.referencia);
      expect(nunca.valor, tipoCambioReferencia);
      expect(nunca.aviso, contains('referencia'));

      // Texto corto del widget.
      expect(deHoy.corto(hoy), 'Dólar S/ 3.70');
      final ayer = tipoCambioVigente(
        guardado: 3.7412,
        fechaGuardado: DateTime(2031, 3, 9),
        hoy: hoy,
      );
      expect(ayer.corto(hoy), 'Dólar S/ 3.74 (de ayer)');
      expect(viejo.corto(hoy), 'Dólar S/ 3.68 (del 8 mar)');
      expect(nunca.corto(hoy), 'Dólar S/ 3.75 (aprox.)');
    });
  });

  test('un movimiento en dólares guarda soles, dólares y su cambio', () {
    final m = Movimiento.fromJson({
      'id': 'a',
      'tipo': 'gasto',
      'monto': 75,
      'categoria': 'Ocio',
      'fecha': '2031-03-10',
      'creado_en': '2031-03-10T10:00:00Z',
      'actualizado_en': '2031-03-10T10:00:00Z',
      'moneda': 'USD',
      'monto_original': 20,
      'tipo_cambio': 3.75,
    });
    expect(m.enDolares, isTrue);
    expect(m.montoEn(Moneda.usd), 20);
    expect(m.montoEn(Moneda.pen), 75);
    // Los viejos siguen en soles.
    final viejo = _mov('b', TipoMovimiento.gasto, 30);
    expect(viejo.enDolares, isFalse);
    expect(viejo.montoEn(Moneda.pen), 30);
  });

  test('la cuenta en dólares suma dólares; el total pasa a soles', () {
    final movs = [
      // Gasto en dólares desde la cuenta en dólares.
      _mov('g', TipoMovimiento.gasto, 75, cuenta: 'usd', usd: 20, tc: 3.75),
      // Compraste 50 dólares con 185 soles.
      _mov(
        't',
        TipoMovimiento.transferencia,
        185,
        cuenta: 'sol',
        destino: 'usd',
        usd: 50,
        tc: 3.7,
      ),
      _mov('i', TipoMovimiento.ingreso, 1000, cuenta: 'sol'),
    ];
    final saldos = saldosPorCuenta([_soles, _dolar], movs);
    expect(saldos['usd'], 130); // 100 − 20 + 50
    expect(saldos['sol'], 815); // 1000 − 185
    final enSoles = saldosEnSoles(
      saldos,
      monedasPorCuenta([_soles, _dolar]),
      3.8,
    );
    expect(enSoles['usd'], 494); // 130 × 3.8
    expect(enSoles['sol'], 815);
  });

  test('tarjeta en dólares: se paga en dólares y aparta soles', () {
    final hoy = DateTime(2031, 3, 10);
    final movs = [
      _mov(
        'c',
        TipoMovimiento.gasto,
        37.5,
        cuenta: 'visa',
        usd: 10,
        tc: 3.75,
        fecha: DateTime(2031, 3, 2),
      ),
    ];
    final t = estadoTarjeta(_visaUsd, movs, hoy);
    expect(t.deuda, 10);
    expect(t.aPagar, 10);
    final d = disponibleHoy(
      cuentas: const [_soles, _visaUsd],
      saldos: const {'sol': 1000, 'visa': -37.5},
      apartado: const {},
      programados: const [],
      pagos: const [],
      tarjetas: [t],
      movimientos: movs,
      hoy: hoy,
      tipoCambio: 3.8,
    );
    expect(d.comprometido, 38); // 10 dólares × 3.8
  });

  group('montoAGuardar', () {
    test('escrito en dólares', () {
      final g = montoAGuardar(
        escrito: 15.99,
        escrita: Moneda.usd,
        cuentaEnDolares: false,
        tc: 3.75,
      );
      expect(g.soles, 59.96);
      expect(g.divisa?.montoOriginal, 15.99);
      expect(g.divisa?.tipoCambio, 3.75);
    });
    test('soles en una cuenta en dólares: guarda también los dólares', () {
      final g = montoAGuardar(
        escrito: 75,
        escrita: Moneda.pen,
        cuentaEnDolares: true,
        tc: 3.75,
      );
      expect(g.soles, 75);
      expect(g.divisa?.moneda, Moneda.usd);
      expect(g.divisa?.montoOriginal, 20);
    });
    test('todo en soles: sin divisa', () {
      final g = montoAGuardar(
        escrito: 10,
        escrita: Moneda.pen,
        cuentaEnDolares: false,
        tc: 3.75,
      );
      expect(g.soles, 10);
      expect(g.divisa, isNull);
    });
  });

  group('captura rápida', () {
    final arbol = ArbolCategorias(const []);
    BorradorMovimiento? p(String t) => parsearMovimiento(
      t,
      arbol: arbol,
      cuentas: const [_soles],
      hoy: DateTime(2031, 3, 10),
    );

    test('entiende dólares', () {
      final a = p('20 dólares netflix')!;
      expect(a.monto, 20);
      expect(a.moneda, Moneda.usd);
      final b = p(r'$15.50 uber')!;
      expect(b.monto, 15.5);
      expect(b.moneda, Moneda.usd);
      expect(b.nota.toLowerCase(), 'uber');
      final c = p('15 soles almuerzo')!;
      expect(c.moneda, isNull);
    });

    test('sin moneda dicha usa la de la cuenta', () {
      final l = MovimientoListo(
        tipo: TipoMovimiento.gasto,
        monto: 12,
        fecha: DateTime(2031, 3, 10),
        categoriaTexto: 'Otros',
        cuentaId: 'usd',
      );
      expect(monedaDeListo(l, const [_soles, _dolar]), Moneda.usd);
      expect(monedaDeListo(l, const [_soles]), Moneda.pen);
    });
  });

  test('las filas mandan la moneda solo cuando se pasa', () {
    final sin = filaMovimientoCompleta(
      tipo: TipoMovimiento.gasto,
      monto: 10,
      categoria: 'Otros',
      fecha: DateTime(2031, 3, 10),
    );
    expect(sin.containsKey('moneda'), isFalse);
    final con = filaMovimientoCompleta(
      tipo: TipoMovimiento.gasto,
      monto: 75,
      categoria: 'Otros',
      fecha: DateTime(2031, 3, 10),
      divisa: (moneda: Moneda.usd, montoOriginal: 20, tipoCambio: 3.75),
    );
    expect(con['moneda'], 'USD');
    expect(con['monto_original'], 20);
    expect(con['tipo_cambio'], 3.75);
    final aSoles = filaMovimientoCompleta(
      tipo: TipoMovimiento.gasto,
      monto: 10,
      categoria: 'Otros',
      fecha: DateTime(2031, 3, 10),
      divisa: (moneda: Moneda.pen, montoOriginal: 0, tipoCambio: 1),
    );
    expect(aSoles['moneda'], 'PEN');
    expect(aSoles['monto_original'], isNull);
    expect(aSoles['tipo_cambio'], isNull);

    expect(
      filaCuenta(
        nombre: 'Ahorro',
        tipo: TipoCuenta.banco,
        saldoInicial: 0,
        moneda: Moneda.usd,
      )['moneda'],
      'USD',
    );
    expect(
      filaCuenta(
        nombre: 'Ahorro',
        tipo: TipoCuenta.banco,
        saldoInicial: 0,
      ).containsKey('moneda'),
      isFalse,
    );
  });
}
