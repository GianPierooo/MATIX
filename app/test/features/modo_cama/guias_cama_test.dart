// Lo nuevo para dormir: respirar, aflojar el cuerpo, relatos, la rutina de
// corrido, el sonido por voz y cómo cambia la pantalla según la hora.
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:matix/core/sonido/ambientes.dart';
import 'package:matix/features/modo_cama/application/ambientes_cama.dart';
import 'package:matix/features/modo_cama/application/conversacion_cama.dart';
import 'package:matix/features/modo_cama/domain/guias_cama.dart';
import 'package:matix/features/modo_cama/domain/pantalla_cama.dart';
import 'package:matix/features/modo_cama/domain/ruta_cama.dart';
import 'package:matix/features/modo_cama/domain/sonido_dicho.dart';
import 'package:matix/features/modo_cama/domain/sueno_cama.dart';

import 'fakes_cama.dart';

final _noche = DateTime(2026, 12, 28, 22, 30);
final _madrugada = DateTime(2026, 12, 29, 3, 10);

class _Mundo {
  _Mundo(List<Object> cola, {this.esperar}) {
    oido = FakeOido(voz, cola);
    c = ConversacionCama(
      PuertosCama(
        oido: oido,
        voz: voz,
        preguntar: (d) async {
          preguntas.add(d);
          return const RespuestaCama('Va.');
        },
        meVoyADormir: () async => dormidas++,
        guardarCierre: (_, _) async {},
        anotar: (_) async {},
        recordar: (x) async =>
            RecordadoCama('Comprar pan', deshacer: () async {}),
        sueno: () async => const SuenoCama(),
        vibrar: vibras.add,
        reloj: () => DateTime.utc(2026, 12, 29, 3, 30), // 10:30 pm en Lima
        sonido: (s) async {
          sonidos.add(s);
          return 'Lluvia.';
        },
        turnoRelato: () async => 1,
        resumenManana: () async => 'Mañana lo primero es Clase, a las 9 am.',
        esperar: esperar ?? (d) async => silencios.add(d),
      ),
      respiro: Duration.zero,
    );
    c.estado.addListener(() => fases.add(c.estado.value));
  }

  final voz = FakeVoz();
  late final FakeOido oido;
  late final ConversacionCama c;
  final Future<void> Function(Duration)? esperar;
  final preguntas = <String>[];
  final sonidos = <SonidoDicho>[];
  final silencios = <Duration>[];
  final vibras = <Vibra>[];
  final fases = <EstadoCama>[];
  int dormidas = 0;
}

void main() {
  group('lo que entiende', () {
    void va(String d, RutaCama t, {GuiaCama? guia, DateTime? a}) {
      final r = rutaCama(d, a ?? _noche);
      expect((r.tipo, r.guia), (t, guia), reason: d);
    }

    test('guías', () {
      for (final d in [
        'Respira conmigo',
        'respiremos',
        'quiero respirar un rato',
        'oye Matix, ayúdame a respirar',
        'hagamos una respiración',
      ]) {
        va(d, RutaCama.guia, guia: GuiaCama.respirar);
      }
      for (final d in ['relájame', 'ayúdame a relajarme', 'relaja mi cuerpo']) {
        va(d, RutaCama.guia, guia: GuiaCama.cuerpo);
      }
      for (final d in [
        'Cuéntame algo',
        'cuéntame un cuento para dormir',
        'cuéntame otra historia porfa',
        'un cuento',
      ]) {
        va(d, RutaCama.guia, guia: GuiaCama.relato);
      }
      for (final d in [
        'no puedo dormir',
        'todavía no me duermo pe',
        'no tengo sueño',
      ]) {
        va(d, RutaCama.desvelo);
      }
      va('ayúdame a dormir', RutaCama.rutina);
      va('rutina de noche', RutaCama.rutina);
      va('me desperté', RutaCama.desvelo, a: _madrugada);
    });

    test('lo que se parece y no es', () {
      for (final d in [
        'cuéntame qué tengo mañana',
        'cuánto gasté en el cuento de Ana',
        'me cuesta respirar',
        'tengo cita para relajarme mañana a las 5',
        'qué historia tengo pendiente',
      ]) {
        final t = rutaCama(d, _noche).tipo;
        expect(
          t,
          isNot(anyOf(RutaCama.guia, RutaCama.desvelo, RutaCama.rutina)),
          reason: d,
        );
      }
      // De día "me desperté" sigue yendo al asistente, que lo anota.
      va('me desperté', RutaCama.asistente, a: DateTime(2026, 12, 29, 7));
    });

    test('sonidos', () {
      SonidoDicho? s(String d) => rutaCama(d, _noche).sonido;
      expect(s('pon lluvia'), (clave: 'lluvia', apagar: false, minutos: null));
      expect(s('ponme el sonido del mar'), (
        clave: 'mar',
        apagar: false,
        minutos: null,
      ));
      expect(s('pon grillos por media hora')?.minutos, 30);
      expect(s('pon la lluvia toda la noche')?.minutos, 600);
      expect(s('pon el ventilador')?.clave, 'marron');
      expect(s('pon un sonido')?.clave, 'lluvia');
      expect(s('apaga el sonido')?.apagar, isTrue);
      expect(s('quita la lluvia porfa')?.apagar, isTrue);
      expect(s('apaga la lluvia en quince minutos'), (
        clave: null,
        apagar: false,
        minutos: 15,
      ));
      for (final d in [
        'pon comprar pan en mi lista',
        'va a haber lluvia mañana',
        'apaga la alarma',
        'pon la alarma a las 6',
        'quita la tarea del mar',
        'viaje al mar el sábado',
      ]) {
        expect(s(d), isNull, reason: d);
      }
      expect(temporizadorPara(20), Temporizador.min30);
      expect(temporizadorPara(600), Temporizador.nochEntera);
    });
  });

  group('las guías', () {
    test(
      'respirar: 2 minutos, con voz solo al inicio, y queda a oscuras',
      () async {
        final m = _Mundo([const OidoTexto('respira conmigo')]);
        await m.c.tocar();
        final total = m.silencios.fold(Duration.zero, (a, b) => a + b);
        expect(total, const Duration(minutes: 2));
        expect(m.vibras.where((v) => v == Vibra.toma), hasLength(12));
        expect(m.voz.dichos.where((d) => d == 'Toma aire'), hasLength(3));
        expect(m.fases.any((e) => e.inhala == true), isTrue);
        expect(m.fases.any((e) => e.inhala == false), isTrue);
        expect(m.c.estado.value.oscuro, isTrue);
        expect(m.c.estado.value.fase, FaseCama.reposo);
        expect(m.oido.limites, hasLength(1), reason: 'no vuelve a escuchar');
        expect(m.dormidas, 0, reason: 'solo lo anota si lo dices');
      },
    );

    test('un toque la corta de verdad', () async {
      final paso = Completer<void>();
      final m = _Mundo([], esperar: (_) => paso.future);
      final va = m.c.pedir('cuéntame algo');
      await Future<void>.delayed(const Duration(milliseconds: 5));
      expect(m.c.estado.value.fase, FaseCama.guia);
      await m.c.tocar();
      expect(m.c.estado.value.fase, FaseCama.reposo);
      expect(m.c.estado.value.matix, kAyudaCama);
      paso.complete();
      await va;
      expect(m.voz.dichos, hasLength(1), reason: 'no siguió contando');
      expect(m.c.estado.value.oscuro, isFalse);
    });

    test('no puedo dormir: ofrece tres y entiende cuál', () async {
      for (final (dicho, primera) in [
        ('lo segundo', kGuiaCuerpo.first.voz),
        ('cuéntame algo pe', kRelatos[1].lineas.first),
        ('ya', 'Sigue a Matix. Toma aire cuando crece.'),
      ]) {
        final m = _Mundo([
          const OidoTexto('no puedo dormir'),
          OidoTexto(dicho),
        ]);
        await m.c.tocar();
        expect(m.voz.dichos.take(2), [kOfreceGuia, primera], reason: dicho);
      }
      final no = _Mundo([
        const OidoTexto('no puedo dormir'),
        const OidoTexto('no'),
      ]);
      await no.c.tocar();
      expect(no.voz.dichos.last, 'Va. Aquí estoy.');
      expect(no.preguntas, isEmpty);
    });

    test(
      'ayúdame a dormir: mañana, anotar, buenas noches y respirar',
      () async {
        final m = _Mundo([
          const OidoTexto('ayúdame a dormir'),
          const OidoTexto('acuérdame de comprar pan'),
          const OidoTexto('eso es todo'),
        ]);
        await m.c.tocar();
        expect(m.voz.dichos.first, startsWith('Mañana lo primero es Clase'));
        expect(m.voz.dichos[1], startsWith('Anotado: Comprar pan'));
        expect(m.dormidas, 1);
        expect(m.voz.dichos, contains('Toma aire'));
        expect(m.c.estado.value.oscuro, isTrue);
        expect(m.c.yaDormia, isTrue);
      },
    );

    test(
      'en la rutina, buenas noches en medio no lo anota dos veces',
      () async {
        final m = _Mundo([
          const OidoTexto('ayúdame a dormir'),
          const OidoTexto('no'),
        ]);
        await m.c.tocar();
        expect(m.dormidas, 1);
        expect(m.preguntas, isEmpty);
      },
    );

    test('el sonido se pone sin pasar por el asistente', () async {
      final m = _Mundo([const OidoTexto('pon lluvia')]);
      await m.c.tocar();
      expect(m.sonidos.single.clave, 'lluvia');
      expect(m.preguntas, isEmpty);
      expect(m.voz.dichos, ['Lluvia.']);
    });

    test('los relatos rotan sin repetir', () {
      final t = {for (var i = 0; i < kRelatos.length; i++) relatoDe(i).titulo};
      expect(t, hasLength(kRelatos.length));
    });
  });

  test('te escucho solo sale con el micrófono abierto', () async {
    final m = _Mundo([const OidoTexto('gracias')]);
    await m.c.tocar();
    final f = m.fases.map((e) => e.fase).toList();
    expect(
      f.indexOf(FaseCama.abriendo),
      lessThan(f.indexOf(FaseCama.escuchando)),
    );
  });

  group('según la hora', () {
    final dormir = DateTime.utc(2026, 12, 29, 3); // 10 pm
    final alarma = DateTime.utc(2026, 12, 29, 11); // 6 am
    MomentoCama en(DateTime utc, {bool ya = false}) => momentoCama(
      ahora: utc,
      hora: utc.subtract(const Duration(hours: 5)).hour,
      yaDormia: ya,
      dormir: dormir,
      alarma: alarma,
    );

    test('la noche avanza', () {
      expect(en(DateTime.utc(2026, 12, 29, 1)), MomentoCama.temprano);
      expect(en(DateTime.utc(2026, 12, 29, 2, 20)), MomentoCama.cerca);
      expect(en(DateTime.utc(2026, 12, 29, 3, 20)), MomentoCama.tarde);
      expect(en(DateTime.utc(2026, 12, 29, 8)), MomentoCama.madrugada);
      expect(en(DateTime.utc(2026, 12, 29, 10, 30)), MomentoCama.madrugada);
      expect(en(DateTime.utc(2026, 12, 29, 11, 5)), MomentoCama.manana);
      expect(
        en(DateTime.utc(2026, 12, 29, 3, 40), ya: true),
        MomentoCama.madrugada,
      );
    });

    test('lo que dice y lo que ofrece', () {
      final a = DateTime.utc(2026, 12, 29, 2, 40);
      expect(
        saludoCama(MomentoCama.cerca, dormir: dormir, ahora: a),
        startsWith('Te quedan 20 minutos.'),
      );
      expect(faltaCorta(const Duration(minutes: 70)), '1 hora y 10');
      expect(
        ofrecerCama(
          MomentoCama.madrugada,
          yaDormia: true,
          aprendidas: const ['x'],
        ),
        isNot(contains('x')),
      );
    });

    test('a la mañana siguiente ya no manda a dormir', () {
      final s = SuenoCama(horaDormir: dormir, alarma: alarma);
      expect(s.pasada(DateTime.utc(2026, 12, 29, 4)), isTrue);
      expect(s.pasada(DateTime.utc(2026, 12, 29, 12)), isFalse);
    });

    test('la luna va de 7 pm a 7 am', () {
      expect(avanceNoche(DateTime(2026, 1, 1, 19)), 0);
      expect(avanceNoche(DateTime(2026, 1, 1, 1)), .5);
      expect(avanceNoche(DateTime(2026, 1, 1, 12)), isNull);
    });
  });
}
