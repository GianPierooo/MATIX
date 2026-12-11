import 'package:flutter_test/flutter_test.dart';
import 'package:matix/features/apuntes/domain/apunte.dart';
import 'package:matix/features/finanzas/domain/catalogo_finanzas.dart';
import 'package:matix/features/finanzas/domain/medidores_finanzas.dart';
import 'package:matix/features/proyectos/domain/proyecto.dart';
import 'package:matix/features/vida/domain/resumen_vida.dart';

final _f = DateTime(2026, 12, 1);

Proyecto _p(String n, {int? avance, bool skill = false, int? prio}) => Proyecto(
  id: n,
  nombre: n,
  estado: EstadoProyecto.activo,
  ultimaActividadEn: _f,
  creadoEn: _f,
  actualizadoEn: _f,
  avance: avance,
  esSkill: skill,
  prioridad: prio,
);

void main() {
  test('finanzas: tienes suma cuentas activas y cierras descuenta lo que falta', () {
    const cuentas = [
      Cuenta(id: 'a', nombre: 'BCP', saldoInicial: 100),
      Cuenta(id: 'b', nombre: 'Yape'),
      Cuenta(id: 'c', nombre: 'Vieja', archivada: true),
    ];
    const p = ProyeccionMes(
      ingresos: 0,
      gastos: 0,
      gastoVariable: 0,
      programadosGasto: 80,
      programadosIngreso: 50,
      variableRestante: 20,
      diaActual: 11,
      diasMes: 31,
    );
    final r = resumenFinanzasVida(cuentas, {'a': 1000, 'b': 240, 'c': 9}, p);
    expect(r.tienes, 1240);
    expect(r.cierras, 1190);
    expect(r.sinSaldo, isFalse);
  });

  test('finanzas: sin saldo inicial en ninguna cuenta pide poner saldo', () {
    final r = resumenFinanzasVida(
      const [Cuenta(id: 'a', nombre: 'BCP')],
      {'a': -300},
      null,
    );
    expect(r.sinSaldo, isTrue);
    expect(resumenFinanzasVida(const [], {}, null).hayCuentas, isFalse);
  });

  test('proyectos: cuenta activos sin skills y nombra el más atrasado', () {
    final r = resumenProyectosVida([
      _p('Matix', avance: 15, prio: 1),
      _p('Tienda', avance: 60, prio: 2),
      _p('Libro'),
      _p('Guitarra', skill: true),
    ]);
    expect(r.activos.length, 3);
    expect(r.linea, '3 activos · Matix al 15 %');
    expect(r.skills, ['Guitarra']);
    expect(resumenProyectosVida(const []).linea, 'Sin proyectos activos');
  });

  test('apuntes: ignora archivados y muestra el último', () {
    final r = resumenApuntesVida([
      Apunte(id: '1', titulo: 'Viejo', creadoEn: _f, actualizadoEn: _f),
      Apunte(
        id: '2',
        titulo: 'Nuevo',
        creadoEn: _f,
        actualizadoEn: _f.add(const Duration(days: 1)),
      ),
      Apunte(
        id: '3',
        titulo: 'Archivado',
        creadoEn: _f,
        actualizadoEn: _f.add(const Duration(days: 3)),
        archivadoEn: _f,
      ),
    ]);
    expect(r.cantidad, 2);
    expect(r.linea, '2 · último: Nuevo');
    expect(resumenApuntesVida(const []).linea, 'Aún no hay apuntes · Crear uno');
  });
}
