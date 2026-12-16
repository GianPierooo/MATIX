// Chat local sin IA (Plan_Sin_Servidor 1.4/1.5): crear, consultar, completar,
// mover, borrar y restaurar tareas por texto o voz, sin adivinar.
import 'package:flutter_test/flutter_test.dart';
import 'package:matix/core/comandos/fechas_es.dart' as fechas;
import 'package:matix/features/atajos/data/atajos_repository.dart';
import 'package:matix/features/atajos/domain/atajo.dart';
import 'package:matix/features/matix/data/matix_chat_local.dart';
import 'package:matix/features/matix/data/matix_chat_repository.dart';
import 'package:matix/features/matix/domain/respuesta_asistente.dart';
import 'package:matix/features/matix/providers/navegacion_matix_provider.dart';
import 'package:matix/features/tareas/data/tareas_repository.dart';
import 'package:matix/features/tareas/domain/ordenes_tareas.dart';
import 'package:matix/features/tareas/domain/tarea.dart';

/// Repo en memoria con el comportamiento de la base (papelera, repetición).
class _MemTareas implements TareasRepository {
  final Map<String, Tarea> filas = {};
  final Set<String> papelera = {};
  int _n = 0;

  Tarea _nueva(String titulo, {DateTime? vence, Repeticion? rep}) {
    final id = 't${++_n}';
    final t = Tarea(
      id: id,
      titulo: titulo,
      venceEn: vence,
      repeticion: rep,
      creadaEn: DateTime.utc(2026),
      actualizadaEn: DateTime.utc(2026),
    );
    filas[id] = t;
    return t;
  }

  @override
  Future<List<Tarea>> listar() async =>
      filas.values.where((t) => !papelera.contains(t.id)).toList();

  @override
  Future<List<Tarea>> listarPapelera() async =>
      filas.values.where((t) => papelera.contains(t.id)).toList();

  @override
  Future<Tarea> crear({
    required String titulo,
    String? nota,
    DateTime? venceEn,
    Prioridad prioridad = Prioridad.media,
    String? categoriaId,
    String? cursoId,
    String? proyectoId,
    Repeticion? repeticion,
    DateTime? recordarEn,
  }) async => _nueva(titulo, vence: venceEn, rep: repeticion);

  @override
  Future<Tarea> marcarCompletada(String id, {required bool completada}) async {
    final t = filas[id]!;
    filas[id] = _con(t, completada: completada);
    return filas[id]!;
  }

  @override
  Future<Tarea> actualizar(String id, Map<String, dynamic> cambios) async {
    final v = cambios['vence_en'] as String?;
    filas[id] = _con(filas[id]!, venceEn: v == null ? null : DateTime.parse(v));
    return filas[id]!;
  }

  @override
  Future<void> borrar(String id) async => papelera.add(id);

  @override
  Future<Tarea> restaurar(String id) async {
    papelera.remove(id);
    return filas[id]!;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Tarea _con(Tarea t, {bool? completada, DateTime? venceEn}) => Tarea(
  id: t.id,
  titulo: t.titulo,
  venceEn: venceEn ?? t.venceEn,
  repeticion: t.repeticion,
  completada: completada ?? t.completada,
  creadaEn: t.creadaEn,
  actualizadaEn: t.actualizadaEn,
);

void main() {
  // Jueves 2-jul-2026 10:00 en Lima.
  final ahora = DateTime.utc(2026, 7, 2, 10);
  late _MemTareas mem;
  late MatixChatLocal chat;
  final apuntes = <String>[];

  setUp(() {
    mem = _MemTareas();
    apuntes.clear();
    chat = MatixChatLocal(
      tareas: mem,
      crearApunte: (t) async {
        apuntes.add(t);
        return null;
      },
      reloj: () => ahora,
    );
  });

  Future<String> decir(String m) async =>
      (await chat.enviar(historial: const [], mensaje: m)).respuesta;

  test('crea una tarea con fecha y la confirma en hora de Lima', () async {
    final r = await decir('recuérdame llamar al banco mañana a las 3pm');
    expect(r, 'Listo, anoté «llamar al banco» para mañana a las 3 p. m.');
    final t = mem.filas.values.single;
    expect(t.titulo, 'llamar al banco');
    // 15:00 en Lima = 20:00 UTC
    expect(t.venceEn!.toUtc(), DateTime.utc(2026, 7, 3, 20));
  });

  test('dice qué guardó para Lo guardé así', () async {
    final turno = await chat.enviar(
      historial: const [],
      mensaje: 'recuérdame llamar al banco mañana a las 3pm',
    );
    final g = turno.guardado!;
    expect(g.tipo, 'tarea');
    expect(g.id, mem.filas.values.single.id);
    expect(g.resumen, 'llamar al banco · mañana a las 3 p. m.');
  });

  test(
    'hora sin a. m./p. m.: elige la razonable y deja la otra en un chip',
    () async {
      final turno = await chat.enviar(
        historial: const [],
        mensaje: 'crea tarea estudiar cálculo mañana a las 5',
      );
      expect(
        turno.respuesta,
        'Listo, anoté «estudiar cálculo» para mañana a las 5 p. m.',
      );
      expect(mem.filas['t1']!.venceEn!.toUtc(), DateTime.utc(2026, 7, 3, 22));
      final chip = turno.correcciones.single;
      expect(chip.etiqueta, '5 a. m.');
      // Tocar el chip manda su frase: la tarea pasa a las 5 a. m.
      expect(await decir(chip.mensaje), startsWith('Moví «estudiar cálculo»'));
      expect(mem.filas['t1']!.venceEn!.toUtc(), DateTime.utc(2026, 7, 3, 10));
    },
  );

  test('consulta las pendientes de hoy', () async {
    mem._nueva(
      'pagar la luz',
      vence: fechas.limaAInstante(DateTime.utc(2026, 7, 2, 18)),
    );
    mem._nueva(
      'otra semana',
      vence: fechas.limaAInstante(DateTime.utc(2026, 7, 9, 9)),
    );
    expect(
      await decir('qué tareas tengo hoy'),
      'Tienes 1 tarea para hoy: pagar la luz.',
    );
  });

  test('completa por título; si hay varias, pide elegir', () async {
    mem._nueva('Pagar la luz');
    mem._nueva('Comprar pan');
    expect(
      await decir('completa la tarea pagar la luz'),
      'Hecho: «Pagar la luz».',
    );
    expect(mem.filas['t1']!.completada, isTrue);

    mem._nueva('Comprar pan integral');
    final t = await chat.enviar(
      historial: const [],
      mensaje: 'ya hice comprar',
    );
    expect(t.respuesta, 'Encontré varias. ¿Cuál?');
    expect(await decir('2'), 'Hecho: «Comprar pan integral».');
  });

  test('mueve de fecha, borra a la papelera y restaura', () async {
    mem._nueva('Dentista');
    expect(
      await decir('mueve la tarea dentista para el viernes a las 4pm'),
      'Moví «Dentista» para mañana a las 4 p. m.',
    );
    expect(mem.filas['t1']!.venceEn!.toUtc(), DateTime.utc(2026, 7, 3, 21));
    // Borrar es consecuente: primero confirma y no toca nada.
    expect(
      await decir('borra la tarea dentista'),
      '¿Mando «Dentista» a la papelera?',
    );
    expect(mem.papelera, isEmpty);
    expect(await decir('sí'), startsWith('Mandé «Dentista» a la papelera.'));
    expect(mem.papelera, {'t1'});
    expect(
      await decir('restaura la tarea dentista'),
      'Listo, «Dentista» volvió a tus tareas.',
    );
    expect(mem.papelera, isEmpty);
  });

  test('anota va a apuntes; lo que no entiende lo dice claro', () async {
    expect(
      await decir('anota: idea del bot'),
      'Guardé el apunte «idea del bot».',
    );
    expect(apuntes, ['idea del bot']);
    expect(await decir('explícame las matrices'), MatixChatLocal.ayuda);
    expect(
      await decir('completa la tarea inexistente'),
      startsWith('No encontré «inexistente»'),
    );
  });

  test(
    'la consulta trae una tarjeta con la lista (Pregúntale a Matix)',
    () async {
      mem._nueva(
        'pagar la luz',
        vence: fechas.limaAInstante(DateTime.utc(2026, 7, 2, 18)),
      );
      mem._nueva(
        'llamar a Juan',
        vence: fechas.limaAInstante(DateTime.utc(2026, 7, 1, 9)),
      );
      final turno = await chat.enviar(
        historial: const [],
        mensaje: 'mis pendientes',
      );
      final lista = turno.tarjetas.single as TarjetaLista;
      expect(lista.destino, SeccionMatix.tareas);
      expect(lista.items.map((i) => i.texto), [
        'llamar a Juan',
        'pagar la luz',
      ]);
      expect(lista.items.first.atrasado, isTrue);
      expect(lista.items.last.atrasado, isFalse);
      expect(lista.items.last.detalle, 'hoy a las 6 p. m.');
      expect(lista.resto, 0);
      expect(turno.noEntendido, isFalse);
    },
  );

  test('la lista muestra 6 y cuenta el resto', () async {
    for (var i = 0; i < 9; i++) {
      mem._nueva('tarea $i');
    }
    final turno = await chat.enviar(
      historial: const [],
      mensaje: 'mis pendientes',
    );
    final lista = turno.tarjetas.single as TarjetaLista;
    expect(lista.items, hasLength(MatixChatLocal.maxItemsLista));
    expect(lista.resto, 3);
  });

  test('lo que no entiende lo marca como no entendido', () async {
    final t = await chat.enviar(
      historial: const [],
      mensaje: 'explícame las matrices',
    );
    expect(t.noEntendido, isTrue);
  });

  group('ordenes_tareas', () {
    test('detecta órdenes y no adivina', () {
      expect(
        detectarOrdenTarea('marca pagar la luz como hecha', ahora)!.consulta,
        'pagar la luz',
      );
      expect(
        detectarOrdenTarea('Terminé el informe', ahora)!.accion,
        AccionTarea.completar,
      );
      final mover = detectarOrdenTarea('pasa el dentista al lunes', ahora)!;
      expect(mover.consulta, 'dentista');
      expect(fechas.isoPared(mover.nuevaFecha!), '2026-07-06T09:00:00');
      expect(
        detectarOrdenTarea('mueve el dentista más tarde', ahora)!.fechaAmbigua,
        isTrue,
      );
      expect(detectarOrdenTarea('cambia el color', ahora), isNull);
      expect(detectarOrdenTarea('hola', ahora), isNull);
    });

    test('fraseFecha en peruano', () {
      expect(
        fraseFecha(DateTime.utc(2026, 7, 2, 13), ahora),
        'hoy a la 1 p. m.',
      );
      expect(
        fraseFecha(DateTime.utc(2026, 7, 10, 9, 30), ahora),
        'el viernes 10 de julio a las 9:30 a. m.',
      );
    });
  });

  group('atajos aprendidos (sin IA)', () {
    late _RemotoMem remoto;
    late _AlmacenMem almacen;
    late MatixChatLocal conAtajos;

    MatixChatLocal nuevoChat() => MatixChatLocal(
      tareas: mem,
      crearApunte: (t) async {
        apuntes.add(t);
        return null;
      },
      reloj: () => ahora,
      atajos: AtajosRepository(remoto: remoto, almacen: almacen),
    );

    setUp(() {
      remoto = _RemotoMem();
      almacen = _AlmacenMem();
      conAtajos = nuevoChat();
    });

    Future<ChatTurno> di(String m) =>
        conAtajos.enviar(historial: const [], mensaje: m);

    test('lo que no entiende lo pregunta con opciones', () async {
      final t = await di('lo de la luz');
      expect(t.respuesta, contains('No entendí'));
      expect(t.opciones!.opciones, MatixChatLocal.opcionesAprender);
    });

    test(
      'elegir "crear tarea" la crea y la recuerda (también en Supabase)',
      () async {
        await di('lo de la luz');
        final t = await di(MatixChatLocal.opcionTarea);
        expect(t.respuesta, contains('La próxima vez'));
        expect(mem.filas.values.single.titulo, 'lo de la luz');
        expect(remoto.filas['lo de la luz']!.comando, Atajo.cmdCrearTarea);

        // La próxima vez: directo, sin preguntar (y con otra puntuación).
        final otra = await di('¡Lo de la LUZ!');
        expect(otra.opciones, isNull);
        expect(mem.filas.length, 2);
      },
    );

    test('con otra frase: aprende la equivalente y la reevalúa', () async {
      await di('que hay pa hoy');
      await di('4'); // "Te lo digo con otra frase"
      final t = await di('qué tareas tengo hoy');
      expect(t.respuesta, contains('No tienes tareas pendientes'));
      expect(
        remoto.filas['que hay pa hoy']!.parametros['frase'],
        'qué tareas tengo hoy',
      );
      final otra = await di('Qué hay pa hoy?');
      expect(otra.respuesta, contains('No tienes tareas pendientes'));
    });

    test('"nada" no guarda nada', () async {
      await di('blablabla');
      final t = await di('nada');
      expect(t.respuesta, contains('no guardo'));
      expect(remoto.filas, isEmpty);
    });

    test('offline: guarda local, lo usa y lo sube al volver la red', () async {
      remoto.caido = true;
      await di('lo de siempre');
      await di(MatixChatLocal.opcionApunte);
      expect(remoto.filas, isEmpty);
      // Otra instancia (app reabierta) lo lee de la copia local.
      conAtajos = nuevoChat();
      await di('lo de siempre');
      expect(apuntes, ['lo de siempre', 'lo de siempre']);
      remoto.caido = false;
      final repo = AtajosRepository(remoto: remoto, almacen: almacen);
      final lista = await repo.listar();
      expect(lista.single.usos, 1);
      expect(remoto.filas['lo de siempre']!.comando, Atajo.cmdCrearApunte);
      await repo.borrar('lo de siempre');
      expect(remoto.filas, isEmpty);
      expect(await repo.buscar('lo de siempre'), isNull);
    });
  });

  test('normalizarFrase quita tildes, signos y espacios de más', () {
    expect(normalizarFrase("  ¿Qué hay  pa' HOY?"), 'que hay pa hoy');
  });
}

class _RemotoMem implements AtajosRemoto {
  final Map<String, Atajo> filas = {};
  bool caido = false;

  void _red() {
    if (caido) throw Exception('sin red');
  }

  @override
  Future<List<Atajo>> listar() async {
    _red();
    return filas.values.toList();
  }

  @override
  Future<void> upsert(Atajo a) async {
    _red();
    filas[a.frase] = a;
  }

  @override
  Future<void> borrar(String frase) async {
    _red();
    filas.remove(frase);
  }
}

class _AlmacenMem implements AtajosAlmacen {
  final Map<String, String> datos = {};
  @override
  Future<String?> leer(String clave) async => datos[clave];
  @override
  Future<void> escribir(String clave, String valor) async =>
      datos[clave] = valor;
}
