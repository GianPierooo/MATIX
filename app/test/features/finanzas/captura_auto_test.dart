import 'package:flutter_test/flutter_test.dart';
import 'package:matix/features/finanzas/domain/captura_auto.dart';
import 'package:matix/features/finanzas/domain/movimiento.dart';

// Ejemplos inventados: ningún dato real.
Captura _cap(
  String id, {
  EstadoCaptura estado = EstadoCaptura.guardado,
  String? movimientoId,
  TipoMovimiento tipo = TipoMovimiento.gasto,
}) => Captura(
  id: id,
  via: 'correo',
  estado: estado,
  recibidoEn: DateTime(2026, 12, 15, 10),
  tipo: tipo,
  monto: 10,
  movimientoId: movimientoId,
);

Movimiento _mov(
  String id, {
  String? categoriaId,
  TipoMovimiento tipo = TipoMovimiento.gasto,
}) => Movimiento(
  id: id,
  tipo: tipo,
  monto: 10,
  categoria: 'Sin categoría',
  fecha: DateTime(2026, 12, 15),
  nota: '',
  creadoEn: DateTime(2026, 12, 15),
  actualizadoEn: DateTime(2026, 12, 15),
  categoriaId: categoriaId,
);

void main() {
  final ahora = DateTime(2026, 12, 15, 12);

  test('Captura.fromJson lee lo que deja el trigger', () {
    final c = Captura.fromJson({
      'id': 'c1',
      'via': 'notificacion',
      'estado': 'por_revisar',
      'recibido_en': '2026-12-15T15:00:00Z',
      'fuente': 'yape',
      'tipo': 'ingreso',
      'monto': 12.5,
      'comercio': 'Persona Demo',
      'ocurrido_en': '2026-12-15T14:58:00Z',
    });
    expect(c.estado, EstadoCaptura.porRevisar);
    expect(c.tipo, TipoMovimiento.ingreso);
    expect(c.monto, 12.5);
    expect(c.esCorreo, isFalse);
    expect(c.cuando, DateTime.utc(2026, 12, 15, 14, 58));
  });

  test('una transferencia sin destino no se puede guardar aún', () {
    final c = Captura.fromJson({
      'id': 'c2',
      'via': 'correo',
      'estado': 'por_revisar',
      'recibido_en': '2026-12-15T15:00:00Z',
      'tipo': 'transferencia',
      'monto': 50,
      'cuenta_id': 'a',
    });
    expect(c.faltaCuentaDestino, isTrue);
  });

  test('haceCuanto', () {
    expect(haceCuanto(ahora, ahora), 'hace un momento');
    expect(
      haceCuanto(ahora.subtract(const Duration(minutes: 5)), ahora),
      'hace 5 min',
    );
    expect(
      haceCuanto(ahora.subtract(const Duration(hours: 2)), ahora),
      'hace 2 h',
    );
    expect(
      haceCuanto(ahora.subtract(const Duration(days: 1)), ahora),
      'hace 1 día',
    );
    expect(
      haceCuanto(ahora.subtract(const Duration(days: 4)), ahora),
      'hace 4 días',
    );
  });

  test('salud del lector: acceso, cola sin internet y último aviso', () {
    expect(
      textoSaludLector(const EstadoLector(), ahora),
      contains('Aún no le das acceso'),
    );
    expect(
      textoSaludLector(const EstadoLector(activo: true), ahora),
      contains('Android le quitó el acceso'),
    );
    expect(
      textoSaludLector(
        EstadoLector(acceso: true, pendientes: 2, ultimoError: ahora),
        ahora,
      ),
      contains('Vi 2 avisos pero no pude mandarlos'),
    );
    expect(
      textoSaludLector(const EstadoLector(acceso: true), ahora),
      contains('Todavía no llega'),
    );
    expect(
      textoSaludLector(
        EstadoLector(
          acceso: true,
          ultimoAviso: ahora.subtract(const Duration(minutes: 3)),
        ),
        ahora,
      ),
      'El último aviso de tus bancos llegó hace 3 min.',
    );
  });

  test('sugiere quitar el ahorro de batería tras 3 días sin avisos', () {
    final viejo = ahora.subtract(const Duration(days: 3));
    expect(
      sugerirBateria(EstadoLector(acceso: true, ultimoAviso: viejo), ahora),
      isTrue,
    );
    expect(
      sugerirBateria(
        EstadoLector(acceso: true, bateria: true, ultimoAviso: viejo),
        ahora,
      ),
      isFalse,
    );
    expect(
      sugerirBateria(EstadoLector(acceso: true, ultimoAviso: ahora), ahora),
      isFalse,
    );
  });

  test('salud del correo según el latido del script', () {
    expect(
      textoSaludCorreo(const ConfigCaptura(), ahora),
      'Aún no conectas tu correo.',
    );
    expect(
      textoSaludCorreo(
        ConfigCaptura(
          ultimoLatidoCorreo: ahora.subtract(const Duration(minutes: 4)),
        ),
        ahora,
      ),
      'Revisé tu correo hace 4 min.',
    );
    expect(
      textoSaludCorreo(
        ConfigCaptura(
          ultimoLatidoCorreo: ahora.subtract(const Duration(hours: 2)),
        ),
        ahora,
      ),
      contains('no revisa tu correo desde hace 2 h'),
    );
  });

  test('EstadoLector.fromMap convierte milisegundos', () {
    final e = EstadoLector.fromMap({
      'acceso': true,
      'ultimoAviso': DateTime(2026, 12, 15).millisecondsSinceEpoch,
      'ultimoEnvio': 0,
      'pendientes': 3,
    });
    expect(e.acceso, isTrue);
    expect(e.ultimoAviso, DateTime(2026, 12, 15));
    expect(e.ultimoEnvio, isNull);
    expect(e.pendientes, 3);
  });

  test('sin categoría: guardadas cuyo movimiento no tiene categoría', () {
    final lista = sinCategoria(
      [
        _cap('a', movimientoId: 'm1'),
        _cap('b', movimientoId: 'm2'),
        _cap('c', movimientoId: 'm3', tipo: TipoMovimiento.transferencia),
        _cap('d', estado: EstadoCaptura.porRevisar),
        _cap('e', movimientoId: 'borrado'),
      ],
      [
        _mov('m1'),
        _mov('m2', categoriaId: 'k'),
        _mov('m3', tipo: TipoMovimiento.transferencia),
      ],
    );
    expect(lista.map((c) => c.id), ['a']);
  });

  test('etiquetas de fuente', () {
    expect(etiquetaFuente('sip_credito'), 'Tarjeta de crédito Sip');
    expect(etiquetaFuente('notif:com.ejemplo'), 'Aviso del banco');
    expect(etiquetaFuente(null), 'Banco');
  });
}
