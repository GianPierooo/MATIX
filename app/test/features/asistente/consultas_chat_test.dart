// Fase 4 dentro del chat completo: las preguntas no chocan con la Agenda
// (agendar, mover, cancelar), Plata, Comida ni Tareas.
import 'package:flutter_test/flutter_test.dart';
import 'package:matix/features/agenda/application/comandos_agenda.dart';
import 'package:matix/features/asistente/consultas/consultas_datos.dart';
import 'package:matix/features/asistente/utilidades/utilidades_asistente.dart';
import 'package:matix/features/finanzas/application/finanzas_chat.dart';
import 'package:matix/features/matix/data/matix_chat_local.dart';
import 'package:matix/features/matix/data/matix_chat_repository.dart';
import 'package:matix/features/nutricion/application/nutricion_chat.dart';

import '../agenda/comandos_agenda_test.dart' show MemEventos;
import 'fakes_asistente.dart';

/// Miércoles 16-dic-2026, 10:00 en Lima (pared).
final _ahora = DateTime.utc(2026, 12, 16, 10);

void main() {
  late MatixChatLocal chat;

  setUp(() async {
    final tareas = MemTareas();
    final eventos = MemEventos();
    await tareas.crear(
      titulo: 'pagar la luz',
      venceEn: DateTime.utc(2026, 12, 17, 14),
    );
    chat = MatixChatLocal(
      tareas: tareas,
      reloj: () => _ahora,
      extensiones: [
        FinanzasChat(
          movimientos: MemMovs(),
          catalogo: MemCat(),
          planificacion: MemPlan(),
          hoy: () => DateTime(2026, 12, 16),
        ),
        NutricionChat(
          repo: MemNutricion(),
          relojUtc: () => DateTime.utc(2026, 12, 16, 15),
        ),
      ],
      comandos: [
        ...ComandosAgenda(eventos: eventos).comandos(),
        ...ConsultasDatos(
          tareas: tareas.listar,
          eventos: eventos.listar,
        ).comandos(),
        ...UtilidadesAsistente(
          obtener: (u) async => {
            'rates': {'USD': 1, 'PEN': 3.75},
          },
        ).comandos(),
      ],
    );
  });

  Future<ChatTurno> di(String m) =>
      chat.enviar(historial: const [], mensaje: m);

  test('agendar y luego preguntar por el día y por la hora', () async {
    final a = await di('agéndame dentista mañana a las 4pm');
    expect(a.tablasCambiadas, ['eventos']);
    final q = await di('qué tengo mañana');
    expect(q.respuesta, contains('Dentista a las 4 p. m.'));
    expect(q.respuesta, contains('pagar la luz'));
    expect(
      (await di('estoy libre mañana a las 4pm')).respuesta,
      startsWith('No,'),
    );
    expect(
      (await di('cuándo es el dentista')).respuesta,
      '«Dentista» es mañana a las 4 p. m.',
    );
  });

  test('las demás áreas siguen igual', () async {
    expect(
      (await di('gasté 15 en almuerzo con yape')).tablasCambiadas,
      contains('movimientos'),
    );
    expect((await di('qué tareas tengo hoy')).toolsUsadas, [
      'consultar_tareas',
    ]);
    expect((await di('crea tarea comprar focos')).toolsUsadas, ['crear_tarea']);
  });

  test('utilidades sin choques con Plata, Consultas ni Tareas', () async {
    expect((await di('qué día cae navidad')).respuesta, contains('viernes'));
    expect(
      (await di('cuánto es el 15% de 230')).respuesta,
      'El 15 % de 230 es 34.5.',
    );
    expect(
      (await di('a cuánto está el dólar')).respuesta,
      startsWith('El dólar está en S/ 3.750.'),
    );
    expect((await di('qué hora es')).respuesta, contains('10 a. m.'));
    // Lo de siempre gana a Wikipedia.
    expect(
      (await di('qué tengo mañana')).respuesta,
      isNot(contains('Wikipedia')),
    );
  });
}
