import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/catalogo_finanzas.dart';
import '../domain/moneda.dart';
import '../domain/movimiento.dart';

/// Cuentas y categorías de Finanzas (tablas `fin_cuentas` y
/// `fin_categorias`, migración 0062). Solo existen en Supabase: el cerebro
/// nunca las tuvo. Se archivan en vez de borrarse, para no dejar movimientos
/// huérfanos.
abstract class CatalogoFinanzasRepository {
  Future<List<Cuenta>> listarCuentas();
  Future<Cuenta> guardarCuenta({
    String? id,
    required String nombre,
    required TipoCuenta tipo,
    required double saldoInicial,
    DatosTarjeta? tarjeta,
    Moneda? moneda,
  });
  Future<void> archivarCuenta(String id, {bool archivada = true});

  Future<List<CategoriaFin>> listarCategorias();
  Future<CategoriaFin> guardarCategoria({
    String? id,
    required String nombre,
    required TipoMovimiento tipo,
    String? padreId,
    String icono = 'otros',
  });
  Future<void> archivarCategoria(String id, {bool archivada = true});
}

/// Fila de `fin_cuentas`. Pura para testear.
/// [tarjeta] (cierre, pago, línea) solo se escribe si se pasa; una cuenta
/// que deja de ser tarjeta los borra.
Map<String, dynamic> filaCuenta({
  required String nombre,
  required TipoCuenta tipo,
  required double saldoInicial,
  DatosTarjeta? tarjeta,
  Moneda? moneda,
}) => {
  'nombre': nombre.trim(),
  'tipo': tipo.name,
  'saldo_inicial': saldoInicial,
  // Solo si se pasa: editar el nombre no cambia la moneda (0121).
  if (moneda != null) 'moneda': moneda.codigo,
  if (tipo != TipoCuenta.tarjeta) ...{
    'dia_cierre': null,
    'dia_pago': null,
    'linea_credito': null,
  } else if (tarjeta != null) ...{
    'dia_cierre': tarjeta.diaCierre,
    'dia_pago': tarjeta.diaPago,
    'linea_credito': tarjeta.linea,
  },
};

/// Fila de `fin_categorias`. Pura para testear.
Map<String, dynamic> filaCategoria({
  required String nombre,
  required TipoMovimiento tipo,
  String? padreId,
  String icono = 'otros',
}) {
  assert(!tipo.esTransferencia, 'Las transferencias no llevan categoría');
  return {
    'nombre': nombre.trim(),
    'tipo': tipo.apiValue,
    'padre_id': padreId,
    'icono': icono,
  };
}

class CatalogoFinanzasRepositorySupabase implements CatalogoFinanzasRepository {
  CatalogoFinanzasRepositorySupabase(this._cliente);
  final SupabaseClient Function() _cliente;
  SupabaseClient get _db => _cliente();

  @override
  Future<List<Cuenta>> listarCuentas() async {
    final filas = await _db
        .from('fin_cuentas')
        .select()
        .order('orden')
        .order('nombre');
    return filas.map(Cuenta.fromJson).toList(growable: false);
  }

  @override
  Future<Cuenta> guardarCuenta({
    String? id,
    required String nombre,
    required TipoCuenta tipo,
    required double saldoInicial,
    DatosTarjeta? tarjeta,
    Moneda? moneda,
  }) async {
    final fila = filaCuenta(
      nombre: nombre,
      tipo: tipo,
      saldoInicial: saldoInicial,
      tarjeta: tarjeta,
      moneda: moneda,
    );
    final res = id == null
        ? await _db.from('fin_cuentas').insert(fila).select().single()
        : await _db
              .from('fin_cuentas')
              .update(fila)
              .eq('id', id)
              .select()
              .single();
    return Cuenta.fromJson(res);
  }

  @override
  Future<void> archivarCuenta(String id, {bool archivada = true}) async {
    await _db.from('fin_cuentas').update({'archivada': archivada}).eq('id', id);
  }

  @override
  Future<List<CategoriaFin>> listarCategorias() async {
    final filas = await _db
        .from('fin_categorias')
        .select()
        .order('orden')
        .order('nombre');
    return filas.map(CategoriaFin.fromJson).toList(growable: false);
  }

  @override
  Future<CategoriaFin> guardarCategoria({
    String? id,
    required String nombre,
    required TipoMovimiento tipo,
    String? padreId,
    String icono = 'otros',
  }) async {
    final fila = filaCategoria(
      nombre: nombre,
      tipo: tipo,
      padreId: padreId,
      icono: icono,
    );
    final res = id == null
        ? await _db.from('fin_categorias').insert(fila).select().single()
        : await _db
              .from('fin_categorias')
              .update(fila)
              .eq('id', id)
              .select()
              .single();
    return CategoriaFin.fromJson(res);
  }

  @override
  Future<void> archivarCategoria(String id, {bool archivada = true}) async {
    await _db
        .from('fin_categorias')
        .update({'archivada': archivada})
        .eq('id', id);
  }
}

/// Con la sección en modo cerebro no hay catálogo: listas vacías y la UI
/// cae a la categoría de texto libre de siempre.
class CatalogoFinanzasRepositoryVacio implements CatalogoFinanzasRepository {
  const CatalogoFinanzasRepositoryVacio();

  static Never _sinSoporte() => throw UnsupportedError(
    'Cuentas y categorías solo existen con Finanzas en Supabase.',
  );

  @override
  Future<List<Cuenta>> listarCuentas() async => const [];
  @override
  Future<List<CategoriaFin>> listarCategorias() async => const [];
  @override
  Future<Cuenta> guardarCuenta({
    String? id,
    required String nombre,
    required TipoCuenta tipo,
    required double saldoInicial,
    DatosTarjeta? tarjeta,
    Moneda? moneda,
  }) async => _sinSoporte();
  @override
  Future<void> archivarCuenta(String id, {bool archivada = true}) async =>
      _sinSoporte();
  @override
  Future<CategoriaFin> guardarCategoria({
    String? id,
    required String nombre,
    required TipoMovimiento tipo,
    String? padreId,
    String icono = 'otros',
  }) async => _sinSoporte();
  @override
  Future<void> archivarCategoria(String id, {bool archivada = true}) async =>
      _sinSoporte();
}
