// Sesenta días de una persona inventada, repetidos con 20 azares distintos:
// cuántas veces acierta Matix, cuántas falla y cuántas molesta, al lado de lo
// que hacía antes (la última cuenta usada; las 9 de fábrica). Las personas,
// comercios y cifras son inventados.
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:matix/core/aprender/memoria.dart';
import 'package:matix/core/aprender/motor.dart';
import 'package:matix/core/aprender/sabido.dart';
import 'package:matix/features/finanzas/application/registro_rapido.dart';
import 'package:matix/features/finanzas/domain/aprendido_plata.dart';
import 'package:matix/features/finanzas/domain/captura_rapida.dart';
import 'package:matix/features/finanzas/domain/catalogo_finanzas.dart';
import 'package:matix/features/finanzas/domain/movimiento.dart';
import 'package:matix/features/tareas/domain/aprendido_tareas.dart';
import 'package:matix/features/tareas/domain/tarea.dart';

const _g = TipoMovimiento.gasto;
final _arbol = ArbolCategorias(const [
  CategoriaFin(id: 'super', nombre: 'Mercado', tipo: _g),
  CategoriaFin(id: 'comida', nombre: 'Comida', tipo: _g),
  CategoriaFin(id: 'transporte', nombre: 'Transporte', tipo: _g),
  CategoriaFin(id: 'salud', nombre: 'Salud', tipo: _g),
]);
const _cuentas = [
  Cuenta(id: 'billetera', nombre: 'Billetera'),
  Cuenta(id: 'banco', nombre: 'Banco'),
  Cuenta(id: 'efectivo', nombre: 'Efectivo'),
];

class _Cuenta {
  int aciertos = 0, errores = 0, calla = 0;
  int get dichas => aciertos + errores;
  double get precision => dichas == 0 ? 0 : aciertos / dichas;
  void sumar(String? dijo, bool bien) {
    if (dijo == null) {
      calla++;
    } else if (bien) {
      aciertos++;
    } else {
      errores++;
    }
  }

  @override
  String toString() =>
      '$aciertos aciertos, $errores errores, $calla sin decir nada '
      '(${(precision * 100).toStringAsFixed(0)} % de lo que dijo)';
}

class _Medida {
  final categoria = _Cuenta(), cuenta = _Cuenta(), hora = _Cuenta();
  final categoriaAntes = _Cuenta(), cuentaAntes = _Cuenta();
  final horaAntes = _Cuenta();
  final horaPuesta = _Cuenta();
  int frases = 0;
  var maxFrasesPorSemana = 0;
}

void _simular(int azar, _Medida m) {
  final r = Random(azar);
  final inicio = DateTime.utc(2026, 9, 1);
  var memoria = const Memoria();
  final movs = <Movimiento>[];
  final tareas = <Tarea>[];
  final frases = <DateTime>[];

  // (nombre, categoría, cuenta) según el día. "Botica" cambia de cuenta a
  // mitad de camino y "Quiosco" no tiene costumbre.
  (String, String) comercio(String n, int dia) => switch (n) {
    'Super Norte' => ('super', 'banco'),
    'Menu Rosa' => ('comida', 'efectivo'),
    'Taxi App' => ('transporte', 'billetera'),
    'Botica Sol' => ('salud', dia < 30 ? 'efectivo' : 'banco'),
    _ => (
      const ['comida', 'salud', 'super'][r.nextInt(3)],
      const ['billetera', 'efectivo', 'banco'][r.nextInt(3)],
    ),
  };
  const nombres = [
    'Super Norte', 'Menu Rosa', 'Menu Rosa', //
    'Taxi App', 'Taxi App', 'Botica Sol', 'Quiosco',
  ];

  for (var dia = 0; dia < 60; dia++) {
    DateTime a(int min) => inicio.add(Duration(days: dia, minutes: min));

    for (var k = 0; k < 2 + r.nextInt(2); k++) {
      final ahora = a(12 * 60 + k * 120);
      final n = nombres[r.nextInt(nombres.length)];
      var (cat, cta) = comercio(n, dia);
      // Una de cada diez veces hace algo distinto.
      if (r.nextInt(10) == 0) cta = _cuentas[r.nextInt(3)].id;
      if (r.nextInt(20) == 0) cat = 'comida';

      final recientes = movs.reversed.toList();
      final sabe = aprendidoDe(
        n,
        senalesPlata(movs),
        memoria: memoria,
        ahora: ahora,
        arbol: _arbol,
        cuentas: _cuentas,
      );
      expect(sabe.categoria?.puesto ?? false, isFalse, reason: 'es Plata');
      expect(sabe.cuenta?.puesto ?? false, isFalse, reason: 'es Plata');
      m.categoria.sumar(sabe.categoria?.valor, sabe.categoria?.valor == cat);
      m.cuenta.sumar(sabe.cuenta?.valor, sabe.cuenta?.valor == cta);
      if (movs.isNotEmpty) {
        final antes = categoriasSugeridas(recientes, _arbol, comercio: n).first;
        m.categoriaAntes.sumar(antes, antes == cat);
        final ultima = ultimaCuentaUsada(recientes);
        m.cuentaAntes.sumar(ultima, ultima == cta);
      }
      for (final (c, real) in [(sabe.categoria, cat), (sabe.cuenta, cta)]) {
        if (c != null && c.valor != real) {
          memoria = memoria.anotar(c.tema, c.valor, Gesto.deshecho, ahora);
        }
      }
      final t = ahora.add(const Duration(minutes: 1));
      movs.add(
        Movimiento(
          id: '$dia-$k',
          tipo: _g,
          monto: 10.0 + r.nextInt(40),
          categoria: '',
          fecha: DateTime(t.year, t.month, t.day),
          nota: n,
          creadoEn: t,
          actualizadoEn: t,
          categoriaId: cat,
          cuentaId: cta,
        ),
      );
    }

    // Una tarea al día. Las compras pasan de las 6 pm a la 1 pm el día 35;
    // las llamadas no tienen hora.
    final (titulo, base, ancho) = switch (r.nextInt(3)) {
      0 => ('Comprar pan', dia < 35 ? 18 * 60 : 13 * 60, 40),
      1 => ('Renovar el DNI', 10 * 60 + 30, 30),
      _ => ('Llamar al gasfitero', 14 * 60, 420),
    };
    final real = base + r.nextInt(2 * ancho + 1) - ancho;
    final ahora = a(7 * 60);
    final c = horaAprendida(
      titulo,
      senalesTareas(tareas),
      memoria: memoria,
      ahora: ahora,
      dia: a(0),
    );
    bool cerca(int h) => (h - real).abs() <= 60;
    final bien = c != null && cerca(int.parse(c.valor));
    m.hora.sumar(c?.valor, bien);
    if (c?.puesto ?? false) m.horaPuesta.sumar(c!.valor, bien);
    m.horaAntes.sumar('540', cerca(540));
    // Solo corrige lo que Matix dejó puesto; lo ofrecido, si no va, lo ignora.
    if (c != null && c.puesto && !bien) {
      memoria = memoria.anotar(c.tema, c.valor, Gesto.deshecho, ahora);
    }
    // a() es hora de pared; el instante real va cinco horas después.
    final fin = a(real).add(const Duration(hours: 5));
    tareas.add(
      Tarea(
        id: 't$dia',
        titulo: titulo,
        completada: true,
        completadaEn: fin,
        creadaEn: ahora,
        actualizadaEn: fin,
      ),
    );

    // De noche abre la app.
    final noche = a(22 * 60);
    final f = fraseDeLaSemana(
      [
        ...sabidoPlata(
          senalesPlata(movs),
          memoria: memoria,
          ahora: noche,
          arbol: _arbol,
          cuentas: _cuentas,
        ),
        ...sabidoTareas(
          senalesTareas(tareas),
          tareas,
          memoria: memoria,
          ahora: noche,
        ),
      ],
      memoria,
      noche,
    );
    if (f != null && memoria.frase?.clave != f.id) {
      frases.add(noche);
      memoria = memoria
          .verFrase(f.id, noche)
          .anotar(f.tema!, f.valor!, Gesto.confirmado, noche)
          .responderFrase();
    }
  }
  m.frases += frases.length;
  for (final x in frases) {
    final n = frases
        .where((y) => !y.isBefore(x) && y.difference(x).inDays < 7)
        .length;
    m.maxFrasesPorSemana = max(m.maxFrasesPorSemana, n);
  }
}

void main() {
  test('60 días: acierta más que antes y molesta poco', () {
    const vidas = 20;
    final m = _Medida();
    for (var i = 1; i <= vidas; i++) {
      _simular(i, m);
    }
    String porVida(int n) => (n / vidas).toStringAsFixed(1);
    final corregidas =
        m.categoria.errores + m.cuenta.errores + m.horaPuesta.errores;
    // ignore: avoid_print
    print('''
60 días x $vidas azares
Categoría  ahora: ${m.categoria}
           antes: ${m.categoriaAntes}
Cuenta     ahora: ${m.cuenta}
           antes: ${m.cuentaAntes}
Hora       ahora: ${m.hora}
           puesta sola: ${m.horaPuesta}
           antes (9 am): ${m.horaAntes}
Por persona en 60 días: ${porVida(corregidas)} propuestas corregidas, ${porVida(m.frases)} frases (máximo ${m.maxFrasesPorSemana} por semana)''');

    expect(m.categoria.precision, greaterThan(0.85));
    expect(m.cuenta.precision, greaterThan(0.8));
    expect(m.cuenta.precision, greaterThan(m.cuentaAntes.precision + 0.2));
    expect(m.horaPuesta.precision, greaterThan(0.8));
    expect(m.hora.precision, greaterThan(m.horaAntes.precision + 0.3));
    expect(m.maxFrasesPorSemana, 1);
  });
}
