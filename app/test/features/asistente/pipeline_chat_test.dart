// Fase 2 del asistente sin IA dentro del chat: normalizar, compuestos,
// empates, referencias, búsqueda difusa, confirmar lo consecuente y Deshacer.
import 'package:flutter_test/flutter_test.dart';
import 'package:matix/features/asistente/registro/comando_matix.dart';
import 'package:matix/features/finanzas/application/finanzas_chat.dart';
import 'package:matix/features/matix/data/matix_chat_local.dart';
import 'package:matix/features/matix/data/matix_chat_repository.dart';
import 'package:matix/features/nutricion/application/nutricion_chat.dart';
import 'package:matix/features/tareas/domain/tarea.dart';

import 'fakes_asistente.dart';

/// Jueves 17-dic-2026, 10:00 en Lima (pared).
final _ahora = DateTime.utc(2026, 12, 17, 10);

void main() {
  late MemTareas tareas;
  late MemMovs movs;
  late MatixChatLocal chat;

  Future<void> armar({List<ComandoMatix> comandos = const []}) async {
    tareas = MemTareas();
    movs = MemMovs();
    await tareas.crear(
      titulo: 'pagar la luz',
      venceEn: DateTime.utc(2026, 12, 18, 14), // mañana 9am Lima
    );
    await tareas.crear(titulo: 'llamar al dentista');
    await tareas.crear(
      titulo: 'regalo para Juan',
      venceEn: DateTime.utc(2026, 12, 20, 14),
    );
    chat = MatixChatLocal(
      tareas: tareas,
      reloj: () => _ahora,
      crearApunte: (t) async => 'a1',
      extensiones: [
        FinanzasChat(
          movimientos: movs,
          catalogo: MemCat(),
          planificacion: MemPlan(),
          hoy: () => DateTime(2026, 12, 17),
        ),
        NutricionChat(
          repo: MemNutricion(),
          relojUtc: () => DateTime.utc(2026, 12, 17, 15),
        ),
      ],
      comandos: comandos,
    );
  }

  Future<ChatTurno> di(String m) =>
      chat.enviar(historial: const [], mensaje: m);
  Iterable<String> titulos() => tareas.filas.values.map((t) => t.titulo);

  setUp(armar);

  group('normalizar', () {
    test('quita el llamado y la cortesía', () async {
      final t = await di('Oye Matix, crea tarea comprar focos porfa');
      expect(t.toolsUsadas, ['crear_tarea']);
      expect(titulos(), contains('comprar focos'));
    });

    test('números en palabras y jerga en plata', () async {
      final t = await di('gasté veinte lucas en taxi');
      expect(t.toolsUsadas, ['crear_movimiento']);
      expect(movs.lista.single.monto, 20);
    });

    test('hora hablada', () async {
      final t = await di(
        'recuérdame sacar la basura mañana a las ocho y media pm',
      );
      expect(t.respuesta, contains('8:30 p. m.'));
    });
  });

  group('compuestos', () {
    test('dos pedidos de áreas distintas en una frase', () async {
      final t = await di(
        'recuérdame comprar pilas mañana y gasté 15 en almuerzo con yape',
      );
      expect(t.toolsUsadas, ['crear_tarea', 'crear_movimiento']);
      expect(titulos(), contains('comprar pilas'));
      expect(movs.lista, hasLength(1));
    });

    test('no corta lo que no son dos pedidos', () async {
      final t = await di('crea tarea comprar pan y leche');
      expect(titulos(), contains('comprar pan y leche'));
      expect(t.toolsUsadas, ['crear_tarea']);
    });
  });

  group('referencias', () {
    test('«muévelo» usa la última tarea creada', () async {
      await di('crea tarea revisar el informe');
      final t = await di('muévelo para el viernes a las 4pm');
      expect(t.toolsUsadas, ['editar_tarea']);
      expect(t.respuesta, contains('revisar el informe'));
    });

    test('«muévelo a las 6» sin a. m./p. m. mueve y deja el chip', () async {
      await di('crea tarea revisar el informe');
      final t = await di('muévelo a las 6');
      expect(t.toolsUsadas, ['editar_tarea']);
      expect(t.respuesta, contains('6 p. m.'));
      expect(t.correcciones.single.etiqueta, contains('6 a. m.'));
      final r = await di(t.correcciones.single.mensaje);
      expect(r.toolsUsadas, ['editar_tarea']);
      expect(r.respuesta, contains('6 a. m.'));
    });

    test('«complétalo» y «bórralo» con confirmación', () async {
      await di('crea tarea lavar el carro');
      expect((await di('complétalo')).toolsUsadas, ['completar_tarea']);
      await di('crea tarea lavar la moto');
      final b = await di('bórralo');
      expect(b.opciones!.opciones, ['Sí', 'No']);
      expect((await di('sí')).toolsUsadas, ['eliminar_tarea']);
    });

    test('sin nada nombrado antes, pregunta cuál', () async {
      final t = await di('bórralo');
      expect(t.respuesta, contains('¿Cuál tarea?'));
    });

    test('«cancela lo de mañana» y «completa lo de Juan»', () async {
      final c = await di('cancela lo de mañana');
      expect(c.respuesta, contains('pagar la luz'));
      expect(c.opciones!.opciones, ['Sí', 'No']);
      expect((await di('no')).respuesta, contains('no toco nada'));
      final j = await di('completa lo de Juan');
      expect(j.toolsUsadas, ['completar_tarea']);
      expect(j.respuesta, contains('regalo para Juan'));
    });
  });

  group('búsqueda difusa y confirmación', () {
    test('con un error de tipeo confirma antes', () async {
      final t = await di('completa la tarea dentsta');
      expect(t.respuesta, contains('¿Te refieres a «llamar al dentista»?'));
      expect((await di('sí')).toolsUsadas, ['completar_tarea']);
    });

    test('borrar siempre pide un toque', () async {
      final t = await di('borra la tarea llamar al dentista');
      expect(t.toolsUsadas, isEmpty);
      expect(titulos(), contains('llamar al dentista'));
      final s = await di('sí');
      expect(s.toolsUsadas, ['eliminar_tarea']);
      expect(s.deshacer, isNotNull);
    });
  });

  group('Deshacer', () {
    test('crear, completar y mover se deshacen', () async {
      final c = await di('crea tarea pagar el agua');
      expect(await c.deshacer!.ejecutar(), contains('quité'));
      final h = await di('completa la tarea pagar la luz');
      expect(await h.deshacer!.ejecutar(), contains('sigue pendiente'));
      expect(
        tareas.filas.values
            .firstWhere((t) => t.titulo == 'pagar la luz')
            .completada,
        isFalse,
      );
    });
  });

  group('empates', () {
    test('dos áreas igual de seguras: pregunta con opciones', () async {
      ComandoMatix cmd(String nombre, String dominio) => ComandoMatix(
        nombre: nombre,
        dominio: dominio,
        descripcion: 'Hacer $nombre',
        riesgo: Riesgo.segura,
        reconocer: (m, _) => m.contains('zeta') ? Reconocimiento(nombre) : null,
        handler: (r, c) async => ChatTurno(
          respuesta: 'hice $nombre',
          toolsUsadas: [nombre],
          tablasCambiadas: const [],
        ),
        prioridad: 500,
      );
      await armar(comandos: [cmd('uno', 'a'), cmd('dos', 'b')]);
      final t = await di('zeta');
      expect(t.opciones!.opciones, ['Hacer uno', 'Hacer dos']);
      expect((await di('2')).respuesta, 'hice dos');
    });
  });

  group('fechas ampliadas (fase 3)', () {
    test('«en 2 horas» crea con hora exacta', () async {
      final t = await di('recuérdame sacar la ropa en 2 horas');
      expect(t.toolsUsadas, ['crear_tarea']);
      expect(titulos(), contains('sacar la ropa'));
      expect(t.correcciones, isEmpty);
    });

    test('«el finde» va al sábado y ofrece el domingo', () async {
      final t = await di('crea tarea lavar el carro el finde');
      expect(t.toolsUsadas, ['crear_tarea']);
      expect(t.respuesta, contains('sábado'));
      expect(t.correcciones.single.etiqueta, contains('domingo'));
    });

    test('repetición: «cada lunes» crea una tarea semanal', () async {
      final t = await di('recuérdame regar las plantas cada lunes');
      expect(t.toolsUsadas, ['crear_tarea']);
      expect(t.respuesta, contains('Se repite cada lunes'));
      final tarea = tareas.filas.values.firstWhere(
        (x) => x.titulo == 'regar las plantas',
      );
      expect(tarea.repeticion, Repeticion.semanal);
    });

    test('repetición que no entra en una tarea: lo dice claro', () async {
      final t = await di('recuérdame ir al gym los martes y jueves a las 7');
      expect(t.toolsUsadas, ['crear_tarea']);
      expect(t.respuesta, contains('agéndalo como evento'));
    });

    test('«de la mañana» justo después corrige la hora supuesta', () async {
      final t = await di('recuérdame llamar a mamá mañana a las 5');
      expect(t.respuesta, contains('5 p. m.'));
      final r = await di('no, de la mañana');
      expect(r.toolsUsadas, ['editar_tarea']);
      expect(r.respuesta, contains('5 a. m.'));
    });

    test('sin título no inventa una tarea', () async {
      final t = await di('crea una tarea para mañana a las 7');
      expect(titulos(), isNot(contains('para mañana a las 7')));
      expect(t.toolsUsadas, isEmpty);
    });
  });
}
