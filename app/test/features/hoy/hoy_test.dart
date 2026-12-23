import 'package:flutter_test/flutter_test.dart';
import 'package:matix/features/eventos/domain/evento.dart';
import 'package:matix/features/hoy/domain/hoy.dart';
import 'package:matix/features/tareas/domain/tarea.dart';

// Lima = UTC-5. Las 15:00 de Lima del 11-dic son las 20:00 UTC.
DateTime lima(int d, int h, [int m = 0]) => DateTime.utc(2026, 12, d, h + 5, m);
final ahora = lima(11, 15);

Tarea t(String id, DateTime? vence, {bool hecha = false, DateTime? hechaEn}) {
  final base = DateTime.utc(2026, 1, 1);
  return Tarea(
    id: id,
    titulo: id,
    venceEn: vence,
    completada: hecha,
    completadaEn: hechaEn,
    creadaEn: base,
    actualizadaEn: base,
  );
}

Evento ev(String id, DateTime ini, DateTime? fin, {bool todoElDia = false}) {
  final base = DateTime.utc(2026, 1, 1);
  return Evento(
    id: id,
    titulo: id,
    iniciaEn: ini,
    terminaEn: fin,
    todoElDia: todoElDia,
    creadoEn: base,
    actualizadoEn: base,
  );
}

void main() {
  test('sin hora = 23:59 o medianoche de Lima', () {
    expect(tareaTieneHora(t('a', lima(11, 23, 59))), isFalse);
    expect(tareaTieneHora(t('b', lima(11, 0))), isFalse);
    expect(tareaTieneHora(t('c', lima(11, 16))), isTrue);
    expect(horaCorta(lima(11, 9, 5)), '9:05 a. m.');
  });

  test('tareas de hoy: con hora primero, sin hora al final, sin las pasadas', () {
    final r = tareasParaHoy([
      t('sinHora', lima(11, 23, 59)),
      t('tarde', lima(11, 18)),
      t('pasada', lima(11, 10)),
      t('manana', lima(12, 9)),
      t('hecha', lima(11, 17), hecha: true),
    ], ahora);
    expect(r.map((e) => e.id), ['tarde', 'sinHora']);
  });

  test('atrasadas: separa esta semana de las viejas', () {
    final a = atrasadas([
      t('hoyPasada', lima(11, 10)),
      t('ayer', lima(10, 23, 59)),
      t('hace7', lima(4, 12)),
      t('hace8', lima(3, 12)),
      t('vieja', DateTime.utc(2026, 6, 1)),
      t('hoySinHora', lima(11, 23, 59)),
    ], ahora);
    expect(a.semana.map((e) => e.id), ['hace7', 'ayer', 'hoyPasada']);
    expect(a.viejas, 2);
    expect(a.texto, '3 de esta semana · 2 viejas');
  });

  test('siguiente: evento en curso gana; si no, lo más cercano', () {
    final enCurso = ev('reunion', lima(11, 14, 30), lima(11, 15, 30));
    final luego = ev('llamada', lima(11, 16), lima(11, 16, 30));
    final tarea = t('tarea', lima(11, 15, 45));
    var s = siguienteDeHoy([luego, enCurso], [tarea], ahora)!;
    expect(s.titulo, 'reunion');
    expect(s.cuanto(ahora), 'ahora');
    s = siguienteDeHoy([luego], [tarea], ahora)!;
    expect(s.titulo, 'tarea');
    expect(s.cuanto(ahora), 'en 45 min');
    s = siguienteDeHoy([luego], const [], ahora)!;
    expect(s.franja, '4:00 p. m. a 4:30 p. m.');
    expect(s.cuanto(ahora), 'en 1 h');
    expect(
      siguienteDeHoy([ev('feriado', lima(11, 0), null, todoElDia: true)], const [], ahora),
      isNull,
    );
  });

  test('completadas hoy y noche en hora de Lima', () {
    expect(completadasHoy([t('x', null, hecha: true, hechaEn: lima(11, 9))], ahora), 1);
    expect(esNoche(lima(11, 19)), isTrue);
    expect(esNoche(lima(11, 18, 59)), isFalse);
    expect(saludo(lima(11, 8)), 'Buenos días');
  });
}
