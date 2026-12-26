import 'package:flutter_test/flutter_test.dart';
import 'package:matix/features/agenda/application/comandos_agenda.dart';
import 'package:matix/features/eventos/data/eventos_repository.dart';
import 'package:matix/features/eventos/domain/evento.dart';
import 'package:matix/features/eventos/domain/recurrencia.dart';
import 'package:matix/features/matix/data/matix_chat_local.dart';
import 'package:matix/features/matix/domain/respuesta_asistente.dart';

import '../asistente/fakes_asistente.dart';

/// Miércoles 16-dic-2026, 10:00 en Lima (pared).
final ahora = DateTime.utc(2026, 12, 16, 10);
DateTime p(int d, int h, [int m = 0]) => DateTime.utc(2026, 12, d, h, m);
DateTime inst(DateTime pared) => pared.add(const Duration(hours: 5));

class MemEventos extends Fake implements EventosRepository {
  final lista = <Evento>[];
  final papelera = <String>{};
  final borradosSoloEsta = <(String, DateTime)>[];
  final ediciones = <(String, Map<String, dynamic>, AlcanceSerie)>[];
  var _n = 0;

  @override
  void Function()? alCambiar;

  @override
  Future<List<Evento>> listar() async =>
      lista.where((e) => !papelera.contains(e.id)).toList();

  @override
  Future<Evento> crear({
    required String titulo,
    String? descripcion,
    required DateTime iniciaEn,
    DateTime? terminaEn,
    bool todoElDia = false,
    String? ubicacion,
    String? cursoId,
    String? proyectoId,
    String? color,
    int? recordatorioOffsetMin,
    ReglaRecurrencia? regla,
  }) async {
    final e = Evento(
      id: 'e${++_n}',
      titulo: titulo,
      iniciaEn: iniciaEn,
      terminaEn: terminaEn,
      todoElDia: todoElDia,
      ubicacion: ubicacion,
      recordatorioOffsetMin: recordatorioOffsetMin,
      regla: regla,
      origen: 'manual',
      creadoEn: DateTime.utc(2026),
      actualizadoEn: DateTime.utc(2026),
    );
    lista.add(e);
    return e;
  }

  @override
  Future<Evento> actualizar(
    String id,
    Map<String, dynamic> cambios, {
    AlcanceSerie alcance = AlcanceSerie.todaSerie,
    DateTime? fecha,
  }) async {
    ediciones.add((id, cambios, alcance));
    final i = lista.indexWhere((e) => e.id == id);
    final e = lista[i];
    DateTime? leer(String k, DateTime? antes) => cambios.containsKey(k)
        ? (cambios[k] == null ? null : DateTime.parse(cambios[k] as String))
        : antes;
    final n = Evento(
      id: e.id,
      titulo: e.titulo,
      iniciaEn: leer('inicia_en', e.iniciaEn)!,
      terminaEn: leer('termina_en', e.terminaEn),
      todoElDia: cambios['todo_el_dia'] as bool? ?? e.todoElDia,
      ubicacion: cambios.containsKey('ubicacion')
          ? cambios['ubicacion'] as String?
          : e.ubicacion,
      recordatorioOffsetMin: cambios.containsKey('recordatorio_offset_min')
          ? cambios['recordatorio_offset_min'] as int?
          : e.recordatorioOffsetMin,
      regla: e.regla,
      origen: e.origen,
      creadoEn: e.creadoEn,
      actualizadoEn: e.actualizadoEn,
    );
    lista[i] = n;
    return n;
  }

  @override
  Future<void> borrar(
    String id, {
    AlcanceSerie alcance = AlcanceSerie.todaSerie,
    DateTime? fecha,
  }) async {
    if (alcance == AlcanceSerie.soloEsta) {
      borradosSoloEsta.add((id, fecha!));
    } else {
      papelera.add(id);
    }
  }

  @override
  Future<Evento> restaurar(String id) async {
    papelera.remove(id);
    return lista.firstWhere((e) => e.id == id);
  }
}

Future<Evento> sembrar(
  MemEventos repo,
  String titulo,
  DateTime inicioPared, {
  ReglaRecurrencia? regla,
}) => repo.crear(
  titulo: titulo,
  iniciaEn: inst(inicioPared),
  terminaEn: inst(inicioPared.add(const Duration(hours: 1))),
  regla: regla,
);

void main() {
  late MemEventos eventos;
  late MemTareas tareas;
  late MatixChatLocal chat;

  setUp(() {
    eventos = MemEventos();
    tareas = MemTareas();
    chat = MatixChatLocal(
      tareas: tareas,
      reloj: () => ahora,
      comandos: ComandosAgenda(eventos: eventos).comandos(),
    );
  });

  Future<dynamic> di(String m) => chat.enviar(historial: const [], mensaje: m);

  test('agenda con tarjeta, aviso por defecto y Deshacer', () async {
    final t = await di('agéndame dentista mañana a las 4pm en Miraflores');
    expect(
      t.respuesta,
      'Listo, agendé «Dentista» mañana a las 4 pm en Miraflores.',
    );
    expect(t.tablasCambiadas, ['eventos']);
    final e = eventos.lista.single;
    expect(e.iniciaEn, inst(p(17, 16)));
    expect(e.ubicacion, 'Miraflores');
    expect(e.recordatorioOffsetMin, 10);
    final tarjeta = t.tarjetas.single as TarjetaEvento;
    expect(tarjeta.inicio, p(17, 16));
    expect(tarjeta.lugar, 'Miraflores');
    expect(await t.deshacer!.ejecutar(), contains('quité'));
    expect(eventos.papelera, {e.id});
  });

  test('hora dudosa: la toma y ofrece el chip que la corrige', () async {
    final t = await di('agenda cita mañana a las 5');
    expect(t.respuesta, contains('¿Era otra hora?'));
    final chip = (t.correcciones as List<ChipCorreccion>).single;
    expect(chip.etiqueta, '5 am');
    final c = await di(chip.mensaje);
    expect(
      c.respuesta,
      'Listo, moví «Cita» para mañana a las 5 am.'.replaceAll('..', '.'),
    );
    expect(eventos.lista.single.iniciaEn, inst(p(17, 5)));
  });

  test('sin fecha pregunta cuándo y agenda con la respuesta', () async {
    final t = await di('agenda dentista');
    expect(t.respuesta, startsWith('¿Para cuándo agendo «Dentista»?'));
    final r = await di('el viernes a las 3pm');
    expect(r.respuesta, contains('agendé «Dentista»'));
    expect(eventos.lista.single.iniciaEn, inst(p(18, 15)));
  });

  test('serie semanal', () async {
    final t = await di('agenda yoga todos los lunes a las 7am');
    expect(
      t.respuesta,
      'Listo, agendé «Yoga» cada lunes a las 7 am.'.replaceAll('..', '.'),
    );
    expect(eventos.lista.single.regla!.diasSemana, {1});
  });

  test('cada 2 semanas: serie con intervalo, sin avisos de primera vez', () async {
    final t = await di('agenda limpieza cada 2 semanas a las 10am');
    expect(t.respuesta, contains('cada 2 semanas'));
    expect(t.respuesta, isNot(contains('primera vez')));
    final regla = eventos.lista.single.regla!;
    expect(regla.frecuencia, FrecuenciaRecurrencia.semanal);
    expect(regla.intervalo, 2);
  });

  test('mover por persona y Deshacer', () async {
    final e = await sembrar(eventos, 'Reunión con Juan', p(18, 15));
    final t = await di('mueve la reunión con Juan al lunes a las 4pm');
    expect(t.respuesta, contains('moví «Reunión con Juan»'));
    expect(eventos.lista.single.iniciaEn, inst(p(21, 16)));
    expect(eventos.lista.single.terminaEn, inst(p(21, 17)));
    await t.deshacer!.ejecutar();
    expect(eventos.lista.single.iniciaEn, e.iniciaEn);
  });

  test('muévelo usa el último evento del que se habló', () async {
    await di('agenda dentista mañana a las 4pm');
    await di('muévelo a las 6pm');
    expect(eventos.lista.single.iniciaEn, inst(p(17, 18)));
  });

  test('cambiar duración', () async {
    await sembrar(eventos, 'Reunión de equipo', p(17, 15));
    final t = await di('que la reunión dure 2 horas');
    expect(t.respuesta, contains('ahora dura 2 horas: de 3 pm a 5 pm'));
    expect(eventos.lista.single.terminaEn, inst(p(17, 17)));
  });

  test('cancelar pide confirmación; «no» lo deja', () async {
    await sembrar(eventos, 'Dentista', p(17, 16));
    final t = await di('cancela lo de mañana');
    expect(t.respuesta, '¿Cancelo «Dentista» de mañana a las 4 pm?');
    expect(t.opciones!.opciones, ['Sí', 'No']);
    expect(eventos.papelera, isEmpty);
    final n = await di('No');
    expect(n.respuesta, 'Listo, lo dejo como estaba.');
    expect(eventos.papelera, isEmpty);
  });

  test('cancelar con «sí» y Deshacer', () async {
    final e = await sembrar(eventos, 'Dentista', p(17, 16));
    await di('cancela el dentista');
    final s = await di('Sí');
    expect(s.respuesta, 'Listo, cancelé «Dentista».');
    expect(eventos.papelera, {e.id});
    await s.deshacer!.ejecutar();
    expect(eventos.papelera, isEmpty);
  });

  test('un «sí» que no responde enseguida no cancela', () async {
    await sembrar(eventos, 'Dentista', p(17, 16));
    await di('cancela el dentista');
    await di('hola');
    await di('sí');
    expect(eventos.papelera, isEmpty);
  });

  test('serie: solo esta vez', () async {
    final s = await sembrar(
      eventos,
      'Yoga',
      p(14, 7),
      regla: const ReglaRecurrencia(frecuencia: FrecuenciaRecurrencia.diaria),
    );
    final t = await di('cancela el yoga de mañana');
    expect(t.opciones!.opciones, contains('Toda la serie'));
    final r = await di('Solo esta vez');
    expect(r.respuesta, contains('cancelé «Yoga» de mañana'));
    expect(eventos.borradosSoloEsta.single.$1, s.id);
    expect(eventos.borradosSoloEsta.single.$2, inst(p(17, 7)));
    expect(eventos.papelera, isEmpty);
  });

  test('varios: pregunta cuál y aplica la elegida', () async {
    await sembrar(eventos, 'Almuerzo con Ana', p(17, 13));
    await sembrar(eventos, 'Dentista', p(17, 16));
    final t = await di('pasa lo de mañana para el viernes');
    expect(t.respuesta, 'Encontré varios. ¿Cuál?');
    await di('2');
    expect(eventos.lista[1].iniciaEn, inst(p(18, 16)));
    expect(eventos.lista[0].iniciaEn, inst(p(17, 13)));
  });

  test('sin evento y sin palabra de evento: sigue Tareas', () async {
    await tareas.crear(titulo: 'comprar pan');
    final t = await di('mueve comprar pan para el viernes a las 4pm');
    expect(t.respuesta, startsWith('Moví «comprar pan»'));
    expect(eventos.ediciones, isEmpty);
  });

  test('evento explícito que no existe: lo dice', () async {
    final t = await di('cancela la reunión con Pedro');
    expect(t.respuesta, startsWith('No encontré ese evento'));
  });

  test('la memoria compartida recuerda el evento', () async {
    await di('agenda dentista mañana a las 4pm');
    final u = chat.memoria.ultimo(ahora: ahora)!;
    expect(u.tipo, 'evento');
    expect(u.titulo, 'Dentista');
    expect(u.fecha, DateTime.utc(2026, 12, 17));
  });

  test('muévelo tras hablar de una tarea es de Tareas', () async {
    await di('agenda dentista mañana a las 4pm');
    await di('crea tarea pagar la luz mañana a las 3pm');
    final t = await di('muévelo para el viernes a las 4pm');
    expect(t.respuesta, isNot(contains('Dentista')));
    expect(eventos.lista.single.iniciaEn, inst(p(17, 16)));
  });

  test('parecido: pregunta «¿Te refieres a...?» y aplica con Sí', () async {
    await sembrar(eventos, 'Reunión con Juan', p(18, 15));
    final t = await di('cancela la reunión con Juam');
    expect(t.respuesta, contains('¿Te refieres a «Reunión con Juan»'));
    expect(t.opciones!.opciones, ['Sí', 'No']);
    final c = await di('Sí');
    expect(c.respuesta, startsWith('¿Cancelo «Reunión con Juan»'));
    await di('Sí');
    expect(eventos.papelera, hasLength(1));
  });

  test('lo de mañana sin eventos queda para Tareas', () async {
    final t = await di('cancela lo de mañana');
    expect(t.respuesta, isNot(startsWith('No encontré ese evento')));
  });

  test(
    'serie recién creada: el chip cambia la hora de toda la serie',
    () async {
      final t = await di('agenda yoga cada lunes a las 7');
      final chip = (t.correcciones as List<ChipCorreccion>).single;
      final c = await di(chip.mensaje);
      expect(c.respuesta, contains('todas las veces'));
      final serie = eventos.lista.single;
      expect(serie.regla, isNotNull);
      expect(eventos.ediciones.single.$3, AlcanceSerie.todaSerie);
    },
  );

  test('mover al día del mes con hora', () async {
    await sembrar(eventos, 'Dentista', p(17, 16));
    await di('mueve el dentista para el 22 a las 10am');
    expect(eventos.lista.single.iniciaEn, inst(p(22, 10)));
  });
}
