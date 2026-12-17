import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../api/matix_client.dart';
import '../domain/movimiento.dart';

/// CRUD de movimientos (ingresos y gastos).
///
/// Patrón del Plan sin servidor (`docs/Guia_Repos_Supabase.md`): una
/// interfaz y dos implementaciones (cerebro / Supabase). El provider elige
/// según `MatixConfig.usaSupabase('finanzas')`; la UI solo ve la interfaz.
/// Balance, resúmenes y gráficos NO van aquí: se calculan en Dart sobre la
/// lista (ver `domain/`).
abstract class MovimientosRepository {
  /// Todos los movimientos, más recientes primero.
  Future<List<Movimiento>> listar();

  Future<Movimiento> obtener(String id);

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
  });

  Future<Movimiento> actualizar({
    required String id,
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
  });

  /// Borrado definitivo (Finanzas no tiene papelera).
  Future<void> borrar(String id);
}

final _fechaFmt = DateFormat('yyyy-MM-dd');

/// Cuerpo común para crear/editar. `fecha` es un `date` sin hora: se manda
/// como `yyyy-MM-dd` del día que eligió el usuario (no se pasa a UTC, que
/// podría correrlo al día siguiente).
Map<String, dynamic> filaMovimiento({
  required TipoMovimiento tipo,
  required double monto,
  required String categoria,
  required DateTime fecha,
  String nota = '',
}) =>
    {
      'tipo': tipo.apiValue,
      'monto': monto,
      'categoria': categoria,
      'fecha': _fechaFmt.format(fecha),
      'nota': nota,
    };

/// Fila completa para Supabase (0062): la base más categoría, cuentas y
/// etiquetas. Siempre manda las cuatro claves para que editar también pueda
/// QUITAR una categoría o cuenta. Una transferencia no lleva categoría y solo
/// ella lleva cuenta destino.
Map<String, dynamic> filaMovimientoCompleta({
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
}) =>
    {
      ...filaMovimiento(
        tipo: tipo,
        monto: monto,
        categoria: tipo.esTransferencia ? 'Transferencia' : categoria,
        fecha: fecha,
        nota: nota,
      ),
      'categoria_id': tipo.esTransferencia ? null : categoriaId,
      'cuenta_id': cuentaId,
      'cuenta_destino_id': tipo.esTransferencia ? cuentaDestinoId : null,
      'etiquetas': etiquetas,
      // 0121: sin [divisa] no se tocan las columnas de moneda (editar otra
      // cosa no convierte a soles un movimiento en dólares).
      if (divisa != null) ...{
        'moneda': divisa.moneda.codigo,
        'monto_original': divisa.moneda.esDolar ? divisa.montoOriginal : null,
        'tipo_cambio': divisa.moneda.esDolar ? divisa.tipoCambio : null,
      },
    };

/// Implementación vieja (el cerebro no conoce cuentas, categorías ni
/// etiquetas: esos campos se ignoran): endpoints `/api/v1/movimientos` del cerebro.
class MovimientosRepositoryCerebro implements MovimientosRepository {
  MovimientosRepositoryCerebro(this._client);
  final MatixClient _client;

  @override
  Future<List<Movimiento>> listar() async {
    final raw = await _client.getList('/api/v1/movimientos');
    return raw
        .cast<Map<String, dynamic>>()
        .map(Movimiento.fromJson)
        .toList(growable: false);
  }

  @override
  Future<Movimiento> obtener(String id) async {
    final j = await _client.getOne('/api/v1/movimientos/$id');
    return Movimiento.fromJson(j);
  }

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
    final j = await _client.post(
      '/api/v1/movimientos',
      filaMovimiento(
          tipo: tipo, monto: monto, categoria: categoria, fecha: fecha, nota: nota),
    );
    return Movimiento.fromJson(j);
  }

  @override
  Future<Movimiento> actualizar({
    required String id,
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
    final j = await _client.patch(
      '/api/v1/movimientos/$id',
      filaMovimiento(
          tipo: tipo, monto: monto, categoria: categoria, fecha: fecha, nota: nota),
    );
    return Movimiento.fromJson(j);
  }

  @override
  Future<void> borrar(String id) => _client.delete('/api/v1/movimientos/$id');
}

/// Implementación nueva: tabla `public.movimientos` de Supabase con la anon
/// key (acceso en `0051_acceso_anon.sql`). `actualizado_en` lo mantiene el
/// trigger `tocar_actualizado` de la base.
class MovimientosRepositorySupabase implements MovimientosRepository {
  MovimientosRepositorySupabase(this._cliente);
  final SupabaseClient Function() _cliente;
  SupabaseClient get _db => _cliente();

  static const _tabla = 'movimientos';

  @override
  Future<List<Movimiento>> listar() async {
    final filas = await _db
        .from(_tabla)
        .select()
        .order('fecha', ascending: false)
        .order('creado_en', ascending: false);
    return filas.map(Movimiento.fromJson).toList(growable: false);
  }

  @override
  Future<Movimiento> obtener(String id) async {
    final fila = await _db.from(_tabla).select().eq('id', id).maybeSingle();
    if (fila == null) throw const MovimientoNoEncontrado();
    return Movimiento.fromJson(fila);
  }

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
    final fila = await _db
        .from(_tabla)
        .insert(filaMovimientoCompleta(
            tipo: tipo,
            monto: monto,
            categoria: categoria,
            fecha: fecha,
            nota: nota,
            categoriaId: categoriaId,
            cuentaId: cuentaId,
            cuentaDestinoId: cuentaDestinoId,
            etiquetas: etiquetas,
            divisa: divisa))
        .select()
        .single();
    return Movimiento.fromJson(fila);
  }

  @override
  Future<Movimiento> actualizar({
    required String id,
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
    final fila = await _db
        .from(_tabla)
        .update(filaMovimientoCompleta(
            tipo: tipo,
            monto: monto,
            categoria: categoria,
            fecha: fecha,
            nota: nota,
            categoriaId: categoriaId,
            cuentaId: cuentaId,
            cuentaDestinoId: cuentaDestinoId,
            etiquetas: etiquetas,
            divisa: divisa))
        .eq('id', id)
        .select()
        .maybeSingle();
    if (fila == null) throw const MovimientoNoEncontrado();
    return Movimiento.fromJson(fila);
  }

  @override
  Future<void> borrar(String id) async {
    final borradas =
        await _db.from(_tabla).delete().eq('id', id).select('id');
    if (borradas.isEmpty) throw const MovimientoNoEncontrado();
  }
}

/// El movimiento ya no existe (lo borraste en otro lado, por ejemplo).
class MovimientoNoEncontrado implements Exception {
  const MovimientoNoEncontrado();
  @override
  String toString() => 'Ese movimiento ya no existe.';
}
