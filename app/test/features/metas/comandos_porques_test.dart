// Datos inventados: nada de lo que Gian escribe en sus porqués va a tests.
// Dentro del chat completo: anotar un porqué no cae en Plata, Comida ni
// Tareas, y "dame mi motivación" responde lo mismo que Hoy.
import 'package:flutter_test/flutter_test.dart';
import 'package:matix/features/finanzas/application/finanzas_chat.dart';
import 'package:matix/features/matix/data/matix_chat_local.dart';
import 'package:matix/features/matix/data/matix_chat_repository.dart';
import 'package:matix/features/metas/application/comandos_porques.dart';
import 'package:matix/features/metas/domain/motivacion.dart';
import 'package:matix/features/nutricion/application/nutricion_chat.dart';

import '../asistente/fakes_asistente.dart';

final _ahora = DateTime.utc(2026, 12, 16, 10);

void main() {
  late MatixChatLocal chat;
  late List<Porque> guardados;
  late MemMovs movs;
  late MemTareas tareas;

  setUp(() {
    guardados = [];
    movs = MemMovs();
    tareas = MemTareas();
    chat = MatixChatLocal(
      tareas: tareas,
      reloj: () => _ahora,
      extensiones: [
        FinanzasChat(
          movimientos: movs,
          catalogo: MemCat(),
          planificacion: MemPlan(),
          hoy: () => DateTime(2026, 12, 16),
        ),
        NutricionChat(
          repo: MemNutricion(),
          relojUtc: () => DateTime.utc(2026, 12, 16, 15),
        ),
      ],
      comandos: ComandosPorques(
        crear: (o) async {
          final p = Porque(
            id: 'p${guardados.length}',
            texto: o.texto,
            tipo: o.tipo,
            sobrePlata: o.sobrePlata,
          );
          guardados.add(p);
          return p;
        },
        borrar: (id) async => guardados.removeWhere((p) => p.id == id),
        listar: () async => List.of(guardados),
        hoy: () => DateTime.utc(2026, 12, 16),
      ).comandos(),
    );
  });

  Future<ChatTurno> di(String m) =>
      chat.enviar(historial: const [], mensaje: m);

  test('por qué quiero el dinero: se guarda, no es un gasto', () async {
    final t = await di('Por qué quiero el dinero: para ayudar a Ana');
    expect(t.tablasCambiadas, ['porques']);
    expect(guardados.single.texto, 'Para ayudar a Ana');
    expect(guardados.single.sobrePlata, isTrue);
    expect(movs.lista, isEmpty);
    expect(t.respuesta, contains('Mis porqués'));
    expect(t.deshacer, isNotNull);
    await t.deshacer!.ejecutar();
    expect(guardados, isEmpty);
  });

  test('anota una motivación no crea una tarea', () async {
    final t = await di('anota una motivación: hoy sí se puede');
    expect(t.tablasCambiadas, ['porques']);
    expect(guardados.single.tipo, TipoPorque.frase);
    expect(await tareas.listar(), isEmpty);
  });

  test('dame mi motivación: la misma que Hoy', () async {
    await di('anota un porqué: texto de prueba');
    final t = await di('dame mi motivación');
    final hoy = motivacionDelDia(guardados, DateTime.utc(2026, 12, 16));
    expect(t.respuesta, startsWith('${hoy.etiqueta}: ${hoy.texto}'));
    expect(t.respuesta, isNot(contains('*')));
  });

  test('sin porqués, frase del banco e invita a escribir', () async {
    final t = await di('motívame');
    expect(t.respuesta, contains('por qué quiero el dinero'));
  });
}
