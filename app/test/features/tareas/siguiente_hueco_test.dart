// Planificador local (Fase 5): siguiente hueco libre para lo atrasado.
import 'package:flutter_test/flutter_test.dart';
import 'package:matix/features/cursos/domain/sesion_clase.dart';
import 'package:matix/features/eventos/domain/evento.dart';
import 'package:matix/features/eventos/domain/recurrencia.dart';
import 'package:matix/features/planificador/domain/disponibilidad.dart';
import 'package:matix/features/tareas/domain/siguiente_hueco.dart';
import 'package:matix/features/tareas/domain/tarea.dart';

/// Instante real de una hora de pared de Lima (UTC-5).
DateTime _lima(int d, int h, [int m = 0]) =>
    DateTime.utc(2026, 12, d, h + 5, m);

Evento _ev(
  String id,
  DateTime ini,
  DateTime? fin, {
  bool todoElDia = false,
  ReglaRecurrencia? regla,
}) => Evento(
  id: id,
  titulo: 'Evento $id',
  iniciaEn: ini,
  terminaEn: fin,
  todoElDia: todoElDia,
  regla: regla,
  creadoEn: DateTime.utc(2026),
  actualizadoEn: DateTime.utc(2026),
);

Tarea _t(
  String id,
  DateTime? vence, {
  DateTime? bloqueIni,
  DateTime? bloqueFin,
  DateTime? recordar,
  int veces = 0,
}) => Tarea(
  id: id,
  titulo: 'Tarea $id',
  venceEn: vence,
  bloqueInicio: bloqueIni,
  bloqueFin: bloqueFin,
  recordarEn: recordar,
  vecesReprogramada: veces,
  creadaEn: DateTime.utc(2026),
  actualizadaEn: DateTime.utc(2026),
);

void main() {
  // Jueves 10-dic-2026, 10:00 Lima.
  final ahora = _lima(10, 10);
  final disp = DisponibilidadSemanal.uniforme(inicio: 9, fin: 21);

  group('ventanas libres', () {
    test('resta lo ocupado con margen y fusiona lo que se pisa', () {
      final libres = ventanasLibres(
        const [Franja(600, 660), Franja(650, 720), Franja(900, 960)],
        desde: 540,
        hasta: 1260,
      );
      expect(libres, const [
        Franja(540, 590),
        Franja(730, 890),
        Franja(970, 1260),
      ]);
    });

    test('sin nada ocupado, todo el día', () {
      expect(ventanasLibres(const [], desde: 540, hasta: 1260), const [
        Franja(540, 1260),
      ]);
    });

    test('desde hoy: ahora + 10 min al siguiente cuarto de hora', () {
      expect(desdeHoy(DateTime.utc(2026, 12, 10, 10, 3)), 10 * 60 + 15);
      expect(desdeHoy(DateTime.utc(2026, 12, 10, 10, 5)), 10 * 60 + 15);
      expect(desdeHoy(DateTime.utc(2026, 12, 10, 10, 6)), 10 * 60 + 30);
    });
  });

  group('siguiente hueco', () {
    test('libre: hoy, en el siguiente cuarto de hora', () {
      final h = siguienteHueco(ahora: ahora, disponibilidad: disp)!;
      expect(h.inicio, DateTime.utc(2026, 12, 10, 10, 15));
      expect(h.fin, DateTime.utc(2026, 12, 10, 10, 45));
      expect(h.inicioInstante, _lima(10, 10, 15));
    });

    test('esquiva un evento del calendario', () {
      final h = siguienteHueco(
        ahora: ahora,
        disponibilidad: disp,
        eventos: [_ev('a', _lima(10, 10), _lima(10, 12))],
      )!;
      expect(h.inicio, DateTime.utc(2026, 12, 10, 12, 10));
    });

    test('evento sin término cuenta una hora', () {
      final h = siguienteHueco(
        ahora: ahora,
        disponibilidad: disp,
        eventos: [_ev('a', _lima(10, 10, 15), null)],
      )!;
      expect(h.inicio, DateTime.utc(2026, 12, 10, 11, 25));
    });

    test('los eventos de todo el día no bloquean', () {
      final h = siguienteHueco(
        ahora: ahora,
        disponibilidad: disp,
        eventos: [_ev('a', _lima(10, 0), _lima(10, 23, 59), todoElDia: true)],
      )!;
      expect(h.inicio, DateTime.utc(2026, 12, 10, 10, 15));
    });

    test('esquiva un evento recurrente que cae hoy', () {
      // Serie diaria de 10:00 a 13:00 que empezó el lunes.
      final h = siguienteHueco(
        ahora: ahora,
        disponibilidad: disp,
        eventos: [
          _ev(
            'serie',
            _lima(7, 10),
            _lima(7, 13),
            regla: const ReglaRecurrencia(
              frecuencia: FrecuenciaRecurrencia.diaria,
            ),
          ),
        ],
      )!;
      expect(h.inicio, DateTime.utc(2026, 12, 10, 13, 10));
    });

    test('esquiva el horario de clases', () {
      // Jueves = diaSemana 3.
      final h = siguienteHueco(
        ahora: ahora,
        disponibilidad: disp,
        sesiones: const [
          SesionClase(
            id: 's',
            cursoId: 'c',
            diaSemana: 3,
            horaInicio: '10:00:00',
            horaFin: '14:00:00',
          ),
          // Otro día: no estorba.
          SesionClase(
            id: 'v',
            cursoId: 'c',
            diaSemana: 4,
            horaInicio: '09:00:00',
            horaFin: '21:00:00',
          ),
        ],
      )!;
      expect(h.inicio, DateTime.utc(2026, 12, 10, 14, 10));
    });

    test('no se pisa con otras tareas con hora, sí ignora la que se mueve', () {
      final otra = _t(
        'otra',
        _lima(10, 11),
        bloqueIni: _lima(10, 10, 15),
        bloqueFin: _lima(10, 11),
      );
      final misma = _t('misma', _lima(10, 10, 30));
      final h = siguienteHueco(
        ahora: ahora,
        disponibilidad: disp,
        tareas: [otra, misma],
        excluirTareaId: 'misma',
      )!;
      expect(h.inicio, DateTime.utc(2026, 12, 10, 11, 10));
    });

    test('tarea sin hora (fin del día) no ocupa franja', () {
      final h = siguienteHueco(
        ahora: ahora,
        disponibilidad: disp,
        tareas: [_t('x', _lima(10, 23, 59))],
      )!;
      expect(h.inicio, DateTime.utc(2026, 12, 10, 10, 15));
    });

    test('día lleno: pasa a mañana desde tu hora de inicio', () {
      final h = siguienteHueco(
        ahora: ahora,
        disponibilidad: disp,
        eventos: [_ev('a', _lima(10, 9), _lima(10, 21))],
      )!;
      expect(h.inicio, DateTime.utc(2026, 12, 11, 9));
    });

    test('tarde ya pasada la disponibilidad: mañana', () {
      final h = siguienteHueco(ahora: _lima(10, 20, 40), disponibilidad: disp)!;
      expect(h.inicio, DateTime.utc(2026, 12, 11, 9));
    });

    test('respeta los días apagados', () {
      // Viernes 11 apagado; el jueves ya pasó la ventana.
      final sinViernes = disp.conDia(5, const DisponibilidadDia(activo: false));
      final h = siguienteHueco(
        ahora: _lima(10, 22),
        disponibilidad: sinViernes,
      )!;
      expect(h.inicio, DateTime.utc(2026, 12, 12, 9));
    });

    test('desde mañana salta hoy', () {
      final h = siguienteHueco(
        ahora: ahora,
        disponibilidad: disp,
        desdeManana: true,
      )!;
      expect(h.inicio, DateTime.utc(2026, 12, 11, 9));
    });

    test('sin hueco en el horizonte: null', () {
      final nada = DisponibilidadSemanal(const {});
      expect(siguienteHueco(ahora: ahora, disponibilidad: nada), isNull);
    });
  });

  group('secuencial', secuencial);

  group('cambios', () {
    test(
      'bloque, vence al final, recordatorio al inicio, +1 reprogramación',
      () {
        final t = _t('a', _lima(1, 9), recordar: _lima(1, 8), veces: 2);
        final h = HuecoLibre(
          DateTime.utc(2026, 12, 10, 15),
          DateTime.utc(2026, 12, 10, 15, 30),
        );
        final c = cambiosHueco(t, h);
        expect(c['bloque_inicio'], _lima(10, 15).toIso8601String());
        expect(c['bloque_fin'], _lima(10, 15, 30).toIso8601String());
        expect(c['vence_en'], _lima(10, 15, 30).toIso8601String());
        expect(c['recordar_en'], _lima(10, 15).toIso8601String());
        expect(c['veces_reprogramada'], 3);
      },
    );

    test('sin recordatorio antes, sin recordatorio después', () {
      final h = HuecoLibre(
        DateTime.utc(2026, 12, 10, 15),
        DateTime.utc(2026, 12, 10, 15, 30),
      );
      expect(cambiosHueco(_t('a', null), h)['recordar_en'], isNull);
    });
  });
}

void secuencial() {
  final ahora = _lima(10, 10);
  final disp = DisponibilidadSemanal.uniforme(inicio: 9, fin: 21);
  test('varias seguidas no se pisan (30 min + 10 de margen)', () {
    final hs = huecosSeguidos(
      ahora: ahora,
      disponibilidad: disp,
      aColocar: [_t('a', _lima(8, 9)), _t('b', _lima(9, 9))],
      tareas: [_t('a', _lima(8, 9)), _t('b', _lima(9, 9))],
    );
    expect(hs[0]!.inicio, DateTime.utc(2026, 12, 10, 10, 15));
    expect(hs[1]!.inicio, DateTime.utc(2026, 12, 10, 10, 55));
  });
  test('si ya no caben, null para las que sobran', () {
    final hs = huecosSeguidos(
      ahora: _lima(10, 20, 10),
      disponibilidad: DisponibilidadSemanal.uniforme(inicio: 20, fin: 21),
      aColocar: [_t('a', null), _t('b', null)],
      horizonte: 0,
    );
    expect(hs[0], isNotNull);
    expect(hs[1], isNull);
  });
}
