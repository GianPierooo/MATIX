import 'package:flutter_test/flutter_test.dart';
import 'package:matix/features/agenda/domain/orden_evento.dart';
import 'package:matix/features/eventos/domain/evento.dart';
import 'package:matix/features/eventos/domain/recurrencia.dart';

/// Miércoles 16-dic-2026, 10:00 en Lima (pared).
final ahora = DateTime.utc(2026, 12, 16, 10);
DateTime p(int d, int h, [int m = 0]) => DateTime.utc(2026, 12, d, h, m);

Evento ev(String id, String titulo, DateTime inicioPared, {String? lugar}) =>
    Evento(
      id: id,
      titulo: titulo,
      iniciaEn: inicioPared.add(const Duration(hours: 5)),
      terminaEn: inicioPared.add(const Duration(hours: 6)),
      ubicacion: lugar,
      origen: 'manual',
      creadoEn: DateTime.utc(2026),
      actualizadoEn: DateTime.utc(2026),
    );

void main() {
  group('detectarAgendar', () {
    test('título, día y hora', () {
      final o = detectarAgendar('agéndame dentista mañana a las 4pm', ahora)!;
      expect(o.titulo, 'Dentista');
      expect(o.inicio, p(17, 16));
      expect(o.fin, p(17, 17));
      expect(o.todoElDia, isFalse);
      expect(o.alternativa, isNull);
    });

    test('rango, persona y lugar', () {
      final o = detectarAgendar(
        'agenda reunión con Juan el viernes de 3 a 5pm en la oficina',
        ahora,
      )!;
      expect(o.titulo, 'Reunión con Juan');
      expect(o.persona, 'Juan');
      expect(o.lugar, 'Oficina');
      expect(o.inicio, p(18, 15));
      expect(o.fin, p(18, 17));
    });

    test('rango que cruza el mediodía', () {
      final o = detectarAgendar('agenda taller mañana de 11 a 1pm', ahora)!;
      expect(o.inicio, p(17, 11));
      expect(o.fin, p(17, 13));
    });

    test('duración', () {
      final o = detectarAgendar(
        'agenda estudio mañana a las 3pm por 2 horas',
        ahora,
      )!;
      expect(o.titulo, 'Estudio');
      expect(o.fin, p(17, 17));
      final y = detectarAgendar(
        'agenda gym mañana a las 7am por hora y media',
        ahora,
      )!;
      expect(y.fin, p(17, 8, 30));
    });

    test('en 2 horas', () {
      final o = detectarAgendar('agenda llamada con Ana en 2 horas', ahora)!;
      expect(o.inicio, p(16, 12));
      expect(o.titulo, 'Llamada con Ana');
    });

    test('hora sin a. m./p. m.: la probable y marcada como dudosa', () {
      final o = detectarAgendar('agenda cita mañana a las 5', ahora)!;
      expect(o.inicio, p(17, 17));
      expect(o.alternativa, p(17, 5));
      final m = detectarAgendar('agenda cita mañana a las 9', ahora)!;
      expect(m.inicio, p(17, 9));
    });

    test('cada 2 semanas: serie semanal con intervalo 2', () {
      final o = detectarAgendar(
        'agenda limpieza cada 2 semanas a las 10am',
        ahora,
      )!;
      expect(o.regla!.frecuencia, FrecuenciaRecurrencia.semanal);
      expect(o.regla!.intervalo, 2);
      expect(o.repeticion, startsWith('cada 2 semanas'));
    });

    test('cada 3 meses: serie mensual con intervalo 3', () {
      final o = detectarAgendar('agenda revisión del carro cada 3 meses', ahora)!;
      expect(o.regla!.frecuencia, FrecuenciaRecurrencia.mensual);
      expect(o.regla!.intervalo, 3);
    });

    test('de lunes a viernes', () {
      final o = detectarAgendar(
        'agenda gym de lunes a viernes a las 7am',
        ahora,
      )!;
      expect(o.regla!.diasSemana, {1, 2, 3, 4, 5});
      expect(o.repeticion, 'de lunes a viernes');
      expect(o.titulo, 'Gym');
    });

    test('solo día: todo el día', () {
      final o = detectarAgendar('agenda feriado el viernes', ahora)!;
      expect(o.todoElDia, isTrue);
      expect(o.inicio, DateTime.utc(2026, 12, 18));
      expect(o.fin, isNull);
    });

    test('recurrencia semanal con días', () {
      final o = detectarAgendar(
        'pon en mi calendario yoga todos los lunes y jueves a las 7am',
        ahora,
      )!;
      expect(o.titulo, 'Yoga');
      expect(o.regla!.frecuencia, FrecuenciaRecurrencia.semanal);
      expect(o.regla!.diasSemana, {1, 4});
      // Hoy es miércoles: la serie arranca el jueves.
      expect(o.inicio, p(17, 7));
    });

    test('recurrencia diaria', () {
      final o = detectarAgendar(
        'agenda meditar todos los días a las 6am',
        ahora,
      )!;
      expect(o.regla!.frecuencia, FrecuenciaRecurrencia.diaria);
      expect(o.titulo, 'Meditar');
    });

    test('aviso', () {
      final o = detectarAgendar(
        'agenda dentista mañana a las 4pm y avísame 30 min antes',
        ahora,
      )!;
      expect(o.avisoMin, 30);
      expect(o.titulo, 'Dentista');
      final s = detectarAgendar(
        'agenda siesta mañana a las 2pm sin aviso',
        ahora,
      )!;
      expect(s.sinAviso, isTrue);
    });

    test('tengo + sustantivo de evento', () {
      final o = detectarAgendar(
        'tengo cita con la doctora el 20 a las 10am',
        ahora,
      )!;
      expect(o.titulo, 'Cita con la doctora');
      expect(o.inicio, p(20, 10));
    });

    test('sin fecha: pide cuándo', () {
      expect(detectarAgendar('agenda dentista', ahora)!.sinFecha, isTrue);
    });

    test('no es suyo', () {
      expect(detectarAgendar('agenda una tarea pagar la luz', ahora), isNull);
      expect(detectarAgendar('tengo hambre', ahora), isNull);
      expect(detectarAgendar('qué tengo mañana', ahora), isNull);
    });
  });

  group('detectarOrdenEvento', () {
    test('mover a día y hora', () {
      final o = detectarOrdenEvento(
        'mueve la reunión con Juan al viernes a las 4pm',
        ahora,
      )!;
      expect(o.accion, AccionEvento.mover);
      expect(o.ref.palabras, ['juan']);
      expect(o.nuevoDia, DateTime.utc(2026, 12, 18));
      expect(o.nuevaHora, [16, 0]);
      expect(o.explicito, isTrue);
    });

    test('muévelo: pronombre, solo hora', () {
      final o = detectarOrdenEvento('muévelo a las 6pm', ahora)!;
      expect(o.ref.pronombre, isTrue);
      expect(o.nuevaHora, [18, 0]);
      expect(o.nuevoDia, isNull);
    });

    test('mejor a las 5 (dudosa)', () {
      final o = detectarOrdenEvento('mejor a las 5', ahora)!;
      expect(o.nuevaHora, [17, 0]);
      expect(o.horaDudosa, '5');
    });

    test('desplazamiento', () {
      final o = detectarOrdenEvento('pásalo una hora más tarde', ahora)!;
      expect(o.desplazamientoMin, 60);
      final a = detectarOrdenEvento('adelanta el dentista 30 minutos', ahora)!;
      expect(a.desplazamientoMin, -30);
      expect(a.ref.palabras, ['dentista']);
    });

    test('cambiar duración', () {
      final o = detectarOrdenEvento('que la reunión dure 2 horas', ahora)!;
      expect(o.accion, AccionEvento.duracion);
      expect(o.duracionMin, 120);
    });

    test('cancelar lo de mañana', () {
      final o = detectarOrdenEvento('cancela lo de mañana', ahora)!;
      expect(o.accion, AccionEvento.cancelar);
      expect(o.ref.dia, DateTime.utc(2026, 12, 17));
      // "lo de" no dice que sea un evento: si no hay, sigue Tareas.
      expect(o.explicito, isFalse);
    });

    test('no toca frases de tareas', () {
      expect(detectarOrdenEvento('borra la tarea comprar pan', ahora), isNull);
      expect(detectarOrdenEvento('mueve la tarea X al viernes', ahora), isNull);
    });

    test('nuevoInicio cambia solo lo que se dijo', () {
      final o = detectarOrdenEvento('muévelo al viernes', ahora)!;
      expect(nuevoInicio(p(17, 15, 30), o), p(18, 15, 30));
    });
  });

  group('buscarEventos', () {
    final lista = [
      ev('a', 'Reunión con Juan', p(18, 15)),
      ev('b', 'Dentista', p(17, 16), lugar: 'Miraflores'),
      ev('c', 'Almuerzo con Ana', p(17, 13)),
      ev('d', 'Dentista', p(10, 16)),
    ];

    test('por persona', () {
      final r = buscarEventos(lista, refDe('el de Juan', ahora), ahora);
      expect(r.map((e) => e.id), ['a']);
    });

    test('lo de mañana: los dos, en orden', () {
      final r = buscarEventos(lista, refDe('lo de mañana', ahora), ahora);
      expect(r.map((e) => e.id), ['c', 'b']);
    });

    test('primero los que vienen', () {
      final r = buscarEventos(lista, refDe('el dentista', ahora), ahora);
      expect(r.first.id, 'b');
    });

    test('pronombre: el último del que se habló', () {
      final r = buscarEventos(lista, refDe('', ahora), ahora, ultimoId: 'c');
      expect(r.map((e) => e.id), ['c']);
      expect(buscarEventos(lista, refDe('', ahora), ahora), isEmpty);
    });
  });
}
