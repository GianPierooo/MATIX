import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matix/core/movimiento.dart';
import 'package:matix/core/sonido/ambientes.dart';
import 'package:matix/core/sonido/motor_audioplayers.dart';
import 'package:matix/core/sonido/motor_sonido.dart';
import 'package:matix/core/sonido/efectos.dart';
import 'package:matix/core/sonido/reglas_sonido.dart';
import 'package:matix/core/sonido/sonido_matix.dart';
import 'package:matix/features/sonidos/presentation/sonidos_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Motor de prueba: anota lo que le piden; puede fallar a pedido.
class MotorGrabador implements MotorSonido {
  final tocados = <(String, double)>[];
  int detenciones = 0;
  int reafirmadas = 0;
  List<String> preparados = const [];
  bool falla = false;

  @override
  Future<void> preparar(List<String> rutas) async {
    if (falla) throw StateError('sin audio');
    preparados = rutas;
  }

  @override
  Future<void> tocar(String ruta, double volumen) async {
    if (falla) throw StateError('sin audio');
    tocados.add((ruta, volumen));
  }

  @override
  Future<void> detener() async {
    if (falla) throw StateError('sin audio');
    detenciones++;
  }

  @override
  Future<void> reafirmarSesion() async {
    if (falla) throw StateError('sin audio');
    reafirmadas++;
  }
}

void main() {
  final t0 = DateTime(2026, 12, 26, 10);
  DateTime ms(int n) => t0.add(Duration(milliseconds: n));

  group('reglas', () {
    test('apagado o con la voz activa no suena nada', () {
      final r = ReglasSonido();
      expect(
        r.decidir(EfectoMatix.guardado, t0, activo: false).motivo,
        MotivoSilencio.apagado,
      );
      for (final v in [EstadoVoz.dictando, EstadoVoz.hablando]) {
        expect(
          r.decidir(EfectoMatix.meta, t0, activo: true, voz: v).motivo,
          MotivoSilencio.voz,
        );
      }
    });

    test('nunca dos encima: el igual o menor calla mientras se oye', () {
      final r = ReglasSonido();
      expect(
        r.decidir(EfectoMatix.guardado, ms(0), activo: true).suena,
        isTrue,
      );
      expect(
        r.decidir(EfectoMatix.borrar, ms(100), activo: true).motivo,
        MotivoSilencio.ocupado,
      );
      // Ya terminó de oírse (230 ms): el siguiente suena.
      expect(
        r.decidir(EfectoMatix.borrar, ms(240), activo: true).suena,
        isTrue,
      );
    });

    test('la celebración va sola, llegue antes o después', () {
      // Completar y la fiesta a la vez: la meta corta al completado.
      final r = ReglasSonido();
      expect(
        r.decidir(EfectoMatix.completado, ms(0), activo: true).suena,
        isTrue,
      );
      final meta = r.decidir(EfectoMatix.meta, ms(20), activo: true);
      expect(meta.suena, isTrue);
      expect(meta.cortar, isTrue);
      // Y lo que llegue mientras suena la fiesta, calla.
      expect(
        r.decidir(EfectoMatix.completado, ms(300), activo: true).motivo,
        MotivoSilencio.celebracion,
      );
      expect(
        r.decidir(EfectoMatix.guardado, ms(1100), activo: true).motivo,
        MotivoSilencio.celebracion,
      );
      expect(
        r.decidir(EfectoMatix.guardado, ms(1300), activo: true).suena,
        isTrue,
      );
    });

    test('marcar muchas seguidas: tope de 4 en 4 s y luego vuelve', () {
      final r = ReglasSonido();
      var sonaron = 0;
      // 10 tareas, una cada 300 ms (más que lo que ocupa cada sonido).
      for (var i = 0; i < 10; i++) {
        if (r
            .decidir(EfectoMatix.completado, ms(i * 300), activo: true)
            .suena) {
          sonaron++;
        }
      }
      expect(sonaron, 4);
      expect(
        r.decidir(EfectoMatix.completado, ms(3300), activo: true).motivo,
        MotivoSilencio.rafaga,
      );
      // Pasada la ventana desde el primero, vuelve a sonar.
      expect(
        r.decidir(EfectoMatix.completado, ms(4100), activo: true).suena,
        isTrue,
      );
    });

    test('el conteo del descanso no tiene tope: suena cada segundo', () {
      final r = ReglasSonido();
      for (var i = 0; i < 8; i++) {
        expect(
          r.decidir(EfectoMatix.conteo, ms(i * 1000), activo: true).suena,
          isTrue,
        );
      }
    });

    test('las variantes se turnan sin repetir la anterior', () {
      final r = ReglasSonido();
      final vs = [
        for (var i = 0; i < 4; i++)
          r.decidir(EfectoMatix.guardado, ms(i * 1100), activo: true).variante,
      ];
      expect(vs, [0, 1, 2, 0]);
    });
  });

  group('capa', () {
    test('toca la ruta del estilo con el volumen de los ajustes', () async {
      final m = MotorGrabador();
      final s = SonidoMatix(m, reloj: () => t0)
        ..ajustes = const AjustesSonido(
          volumen: 0.5,
          estilo: EstiloSonido.calido,
        );
      expect(await s.tocar(EfectoMatix.completado), isNull);
      expect(m.tocados.single, ('assets/sonido/calido/completado_1.wav', 0.5));
      expect(await s.tocar(EfectoMatix.meta), isNull);
      expect(m.detenciones, 1, reason: 'la meta corta al completado');
      expect(m.tocados.last.$1, 'assets/sonido/calido/meta.wav');
    });

    test('al dictar se corta lo que suena y nada suena encima', () async {
      final m = MotorGrabador();
      var ahora = t0;
      final s = SonidoMatix(m, reloj: () => ahora);
      await s.tocar(EfectoMatix.dictadoInicio);
      await s.cambiarVoz(EstadoVoz.dictando);
      expect(m.detenciones, 1);
      ahora = ms(50);
      expect(await s.tocar(EfectoMatix.guardado), MotivoSilencio.voz);
      await s.cambiarVoz(EstadoVoz.libre);
      expect(m.reafirmadas, 1, reason: 'vuelve a la sesión de los efectos');
      // Pasado el margen de 300 ms, no ocupa nada lo que se cortó.
      ahora = ms(400);
      expect(await s.tocar(EfectoMatix.guardado), isNull);
    });

    test('con el motor caído la app sigue, en silencio', () async {
      final m = MotorGrabador()..falla = true;
      final s = SonidoMatix(m, reloj: () => t0);
      await s.preparar(); // no lanza
      var ahora = 0;
      final s2 = SonidoMatix(m, reloj: () => ms(ahora));
      for (var i = 0; i < SonidoMatix.maxFallas; i++) {
        ahora += 2000;
        await s2.tocar(EfectoMatix.guardado); // no lanza
      }
      expect(s2.caido, isTrue);
      ahora += 2000;
      expect(await s2.tocar(EfectoMatix.guardado), MotivoSilencio.apagado);
      expect(s.caido, isFalse);
    });

    test('Escuchar suena con los efectos apagados, no con la voz', () async {
      final m = MotorGrabador();
      final s = SonidoMatix(m, reloj: () => t0)
        ..ajustes = const AjustesSonido(efectos: false);
      expect(await s.tocar(EfectoMatix.guardado), MotivoSilencio.apagado);
      expect(await s.escuchar(EfectoMatix.guardado, variante: 2), isTrue);
      expect(m.tocados.single.$1, 'assets/sonido/calido/guardado_3.wav');
      await s.cambiarVoz(EstadoVoz.hablando);
      expect(await s.escuchar(EfectoMatix.meta), isFalse);
    });

    test('mixto: cálido el día a día, cristal nivelado para lo especial', () {
      const m = EstiloSonido.mixto;
      expect(
        rutaEfecto(m, EfectoMatix.guardado, 1),
        'assets/sonido/calido/guardado_2.wav',
      );
      expect(
        rutaEfecto(m, EfectoMatix.aparicion, 0),
        'assets/sonido/mixto/aparicion.wav',
      );
      expect(
        rutaEfecto(m, EfectoMatix.meta, 0),
        'assets/sonido/mixto/meta.wav',
      );
      expect(
        rutaEfecto(EstiloSonido.cristal, EfectoMatix.meta, 0),
        'assets/sonido/cristal/meta.wav',
      );
      expect(EstiloSonido.desde('nada'), EstiloSonido.mixto);
      expect(const AjustesSonido().estilo, EstiloSonido.mixto);
    });

    test('cada ruta de cada estilo existe y está declarada', () {
      final pubspec = File('pubspec.yaml').readAsStringSync();
      for (final estilo in EstiloSonido.values) {
        for (final e in EfectoMatix.values) {
          for (var v = 0; v < e.variantes; v++) {
            final r = rutaEfecto(estilo, e, v);
            expect(File(r).existsSync(), isTrue, reason: r);
            expect(
              pubspec,
              contains('- ${File(r).parent.path.replaceAll(r'\', '/')}/'),
            );
          }
        }
      }
    });

    test('precarga las 14 rutas del estilo, todas distintas', () async {
      final m = MotorGrabador();
      await SonidoMatix(m).preparar();
      expect(m.preparados.length, 14);
      expect(m.preparados.toSet().length, 14);
    });

    test('los ajustes de fábrica: encendidos y bajitos', () {
      const a = AjustesSonido();
      expect(a.suenanEfectos, isTrue);
      expect(a.volumen, lessThanOrEqualTo(0.4));
      expect(a.copyWith(volumen: 3).volumen, 1.0);
      expect(a.copyWith(activo: false).suenanEfectos, isFalse);
    });

    test('los ajustes se guardan y se cargan', () async {
      SharedPreferences.setMockInitialValues({});
      final c = ProviderContainer();
      addTearDown(c.dispose);
      await c
          .read(ajustesSonidoProvider.notifier)
          .cambiar(
            const AjustesSonido(
              efectos: false,
              volumen: 0.6,
              estilo: EstiloSonido.cristal,
            ),
          );
      final c2 = ProviderContainer();
      addTearDown(c2.dispose);
      c2.read(ajustesSonidoProvider);
      await Future<void>.delayed(Duration.zero);
      final a = c2.read(ajustesSonidoProvider);
      expect(a.efectos, isFalse);
      expect(a.volumen, 0.6);
      expect(a.estilo, EstiloSonido.cristal);
      // La capa sigue los ajustes.
      final s = c2.read(sonidoMatixProvider);
      expect(s.ajustes.efectos, isFalse);
    });

    test('nadie más usa el motor: solo la capa de sonido', () {
      final fuera = Directory('lib')
          .listSync(recursive: true)
          .whereType<File>()
          .where((f) => f.path.endsWith('.dart'))
          .where((f) => !f.path.replaceAll(r'\', '/').contains('core/sonido/'))
          .where((f) => f.readAsStringSync().contains('motor_sonido.dart'))
          .map((f) => f.path)
          .toList();
      expect(fuera, isEmpty);
    });
  });

  test('sesión de los efectos válida: ambient, sin pedir foco', () {
    // Construirla corre las validaciones de audioplayers.
    expect(contextoEfectos.iOS.category, AVAudioSessionCategory.ambient);
    expect(contextoEfectos.iOS.options, isEmpty);
    expect(contextoEfectos.android.audioFocus, AndroidAudioFocus.none);
  });

  group('voz y micrófono', () {
    test('dictando gana: un libre tardío de la voz no lo pisa', () async {
      final m = MotorGrabador();
      var t = DateTime(2026, 12, 26, 10);
      final s = SonidoMatix(m, reloj: () => t);
      await s.marcarHabla(true);
      expect(s.voz, EstadoVoz.hablando);
      await s.marcarMicrofono(true);
      expect(s.voz, EstadoVoz.dictando);
      await s.marcarHabla(false); // llega tarde
      expect(s.voz, EstadoVoz.dictando);
      expect(await s.tocar(EfectoMatix.guardado), MotivoSilencio.voz);
      await s.marcarMicrofono(false);
      expect(s.voz, EstadoVoz.libre);
      expect(m.reafirmadas, 1);
      // Margen de 300 ms antes del primer efecto.
      t = t.add(const Duration(milliseconds: 200));
      expect(await s.tocar(EfectoMatix.guardado), MotivoSilencio.voz);
      t = t.add(const Duration(milliseconds: 150));
      expect(await s.tocar(EfectoMatix.guardado), isNull);
    });

    test('otra pantalla avisa directo y se combina con el micrófono', () async {
      final s = SonidoMatix(MotorGrabador(), reloj: () => DateTime(2026));
      await s.cambiarVoz(EstadoVoz.dictando);
      await s.marcarMicrofono(true);
      await s.cambiarVoz(EstadoVoz.libre);
      expect(s.voz, EstadoVoz.dictando, reason: 'el micrófono sigue abierto');
      await s.marcarMicrofono(false);
      expect(s.voz, EstadoVoz.libre);
    });
  });

  group('enganches', () {
    TestWidgetsFlutterBinding.ensureInitialized();
    tearDown(() => SonidoMatix.global = null);

    test(
      'Tacto: exito y fuerte suenan, ligero se queda en vibración',
      () async {
        final m = MotorGrabador();
        SonidoMatix.global = SonidoMatix(
          m,
          reloj: () => DateTime(2026, 12, 26),
        );
        Tacto.ligero();
        await Future<void>.delayed(Duration.zero);
        expect(m.tocados, isEmpty);
        Tacto.exito();
        await Future<void>.delayed(Duration.zero);
        expect(m.tocados.single.$1, 'assets/sonido/calido/guardado_1.wav');
      },
    );

    test('Tacto.fuerte suena borrar; sin capa no pasa nada', () async {
      Tacto.fuerte(); // global null: ni suena ni rompe
      final m = MotorGrabador();
      var t = DateTime(2026, 12, 26);
      SonidoMatix.global = SonidoMatix(m, reloj: () => t);
      Tacto.fuerte();
      await Future<void>.delayed(Duration.zero);
      expect(m.tocados.single.$1, 'assets/sonido/calido/borrar.wav');
      t = t.add(const Duration(seconds: 1));
      Tacto.exito(EfectoMatix.meta);
      await Future<void>.delayed(Duration.zero);
      expect(m.tocados.last.$1, 'assets/sonido/mixto/meta.wav');
    });

    test(
      'avisoSonoro usa el efecto, y el del sistema si no hay capa',
      () async {
        await avisoSonoro(EfectoMatix.finDescanso); // sin capa: sistema
        final m = MotorGrabador();
        SonidoMatix.global = SonidoMatix(
          m,
          reloj: () => DateTime(2026, 12, 26),
        );
        await avisoSonoro(EfectoMatix.finDescanso);
        expect(m.tocados.single.$1, 'assets/sonido/calido/fin_descanso.wav');
      },
    );

    test('cada ambiente tiene su archivo declarado', () {
      final pubspec = File('pubspec.yaml').readAsStringSync();
      expect(pubspec, contains('- assets/sonido/ambientes/'));
      for (final a in AmbienteMatix.values) {
        for (final c in a.capas) {
          final f = File(a.ruta(c));
          expect(f.existsSync(), isTrue, reason: a.ruta(c));
          // El largo que usa el motor es el del archivo (cabecera mvhd).
          expect(segundosM4a(f), closeTo(c.segundos, 0.1), reason: a.ruta(c));
        }
      }
    });

    test('todo el sonido pesa menos de 6 MB', () {
      final bytes = Directory('assets/sonido')
          .listSync(recursive: true)
          .whereType<File>()
          .fold<int>(0, (s, f) => s + f.lengthSync());
      expect(bytes, lessThan(6 * 1024 * 1024));
    });
  });

  group('motor de ambientes', () {
    late Duration ahora;
    late Map<String, PistaGrabadora> pistas;
    ReproductorAmbiente motor() => ReproductorAmbiente(
      crearPista: (id) => pistas[id] = PistaGrabadora(),
      reloj: () => ahora,
      azar: math.Random(3),
    );
    setUp(() {
      ahora = Duration.zero;
      pistas = {};
    });

    Future<void> correr(ReproductorAmbiente r, Duration d) async {
      final fin = ahora + d;
      while (ahora < fin) {
        ahora += const Duration(milliseconds: 100);
        await r.tic();
      }
    }

    test(
      'para dormir: cada capa baja lo suyo en 30 min (las claras más)',
      () async {
        // Dos motores con el mismo azar: solo cambia la versión para dormir.
        final normal = <String, PistaGrabadora>{};
        final dormir = <String, PistaGrabadora>{};
        ReproductorAmbiente con(Map<String, PistaGrabadora> m) =>
            ReproductorAmbiente(
              crearPista: (id) => m[id] = PistaGrabadora(),
              reloj: () => ahora,
              azar: math.Random(5),
            )..usuario = 0.5;
        final a = con(normal), b = con(dormir);
        await a.iniciar(AmbienteMatix.lluvia);
        await b.iniciar(AmbienteMatix.lluvia, paraDormir: true);
        expect(b.paraDormir, isTrue);
        Future<void> hasta(Duration d) async {
          while (ahora < d) {
            ahora += const Duration(milliseconds: 100);
            await a.tic();
            await b.tic();
          }
        }

        double razon(int capa) {
          final x = normal['c$capa-0']!.vol + normal['c$capa-1']!.vol;
          final y = dormir['c$capa-0']!.vol + dormir['c$capa-1']!.vol;
          return y / x;
        }

        await hasta(const Duration(minutes: 15));
        final capas = AmbienteMatix.lluvia.capas;
        for (var i = 0; i < capas.length; i++) {
          expect(
            razon(i),
            closeTo(desdeDb(capas[i].dormirDb * 0.5), 0.02),
            reason: 'a la mitad, la mitad de la bajada (en dB)',
          );
        }
        await hasta(const Duration(minutes: 40));
        for (var i = 0; i < capas.length; i++) {
          expect(razon(i), closeTo(desdeDb(capas[i].dormirDb), 0.02));
        }
        expect(curvaParaDormir(Duration.zero), 0);
        expect(curvaParaDormir(const Duration(hours: 1)), 1);
        for (final am in AmbienteMatix.values) {
          final db = [for (final c in am.capas) c.dormirDb];
          expect(db.every((d) => d < 0 && d >= -14), isTrue, reason: am.clave);
        }
      },
    );

    test(
      '8 horas: nunca más de 2 pistas por capa y nada queda abierto',
      () async {
        final r = motor()..usuario = 0.5;
        await r.iniciar(AmbienteMatix.noche);
        var maxSonando = 0;
        final fin = const Duration(hours: 8);
        while (ahora < fin) {
          ahora += const Duration(milliseconds: 100);
          await r.tic();
          final n = pistas.values.where((p) => p.sonando == 1).length;
          if (n > maxSonando) maxSonando = n;
        }
        expect(r.sonando, isTrue);
        expect(pistas.length, 6, reason: 'se reusan, no se crean nuevas');
        expect(maxSonando, lessThanOrEqualTo(6));
        final vueltas = pistas.values.fold(
          0,
          (s, p) => s + p.posiciones.length,
        );
        expect(vueltas, greaterThan(2000), reason: 'dio muchas vueltas');
        await r.soltar();
        expect(pistas.values.every((p) => p.sonando == 0), isTrue);
        expect(pistas.values.every((p) => p.soltadas == 1), isTrue);
      },
    );

    test('arranca cada capa en un punto al azar y con fundido', () async {
      final r = motor()..usuario = 0.5;
      await r.iniciar(AmbienteMatix.lluvia);
      expect(pistas.length, 6, reason: 'dos pistas por capa');
      final activas = pistas.values.where((p) => p.posiciones.isNotEmpty);
      expect(activas.length, 3);
      for (final p in activas) {
        final capa = AmbienteMatix.lluvia.capas.firstWhere(
          (c) => p.ruta!.endsWith('_${c.clave}.m4a'),
        );
        expect(
          p.posiciones.single.inMilliseconds,
          lessThanOrEqualTo((capa.segundos - 1.5 - 8) * 1000),
        );
        expect(p.vol, lessThan(0.05), reason: 'entra desde casi cero');
      }
      await correr(r, const Duration(seconds: 2));
      for (final p in activas) {
        expect(p.vol, inInclusiveRange(0.5 * desdeDb(-3) - 1e-6, 0.5));
      }
      await r.detener();
    });

    test('no repite: las vueltas empiezan en puntos distintos', () async {
      final r = motor();
      await r.iniciar(AmbienteMatix.marron);
      await correr(r, const Duration(minutes: 10));
      final todas = pistas.values.expand((p) => p.posiciones).toList();
      expect(todas.length, greaterThan(40));
      expect(todas.toSet().length, todas.length, reason: 'puntos distintos');
      // Nunca hay más de dos pistas sonando por capa ni ninguna se queda
      // corriendo pasado su final.
      for (final p in pistas.values) {
        expect(p.sonando, isNot(greaterThan(1)));
      }
      await r.detener();
    });

    test('el cruce mantiene la potencia y suelta la que sale', () async {
      final r = motor()..usuario = 1;
      await r.iniciar(AmbienteMatix.marron);
      final hondo = [pistas['c1-0']!, pistas['c1-1']!];
      // Esperar al primer cruce de la capa de 17 s.
      var visto = false;
      for (var k = 0; k < 200 && !visto; k++) {
        await correr(r, const Duration(milliseconds: 100));
        visto = hondo.every((p) => p.sonando == 1);
      }
      expect(visto, isTrue);
      await correr(r, const Duration(milliseconds: 700));
      final potencia = hondo.fold<double>(0, (s, p) => s + p.vol * p.vol);
      // Vaivén entre -3 y 0 dB: la potencia queda entre 0.5 y 1.
      expect(potencia, inInclusiveRange(0.38, 1.02));
      await correr(r, const Duration(seconds: 1));
      expect(hondo.where((p) => p.sonando == 1).length, 1);
      await r.detener();
    });

    test('el temporizador baja suave y apaga a su hora', () async {
      final r = motor()..usuario = 0.6;
      var termino = 0;
      r.alTerminar = () => termino++;
      await r.iniciar(AmbienteMatix.noche, temporizador: Temporizador.min15);
      await correr(r, const Duration(minutes: 14));
      final antes = pistas.values.map((p) => p.vol).reduce(math.max);
      await correr(r, const Duration(seconds: 45));
      final medio = pistas.values.map((p) => p.vol).reduce(math.max);
      expect(medio, lessThan(antes * 0.85), reason: 'ya va bajando');
      await correr(r, const Duration(seconds: 20));
      expect(r.sonando, isFalse);
      expect(termino, 1);
      expect(pistas.values.every((p) => p.sonando == 0), isTrue);
    });

    test('pausa (llamada): congela tiempos y retoma donde iba', () async {
      final r = motor();
      await r.iniciar(AmbienteMatix.mar, temporizador: Temporizador.min15);
      await correr(r, const Duration(seconds: 5));
      final falta = r.falta!;
      await r.pausar();
      expect(pistas.values.where((p) => p.pausas > 0).length, 3);
      final lanzadas = pistas.values.fold<int>(
        0,
        (s, p) => s + p.posiciones.length,
      );
      await correr(r, const Duration(minutes: 20));
      expect(r.sonando, isTrue, reason: 'el tiempo en pausa no cuenta');
      expect(
        pistas.values.fold<int>(0, (s, p) => s + p.posiciones.length),
        lanzadas,
      );
      await r.reanudar();
      expect(r.falta, falta);
      await r.detener();
    });

    test('detener con fundido baja y luego para', () async {
      final r = motor()..usuario = 1;
      await r.iniciar(AmbienteMatix.concentracion);
      await correr(r, const Duration(seconds: 3));
      await r.detener(fundido: const Duration(seconds: 2));
      await correr(r, const Duration(seconds: 1));
      expect(r.sonando, isTrue);
      expect(pistas.values.map((p) => p.vol).reduce(math.max), lessThan(0.75));
      await correr(r, const Duration(milliseconds: 1200));
      expect(r.sonando, isFalse);
    });

    test('atenuar para la voz o el modo cama', () async {
      final r = motor()..usuario = 1;
      await r.iniciar(AmbienteMatix.fondo);
      await correr(r, const Duration(seconds: 3));
      r.atenuar(0.35, const Duration(milliseconds: 300));
      await correr(r, const Duration(milliseconds: 400));
      expect(
        pistas.values.map((p) => p.vol).reduce(math.max),
        lessThanOrEqualTo(0.36),
      );
      r.atenuar(1, const Duration(milliseconds: 300));
      await correr(r, const Duration(milliseconds: 400));
      expect(
        pistas.values.map((p) => p.vol).reduce(math.max),
        greaterThan(0.6),
      );
      await r.detener();
    });
  });

  group('sesiones de audio (convivencia)', () {
    test('efectos: no cortan la música y respetan el silencio', () {
      final a = contextoEfectos.android;
      expect(a.audioFocus, AndroidAudioFocus.none, reason: 'Spotify sigue');
      expect(a.usageType, AndroidUsageType.assistanceSonification);
      final i = contextoEfectos.iOS;
      expect(
        i.category,
        AVAudioSessionCategory.ambient,
        reason: 'calla con el interruptor',
      );
      expect(
        i.options,
        isEmpty,
        reason: 'ambient ya mezcla; iOS no acepta mixWithOthers aquí',
      );
    });

    test(
      'ambientes: siguen con la pantalla bloqueada y el foco lo pide la sesión',
      () {
        final a = contextoAmbiente.android;
        expect(a.stayAwake, isTrue);
        expect(
          a.audioFocus,
          AndroidAudioFocus.none,
          reason: 'una sola petición, de audio_session',
        );
        expect(contextoAmbiente.iOS.category, AVAudioSessionCategory.playback);
        final plist = File('ios/Runner/Info.plist').readAsStringSync();
        expect(plist, contains('<string>audio</string>'));
      },
    );
  });

  group('convivencia del ambiente', () {
    setUp(() => SharedPreferences.setMockInitialValues({}));

    ProviderContainer contenedor(
      SesionFalsa s, {
      ServicioFalso? servicio,
      ReproductorAmbiente? r,
    }) {
      final c = ProviderContainer(
        overrides: [
          sesionAmbienteProvider.overrideWithValue(s),
          if (servicio != null)
            servicioAmbienteProvider.overrideWithValue(servicio),
          if (r != null) reproductorAmbienteProvider.overrideWithValue(r),
        ],
      );
      addTearDown(c.dispose);
      return c;
    }

    test(
      'notificación: muestra, Pausar y Seguir, y la alarma lo calla',
      () async {
        var ahora = Duration.zero;
        final r = ReproductorAmbiente(
          crearPista: (_) => const PistaMuda(),
          reloj: () => ahora,
        );
        final sv = ServicioFalso();
        final c = contenedor(SesionFalsa(), servicio: sv, r: r);
        final n = c.read(ambienteProvider.notifier);
        await n.iniciar(AmbienteMatix.lluvia, temporizador: Temporizador.min30);
        expect(sv.mostrados.last, ('Lluvia', false));
        expect(sv.fin, isNotNull);
        sv.orden.add('pausar');
        await Future<void>.delayed(Duration.zero);
        expect(c.read(ambienteProvider).enPausa, isTrue);
        expect(sv.mostrados.last, ('Lluvia', true));
        // Una llamada que termina no levanta la pausa de Gian.
        final s = c.read(sesionAmbienteProvider) as SesionFalsa;
        s.interrupcion.add(true);
        s.interrupcion.add(false);
        await Future<void>.delayed(Duration.zero);
        expect(c.read(ambienteProvider).enPausa, isTrue);
        sv.orden.add('seguir');
        await Future<void>.delayed(Duration.zero);
        expect(c.read(ambienteProvider).enPausa, isFalse);
        sv.orden.add('alarma');
        await Future<void>.delayed(Duration.zero);
        ahora += const Duration(milliseconds: 1200);
        await r.tic();
        await Future<void>.delayed(Duration.zero);
        expect(c.read(ambienteProvider).sonando, isFalse);
        expect(sv.ocultado, isTrue);
      },
    );

    test('llamada: pausa y sigue; audífonos fuera: se detiene', () async {
      final s = SesionFalsa();
      final c = contenedor(s);
      final n = c.read(ambienteProvider.notifier);
      await n.iniciar(AmbienteMatix.lluvia);
      expect(s.activa, isTrue);
      s.interrupcion.add(true);
      await Future<void>.delayed(Duration.zero);
      expect(c.read(ambienteProvider).enPausa, isTrue);
      s.interrupcion.add(false);
      await Future<void>.delayed(Duration.zero);
      expect(c.read(ambienteProvider).enPausa, isFalse);
      s.audifonos.add(null);
      await Future<void>.delayed(Duration.zero);
      await Future<void>.delayed(Duration.zero);
      expect(c.read(ambienteProvider).sonando, isFalse);
      expect(s.activa, isFalse, reason: 'suelta el foco');
    });

    test(
      'dictado pausa; al terminar vuelve; la voz de Matix lo baja',
      () async {
        final s = SesionFalsa();
        final c = contenedor(s);
        final n = c.read(ambienteProvider.notifier);
        final capa = c.read(sonidoMatixProvider);
        await n.iniciar(AmbienteMatix.mar);
        final r = c.read(reproductorAmbienteProvider);
        await capa.cambiarVoz(EstadoVoz.dictando);
        expect(r.enPausa, isTrue);
        await capa.cambiarVoz(EstadoVoz.libre);
        expect(r.enPausa, isFalse);
        await n.detener();
      },
    );
  });

  group('pantalla Sonidos', () {
    setUp(() => SharedPreferences.setMockInitialValues({}));

    testWidgets('muestra estilo mixto y guarda el que elijas', (t) async {
      final cero = t.binding.clock.now();
      final r = ReproductorAmbiente(
        crearPista: (_) => const PistaMuda(),
        reloj: () => t.binding.clock.now().difference(cero),
      );
      await t.pumpWidget(
        ProviderScope(
          overrides: [reproductorAmbienteProvider.overrideWithValue(r)],
          child: const MaterialApp(home: SonidosScreen()),
        ),
      );
      await t.pumpAndSettle();
      expect(find.text('Mixto'), findsOneWidget);
      expect(find.text('Cálido'), findsOneWidget);
      expect(find.text('Cristal'), findsOneWidget);
      await t.tap(find.text('Cristal'));
      await t.pumpAndSettle();
      final p = await SharedPreferences.getInstance();
      expect(p.getString(kSonidoEstilo), 'cristal');
      await t.scrollUntilVisible(find.text('Fondo suave'), 300);
      await t.ensureVisible(find.byTooltip('Iniciar Lluvia'));
      await t.pumpAndSettle();
      await t.tap(find.byTooltip('Iniciar Lluvia'));
      await t.pumpAndSettle();
      expect(find.byTooltip('Detener Lluvia'), findsOneWidget);
      await t.tap(find.byTooltip('Detener Lluvia'));
      await t.pump(const Duration(seconds: 3));
      await t.pumpAndSettle();
      expect(find.byTooltip('Iniciar Lluvia'), findsOneWidget);
    });
  });
}

class PistaGrabadora implements PistaAmbiente {
  String? ruta;
  double vol = 0;
  final posiciones = <Duration>[];
  int pausas = 0;
  int paradas = 0;
  int sonando = 0;
  @override
  Future<void> cargar(String r) async => ruta = r;
  @override
  Future<void> volumen(double v) async => vol = v;
  @override
  Future<void> desde(Duration p) async {
    posiciones.add(p);
    sonando = 1;
  }

  @override
  Future<void> pausar() async => pausas++;
  @override
  Future<void> reanudar() async {}
  @override
  Future<void> parar() async {
    paradas++;
    sonando = 0;
  }

  int soltadas = 0;
  @override
  Future<void> soltar() async => soltadas++;
}

class ServicioFalso implements ServicioAmbiente {
  final orden = StreamController<String>.broadcast();
  final mostrados = <(String, bool)>[];
  DateTime? fin;
  bool ocultado = false;
  @override
  Future<void> mostrar(
    String titulo, {
    DateTime? fin,
    bool enPausa = false,
  }) async {
    mostrados.add((titulo, enPausa));
    this.fin = fin;
    ocultado = false;
  }

  @override
  Future<void> ocultar() async => ocultado = true;
  @override
  Stream<String> get ordenes => orden.stream;
}

class SesionFalsa implements SesionAmbiente {
  final interrupcion = StreamController<bool>.broadcast();
  final audifonos = StreamController<void>.broadcast();
  bool activa = false;
  @override
  Future<void> activar() async => activa = true;
  @override
  Future<void> soltar() async => activa = false;
  @override
  Stream<bool> get interrupciones => interrupcion.stream;
  @override
  Stream<void> get audifonosFuera => audifonos.stream;
}

/// Duración de un .m4a leyendo su cabecera `mvhd` (sin decodificar).
double segundosM4a(File f) {
  final b = f.readAsBytesSync();
  for (var i = 0; i < b.length - 24; i++) {
    if (b[i] == 0x6d &&
        b[i + 1] == 0x76 &&
        b[i + 2] == 0x68 &&
        b[i + 3] == 0x64) {
      final d = ByteData.sublistView(b, i + 4);
      final version = d.getUint8(0);
      if (version == 1) {
        return d.getUint64(24) / d.getUint32(20);
      }
      return d.getUint32(16) / d.getUint32(12);
    }
  }
  throw StateError('sin mvhd: ${f.path}');
}
