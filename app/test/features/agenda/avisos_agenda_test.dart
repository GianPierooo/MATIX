import 'package:flutter_test/flutter_test.dart';
import 'package:matix/features/agenda/domain/avisos_agenda.dart';
import 'package:matix/features/agenda/domain/linea_tiempo.dart';
import 'package:matix/features/eventos/domain/evento.dart';
import 'package:matix/features/hoy/domain/aviso_hoy.dart';

Evento _ev(String id, DateTime ini, {bool todo = false, String? lugar}) =>
    Evento(
      id: id,
      titulo: 'Dentista',
      iniciaEn: ini,
      todoElDia: todo,
      ubicacion: lugar,
      creadoEn: ini,
      actualizadoEn: ini,
    );

void main() {
  // 10:00 en Lima = 15:00Z.
  final ahora = DateTime.utc(2026, 12, 14, 15);

  test('solo eventos con hora que empiezan en menos de 2 horas', () {
    final a = avisosAgenda([
      _ev('pasado', ahora.subtract(const Duration(minutes: 5))),
      _ev(
        'pronto',
        ahora.add(const Duration(minutes: 45)),
        lugar: 'Miraflores',
      ),
      _ev('justo', ahora.add(const Duration(hours: 2))),
      _ev('tarde', ahora.add(const Duration(hours: 2, minutes: 1))),
      _ev('dia', ahora.add(const Duration(hours: 1)), todo: true),
    ], ahora);
    expect(a.map((x) => x.ruta), ['evento:pronto', 'evento:justo']);
    final p = a.first;
    expect(p.area, AreaAviso.agenda);
    expect(p.prioridad, greaterThanOrEqualTo(PrioridadAviso.urgente));
    expect(p.titulo, 'Dentista');
    expect(p.detalle, '10:45 a. m. · En 45 min · Miraflores');
    expect(p.accion, 'Ver');
    expect(a[1].detalle, endsWith(' · En 2 h'));
  });

  test('el mas cercano va primero y el id es estable', () {
    final a = avisosAgenda([
      _ev('b', ahora.add(const Duration(minutes: 90))),
      _ev('a', ahora.add(const Duration(minutes: 20))),
    ], ahora);
    expect(a.first.ruta, 'evento:a');
    final otra = avisosAgenda([
      _ev('a', ahora.add(const Duration(minutes: 20))),
    ], ahora.add(const Duration(minutes: 5)));
    expect(otra.first.id, a.first.id);
  });

  test('faltaTexto', () {
    expect(faltaTexto(const Duration(minutes: 80)), 'En 1 h 20 min');
    expect(faltaTexto(const Duration(seconds: 61)), 'En 2 min');
  });

  test('sinChoque quita los huecos que pisan el entreno', () {
    final d = DateTime.utc(2026, 12, 14);
    final h1 = HuecoLibre(
      d.add(const Duration(hours: 9)),
      d.add(const Duration(hours: 11)),
    );
    final h2 = HuecoLibre(
      d.add(const Duration(hours: 17)),
      d.add(const Duration(hours: 19)),
    );
    final r = sinChoque([h1, h2], d.add(const Duration(hours: 18)), 45);
    expect(r, [h1]);
    expect(sinChoque([h1, h2], null, 45), [h1, h2]);
  });
}
