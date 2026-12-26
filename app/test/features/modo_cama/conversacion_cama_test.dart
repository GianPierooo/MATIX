import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:matix/core/sonido/reglas_sonido.dart' show EstadoVoz;
import 'package:matix/features/modo_cama/application/conversacion_cama.dart';
import 'package:matix/features/modo_cama/application/puertos_cama.dart';

import 'fakes_cama.dart';

class Banco {
  Banco(List<Object> cola, {this.responder}) {
    voz = FakeVoz();
    oido = FakeOido(voz, cola);
  }

  late final FakeVoz voz;
  late final FakeOido oido;
  final RespuestaCama Function(String)? responder;
  final preguntas = <String>[];
  final anotadas = <String>[];
  int dormir = 0;
  ({List<String> cosas, String? nota})? cierre;

  late final c = ConversacionCama(
    PuertosCama(
      oido: oido,
      voz: voz,
      preguntar: (d) async {
        preguntas.add(d);
        return (responder ?? (_) => const RespuestaCama('Listo.'))(d);
      },
      meVoyADormir: () async => dormir++,
      guardarCierre: (cosas, nota) async => cierre = (cosas: cosas, nota: nota),
      anotar: (d) async => anotadas.add(d),
    ),
    respiro: Duration.zero,
  );
}

void main() {
  test('silencio al empezar: lo dice en pantalla, sin hablar', () async {
    final b = Banco([const OidoTexto('')]);
    await b.c.tocar();
    expect(b.c.estado.value.fase, FaseCama.reposo);
    expect(b.c.estado.value.matix, kNoOi);
    expect(b.voz.dichos, isEmpty);
    expect(b.preguntas, isEmpty);
  });

  test('sin permiso de micrófono: lo dice y no insiste', () async {
    final b = Banco([const OidoSinPermiso()]);
    await b.c.tocar();
    expect(b.voz.dichos, [kSinPermiso]);
    expect(b.oido.limites, hasLength(1));
    expect(b.c.estado.value.fase, FaseCama.reposo);
  });

  test('error de voz: lo dice y queda en reposo', () async {
    final b = Banco([const OidoError()]);
    await b.c.tocar();
    expect(b.voz.dichos, [kErrorVoz]);
    expect(b.c.estado.value.fase, FaseCama.reposo);
  });

  test('sin internet: lo dice con calma y no reabre el micrófono', () async {
    final b = Banco([
      const OidoTexto('qué clima hace'),
    ], responder: (_) => const RespuestaCama('', sinRed: true));
    await b.c.tocar();
    expect(b.voz.dichos, [kSinRed]);
    expect(b.oido.limites, hasLength(1));
  });

  test('si el asistente falla, responde algo útil', () async {
    final b = Banco([const OidoTexto('qué tengo mañana')]);
    final c = ConversacionCama(
      PuertosCama(
        oido: b.oido,
        voz: b.voz,
        preguntar: (_) async => throw StateError('x'),
        meVoyADormir: () async {},
        guardarCierre: (_, _) async {},
        anotar: (_) async {},
      ),
      respiro: Duration.zero,
    );
    await c.tocar();
    expect(b.voz.dichos, [kErrorMatix]);
  });

  test(
    'responde, reabre el micrófono unos segundos y el silencio corta',
    () async {
      final b = Banco(
        [const OidoTexto('qué tengo mañana'), const OidoTexto('')],
        responder: (_) => const RespuestaCama('Mañana a las 9 tienes Flambo.'),
      );
      await b.c.tocar();
      expect(b.preguntas, ['qué tengo mañana']);
      expect(b.voz.dichos, ['Mañana a las 9 tienes Flambo.']);
      expect(b.oido.limites, [kEscuchaPrimera, kEscuchaSigue]);
      expect(b.c.estado.value.fase, FaseCama.reposo);
      expect(b.c.estado.value.matix, 'Mañana a las 9 tienes Flambo.');
      expect(b.oido.escuchoMientrasHablaba, isFalse);
    },
  );

  test('"gracias" y "eso es todo" cierran', () async {
    for (final f in ['gracias', 'Eso es todo.', 'ok gracias matix']) {
      final b = Banco([const OidoTexto('qué hora es'), OidoTexto(f)]);
      await b.c.tocar();
      expect(b.preguntas, ['qué hora es'], reason: f);
      expect(b.voz.dichos.last, startsWith('Listo.'), reason: f);
      expect(b.oido.limites, hasLength(2), reason: f);
    }
  });

  test(
    'un toque a media escucha corta y no se atiende lo que llegue',
    () async {
      final pendiente = Completer<Oido>();
      final b = Banco([pendiente]);
      final conversa = b.c.tocar();
      await Future<void>.delayed(Duration.zero);
      expect(b.c.estado.value.fase, FaseCama.escuchando);
      await b.c.tocar(); // segundo toque: corta
      expect(b.oido.cancelados, 1);
      expect(b.c.estado.value.fase, FaseCama.reposo);
      pendiente.complete(const OidoTexto('anota comprar pan'));
      await conversa;
      expect(b.preguntas, isEmpty);
      expect(b.voz.dichos, isEmpty);
    },
  );

  test('"sí" y "no" a la confirmación van al asistente de siempre', () async {
    for (final r in ['sí', 'no']) {
      final b = Banco(
        [
          const OidoTexto('debo 50 soles a Juan'),
          OidoTexto(r),
          const OidoTexto(''),
        ],
        responder: (d) => d == r
            ? RespuestaCama(r == 'sí' ? 'Guardado.' : 'Ok, no lo guardo.')
            : const RespuestaCama(
                'Le debes S/ 50 a Juan. ¿Lo guardo?',
                esperaRespuesta: true,
              ),
      );
      await b.c.tocar();
      expect(b.preguntas, ['debo 50 soles a Juan', r]);
      expect(b.voz.dichos.last, r == 'sí' ? 'Guardado.' : 'Ok, no lo guardo.');
      // "sí"/"no" no se aprenden.
      expect(b.anotadas, ['debo 50 soles a Juan']);
    }
  });

  test('"me voy a dormir" registra la noche y oscurece', () async {
    final b = Banco([const OidoTexto('Matix, me voy a dormir')]);
    await b.c.tocar();
    expect(b.dormir, 1);
    expect(b.preguntas, isEmpty);
    expect(b.voz.dichos, ['Anotado. Mañana no tienes alarma. Que descanses.']);
    expect(b.c.estado.value.oscuro, isTrue);
    expect(b.oido.limites, hasLength(1));
    b.c.despertar();
    expect(b.c.estado.value.oscuro, isFalse);
  });

  test('cierre del día hablado: guarda con "sí"', () async {
    final b = Banco([
      const OidoTexto('hagamos el cierre del día'),
      const OidoTexto('avancé la tesis, fui al gym y cociné'),
      const OidoTexto('nada'),
      const OidoTexto('sí'),
    ]);
    await b.c.tocar();
    expect(b.cierre?.cosas, ['Avancé la tesis', 'Fui al gym', 'Cociné']);
    expect(b.cierre?.nota, isNull);
    expect(b.voz.dichos.last, startsWith('Guardado'));
    expect(b.preguntas, isEmpty);
  });

  test('cierre del día: si no entiende el sí o no, no guarda', () async {
    final b = Banco([
      const OidoTexto('cierre del día'),
      const OidoTexto('estudié'),
      const OidoTexto('mañana llamar al banco'),
      const OidoTexto('mmm'),
      const OidoTexto('quizás'),
    ]);
    await b.c.tocar();
    expect(b.cierre, isNull);
    expect(b.voz.dichos.last, contains('no lo guardé'));
  });

  test('cierre del día: con "no" no guarda', () async {
    final b = Banco([
      const OidoTexto('cierre del día'),
      const OidoTexto('estudié'),
      const OidoTexto('nada'),
      const OidoTexto('no'),
    ]);
    await b.c.tocar();
    expect(b.cierre, isNull);
    expect(b.voz.dichos.last, 'Ok, no lo guardo.');
  });

  test('una sugerencia tocada se pide sin escuchar primero', () async {
    final b = Banco([const OidoTexto('')]);
    await b.c.pedir('qué tengo mañana');
    expect(b.preguntas, ['qué tengo mañana']);
    expect(b.oido.limites, [kEscuchaSigue]);
  });

  test('nunca más de las vueltas máximas sin un toque', () async {
    final b = Banco([
      for (var i = 0; i < 20; i++) OidoTexto('pregunta número $i'),
    ]);
    await b.c.tocar();
    expect(b.preguntas, hasLength(kMaxVueltas));
  });

  test('el ambiente se calla mientras escucha y vuelve al cerrar', () async {
    final avisos = <EstadoVoz>[];
    final voz = FakeVoz();
    final o = OidoQueCallaAmbiente(
      FakeOido(voz, [const OidoTexto('hola matix')]),
      (v) async => avisos.add(v),
    );
    expect(await o.escuchar(kEscuchaPrimera), isA<OidoTexto>());
    expect(avisos, [EstadoVoz.dictando, EstadoVoz.libre]);
    await o.cancelar();
    expect(avisos.last, EstadoVoz.libre);
  });
}
