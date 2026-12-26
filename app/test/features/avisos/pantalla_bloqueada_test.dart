// Montos y nombres de deudas no se ven en la notificación salvo que lo pidas.
import 'package:flutter_test/flutter_test.dart';
import 'package:matix/core/notificaciones/plan_avisos.dart';
import 'package:matix/core/notificaciones/preferencias_notif.dart';
import 'package:matix/features/avisos/application/sincronizador_avisos.dart';
import 'package:matix/features/finanzas/domain/pagos.dart' show AvisoPago;

void main() {
  final ahora = DateTime.utc(2027, 1, 4, 12);
  final luz = solicitudesPago(
    PagoAviso(
      id: 'p',
      nombre: 'Luz',
      monto: 120,
      fecha: DateTime.utc(2027, 1, 6),
    ),
    ahora,
  );
  final deuda = solicitudDeuda(
    AvisoPago(
      clave: 'fin-deuda-d1-2027-01-07-dia',
      titulo: 'Hoy vence lo de Carlos',
      cuerpo: 'S/ 200.00. Cuando le pagues, márcalo en Plata, Pagos por hacer.',
      cuando: DateTime.utc(2027, 1, 7, 9),
    ),
  );

  test('de fábrica no se muestran montos', () {
    expect(const PreferenciasNotif().montosEnAvisos, isFalse);
    final p = PreferenciasNotif.deLista(
      const PreferenciasNotif(montosEnAvisos: true).aLista(),
    );
    expect(p.montosEnAvisos, isTrue);
  });

  test('pago: el nombre sí, el monto no', () {
    final t = textoNotificacion(luz[1], montos: false);
    expect(t.titulo, 'Paga Luz hoy');
    expect(t.cuerpo, 'Si ya lo hiciste, toca Ya pagué.');
    final con = textoNotificacion(luz[1], montos: true);
    expect(con.cuerpo, 'S/ 120.00. Si ya lo hiciste, toca Ya pagué.');
  });

  test('deuda: ni a quién ni cuánto', () {
    final t = textoNotificacion(deuda, montos: false);
    expect(t.titulo, 'Hoy vence una deuda');
    expect(t.cuerpo, isNot(contains('S/')));
    expect('${t.titulo} ${t.cuerpo}', isNot(contains('Carlos')));
    expect(
      tituloDeudaPublico('Mañana te paga Ana'),
      'Mañana te devuelven una plata',
    );
  });

  test('pagos juntos: sin montos ni nombres de deudas en ninguna línea', () {
    final g = avisoAgrupado([luz[1], deuda.copyWith(cuando: luz[1].cuando)]);
    final t = textoNotificacion(g, montos: false);
    expect(t.lineas, isNull);
    expect('${t.titulo} ${t.cuerpo}', isNot(contains('Carlos')));
    expect('${t.titulo} ${t.cuerpo}', isNot(contains('S/ 1')));
  });

  test('cualquier otro texto con plata se tapa', () {
    expect(
      ocultarMontos('Esta semana pagas Luz y Internet, S/ 1,219.50 en total.'),
      'Esta semana pagas Luz y Internet, S/ *** en total.',
    );
    expect(ocultarMontos('Sin plata aquí.'), 'Sin plata aquí.');
  });
}
