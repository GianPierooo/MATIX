// Registro único ComandoMatix (Asistente_Sin_IA.md, fase 1).
import 'package:flutter_test/flutter_test.dart';
import 'package:matix/features/asistente/registro/comando_matix.dart';
import 'package:matix/features/finanzas/application/finanzas_chat.dart';
import 'package:matix/features/matix/data/matix_chat_local.dart';
import 'package:matix/features/matix/data/matix_chat_repository.dart';
import 'package:matix/features/nutricion/application/nutricion_chat.dart';

import 'fakes_asistente.dart';

final _ahora = DateTime.utc(2026, 12, 17, 10);

ChatTurno _t(String s) =>
    ChatTurno(respuesta: s, toolsUsadas: const [], tablasCambiadas: const []);

ComandoMatix _cmd(
  String nombre, {
  int prioridad = 0,
  double puntaje = 1,
  String? grupo,
  Riesgo riesgo = Riesgo.segura,
  HandlerComando? handler,
  bool Function(String)? si,
}) => ComandoMatix(
  nombre: nombre,
  dominio: 'prueba',
  descripcion: nombre,
  riesgo: riesgo,
  reconocer: (m, _) =>
      (si ?? (_) => true)(m) ? Reconocimiento(nombre, puntaje: puntaje) : null,
  handler: handler ?? (r, c) async => _t(nombre),
  prioridad: prioridad,
  grupo: grupo,
);

MatixChatLocal _chat({List<ComandoMatix> comandos = const []}) =>
    MatixChatLocal(
      tareas: MemTareas(),
      reloj: () => _ahora,
      extensiones: [
        FinanzasChat(movimientos: MemMovs(), catalogo: MemCat()),
        NutricionChat(repo: MemNutricion()),
      ],
      comandos: comandos,
    );

void main() {
  group('RegistroComandos', () {
    test('ordena por prioridad, luego puntaje, luego orden de registro', () {
      final r = RegistroComandos()
        ..registrarTodos([
          _cmd('a', prioridad: 1),
          _cmd('b', prioridad: 5, puntaje: 0.5),
          _cmd('c', prioridad: 5, puntaje: 0.9),
          _cmd('d', prioridad: 5, puntaje: 0.9),
        ]);
      expect(r.candidatos('x', _ahora).map((c) => c.comando.nombre), [
        'c',
        'd',
        'b',
        'a',
      ]);
    });

    test('nombres duplicados y conectar a uno inexistente fallan', () {
      final r = RegistroComandos()..registrar(_cmd('a'));
      expect(() => r.registrar(_cmd('a')), throwsArgumentError);
      expect(() => r.conectar('zz', (_, _) async => null), throwsArgumentError);
    });

    test(
      'si un handler declina, sigue el siguiente; su grupo no se repite',
      () async {
        var llamadasGrupo = 0;
        Future<ChatTurno?> declina(Reconocimiento r, ContextoComando c) async {
          llamadasGrupo++;
          return null;
        }

        final r = RegistroComandos()
          ..registrarTodos([
            _cmd('g1', prioridad: 9, grupo: 'g', handler: declina),
            _cmd('g2', prioridad: 8, grupo: 'g', handler: declina),
            _cmd('otro', prioridad: 1),
          ]);
        final t = await r.despachar('x', _ahora);
        expect(t!.respuesta, 'otro');
        expect(llamadasGrupo, 1);
      },
    );

    test('un reconocedor que revienta no tumba nada', () async {
      final r = RegistroComandos()
        ..registrar(
          ComandoMatix(
            nombre: 'roto',
            dominio: 'prueba',
            descripcion: 'roto',
            riesgo: Riesgo.segura,
            reconocer: (_, _) => throw StateError('x'),
          ),
        )
        ..registrar(_cmd('bien'));
      expect((await r.despachar('x', _ahora))!.respuesta, 'bien');
    });

    test('lo prohibido nunca se ejecuta', () async {
      var ejecutado = false;
      final r = RegistroComandos()
        ..registrar(
          _cmd(
            'peligro',
            riesgo: Riesgo.prohibida,
            handler: (_, _) async {
              ejecutado = true;
              return _t('hecho');
            },
          ),
        );
      final t = await r.despachar('x', _ahora);
      expect(t!.respuesta, RegistroComandos.textoProhibido);
      expect(ejecutado, isFalse);
    });

    test('conectar reemplaza el handler', () async {
      final r = RegistroComandos()..registrar(_cmd('a'));
      r.conectar('a', (_, _) async => _t('nuevo'));
      expect((await r.despachar('x', _ahora))!.respuesta, 'nuevo');
    });
  });

  group('el chat local usa el registro', () {
    test('declara tareas, apuntes, plata y comida con riesgo', () {
      final r = _chat().registro;
      for (final n in [
        'plata_registrar',
        'plata_borrar_ultimo',
        'comida_registrar',
        'saludo',
        'crear_tarea',
        'crear_apunte',
        'consultar_tareas',
        'completar_tarea',
        'mover_tarea',
        'borrar_tarea',
        'restaurar_tarea',
        'aclarar_meridiano',
      ]) {
        expect(r.existe(n), isTrue, reason: n);
        expect(r.get(n)!.handler, isNotNull, reason: n);
      }
      expect(r.get('borrar_tarea')!.riesgo, Riesgo.consecuente);
      expect(r.get('plata_borrar_ultimo')!.riesgo, Riesgo.consecuente);
      expect(r.get('crear_tarea')!.riesgo, Riesgo.segura);
    });

    test('cada ejemplo lo reconoce su propio comando como el mejor', () {
      final r = _chat().registro;
      for (final c in r.comandos) {
        for (final e in c.ejemplos) {
          expect(r.mejor(e, _ahora)?.comando.nombre, c.nombre, reason: e);
        }
      }
    });

    test('otra área se suma con comandos: y gana a tareas', () async {
      final chat = _chat(
        comandos: [
          _cmd(
            'crear_evento',
            prioridad: 500,
            si: (m) => m.contains('agéndame'),
          ),
        ],
      );
      final t = await chat.enviar(
        historial: const [],
        mensaje: 'agéndame dentista el lunes a las 10am',
      );
      expect(t.respuesta, 'crear_evento');
      final otra = await chat.enviar(
        historial: const [],
        mensaje: 'crea tarea pagar el agua',
      );
      expect(otra.toolsUsadas, ['crear_tarea']);
    });

    test('reconocer de plata y comida es puro y en orden', () {
      expect(FinanzasChat.reconocer('qué me toca pagar'), 'plata_por_pagar');
      expect(FinanzasChat.reconocer('gasté 15 en taxi'), 'plata_registrar');
      expect(
        FinanzasChat.reconocer('borra el último gasto'),
        'plata_borrar_ultimo',
      );
      expect(FinanzasChat.reconocer('crea tarea X'), isNull);
      expect(NutricionChat.reconocer('tomé 2 vasos de agua'), 'comida_agua');
      expect(NutricionChat.reconocer('crea tarea X'), isNull);
    });
  });
}
