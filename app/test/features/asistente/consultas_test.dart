// Fase 4 del asistente sin IA: preguntas sobre los datos (agenda, cuándo es,
// estoy libre, sueño, entreno y metas). Datos inventados, sin nada personal.
import 'package:flutter_test/flutter_test.dart';
import 'package:matix/core/comandos/fechas_es.dart' as fechas;
import 'package:matix/features/asistente/consultas/consultas_datos.dart';
import 'package:matix/features/asistente/registro/comando_matix.dart';
import 'package:matix/features/ejercicio/domain/sesion.dart';
import 'package:matix/features/eventos/domain/evento.dart';
import 'package:matix/features/eventos/domain/recurrencia.dart';
import 'package:matix/features/matix/data/matix_chat_repository.dart';
import 'package:matix/features/matix/domain/respuesta_asistente.dart';
import 'package:matix/features/matix/providers/navegacion_matix_provider.dart';
import 'package:matix/features/metas/domain/resumen_meta.dart';
import 'package:matix/features/sueno/domain/registro_sueno.dart';
import 'package:matix/features/tareas/domain/tarea.dart';

import 'fakes_asistente.dart';

/// Jueves 17-dic-2026, 10:00 en Lima (pared).
final _ahora = DateTime.utc(2026, 12, 17, 10);

DateTime _lima(int mes, int dia, int h, [int m = 0]) =>
    fechas.limaAInstante(DateTime.utc(2026, mes, dia, h, m));

int _n = 0;
Evento _evento(
  String titulo,
  DateTime ini, {
  DateTime? fin,
  bool todoElDia = false,
  ReglaRecurrencia? regla,
}) => Evento(
  id: 'e${++_n}',
  titulo: titulo,
  iniciaEn: ini,
  terminaEn: fin,
  todoElDia: todoElDia,
  regla: regla,
  origen: 'manual',
  creadoEn: DateTime.utc(2026),
  actualizadoEn: DateTime.utc(2026),
);

void main() {
  late MemTareas tareas;
  late List<Evento> eventos;
  late List<NocheSueno> noches;
  late List<Sesion> sesiones;
  late List<ResumenMeta> metas;
  late RegistroComandos registro;

  setUp(() async {
    tareas = MemTareas();
    await tareas.crear(titulo: 'pagar la luz', venceEn: _lima(12, 18, 9));
    await tareas.crear(titulo: 'renovar el DNI', venceEn: _lima(12, 15, 18));
    await tareas.crear(titulo: 'leer el capítulo 3');
    await tareas.crear(titulo: 'comprar regalo', venceEn: _lima(12, 19, 12));
    eventos = [
      _evento('Reunión con Ana', _lima(12, 18, 15), fin: _lima(12, 18, 16)),
      _evento('Gym', _lima(12, 18, 19)),
      _evento(
        'Clase de inglés',
        _lima(12, 1, 18),
        fin: _lima(12, 1, 19, 30),
        regla: const ReglaRecurrencia(
          frecuencia: FrecuenciaRecurrencia.semanal,
          diasSemana: {2},
        ),
      ),
      _evento('Cumpleaños de Leo', _lima(12, 20, 0), todoElDia: true),
    ];
    noches = [
      for (var i = 1; i <= 4; i++)
        NocheSueno(
          noche: DateTime.utc(2026, 12, 17 - i),
          acostado: _lima(12, 17 - i, 23),
          despertado: _lima(12, 17 - i + 1, 5, 30),
        ),
    ];
    sesiones = [
      Sesion(dia: DateTime.utc(2026, 12, 15), titulo: 'Piernas', minutos: 45),
      Sesion(dia: DateTime.utc(2026, 12, 16), titulo: 'Box', minutos: 30),
    ];
    metas = [
      const ResumenMeta(
        id: 'm1',
        titulo: 'Ahorrar para la bici',
        area: AreaMeta.general,
        progreso: 0.6,
        estado: EstadoAvanceMeta.enCamino,
        detalle: 'Te faltan S/ 400',
      ),
      const ResumenMeta(
        id: 'm2',
        titulo: 'Inglés B2',
        area: AreaMeta.general,
        progreso: 0.2,
        estado: EstadoAvanceMeta.atrasada,
        detalle: 'Llevas 1 de 3 clases esta semana',
        siguientePaso: 'Repasar el capítulo 4',
      ),
    ];
    registro = RegistroComandos()
      ..registrarTodos(
        ConsultasDatos(
          tareas: tareas.listar,
          eventos: () async => eventos,
          noches: (desde) async => noches,
          sesiones: (d, h) async => sesiones,
          metas: () async => metas,
        ).comandos(),
      );
  });

  Future<ChatTurno> di(String m) async {
    final t = await registro.despachar(m, _ahora);
    expect(t, isNotNull, reason: 'no reconoció «$m»');
    return t!;
  }

  group('agenda', () {
    test('qué tengo mañana: eventos y tareas', () async {
      final t = await di('¿qué tengo mañana?');
      expect(t.respuesta, contains('2 eventos'));
      expect(t.respuesta, contains('Reunión con Ana a las 3 p. m.'));
      expect(t.respuesta, contains('Gym a las 7 p. m.'));
      expect(t.respuesta, contains('pagar la luz (9 a. m.)'));
      final lista = t.tarjetas.single as TarjetaLista;
      expect(lista.items.length, 3);
    });

    test('hoy sin nada avisa las vencidas', () async {
      final t = await di('que tengo hoy');
      expect(t.respuesta, contains('libre'));
      expect(t.respuesta, contains('1 tarea vencida'));
    });

    test('un día de la semana y la serie que se repite', () async {
      final t = await di('mi agenda del martes');
      expect(t.respuesta, contains('Clase de inglés a las 6 p. m.'));
    });

    test('cómo viene mi semana', () async {
      final t = await di('cómo viene mi semana');
      expect(t.respuesta, contains('Esta semana'));
      expect(t.respuesta, contains('Cumpleaños de Leo'));
      expect(t.respuesta, contains('comprar regalo'));
    });

    test('variación: no repite la misma frase', () async {
      final a = await di('qué tengo el lunes');
      final b = await di('qué tengo el lunes');
      expect(a.respuesta, isNot(b.respuesta));
    });

    test('no se confunde con otras preguntas', () async {
      expect(await registro.despachar('qué tengo que comprar', _ahora), isNull);
      expect(registro.mejor('qué tareas tengo hoy', _ahora), isNull);
    });
  });

  group('cuándo es', () {
    test('un evento', () async {
      final t = await di('¿cuándo es la reunión con Ana?');
      expect(t.respuesta, '«Reunión con Ana» es mañana a las 3 p. m.');
      final card = t.tarjetas.single as TarjetaEvento;
      expect(card.titulo, 'Reunión con Ana');
      expect(card.inicio.hour, 15);
    });

    test('una tarea que vence y otra atrasada', () async {
      expect(
        (await di('cuándo vence pagar la luz')).respuesta,
        '«pagar la luz» vence mañana a las 9 a. m.',
      );
      final dni = await di('cuando vence el dni');
      expect(dni.respuesta, contains('atrasada'));
      final lista = dni.tarjetas.single as TarjetaLista;
      expect(lista.items.single.atrasado, isTrue);
      expect(lista.destino, SeccionMatix.tareas);
    });

    test('la serie da la próxima', () async {
      final t = await di('cuándo es la clase de inglés');
      expect(t.respuesta, contains('el martes 22'));
      expect(t.respuesta, contains('próxima de la serie'));
    });

    test('sin fecha y no encontrado', () async {
      expect(
        (await di('cuándo toca leer el capítulo 3')).respuesta,
        '«leer el capítulo 3» no tiene fecha.',
      );
      expect((await di('cuándo es el matrimonio')).respuesta, contains('No'));
    });

    test('«qué día cae el 25» no es una búsqueda', () async {
      expect(registro.mejor('que dia cae el 25', _ahora), isNull);
    });
  });

  group('estoy libre', () {
    test('a una hora ocupada y a una libre', () async {
      final o = await di('¿estoy libre mañana a las 3?');
      expect(o.respuesta, startsWith('No, mañana a las 3 p. m. tienes'));
      expect(o.respuesta, contains('«Reunión con Ana» de 3 p. m. a 4 p. m.'));
      expect((o.tarjetas.single as TarjetaEvento).titulo, 'Reunión con Ana');
      final l = await di('estoy libre mañana a las 5pm');
      expect(l.respuesta, 'Sí, mañana a las 5 p. m. estás libre.');
    });

    test('una franja y un día entero', () async {
      final t = await di('tengo algo mañana en la noche');
      expect(t.respuesta, startsWith('Sí,'));
      expect(t.respuesta, contains('Gym'));
      final d = await di('estoy libre el domingo');
      expect(d.respuesta, contains('no tienes nada agendado'));
      expect(d.respuesta, contains('«Cumpleaños de Leo» todo el día'));
      final s = await di('estoy libre el sábado');
      expect(s.respuesta, 'Sí, el sábado 19 no tienes nada agendado.');
    });

    test('«tengo algo que hacer» no es agenda', () async {
      expect(registro.mejor('tengo algo que hacer', _ahora), isNull);
    });
  });

  test('sueño: anoche y el promedio', () async {
    final t = await di('cuánto dormí anoche');
    expect(t.respuesta, contains('Anoche dormiste 6 h 30 min.'));
    expect(t.respuesta, contains('4 noches registradas'));
    expect(t.respuesta, anyOf(contains('faltando sueño'), contains('7 horas')));
  });

  test('entreno: la semana y hoy', () async {
    final t = await di('cuánto entrené esta semana');
    expect(t.respuesta, contains('2 veces, 1 h 15 min en total'));
    expect(t.respuesta, contains('ayer: Box (30 min)'));
    expect((await di('ya entrené hoy?')).respuesta, contains('Hoy'));
  });

  test('metas: todas y una por nombre', () async {
    final t = await di('cómo voy con mis metas');
    expect(t.respuesta, contains('2 metas activas'));
    expect(t.respuesta, contains('empujón es «Inglés B2»'));
    final b = await di('cómo va mi meta de la bici');
    expect(b.respuesta, contains('vas en 60 %, al día'));
    expect(b.respuesta, contains('Te faltan S/ 400.'));
  });

  test('las respuestas no traen markdown ni emojis', () async {
    for (final f in [
      'qué tengo mañana',
      'cómo viene mi semana',
      'cuánto dormí',
      'cómo voy con mis metas',
    ]) {
      final r = (await di(f)).respuesta;
      expect(r, isNot(contains('*')));
      expect(r, isNot(contains('#')));
      expect(
        RegExp(r'[\u{1F300}-\u{1FAFF}]', unicode: true).hasMatch(r),
        isFalse,
      );
    }
  });

  test('los tipos usados existen', () {
    expect(Repeticion.values, isNotEmpty);
  });
}
