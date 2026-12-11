import 'package:flutter_test/flutter_test.dart';
import 'package:matix/features/captura_camara/domain/lector_recibo.dart';
import 'package:matix/features/captura_camara/domain/recibo_propuesto.dart';
import 'package:matix/features/finanzas/domain/catalogo_finanzas.dart';
import 'package:matix/features/finanzas/domain/movimiento.dart';

/// Lector local de recibos y Yape/Plin (sin IA). Textos como los da ML Kit.

const _g = TipoMovimiento.gasto;
final _arbol = ArbolCategorias(const [
  CategoriaFin(id: 'comida', nombre: 'Comida', tipo: _g),
  CategoriaFin(id: 'super', nombre: 'Supermercado', tipo: _g, padreId: 'comida'),
  CategoriaFin(id: 'snack', nombre: 'Snacks y café', tipo: _g, padreId: 'comida'),
  CategoriaFin(id: 'envios', nombre: 'Envíos a personas', tipo: _g),
  CategoriaFin(id: 'otros', nombre: 'Otros', tipo: _g),
]);
const _cuentas = [
  Cuenta(id: 'efe', nombre: 'Efectivo'),
  Cuenta(id: 'yape', nombre: 'Yape', tipo: TipoCuenta.billetera),
  Cuenta(id: 'plin', nombre: 'Plin Interbank', tipo: TipoCuenta.billetera),
  Cuenta(id: 'visa', nombre: 'Visa BCP', tipo: TipoCuenta.tarjeta),
];
final _hoy = DateTime(2026, 12, 10);

ReciboPropuesto _leer(String t) =>
    leerRecibo(t, arbol: _arbol, cuentas: _cuentas, hoy: _hoy);

const _tambo = '''
TIENDAS TAMBO S.A.C.
RUC: 20563529378
AV. JAVIER PRADO ESTE 4200
BOLETA DE VENTA ELECTRONICA
B201-00045123
FECHA EMISION: 05/12/2026 13:45:10
1 GALLETA OREO 6PK          3.50
1 GASEOSA INCA KOLA 500ML   2.80
2 CHOCOLATE SUBLIME         5.00
OP. GRAVADA       S/   9.66
IGV 18%           S/   1.74
TOTAL             S/  11.40
EFECTIVO          S/  20.00
VUELTO            S/   8.60
''';

const _plazaVea = '''
SUPERMERCADOS PERUANOS S.A.
R.U.C. 20100070970
PLAZA VEA JOCKEY
BOLETA ELECTRONICA B0F2-00881234
Fecha: 08/12/2026  Hora: 19:02
ARROZ COSTENO 5KG    24.90
ACEITE PRIMOR 1L     11.50
LECHE GLORIA X6      23.40
SUB TOTAL
IGV
IMPORTE TOTAL
50.51
9.09
59.60
VISA ****1234   59.60
''';

const _factura = '''
POLLERIA EL REY DORADO S.A.C.
RUC 20601234565
FACTURA ELECTRONICA F001-00071945
Fecha de emisión: 3 de diciembre de 2026
Señor(es): GIAN SERVICIOS E.I.R.L.
RUC: 20512345671
1/4 POLLO A LA BRASA   2   72.00
VALOR DE VENTA: 61.02
I.G.V. (18%): 10.98
IMPORTE TOTAL: S/ 72.00
''';

void main() {
  group('montos (parse_amount)', () {
    test('formatos peruanos', () {
      expect(montoDe('1,180.00'), 1180);
      expect(montoDe('1.180,00'), 1180);
      expect(montoDe('S/ 1 180.00'), 1180);
      expect(montoDe("1'180.00"), 1180);
      expect(montoDe('1,180'), 1180);
      expect(montoDe('12.50'), 12.5);
      expect(montoDe('S/.15'), 15);
      expect(montoDe('nada'), isNull);
    });

    test('RUC con dígito verificador', () {
      expect(rucValido('20100070970'), isTrue);
      expect(rucValido('20100070971'), isFalse);
      expect(rucValido('12345678901'), isFalse);
    });
  });

  group('boletas y facturas', () {
    test('Tambo: total etiquetado, no el efectivo ni el vuelto', () {
      final r = _leer(_tambo);
      expect(r.origen, OrigenRecibo.recibo);
      expect(r.monto, 11.40);
      expect(r.subtotal, 9.66);
      expect(r.igv, 1.74);
      expect(r.cuadra, isTrue);
      expect(r.fecha, DateTime(2026, 12, 5));
      expect(r.hora, '13:45');
      expect(r.comercio, 'Tambo');
      expect(r.categoriaId, 'snack');
      expect(r.ruc, '20563529378');
      expect(r.cuentaId, 'efe');
      expect(r.tipo, TipoMovimiento.gasto);
      expect(r.avisos, isEmpty);
    });

    test('Plaza Vea: etiquetas en columna, IMPORTE TOTAL, pagado con Visa', () {
      final r = _leer(_plazaVea);
      expect(r.monto, 59.60);
      expect(r.subtotal, 50.51);
      expect(r.igv, 9.09);
      expect(r.cuadra, isTrue);
      expect(r.comercio, 'Plaza Vea');
      expect(r.categoriaId, 'super');
      expect(r.ruc, '20100070970');
      expect(r.fecha, DateTime(2026, 12, 8));
      expect(r.cuentaId, 'visa');
    });

    test('factura con IGV: RUC del emisor y no del cliente, fecha en letras', () {
      final r = _leer(_factura);
      expect(r.monto, 72.00);
      expect(r.subtotal, 61.02);
      expect(r.igv, 10.98);
      expect(r.cuadra, isTrue);
      expect(r.ruc, '20601234565');
      expect(r.fecha, DateTime(2026, 12, 3));
      expect(r.comercio, 'Polleria El Rey Dorado');
    });

    test('subtotal + IGV que no da el total → aviso', () {
      final r = _leer('BODEGA LUCHO\nBOLETA B001-12\nSUBTOTAL 10.00\nIGV 1.80\nTOTAL 15.00');
      expect(r.monto, 15.00);
      expect(r.cuadra, isFalse);
      expect(r.avisos.single, contains('no da el total'));
    });

    test('sin TOTAL: completa con base + IGV', () {
      final r = _leer('MINIMARKET SOL\nBOLETA B001-99\nOP. GRAVADA 20.00\nIGV 3.60');
      expect(r.monto, 23.60);
      expect(r.cuadra, isNull);
    });

    test('sin etiquetas: el mayor monto con céntimos solo en su línea', () {
      final r = _leer('CAFE LA ESQUINA\nTICKET 0045\n2 CAFE\n7.00\n1 PAN\n3.50\n10.50');
      expect(r.monto, 10.50);
    });

    test('sin total por ningún lado → monto vacío y aviso', () {
      final r = _leer('FERRETERIA PEPE\nBOLETA B001-55\nGracias por su compra');
      expect(r.monto, isNull);
      expect(r.avisos, contains('No encontré el total. Escríbelo.'));
    });
  });

  group('Yape y Plin', () {
    test('Yape enviado (pantalla de éxito)', () {
      final r = _leer('''
¡Yapeaste!
S/ 15
Juan Carlos Pérez
10 dic. 2026 | 01:23 p. m.
Nro. de celular *** *** 123
Destino: Yape
Nro. de operación
04512233
''');
      expect(r.origen, OrigenRecibo.yape);
      expect(r.tipo, TipoMovimiento.gasto);
      expect(r.monto, 15);
      expect(r.comercio, 'Juan Carlos Pérez');
      expect(r.fecha, DateTime(2026, 12, 10));
      expect(r.hora, '13:23');
      expect(r.cuentaId, 'yape');
      expect(r.categoriaId, 'envios');
    });

    test('Yape recibido: ingreso con la persona que pagó', () {
      final r = _leer('''
Yape
Ana Torres te yapeó S/ 20.50
8 dic. 2026 - 09:05 a. m.
''');
      expect(r.tipo, TipoMovimiento.ingreso);
      expect(r.monto, 20.50);
      expect(r.comercio, 'Ana Torres');
      expect(r.fecha, DateTime(2026, 12, 8));
      expect(r.hora, '09:05');
      expect(r.cuentaId, 'yape');
      expect(r.categoriaId, isNull);
    });

    test('Plin enviado con «a Persona» y fecha sin año', () {
      final r = _leer('Plineaste S/ 32.00 a María López\n9 dic, 7:40 p. m.');
      expect(r.origen, OrigenRecibo.plin);
      expect(r.monto, 32);
      expect(r.comercio, 'María López');
      expect(r.fecha, DateTime(2026, 12, 9));
      expect(r.cuentaId, 'plin');
    });
  });

  group('texto basura', () {
    test('devuelve una propuesta vacía sin romperse', () {
      for (final t in [
        '',
        '   \n  ',
        'hola mundo esto no es un recibo',
        'Lista de compras:\n- pan\n- leche',
        '%%%%%\n@@@ 12:99 /// s/ \n ;;;',
        'Yapeaste',
      ]) {
        final r = _leer(t);
        expect(r.monto, isNull, reason: t);
        if (t != 'Yapeaste') expect(r.origen, OrigenRecibo.nada, reason: t);
      }
    });

    test('pareceReciboOPago distingue', () {
      expect(pareceReciboOPago(_tambo), isTrue);
      expect(pareceReciboOPago(_factura), isTrue);
      expect(pareceReciboOPago('¡Yapeaste!\nS/ 15\nJuan'), isTrue);
      expect(pareceReciboOPago('Lista de compras:\n- pan\n- leche'), isFalse);
      expect(pareceReciboOPago('Reunión el lunes 10:00'), isFalse);
    });
  });
}
