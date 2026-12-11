import 'package:flutter_test/flutter_test.dart';
import 'package:matix/features/agenda/domain/linea_tiempo.dart';
import 'package:matix/features/eventos/domain/evento.dart';
import 'package:matix/features/tareas/domain/tarea.dart';

// Lima = UTC-5.
DateTime lima(int d, int h, [int m = 0]) => DateTime.utc(2026, 12, d, h + 5, m);
final dia11 = DateTime(2026, 12, 11);

Tarea t(String id, DateTime? vence, {bool hecha = false}) {
  final base = DateTime.utc(2026, 1, 1);
  return Tarea(
    id: id,
    titulo: id,
    venceEn: vence,
    completada: hecha,
    creadaEn: base,
    actualizadaEn: base,
  );
}

Evento ev(String id, DateTime ini, {bool todoElDia = false}) {
  final base = DateTime.utc(2026, 1, 1);
  return Evento(
    id: id,
    titulo: id,
    iniciaEn: ini,
    terminaEn: ini.add(const Duration(hours: 1)),
    todoElDia: todoElDia,
    creadoEn: base,
    actualizadoEn: base,
  );
}

void main() {
  final eventos = [
    ev('clase', lima(11, 16)),
    ev('feriado', lima(11, 0), todoElDia: true),
  ];
  final tareas = [
    t('llamar', lima(11, 10)),
    t('comprar', lima(11, 23, 59)),
    t('hecha', lima(11, 9), hecha: true),
    t('manana', lima(12, 10)),
    t('sin fecha', null),
  ];

  test('armarDia ordena por hora y separa todo el día y sin hora', () {
    final d = armarDia(dia11, eventos, tareas);
    expect(d.todoElDia.map((e) => e.id), ['feriado']);
    expect(d.conHora.map((i) => i.titulo), ['llamar', 'clase']);
    expect(d.sinHora.map((x) => x.id), ['comprar']);
    expect(d.total, 4);
  });

  test('el filtro deja solo tareas o solo eventos', () {
    final soloT = armarDia(dia11, eventos, tareas, filtro: FiltroAgenda.tareas);
    expect(soloT.todoElDia, isEmpty);
    expect(soloT.conHora.map((i) => i.titulo), ['llamar']);
    final soloE = armarDia(
      dia11,
      eventos,
      tareas,
      filtro: FiltroAgenda.eventos,
    );
    expect(soloE.sinHora, isEmpty);
    expect(soloE.conHora.map((i) => i.titulo), ['clase']);
  });

  test('día sin nada queda vacío', () {
    expect(armarDia(DateTime(2026, 12, 20), const [], tareas).vacio, isTrue);
  });

  test('indiceAhora cae antes del primer ítem que no empezó', () {
    final items = armarDia(dia11, eventos, tareas).conHora;
    expect(indiceAhora(items, lima(11, 8)), 0);
    expect(indiceAhora(items, lima(11, 12)), 1);
    expect(indiceAhora(items, lima(11, 20)), 2);
    expect(items.first.pasado(lima(11, 12)), isTrue);
  });

  test('celdasMes empieza en lunes y completa semanas', () {
    // 1-dic-2026 es martes: un hueco al inicio.
    final c = celdasMes(DateTime(2026, 12));
    expect(c.first, isNull);
    expect(c[1], DateTime(2026, 12, 1));
    expect(c.length % 7, 0);
    expect(c.whereType<DateTime>().length, 31);
  });

  test('diasDesde cruza el fin de mes', () {
    final d = diasDesde(DateTime(2026, 12, 30), 3);
    expect(d.last, DateTime(2027, 1, 1));
  });
}
