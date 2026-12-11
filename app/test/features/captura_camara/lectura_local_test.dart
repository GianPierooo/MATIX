import 'package:flutter_test/flutter_test.dart';
import 'package:matix/features/captura_camara/domain/destino_ocr.dart';
import 'package:matix/features/captura_camara/domain/evento_propuesto.dart';
import 'package:matix/features/captura_camara/domain/lectura_local.dart';

/// Cámara inteligente sin cerebro: clasificar y extraer con reglas fijas.

void main() {
  test('clasifica recibo, Yape, horario, lista y apunte', () {
    expect(clasificarCaptura('TIENDAS TAMBO\nBOLETA B201-1\nTOTAL S/ 11.40'), DestinoOcr.recibo);
    expect(clasificarCaptura('¡Yapeaste!\nS/ 15\nJuan Pérez'), DestinoOcr.recibo);
    expect(
      clasificarCaptura('Cálculo lunes y miércoles 8:00 - 10:00\nFísica martes 14:00 - 16:00'),
      DestinoOcr.eventos,
    );
    expect(clasificarCaptura('Pendientes:\n- comprar pan\n- llamar a Ana\n- pagar luz'), DestinoOcr.tareas);
    expect(clasificarCaptura('La fotosíntesis convierte luz en energía química.'), DestinoOcr.apunte);
    expect(clasificarCaptura(''), DestinoOcr.apunte);
  });

  test('tareas: una por renglón, sin viñetas ni encabezados, con fecha', () {
    final t = tareasDeTexto(
      'Pendientes:\n- comprar pan\n☐ entregar informe el viernes\n1) llamar a Ana\n--',
      DateTime.utc(2026, 12, 10, 15), // jueves 10 a. m. en Lima
    );
    expect(t.map((e) => e.titulo), ['comprar pan', 'entregar informe', 'llamar a Ana']);
    expect(t[1].venceEn, DateTime(2026, 12, 11));
    expect(t[0].venceEn, isNull);
  });

  test('eventos: clases recurrentes y fechas únicas de sílabo', () {
    final e = eventosDeTexto(
      'Cálculo I lunes y miércoles 8:00 - 10:00\n'
      'Física: martes 2:00 pm a 4:00 pm\n'
      '15/04 Primer parcial\n'
      'Entrega de proyecto 3 de mayo 23:59\n'
      'Bibliografía recomendada',
      DateTime(2026, 3, 1),
    );
    expect(e.length, 4);
    expect(e[0].tipo, TipoEventoPropuesto.recurrente);
    expect(e[0].titulo, 'Cálculo I');
    expect(e[0].diasSemana, {1, 3});
    expect((e[0].horaInicio, e[0].horaFin), ('08:00', '10:00'));
    expect(e[1].titulo, 'Física');
    expect((e[1].horaInicio, e[1].horaFin), ('14:00', '16:00'));
    expect(e[2].tipo, TipoEventoPropuesto.unico);
    expect(e[2].titulo, 'Primer parcial');
    expect(e[2].fecha, DateTime(2026, 4, 15));
    expect(e[3].titulo, 'Entrega de proyecto');
    expect(e[3].fecha, DateTime(2026, 5, 3));
    expect(e[3].horaInicio, '23:59');
  });

  test('texto basura no rompe', () {
    expect(tareasDeTexto('%%%\n--\n12', DateTime.utc(2026)), isEmpty);
    expect(eventosDeTexto('%%%\n99:99\n31/31', DateTime(2026)), isEmpty);
  });
}
