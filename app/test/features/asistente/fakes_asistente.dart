// Repos en memoria para probar el asistente sin IA completo (tareas, plata y
// comida) sin red. Copiados de los tests de cada área; datos inventados.
import 'package:flutter_test/flutter_test.dart';
import 'package:matix/features/finanzas/data/catalogo_finanzas_repository.dart';
import 'package:matix/features/finanzas/data/deudas_repository.dart';
import 'package:matix/features/finanzas/data/metas_repository.dart';
import 'package:matix/features/finanzas/data/movimientos_repository.dart';
import 'package:matix/features/finanzas/data/planificacion_repository.dart';
import 'package:matix/features/finanzas/domain/catalogo_finanzas.dart';
import 'package:matix/features/finanzas/domain/deudas.dart';
import 'package:matix/features/finanzas/domain/metas.dart' show MetaCompra;
import 'package:matix/features/finanzas/domain/movimiento.dart';
import 'package:matix/features/finanzas/domain/planificacion.dart';
import 'package:matix/features/metas/data/metas_repository.dart' show MetasGeneralesRepository;
import 'package:matix/features/nutricion/data/nutricion_repository.dart';
import 'package:matix/features/nutricion/domain/alimento.dart';
import 'package:matix/features/nutricion/domain/perfil.dart';
import 'package:matix/features/nutricion/domain/registro.dart';
import 'package:matix/features/tareas/data/tareas_repository.dart';
import 'package:matix/features/tareas/domain/tarea.dart';

/// Repo en memoria con el comportamiento de la base (papelera, repetición).
class MemTareas implements TareasRepository {
  final Map<String, Tarea> filas = {};
  final Set<String> papelera = {};
  int _n = 0;

  final subtareas = <String, Subtarea>{};

  @override
  Future<Tarea> obtener(String id) async => filas[id]!;

  @override
  Future<Subtarea> crearSubtarea({
    required String tareaId,
    required String titulo,
    int orden = 0,
  }) async {
    final s = Subtarea(
      id: 's${++_n}',
      tareaId: tareaId,
      titulo: titulo,
      orden: orden,
      creadaEn: DateTime.utc(2026),
    );
    return subtareas[s.id] = s;
  }

  @override
  Future<void> borrarSubtarea(String id) async => subtareas.remove(id);

  @override
  Future<List<Subtarea>> listarSubtareasDe(String tareaId) async =>
      subtareas.values.where((s) => s.tareaId == tareaId).toList();

  Tarea _nueva(
    String titulo, {
    DateTime? vence,
    Repeticion? rep,
    int? dia,
    String? nota,
    String? cat,
    DateTime? recordar,
  }) {
    final id = 't${++_n}';
    final t = Tarea(
      id: id,
      titulo: titulo,
      nota: nota,
      categoriaId: cat,
      venceEn: vence,
      repeticion: rep,
      repeticionDia: dia,
      recordarEn: recordar,
      creadaEn: DateTime.utc(2026),
      actualizadaEn: DateTime.utc(2026),
    );
    filas[id] = t;
    return t;
  }

  @override
  Future<List<Tarea>> listar() async =>
      filas.values.where((t) => !papelera.contains(t.id)).toList();

  @override
  Future<List<Tarea>> listarPapelera() async =>
      filas.values.where((t) => papelera.contains(t.id)).toList();

  @override
  Future<Tarea> crear({
    required String titulo,
    String? nota,
    DateTime? venceEn,
    Prioridad prioridad = Prioridad.media,
    String? categoriaId,
    String? cursoId,
    String? proyectoId,
    Repeticion? repeticion,
    int? repeticionDia,
    DateTime? recordarEn,
  }) async => _nueva(
    titulo,
    vence: venceEn,
    rep: repeticion,
    dia: repeticionDia,
    nota: nota,
    cat: categoriaId,
    recordar: recordarEn,
  );

  @override
  Future<Tarea> marcarCompletada(String id, {required bool completada}) async {
    final t = filas[id]!;
    filas[id] = _conT(t, completada: completada);
    return filas[id]!;
  }

  @override
  Future<Tarea> actualizar(String id, Map<String, dynamic> cambios) async {
    final t = filas[id]!;
    DateTime? f(String k, DateTime? antes) => !cambios.containsKey(k)
        ? antes
        : cambios[k] == null
        ? null
        : DateTime.parse(cambios[k] as String);
    T? v<T>(String k, T? antes) =>
        cambios.containsKey(k) ? cambios[k] as T? : antes;
    return filas[id] = Tarea(
      id: t.id,
      titulo: v<String>('titulo', t.titulo)!,
      nota: v('nota', t.nota),
      venceEn: f('vence_en', t.venceEn),
      categoriaId: v('categoria_id', t.categoriaId),
      repeticion: cambios.containsKey('repeticion')
          ? Repeticion.fromJsonOrNull(cambios['repeticion'] as String?)
          : t.repeticion,
      repeticionDia: v('repeticion_dia', t.repeticionDia),
      completada: t.completada,
      completadaEn: t.completadaEn,
      recordarEn: f('recordar_en', t.recordarEn),
      bloqueInicio: f('bloque_inicio', t.bloqueInicio),
      bloqueFin: f('bloque_fin', t.bloqueFin),
      creadaEn: t.creadaEn,
      actualizadaEn: t.actualizadaEn,
    );
  }

  @override
  Future<void> borrar(String id) async => papelera.add(id);

  @override
  Future<Tarea> restaurar(String id) async {
    papelera.remove(id);
    return filas[id]!;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Tarea _conT(Tarea t, {bool? completada}) => Tarea(
  id: t.id,
  titulo: t.titulo,
  nota: t.nota,
  categoriaId: t.categoriaId,
  bloqueInicio: t.bloqueInicio,
  bloqueFin: t.bloqueFin,
  venceEn: t.venceEn,
  repeticion: t.repeticion,
  repeticionDia: t.repeticionDia,
  completada: completada ?? t.completada,
  creadaEn: t.creadaEn,
  actualizadaEn: t.actualizadaEn,
);

const _g = TipoMovimiento.gasto;

class MemMovs extends Fake implements MovimientosRepository {
  final lista = <Movimiento>[];
  var n = 0;

  @override
  Future<List<Movimiento>> listar() async => List.of(lista);

  @override
  Future<Movimiento> crear({
    required TipoMovimiento tipo,
    required double monto,
    required String categoria,
    required DateTime fecha,
    String nota = '',
    String? categoriaId,
    String? cuentaId,
    String? cuentaDestinoId,
    List<String> etiquetas = const [],
    Divisa? divisa,
  }) async {
    n++;
    final m = Movimiento(
      id: 'id$n',
      tipo: tipo,
      monto: monto,
      categoria: categoria,
      fecha: fecha,
      nota: nota,
      creadoEn: DateTime(2026, 12, 10, 0, 0, n),
      actualizadoEn: DateTime(2026, 12, 10),
      categoriaId: categoriaId,
      cuentaId: cuentaId,
      cuentaDestinoId: cuentaDestinoId,
      etiquetas: etiquetas,
    );
    lista.insert(0, m);
    return m;
  }

  @override
  Future<void> borrar(String id) async => lista.removeWhere((m) => m.id == id);
}

class MemCat extends Fake implements CatalogoFinanzasRepository {
  @override
  Future<List<CategoriaFin>> listarCategorias() async => const [
    CategoriaFin(id: 'comida', nombre: 'Comida', tipo: _g),
    CategoriaFin(
      id: 'almuerzo',
      nombre: 'Almuerzo',
      tipo: _g,
      padreId: 'comida',
    ),
    CategoriaFin(id: 'otros', nombre: 'Otros', tipo: _g),
    CategoriaFin(id: 'sueldo', nombre: 'Sueldo', tipo: TipoMovimiento.ingreso),
  ];

  @override
  Future<List<Cuenta>> listarCuentas() async => const [
    Cuenta(id: 'yape', nombre: 'Yape', tipo: TipoCuenta.billetera),
    Cuenta(id: 'banco', nombre: 'Banco', tipo: TipoCuenta.banco),
  ];
}

class MemPlan extends Fake implements PlanificacionRepository {
  MemPlan({this.conFijos = true});

  /// Con Netflix, Luz y Alquiler ya anotados.
  final bool conFijos;
  /// (programado, movimiento) enlazados y fechas devueltas al deshacer.
  final pagados = <(String, String)>[];
  final cambios = <String, Map<String, dynamic>>{};

  /// Lo creado o cambiado aquí, en el orden en que se creó.
  final nuevos = <String, Programado>{};
  int _n = 0;

  /// Sin internet: no deja escribir.
  bool caido = false;

  @override
  Future<bool> enlazarProgramado(
    Programado p,
    String movimientoId, {
    String? categoriaTexto,
  }) async {
    pagados.add((p.id, movimientoId));
    return true;
  }

  @override
  Future<Programado> guardarProgramado(
    Map<String, dynamic> fila, {
    String? id,
  }) async {
    if (caido) throw StateError('sin internet');
    final i = id ?? 'p${++_n}';
    if (id != null) cambios[i] = fila;
    final p = nuevos[i] ??
        (id == null
            ? null
            : _fijos.where((p) => p.id == i).firstOrNull);
    return nuevos[i] = Programado.fromJson({
      if (p != null) ...{
        'nombre': p.nombre,
        'tipo': p.tipo.name,
        'monto': p.monto,
        'proxima_fecha': p.proximaFecha.toIso8601String(),
        'dia_ancla': p.diaAncla,
        'frecuencia': p.frecuencia.name,
        'cada': p.cada,
        'nota': p.nota,
      },
      ...fila,
      'id': i,
    });
  }

  @override
  Future<void> borrarProgramado(String id) async => nuevos.remove(id);

  @override
  Future<List<Programado>> listarProgramados() async => [
    for (final p in _fijos) nuevos[p.id] ?? p,
    for (final p in nuevos.values)
      if (!_fijos.any((x) => x.id == p.id)) p,
  ];

  late final _fijos = conFijos ? _losFijos : const <Programado>[];

  static final _losFijos = [
    Programado(
      id: 'a',
      nombre: 'Netflix',
      tipo: _g,
      monto: 44.9,
      proximaFecha: DateTime(2026, 12, 12),
      diaAncla: 12,
    ),
    Programado(
      id: 'b',
      nombre: 'Luz',
      tipo: _g,
      monto: 80,
      proximaFecha: DateTime(2026, 12, 8),
      diaAncla: 8,
    ),
    Programado(
      id: 'c',
      nombre: 'Alquiler',
      tipo: _g,
      monto: 800,
      proximaFecha: DateTime(2026, 12, 30),
      diaAncla: 30,
    ),
  ];

  @override
  Future<List<Presupuesto>> listarPresupuestos() async => const [
    Presupuesto(id: 'z', categoriaId: 'comida', monto: 100),
  ];
}

class MemMetasCompra extends Fake implements MetasRepository {
  final filas = <String, Map<String, dynamic>>{};
  int _n = 0;

  @override
  Future<MetaCompra> crear(Map<String, dynamic> fila) async {
    final id = 'mc${++_n}';
    filas[id] = fila;
    return MetaCompra(
      id: id,
      nombre: fila['nombre'] as String,
      monto: fila['monto'] as double,
      creadoEn: DateTime.utc(2026, 12, 17),
    );
  }

  @override
  Future<void> borrar(String id) async => filas.remove(id);
}

class MemMetas extends Fake implements MetasGeneralesRepository {
  final filas = <String, Map<String, dynamic>>{};
  int _n = 0;

  @override
  Future<String> crear(Map<String, dynamic> fila) async {
    filas['mg${++_n}'] = fila;
    return 'mg$_n';
  }

  @override
  Future<void> borrar(String id) async => filas.remove(id);
}

/// Repo en memoria: guarda lo que se inserta.
class MemNutricion implements NutricionRepository {
  final registros = <RegistroComida>[];
  final agua = <RegistroAgua>[];
  final pesosG = <DateTime, double>{};
  var _n = 0;

  /// Simulan quedarse sin internet al leer o al escribir.
  var leerFalla = false;
  var escribirFalla = false;
  static final _sinRed = Exception('ClientException: Failed host lookup');

  static Alimento _a(
    String id,
    String nombre,
    List<String> sin,
    double kcal,
    double prot,
    String porcion,
    double g,
  ) => Alimento(
    id: id,
    nombre: nombre,
    kcal: kcal,
    proteina: prot,
    sinonimos: sin,
    porciones: [Porcion(id: 'p$id', nombre: porcion, gramos: g)],
  );

  final cat = [
    _a('lomo', 'Lomo saltado con arroz', ['lomo'], 147, 5, '1 plato', 450),
    _a('pan', 'Pan francés', ['pan'], 290, 9, '1 unidad', 35),
    _a('pani', 'Pan integral', [], 250, 10, '1 tajada', 30),
    _a('palta', 'Palta', ['aguacate'], 160, 2, '1/4 unidad', 50),
    _a('leche', 'Leche entera', [], 61, 3, '1 vaso', 250),
    _a('ley', 'Leche evaporada', [], 134, 7, '1 cda', 15),
  ];

  @override
  Future<List<Alimento>> catalogo() async => cat;

  @override
  Future<List<RegistroComida>> insertarRegistros(
    List<Map<String, dynamic>> filas,
  ) async {
    if (escribirFalla) throw _sinRed;
    final rs = [
      for (final f in filas) RegistroComida.fromJson({...f, 'id': 'r${_n++}'}),
    ];
    registros.addAll(rs);
    return rs;
  }

  @override
  Future<List<RegistroComida>> registrosEntre(DateTime d, DateTime h) async =>
      leerFalla
      ? throw _sinRed
      : registros
            .where((r) => !r.comidoEn.isBefore(d) && r.comidoEn.isBefore(h))
            .toList();

  @override
  Future<List<RegistroAgua>> aguaEntre(DateTime d, DateTime h) async =>
      leerFalla ? throw _sinRed : agua;

  @override
  Future<RegistroAgua> agregarAgua(int ml, DateTime en) async {
    if (escribirFalla) throw _sinRed;
    final a = RegistroAgua(id: 'a${_n++}', registradoEn: en, ml: ml);
    agua.add(a);
    return a;
  }

  @override
  Future<void> borrarRegistros(List<String> ids) async =>
      registros.removeWhere((r) => ids.contains(r.id));

  @override
  Future<void> borrarAgua(String id) async =>
      agua.removeWhere((a) => a.id == id);

  @override
  Future<void> borrarPeso(DateTime fecha) async => pesosG.remove(fecha);

  @override
  Future<void> guardarPeso(DateTime fecha, double kg) async =>
      pesosG[fecha] = kg;

  @override
  Future<List<RegistroPeso>> pesos({int limite = 120}) async => const [];

  @override
  Future<PerfilNutricion> perfil() async => const PerfilNutricion();

  @override
  dynamic noSuchMethod(Invocation i) => throw UnimplementedError();
}

/// Deudas en memoria (sin abonos): basta para que el chat las registre.
class MemDeudas extends Fake implements DeudasRepository {
  final lista = <Deuda>[];

  @override
  Future<List<Deuda>> listar() async => List.of(lista);

  @override
  Future<Deuda> crear({
    required String persona,
    required DireccionDeuda direccion,
    required double monto,
    required DateTime fecha,
    DateTime? vence,
    String nota = '',
    String? cuentaId,
  }) async {
    final d = Deuda(
      id: 'd${lista.length}',
      persona: persona,
      direccion: direccion,
      monto: monto,
      fecha: fecha,
      cuentaId: cuentaId,
      nota: nota,
      vence: vence,
    );
    lista.add(d);
    return d;
  }

  @override
  Future<void> actualizar(String id, Map<String, dynamic> cambios) async {
    final i = lista.indexWhere((d) => d.id == id), d = lista[i];
    final v = cambios['vence'] as String?;
    lista[i] = Deuda(
      id: d.id,
      persona: d.persona,
      direccion: d.direccion,
      monto: d.monto,
      fecha: d.fecha,
      vence: v == null ? null : DateTime.parse(v),
      cuentaId: d.cuentaId,
      nota: d.nota,
      abonos: d.abonos,
    );
  }

  @override
  Future<void> borrar(String id) async => lista.removeWhere((d) => d.id == id);

  @override
  Future<void> borrarAbono(String id) async {
    for (final (i, d) in lista.indexed.toList()) {
      if (!d.abonos.any((a) => a.id == id)) continue;
      lista[i] = Deuda(
        id: d.id,
        persona: d.persona,
        direccion: d.direccion,
        monto: d.monto,
        fecha: d.fecha,
        cuentaId: d.cuentaId,
        nota: d.nota,
        abonos: [
          for (final a in d.abonos)
            if (a.id != id) a,
        ],
      );
    }
  }

  @override
  Future<void> abonar(
    String deudaId, {
    required double monto,
    required DateTime fecha,
    String? cuentaId,
    String nota = '',
  }) async {
    final i = lista.indexWhere((d) => d.id == deudaId);
    final d = lista[i];
    final abonos = [
      ...d.abonos,
      Abono(id: 'x${d.abonos.length}', deudaId: deudaId, monto: monto, fecha: fecha),
    ];
    lista[i] = Deuda(
      id: d.id,
      persona: d.persona,
      direccion: d.direccion,
      monto: d.monto,
      fecha: d.fecha,
      cuentaId: d.cuentaId,
      nota: d.nota,
      abonos: abonos,
      cerrada: abonos.fold<double>(0, (s, a) => s + a.monto) >= d.monto,
    );
  }
}
