import 'package:flutter_test/flutter_test.dart';
import 'package:matix/features/finanzas/application/pagar_fijo.dart';
import 'package:matix/features/finanzas/data/config_plata_repository.dart';
import 'package:matix/features/finanzas/data/deudas_repository.dart';
import 'package:matix/features/finanzas/data/planificacion_repository.dart';
import 'package:matix/features/finanzas/domain/asistente_plata.dart';
import 'package:matix/features/finanzas/domain/catalogo_finanzas.dart';
import 'package:matix/features/finanzas/domain/disponible_hoy.dart';
import 'package:matix/features/finanzas/domain/metas.dart';
import 'package:matix/features/finanzas/domain/movimiento.dart';
import 'package:matix/features/finanzas/domain/pagos.dart';
import 'package:matix/features/finanzas/domain/planificacion.dart';
import 'package:matix/features/finanzas/presentation/formato_finanzas.dart';

// Correcciones de la prueba completa de Plata. Datos inventados.

const _banco = Cuenta(
  id: 'b',
  nombre: 'Banco',
  tipo: TipoCuenta.banco,
  saldoInicial: 600,
);

Programado _prog(String nombre, double monto, DateTime fecha) => Programado(
  id: 'p-$nombre',
  nombre: nombre,
  tipo: TipoMovimiento.gasto,
  monto: monto,
  proximaFecha: fecha,
  diaAncla: fecha.day,
);

PagoPrevisto _pago(Programado p, {bool atrasado = false}) => PagoPrevisto(
  origen: OrigenPago.programado,
  id: p.id,
  nombre: p.nombre,
  monto: p.monto,
  fecha: p.proximaFecha,
  atrasado: atrasado,
  programado: p,
);

class _Plan extends Fake implements PlanificacionRepository {
  final pagados = <(String, double?)>[];
  @override
  Future<String?> registrarProgramado(
    Programado p, {
    double? monto,
    DateTime? fecha,
    String? categoriaTexto,
  }) async {
    pagados.add((p.nombre, monto));
    return 'mov-1';
  }
}

class _Deudas extends Fake implements DeudasRepository {}

void main() {
  test('paso 3: avisa qué pagos fijos no tienen monto', () {
    expect(avisoPagosSinMonto(const []), isNull);
    expect(
      avisoPagosSinMonto(const ['Internet']),
      'Falta el monto de Internet. Ponlo o quítalo con la X para seguir.',
    );
    expect(
      avisoPagosSinMonto(const ['Internet', 'Luz', 'Netflix']),
      contains('Internet, Luz y Netflix'),
    );
  });

  test('cuándo te pagan va a la base: irregular borra los días', () {
    final f = filaConfigPago((dia: 15, dia2: 30, irregular: false));
    expect(f['dia_pago'], 15);
    expect(f['dia_pago_2'], 30);
    expect(f['pago_irregular'], false);
    final irr = filaConfigPago((dia: 15, dia2: 30, irregular: true));
    expect(irr['dia_pago'], isNull);
    expect(irr['dia_pago_2'], isNull);
    expect(
      configPagoDe({'dia_pago': 5, 'dia_pago_2': 20, 'pago_irregular': false}),
      (dia: 5, dia2: 20, irregular: false),
    );
  });

  DisponibleHoy disp({
    int? dia,
    int? dia2,
    double sinCuenta = 0,
    Map<String, double> apartado = const {},
  }) => disponibleHoy(
    cuentas: const [_banco],
    saldos: const {'b': 600},
    apartado: apartado,
    apartadoSinCuenta: sinCuenta,
    programados: const [],
    pagos: const [],
    tarjetas: const [],
    movimientos: const [],
    hoy: DateTime(2031, 3, 10),
    diaCobro: dia,
    diaCobro2: dia2,
  );

  test('quincena: el cobro es el día de pago que llega primero', () {
    expect(disp(dia: 30).cobro, DateTime(2031, 3, 30));
    expect(disp(dia: 30, dia2: 15).cobro, DateTime(2031, 3, 15));
    // El 5 ya pasó: el próximo es el 5 de abril, después del 30.
    expect(disp(dia: 5, dia2: 30).cobro, DateTime(2031, 3, 30));
  });

  test('lo apartado en metas sin cuenta baja el Hoy puedes gastar', () {
    final base = disp(dia: 30);
    final conMeta = disp(dia: 30, sinCuenta: 100);
    expect(base.liquido, 600);
    expect(conMeta.liquido, 500);
    // Sin doble conteo: una meta con cuenta va en [apartado], no aquí.
    final metas = [
      MetaCompra(
        id: 'a',
        nombre: 'Bici',
        monto: 500,
        creadoEn: DateTime(2031),
        aportes: [
          AporteMeta(id: 'x', metaId: 'a', monto: 100, fecha: DateTime(2031)),
        ],
      ),
      MetaCompra(
        id: 'c',
        nombre: 'Viaje',
        monto: 900,
        cuentaId: 'b',
        creadoEn: DateTime(2031),
        aportes: [
          AporteMeta(id: 'y', metaId: 'c', monto: 50, fecha: DateTime(2031)),
        ],
      ),
    ];
    expect(apartadoSinCuenta(metas), 100);
    expect(apartadoPorCuenta(metas), {'b': 50});
    final ambas = disp(
      dia: 30,
      sinCuenta: apartadoSinCuenta(metas),
      apartado: apartadoPorCuenta(metas),
    );
    expect(ambas.liquido, 450);
  });

  test('sin saldos puestos se invita a ponerlos', () {
    const nueva = Cuenta(id: 'y', nombre: 'Yape', tipo: TipoCuenta.billetera);
    expect(faltanSaldos(const [nueva], const {'y': 0}), isTrue);
    expect(faltanSaldos(const [nueva], const {'y': 40}), isFalse);
    expect(faltanSaldos(const [_banco], const {'b': 600}), isFalse);
    expect(faltanSaldos(const [], const {}), isFalse);
  });

  test('Te queda negativo lleva su signo', () {
    expect(solesConSigno(-50), '− S/ 50.00');
    expect(solesConSigno(20), 'S/ 20.00');
  });

  group('pagar un pago fijo (Ya pagué y «pagué la luz»)', () {
    final luz = _prog('Luz del Sur', 85.5, DateTime(2031, 3, 12));
    final internet = _prog('Internet', 99, DateTime(2031, 3, 20));
    final pagos = [_pago(luz), _pago(internet)];

    test('encuentra el pago por la frase', () {
      expect(pagoFijoDeTexto('pagué la luz', pagos)?.nombre, 'Luz del Sur');
      expect(
        pagoFijoDeTexto('ya pagué el internet', pagos)?.nombre,
        'Internet',
      );
      expect(pagoFijoDeTexto('pagué el agua', pagos), isNull);
    });

    test('anota con el monto del pago fijo o el que digas', () async {
      final plan = _Plan();
      final hecho = await pagarFijo(
        planificacion: plan,
        deudas: _Deudas(),
        p: pagos.first,
        arbol: ArbolCategorias(const []),
        hoy: DateTime(2031, 3, 10),
      );
      expect(hecho, (registrado: true, nombre: 'Luz del Sur', monto: 85.5));
      final otro = await pagarFijo(
        planificacion: plan,
        deudas: _Deudas(),
        p: pagos.first,
        arbol: ArbolCategorias(const []),
        hoy: DateTime(2031, 3, 10),
        monto: 90,
      );
      expect(otro.monto, 90);
      expect(plan.pagados, [('Luz del Sur', null), ('Luz del Sur', 90.0)]);
    });
  });
}
