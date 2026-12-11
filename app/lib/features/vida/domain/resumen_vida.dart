import '../../apuntes/domain/apunte.dart';
import '../../finanzas/domain/catalogo_finanzas.dart';
import '../../finanzas/domain/medidores_finanzas.dart';
import '../../proyectos/domain/proyecto.dart';

/// Los números clave de cada tarjeta de Vida, calculados sin UI para
/// poder probarlos.

class ResumenFinanzasVida {
  const ResumenFinanzasVida({
    required this.tienes,
    required this.cierras,
    required this.hayCuentas,
    required this.sinSaldo,
  });

  /// Suma de los saldos de las cuentas activas.
  final double tienes;

  /// Con cuánto cierras el mes: lo que tienes + lo que falta entrar
  /// (programados) - lo que falta salir (programados + gasto variable al
  /// ritmo de este mes).
  final double cierras;
  final bool hayCuentas;

  /// Ninguna cuenta tiene saldo inicial: los números salen de los
  /// movimientos y no reflejan la plata real ("Poner saldo").
  final bool sinSaldo;
}

ResumenFinanzasVida resumenFinanzasVida(
  List<Cuenta> cuentas,
  Map<String, double> saldos,
  ProyeccionMes? p,
) {
  final activas = cuentas.where((c) => !c.archivada).toList();
  final tienes = activas.fold<double>(0, (a, c) => a + (saldos[c.id] ?? 0));
  final falta = p == null
      ? 0.0
      : p.programadosIngreso - p.programadosGasto - p.variableRestante;
  return ResumenFinanzasVida(
    tienes: tienes,
    cierras: tienes + falta,
    hayCuentas: activas.isNotEmpty,
    sinSaldo: activas.isNotEmpty && activas.every((c) => c.saldoInicial == 0),
  );
}

class ResumenProyectosVida {
  const ResumenProyectosVida({
    required this.activos,
    required this.masAtrasado,
    required this.skills,
  });

  /// Proyectos de trabajo activos (sin skills).
  final List<Proyecto> activos;

  /// El activo con menor avance (entre los que tienen plan), o null.
  final Proyecto? masAtrasado;

  /// Nombres de las skills activas.
  final List<String> skills;

  String get linea {
    if (activos.isEmpty) return 'Sin proyectos activos';
    final n = activos.length == 1 ? '1 activo' : '${activos.length} activos';
    final p = masAtrasado;
    if (p == null) return n;
    return '$n · ${p.nombre} al ${p.avance} %';
  }
}

ResumenProyectosVida resumenProyectosVida(List<Proyecto> todos) {
  final activos = todos.where((p) => p.esActivo && !p.esSkill).toList()
    ..sort((a, b) => (a.prioridad ?? 99).compareTo(b.prioridad ?? 99));
  Proyecto? atrasado;
  for (final p in activos) {
    if (p.avance == null) continue;
    if (atrasado == null || p.avance! < atrasado.avance!) atrasado = p;
  }
  final skills = todos
      .where((p) => p.esSkill && p.estado != EstadoProyecto.terminado)
      .map((p) => p.nombre)
      .toList();
  return ResumenProyectosVida(
    activos: activos,
    masAtrasado: atrasado,
    skills: skills,
  );
}

class ResumenApuntesVida {
  const ResumenApuntesVida({required this.cantidad, this.ultimo});
  final int cantidad;
  final Apunte? ultimo;

  String get linea {
    if (cantidad == 0) return 'Aún no hay apuntes · Crear uno';
    final u = ultimo!;
    final t = u.titulo.trim().isEmpty ? 'Sin título' : u.titulo.trim();
    return '$cantidad · último: $t';
  }
}

ResumenApuntesVida resumenApuntesVida(List<Apunte> todos) {
  final vivos = todos.where((a) => a.archivadoEn == null).toList()
    ..sort((a, b) => b.actualizadoEn.compareTo(a.actualizadoEn));
  return ResumenApuntesVida(
    cantidad: vivos.length,
    ultimo: vivos.isEmpty ? null : vivos.first,
  );
}
