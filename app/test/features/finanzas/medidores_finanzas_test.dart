import 'package:flutter_test/flutter_test.dart';
import 'package:matix/features/finanzas/domain/catalogo_finanzas.dart';
import 'package:matix/features/finanzas/domain/medidores_finanzas.dart';
import 'package:matix/features/finanzas/domain/movimiento.dart';
import 'package:matix/features/finanzas/domain/planificacion.dart';

/// Bloque D de Finanzas: proyección del mes, comparación y filtros. Puro.

const _g = TipoMovimiento.gasto;
const _i = TipoMovimiento.ingreso;
final hoy = DateTime(2026, 12, 10);

final arbol = ArbolCategorias(const [
  CategoriaFin(id: 'comida', nombre: 'Comida', tipo: _g),
  CategoriaFin(id: 'almuerzo', nombre: 'Almuerzo', tipo: _g, padreId: 'comida'),
  CategoriaFin(id: 'taxi', nombre: 'Taxi', tipo: _g),
]);

Movimiento _m(
  TipoMovimiento t,
  double monto, {
  DateTime? fecha,
  String? cat,
  String texto = 'Otros',
  String? cuenta,
  String nota = '',
  List<String> etiquetas = const [],
  String? programado,
}) => Movimiento(
  id: '$monto',
  tipo: t,
  monto: monto,
  categoria: texto,
  fecha: fecha ?? hoy,
  nota: nota,
  creadoEn: hoy,
  actualizadoEn: hoy,
  categoriaId: cat,
  cuentaId: cuenta,
  etiquetas: etiquetas,
  programadoId: programado,
);

void main() {
  test('proyección: variable al ritmo + programados que faltan', () {
    final movs = [
      _m(_i, 3000, fecha: DateTime(2026, 12, 1)),
      _m(_g, 100, fecha: DateTime(2026, 12, 2)),
      _m(_g, 200, fecha: DateTime(2026, 12, 9)),
      _m(_g, 800, fecha: DateTime(2026, 12, 1), programado: 'alq'),
      _m(_g, 999, fecha: DateTime(2026, 11, 30)),
    ];
    final prog = [
      Programado(id: 'n', nombre: 'Netflix', tipo: _g, monto: 45,
          proximaFecha: DateTime(2026, 12, 20), diaAncla: 20),
      Programado(id: 's', nombre: 'Semanal', tipo: _g, monto: 10,
          proximaFecha: DateTime(2026, 12, 14), diaAncla: 14,
          frecuencia: Frecuencia.semanal),
      Programado(id: 'x', nombre: 'Extra', tipo: _i, monto: 500,
          proximaFecha: DateTime(2026, 12, 28), diaAncla: 28),
      Programado(id: 'f', nombre: 'Enero', tipo: _g, monto: 70,
          proximaFecha: DateTime(2027, 1, 5), diaAncla: 5),
    ];
    final p = proyeccionMes(movs, prog, hoy);
    expect(p.ingresos, 3000);
    expect(p.gastos, 1100);
    expect(p.gastoVariable, 300);
    expect(p.programadosGasto, 45 + 10 * 3); // 14, 21 y 28 de diciembre
    expect(p.programadosIngreso, 500);
    expect(p.variablePorDia, 30);
    expect(p.variableRestante, 30 * 21);
    expect(p.gastoFinal, 1100 + 75 + 630);
    expect(p.balanceFinal, 3500 - 1805);
  });

  test('vs mes pasado a la misma altura', () {
    final movs = [
      _m(_g, 100, fecha: DateTime(2026, 12, 3)),
      _m(_g, 40, fecha: DateTime(2026, 11, 5)),
      _m(_g, 500, fecha: DateTime(2026, 11, 25)), // después del día 10
    ];
    expect(diferenciaVsMesPasado(movs, hoy), 60);
    expect(diferenciaVsMesPasado([_m(_g, 5)], hoy), isNull);
  });

  group('filtros', () {
    final movs = [
      _m(_g, 12, cat: 'almuerzo', cuenta: 'yape', nota: 'Menú con Lucía', etiquetas: ['uni']),
      _m(_g, 8, texto: 'Comida', fecha: DateTime(2026, 11, 2)),
      _m(_g, 20, cat: 'taxi', cuenta: 'efe'),
      _m(_i, 100, cuenta: 'yape'),
    ];

    test('por categoría principal (incluye subs y viejos por texto)', () {
      final r = filtrarMovimientos(movs, const FiltroMovimientos(categoriaId: 'comida'), arbol);
      expect(r.map((m) => m.monto), [12, 8]);
      final porNombre = filtrarMovimientos(
          movs, const FiltroMovimientos(categoriaTexto: 'Comida'), arbol);
      expect(porNombre.map((m) => m.monto), [12, 8]);
    });

    test('texto, cuenta, tipo, etiqueta y rango', () {
      expect(filtrarMovimientos(movs, const FiltroMovimientos(texto: 'lucia'), arbol).single.monto, 12);
      expect(filtrarMovimientos(movs, const FiltroMovimientos(texto: 'almuerzo'), arbol).single.monto, 12);
      expect(filtrarMovimientos(movs, const FiltroMovimientos(cuentaId: 'yape'), arbol).length, 2);
      expect(filtrarMovimientos(movs, const FiltroMovimientos(tipo: _i), arbol).single.monto, 100);
      expect(filtrarMovimientos(movs, const FiltroMovimientos(etiqueta: 'uni'), arbol).single.monto, 12);
      final dic = filtrarMovimientos(
          movs, FiltroMovimientos(desde: DateTime(2026, 12, 1), hasta: DateTime(2026, 12, 31)), arbol);
      expect(dic.length, 3);
      expect(totalesDe(dic).gastos, 32);
    });

    test('copyWith quita con () => null', () {
      const f = FiltroMovimientos(tipo: _g, cuentaId: 'a');
      final g = f.copyWith(tipo: () => null);
      expect(g.tipo, isNull);
      expect(g.cuentaId, 'a');
      expect(const FiltroMovimientos().vacio, isTrue);
    });
  });
}
