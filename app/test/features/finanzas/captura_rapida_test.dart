import 'package:flutter_test/flutter_test.dart';
import 'package:matix/features/finanzas/application/registro_rapido.dart';
import 'package:matix/features/finanzas/domain/captura_rapida.dart';
import 'package:matix/features/finanzas/domain/catalogo_finanzas.dart';
import 'package:matix/features/finanzas/domain/consultas_finanzas.dart';
import 'package:matix/features/finanzas/domain/movimiento.dart';

/// Bloque B de Finanzas: captura rápida y consultas sin IA. Todo puro.

const _g = TipoMovimiento.gasto;
const _i = TipoMovimiento.ingreso;

final arbol = ArbolCategorias(const [
  CategoriaFin(id: 'comida', nombre: 'Comida', tipo: _g, icono: 'comida'),
  CategoriaFin(id: 'almuerzo', nombre: 'Almuerzo', tipo: _g, padreId: 'comida'),
  CategoriaFin(id: 'snacks', nombre: 'Snacks y café', tipo: _g, padreId: 'comida'),
  CategoriaFin(id: 'super', nombre: 'Supermercado', tipo: _g, padreId: 'comida'),
  CategoriaFin(id: 'transp', nombre: 'Transporte', tipo: _g),
  CategoriaFin(id: 'taxi', nombre: 'Taxi', tipo: _g, padreId: 'transp'),
  CategoriaFin(id: 'serv', nombre: 'Servicios', tipo: _g),
  CategoriaFin(id: 'luz', nombre: 'Luz', tipo: _g, padreId: 'serv'),
  CategoriaFin(id: 'envios', nombre: 'Envíos a personas', tipo: _g),
  CategoriaFin(id: 'otros', nombre: 'Otros', tipo: _g),
  CategoriaFin(id: 'sueldo', nombre: 'Sueldo', tipo: _i),
  CategoriaFin(id: 'otrosi', nombre: 'Otros ingresos', tipo: _i),
]);

const cuentas = [
  Cuenta(id: 'efe', nombre: 'Efectivo', tipo: TipoCuenta.efectivo),
  Cuenta(id: 'yape', nombre: 'Yape', tipo: TipoCuenta.billetera),
  Cuenta(id: 'banco', nombre: 'Banco', tipo: TipoCuenta.banco),
  Cuenta(id: 'vieja', nombre: 'Vieja', archivada: true),
];

/// Jueves 10 de diciembre de 2026.
final hoy = DateTime(2026, 12, 10);

BorradorMovimiento? p(String t, {bool verbo = false, List<Movimiento> h = const []}) =>
    parsearMovimiento(
      t,
      arbol: arbol,
      cuentas: cuentas,
      hoy: hoy,
      exigirVerbo: verbo,
      historial: h,
    );

Movimiento _m(
  TipoMovimiento tipo,
  double monto, {
  String categoria = 'Otros',
  String? categoriaId,
  String? cuenta,
  String nota = '',
  DateTime? fecha,
  DateTime? creado,
}) => Movimiento(
  id: 'm${monto.toInt()}',
  tipo: tipo,
  monto: monto,
  categoria: categoria,
  fecha: fecha ?? hoy,
  nota: nota,
  creadoEn: creado ?? hoy,
  actualizadoEn: hoy,
  categoriaId: categoriaId,
  cuentaId: cuenta,
);

void main() {
  group('monto', () {
    test('formatos comunes', () {
      expect(montoDeTexto('15'), 15);
      expect(montoDeTexto('15.50'), 15.5);
      expect(montoDeTexto('15,5'), 15.5);
      expect(montoDeTexto('1,200'), 1200);
      expect(montoDeTexto('1.200,50'), 1200.5);
      expect(montoDeTexto('20soles'), 20);
      expect(montoDeTexto('taxi'), isNull);
      expect(montoDeTexto('0'), isNull);
    });

    test('montoDeCampo: el lector de todos los formularios', () {
      expect(montoDeCampo('1,200'), 1200); // antes el editor lo hacía 1.20
      expect(montoDeCampo('12,50'), 12.5);
      expect(montoDeCampo(' S/ 30 '), 30);
      expect(montoDeCampo('S/.15.5'), 15.5);
      expect(montoDeCampo('1200.00'), 1200);
      expect(montoDeCampo('0'), isNull);
      expect(montoDeCampo(''), isNull);
      expect(montoDeCampo('abc'), isNull);
    });

    test('saldoDeCampo acepta cero, vacío y negativo', () {
      expect(saldoDeCampo(''), 0);
      expect(saldoDeCampo('0'), 0);
      expect(saldoDeCampo('0.00'), 0);
      expect(saldoDeCampo('-150,5'), -150.5);
      expect(saldoDeCampo('2,500'), 2500);
      expect(saldoDeCampo('-'), 0);
      expect(saldoDeCampo('x'), isNull);
    });
  });

  group('parsearMovimiento', () {
    test('gasté 15 en almuerzo con yape', () {
      final b = p('gasté 15 en almuerzo con yape')!;
      expect(b.tipo, _g);
      expect(b.monto, 15);
      expect(b.categoriaId, 'almuerzo');
      expect(b.cuentaId, 'yape');
      expect(b.fecha, hoy);
      expect(b.nota, '');
      expect(b.completo, isTrue);
    });

    test('sin verbo en la barra: «12.50 menú» es gasto', () {
      final b = p('12.50 menú')!;
      expect(b.tipo, _g);
      expect(b.monto, 12.5);
      expect(b.categoriaId, 'almuerzo');
    });

    test('el chat exige verbo', () {
      expect(p('12.50 menú', verbo: true), isNull);
      expect(p('crea tarea pagar la luz el 15', verbo: true), isNull);
      expect(p('almorcé lomo saltado', verbo: true), isNull);
    });

    test('ayer, con S/ pegado y en efectivo', () {
      final b = p('ayer S/20 taxi en efectivo')!;
      expect(b.monto, 20);
      expect(b.fecha, DateTime(2026, 12, 9));
      expect(b.categoriaId, 'taxi');
      expect(b.cuentaId, 'efe');
    });

    test('anteayer y el lunes', () {
      expect(p('anteayer 5 cafe')!.fecha, DateTime(2026, 12, 8));
      expect(p('el lunes 5 cafe')!.fecha, DateTime(2026, 12, 7));
      // Hoy es jueves: «el jueves» es el de la semana pasada.
      expect(p('el jueves 5 cafe')!.fecha, DateTime(2026, 12, 3));
    });

    test('«el 5» es fecha, no monto', () {
      final b = p('gasté 30 en luz el 5')!;
      expect(b.monto, 30);
      expect(b.fecha, DateTime(2026, 12, 5));
      expect(b.categoriaId, 'luz');
      // Un día que todavía no llega es del mes pasado.
      expect(p('gasté 30 en luz el 20')!.fecha, DateTime(2026, 11, 20));
    });

    test('«3 de noviembre»', () {
      final b = p('pagué 80 el 3 de noviembre')!;
      expect(b.fecha, DateTime(2026, 11, 3));
      expect(b.monto, 80);
    });

    test('dos montos sueltos: no adivina', () {
      final b = p('compré 2 panes 3')!;
      expect(b.monto, isNull);
      expect(b.completo, isFalse);
    });

    test('dos números pero uno con soles', () {
      expect(p('compré 2 panes a 3 soles')!.monto, 3);
    });

    test('me pagaron 500 de sueldo', () {
      final b = p('me pagaron 500 de sueldo', verbo: true)!;
      expect(b.tipo, _i);
      expect(b.monto, 500);
      expect(b.categoriaId, 'sueldo');
    });

    test('me yapearon 30: ingreso a Yape', () {
      final b = p('me yapearon 30', verbo: true)!;
      expect(b.tipo, _i);
      expect(b.cuentaId, 'yape');
      expect(b.categoriaId, isNull);
    });

    test('yapeé: gasto desde Yape', () {
      final b = p('yapeé 12 del almuerzo', verbo: true)!;
      expect(b.cuentaId, 'yape');
      expect(b.categoriaId, 'almuerzo');
    });

    test('transferencia entre cuentas', () {
      final b = p('pasé 100 del banco a yape', verbo: true)!;
      expect(b.tipo, TipoMovimiento.transferencia);
      expect(b.cuentaId, 'banco');
      expect(b.cuentaDestinoId, 'yape');
      expect(b.completo, isTrue);
    });

    test('«le pasé 20 a Juan» es un envío, no transferencia', () {
      final b = p('le pasé 20 a Juan', verbo: true)!;
      expect(b.tipo, _g);
      expect(b.categoriaId, 'envios');
      expect(b.nota, 'Juan');
    });

    test('la nota guarda lo que no es dato', () {
      final b = p('gasté 25 en almuerzo con Lucía #cumple')!;
      expect(b.categoriaId, 'almuerzo');
      expect(b.nota, 'Almuerzo con Lucía');
      expect(b.etiquetas, ['cumple']);
    });

    test('cuenta archivada no se usa', () {
      expect(p('gasté 5 con vieja')!.cuentaId, isNull);
    });

    test('recuerda la categoría de una nota repetida', () {
      final h = [_m(_g, 300, categoriaId: 'serv', nota: 'Pensión de Lucía')];
      final b = p('300 pensión de Lucía', h: h)!;
      expect(b.categoriaId, 'serv');
    });

    test('texto sin monto ni verbo: nada', () {
      expect(p('hola qué tal'), isNull);
    });
  });

  group('completarBorrador', () {
    test('rellena cuenta usada y Otros', () {
      final h = [_m(_g, 1, cuenta: 'banco')];
      final l = completarBorrador(
        BorradorMovimiento(tipo: _g, monto: 9, fecha: hoy),
        arbol: arbol,
        historial: h,
      )!;
      expect(l.cuentaId, 'banco');
      expect(l.categoriaId, 'otros');
      expect(l.categoriaTexto, 'Otros');
    });

    test('ingreso sin categoría → Otros ingresos; texto = principal', () {
      final l = completarBorrador(
        BorradorMovimiento(tipo: _i, monto: 9, fecha: hoy),
        arbol: arbol,
        historial: const [],
      )!;
      expect(l.categoriaId, 'otrosi');
      final l2 = completarBorrador(
        BorradorMovimiento(tipo: _g, monto: 9, fecha: hoy, categoriaId: 'taxi'),
        arbol: arbol,
        historial: const [],
      )!;
      expect(l2.categoriaTexto, 'Transporte');
    });

    test('sin monto no se guarda', () {
      expect(
        completarBorrador(
          BorradorMovimiento(tipo: _g, monto: null, fecha: hoy),
          arbol: arbol,
          historial: const [],
        ),
        isNull,
      );
    });

    test('describe lo guardado', () {
      final l = completarBorrador(
        p('ayer 15 almuerzo con yape')!,
        arbol: arbol,
        historial: const [],
      )!;
      expect(
        describirListo(l, arbol: arbol, cuentas: cuentas, hoy: hoy, soles: (v) => 'S/ $v'),
        'un gasto de S/ 15.0 en Comida · Almuerzo, con Yape, ayer',
      );
    });
  });

  group('frecuentes', () {
    test('lo repetido primero; lo único no', () {
      final movs = [
        _m(_g, 12, categoriaId: 'almuerzo', cuenta: 'yape'),
        _m(_g, 12, categoriaId: 'almuerzo', cuenta: 'yape'),
        _m(_g, 12, categoriaId: 'almuerzo', cuenta: 'yape'),
        _m(_g, 3, categoriaId: 'snacks', cuenta: 'efe'),
        _m(_g, 3, categoriaId: 'snacks', cuenta: 'efe'),
        _m(_g, 50, categoriaId: 'taxi'),
        _m(_g, 12, categoriaId: 'almuerzo', fecha: DateTime(2026, 1, 1)),
      ];
      final f = frecuentes(movs, hoy: hoy);
      expect(f.map((x) => (x.categoriaId, x.veces)), [('almuerzo', 3), ('snacks', 2)]);
      expect(f.first.borrador(hoy).completo, isTrue);
    });
  });

  group('consultas', () {
    test('detecta tipo, periodo y filtro', () {
      var c = detectarConsultaFinanzas('¿Cuánto gasté en comida este mes?')!;
      expect((c.tipo, c.periodo, c.filtro), (TipoConsulta.gasto, PeriodoConsulta.mes, 'comida'));
      c = detectarConsultaFinanzas('cuanto he gastado hoy')!;
      expect((c.tipo, c.periodo, c.filtro), (TipoConsulta.gasto, PeriodoConsulta.hoy, ''));
      c = detectarConsultaFinanzas('cuánto gasté el mes pasado en taxi')!;
      expect((c.periodo, c.filtro), (PeriodoConsulta.mesPasado, 'taxi'));
      c = detectarConsultaFinanzas('en qué gasté más esta semana')!;
      expect((c.tipo, c.periodo), (TipoConsulta.mayoresGastos, PeriodoConsulta.semana));
      c = detectarConsultaFinanzas('cuánto tengo en yape')!;
      expect((c.tipo, c.filtro), (TipoConsulta.saldo, 'yape'));
      c = detectarConsultaFinanzas('mi balance')!;
      expect(c.tipo, TipoConsulta.balance);
      expect(detectarConsultaFinanzas('qué tareas tengo hoy'), isNull);
      expect(detectarConsultaFinanzas('que tengo que hacer'), isNull);
    });

    final movs = [
      _m(_g, 12, categoriaId: 'almuerzo', cuenta: 'yape'),
      _m(_g, 8, categoriaId: 'super', cuenta: 'yape', fecha: DateTime(2026, 12, 2)),
      _m(_g, 25, categoriaId: 'taxi', cuenta: 'efe'),
      _m(_g, 5, categoria: 'Comida', fecha: DateTime(2026, 11, 30)),
      _m(_i, 100, categoriaId: 'sueldo', cuenta: 'banco'),
    ];
    String r(String t) => responderConsulta(
      detectarConsultaFinanzas(t)!,
      movimientos: movs,
      arbol: arbol,
      cuentas: cuentas,
      hoy: hoy,
    );

    test('gasto por categoría principal incluye subcategorías', () {
      expect(r('cuánto gasté en comida este mes'),
          'Este mes gastaste S/ 20.00 en Comida (2 movimientos).');
      expect(r('cuánto gasté en comida el mes pasado'),
          'El mes pasado gastaste S/ 5.00 en Comida (1 movimiento).');
      expect(r('cuánto gasté hoy'), 'Hoy gastaste S/ 37.00 (2 movimientos).');
      expect(r('cuánto gasté con yape'), 'Este mes gastaste S/ 20.00 con Yape (2 movimientos).');
    });

    test('mayores gastos, saldo y balance', () {
      expect(r('en qué gasté más'),
          'Este mes gastaste S/ 45.00. Lo que más: Transporte S/ 25.00, Comida S/ 20.00.');
      expect(r('cuánto tengo en yape'), 'En Yape tienes - S/ 20.00.');
      expect(r('mi balance'),
          'Este mes entraron S/ 100.00 y salieron S/ 45.00. Balance: S/ 55.00.');
    });
  });

  group('categoriasSugeridas (gasto en dos toques)', () {
    final hist = [
      _m(_g, 12, categoriaId: 'almuerzo', nota: 'Menú del día', fecha: DateTime(2026, 12, 9)),
      _m(_g, 85, categoriaId: 'super', nota: 'Plaza Vea', fecha: DateTime(2026, 12, 8)),
      _m(_g, 15, categoriaId: 'taxi', fecha: DateTime(2026, 12, 7)),
      _m(_i, 500, categoriaId: 'sueldo', fecha: DateTime(2026, 12, 10)),
    ];

    test('sin pistas: la última vez primero, luego el catálogo', () {
      final l = categoriasSugeridas(hist, arbol);
      expect(l.take(3), ['almuerzo', 'super', 'taxi']);
      expect(l, isNot(contains('sueldo'))); // solo gastos
      expect(l.length, 6);
    });

    test('el comercio manda', () {
      expect(categoriasSugeridas(hist, arbol, comercio: 'plaza vea').first, 'super');
    });

    test('un monto parecido sube su categoría', () {
      expect(categoriasSugeridas(hist, arbol, monto: 14).first, 'almuerzo');
      expect(categoriasSugeridas(hist, arbol, monto: 80).first, 'super');
    });

    test('sin historial, las principales del catálogo', () {
      expect(categoriasSugeridas(const [], arbol, limite: 3),
          arbol.principales(_g).take(3).map((c) => c.id));
    });
  });
}
