import 'package:flutter_test/flutter_test.dart';
import 'package:matix/features/finanzas/data/catalogo_finanzas_repository.dart';
import 'package:matix/features/finanzas/data/movimientos_repository.dart';
import 'package:matix/features/finanzas/domain/catalogo_finanzas.dart';
import 'package:matix/features/finanzas/domain/movimiento.dart';
import 'package:matix/features/finanzas/presentation/cuentas_screen.dart';

/// Bloque A de Finanzas (0062): cuentas con saldo, categorías de dos
/// niveles, etiquetas y transferencias. Todo puro.

Movimiento _m(
  TipoMovimiento tipo,
  double monto, {
  String categoria = 'Otros',
  String? categoriaId,
  String? cuenta,
  String? destino,
  List<String> etiquetas = const [],
}) =>
    Movimiento(
      id: 'x',
      tipo: tipo,
      monto: monto,
      categoria: categoria,
      fecha: DateTime(2026, 12, 10),
      creadoEn: DateTime(2026, 12, 10),
      actualizadoEn: DateTime(2026, 12, 10),
      categoriaId: categoriaId,
      cuentaId: cuenta,
      cuentaDestinoId: destino,
      etiquetas: etiquetas,
    );

const _cats = [
  CategoriaFin(id: 'comida', nombre: 'Comida', tipo: TipoMovimiento.gasto, icono: 'comida'),
  CategoriaFin(id: 'almuerzo', nombre: 'Almuerzo', tipo: TipoMovimiento.gasto, padreId: 'comida', orden: 0),
  CategoriaFin(id: 'super', nombre: 'Supermercado', tipo: TipoMovimiento.gasto, padreId: 'comida', orden: 1),
  CategoriaFin(id: 'viejo', nombre: 'Viejo', tipo: TipoMovimiento.gasto, padreId: 'comida', archivada: true),
  CategoriaFin(id: 'transp', nombre: 'Transporte', tipo: TipoMovimiento.gasto, orden: 1),
  CategoriaFin(id: 'sueldo', nombre: 'Sueldo', tipo: TipoMovimiento.ingreso),
  CategoriaFin(id: 'pension', nombre: 'Pensión', tipo: TipoMovimiento.gasto, orden: 5),
];

void main() {
  group('tipo de movimiento', () {
    test('lee y escribe transferencia', () {
      expect(tipoMovimientoDe('transferencia'), TipoMovimiento.transferencia);
      expect(TipoMovimiento.transferencia.apiValue, 'transferencia');
      expect(tipoMovimientoDe(null), TipoMovimiento.gasto);
    });

    test('el resumen ignora las transferencias', () {
      final r = resumenDe([
        _m(TipoMovimiento.ingreso, 100),
        _m(TipoMovimiento.gasto, 30),
        _m(TipoMovimiento.transferencia, 50, cuenta: 'a', destino: 'b'),
      ]);
      expect(r.ingresos, 100);
      expect(r.gastos, 30);
    });

    test('fromJson lee cuenta, categoría y etiquetas (y tolera filas viejas)', () {
      final base = {
        'id': '1',
        'tipo': 'gasto',
        'monto': 15,
        'categoria': 'Comida',
        'fecha': '2026-12-10',
        'nota': '',
        'creado_en': '2026-12-10T12:00:00Z',
        'actualizado_en': '2026-12-10T12:00:00Z',
      };
      final viejo = Movimiento.fromJson(base);
      expect(viejo.cuentaId, isNull);
      expect(viejo.etiquetas, isEmpty);
      final nuevo = Movimiento.fromJson({
        ...base,
        'categoria_id': 'almuerzo',
        'cuenta_id': 'yape',
        'etiquetas': ['uni'],
      });
      expect(nuevo.categoriaId, 'almuerzo');
      expect(nuevo.cuentaId, 'yape');
      expect(nuevo.etiquetas, ['uni']);
    });
  });

  group('saldos por cuenta', () {
    const cuentas = [
      Cuenta(id: 'efe', nombre: 'Efectivo', saldoInicial: 50),
      Cuenta(id: 'yape', nombre: 'Yape', tipo: TipoCuenta.billetera),
    ];

    test('ingresos suman, gastos restan, transferencias mueven', () {
      final s = saldosPorCuenta(cuentas, [
        _m(TipoMovimiento.ingreso, 200, cuenta: 'yape'),
        _m(TipoMovimiento.gasto, 15, cuenta: 'yape'),
        _m(TipoMovimiento.transferencia, 40, cuenta: 'yape', destino: 'efe'),
        _m(TipoMovimiento.gasto, 10, cuenta: 'efe'),
        _m(TipoMovimiento.gasto, 999), // sin cuenta: no afecta
        _m(TipoMovimiento.gasto, 5, cuenta: 'otra'), // cuenta desconocida
      ]);
      expect(s['yape'], 145);
      expect(s['efe'], 80);
    });

    test('saldo inicial para que hoy cuadre con lo que dices', () {
      expect(saldoInicialPara(100, 145), -45);
      expect(saldoInicialPara(80.1, 0.05), 80.05);
    });
  });

  group('árbol de categorías', () {
    final arbol = ArbolCategorias(_cats);

    test('principales por tipo y en orden, sin archivadas', () {
      expect(arbol.principales(TipoMovimiento.gasto).map((c) => c.id),
          ['comida', 'transp', 'pension']);
      expect(arbol.hijas('comida').map((c) => c.id), ['almuerzo', 'super']);
      expect(arbol.hijas('comida', incluirArchivadas: true).length, 3);
    });

    test('nombre completo y principal', () {
      expect(arbol.nombreCompleto('almuerzo'), 'Comida · Almuerzo');
      expect(arbol.nombreCompleto('comida'), 'Comida');
      expect(arbol.nombreCompleto(null), '');
      expect(arbol.principalDe('super')!.id, 'comida');
      expect(textoCategoriaPrincipal('super', arbol), 'Comida');
      expect(textoCategoriaPrincipal(null, arbol), 'Otros');
    });

    test('buscar ignora tildes y mayúsculas y respeta el tipo', () {
      expect(arbol.buscar('pension', TipoMovimiento.gasto)!.id, 'pension');
      expect(arbol.buscar('ALMUERZO', TipoMovimiento.gasto)!.id, 'almuerzo');
      expect(arbol.buscar('Sueldo', TipoMovimiento.gasto), isNull);
      expect(arbol.buscar('Viejo', TipoMovimiento.gasto), isNull);
    });

    test('etiqueta a mostrar: catálogo, texto viejo o transferencia', () {
      expect(etiquetaCategoria(
              _m(TipoMovimiento.gasto, 1, categoriaId: 'almuerzo'), arbol),
          'Comida · Almuerzo');
      expect(etiquetaCategoria(
              _m(TipoMovimiento.gasto, 1, categoria: 'Yape'), arbol),
          'Yape');
      expect(
          etiquetaCategoria(
              _m(TipoMovimiento.transferencia, 1, cuenta: 'a', destino: 'b'),
              arbol),
          'Transferencia');
    });
  });

  group('etiquetas', () {
    test('normaliza y quita repetidos', () {
      expect(normalizarEtiquetas('#Viaje, uni  viaje,,'), ['viaje', 'uni']);
      expect(normalizarEtiquetas('  '), isEmpty);
    });

    test('las más usadas primero', () {
      expect(
          etiquetasUsadas([
            _m(TipoMovimiento.gasto, 1, etiquetas: ['uni']),
            _m(TipoMovimiento.gasto, 1, etiquetas: ['viaje', 'uni']),
          ]),
          ['uni', 'viaje']);
    });
  });

  group('filas para Supabase', () {
    test('movimiento completo con cuenta, categoría y etiquetas', () {
      final f = filaMovimientoCompleta(
        tipo: TipoMovimiento.gasto,
        monto: 15,
        categoria: 'Comida',
        fecha: DateTime(2026, 12, 10),
        categoriaId: 'almuerzo',
        cuentaId: 'yape',
        cuentaDestinoId: 'efe', // un gasto no lleva destino
        etiquetas: ['uni'],
      );
      expect(f['categoria_id'], 'almuerzo');
      expect(f['cuenta_id'], 'yape');
      expect(f['cuenta_destino_id'], isNull);
      expect(f['etiquetas'], ['uni']);
    });

    test('transferencia: sin categoría y con destino', () {
      final f = filaMovimientoCompleta(
        tipo: TipoMovimiento.transferencia,
        monto: 40,
        categoria: 'Comida',
        fecha: DateTime(2026, 12, 10),
        categoriaId: 'almuerzo',
        cuentaId: 'banco',
        cuentaDestinoId: 'yape',
      );
      expect(f['tipo'], 'transferencia');
      expect(f['categoria'], 'Transferencia');
      expect(f['categoria_id'], isNull);
      expect(f['cuenta_destino_id'], 'yape');
    });

    test('cuenta y categoría', () {
      expect(
          filaCuenta(
              nombre: ' Yape ', tipo: TipoCuenta.billetera, saldoInicial: 20),
          {
            'nombre': 'Yape',
            'tipo': 'billetera',
            'saldo_inicial': 20.0,
            // Lo de tarjeta se limpia en una cuenta que no es tarjeta.
            'dia_cierre': null,
            'dia_pago': null,
            'linea_credito': null,
          });
      // Tarjeta: se escribe solo si se pasan los datos.
      expect(
          filaCuenta(
              nombre: 'Visa',
              tipo: TipoCuenta.tarjeta,
              saldoInicial: -10,
              tarjeta: (diaCierre: 20, diaPago: 5, linea: 3000)),
          {
            'nombre': 'Visa',
            'tipo': 'tarjeta',
            'saldo_inicial': -10.0,
            'dia_cierre': 20,
            'dia_pago': 5,
            'linea_credito': 3000.0,
          });
      expect(
          filaCuenta(
                  nombre: 'Visa', tipo: TipoCuenta.tarjeta, saldoInicial: 0)
              .containsKey('dia_cierre'),
          isFalse);
      expect(
          filaCategoria(
              nombre: 'Menú', tipo: TipoMovimiento.gasto, padreId: 'comida'),
          {
            'nombre': 'Menú',
            'tipo': 'gasto',
            'padre_id': 'comida',
            'icono': 'otros',
          });
    });
  });
}
