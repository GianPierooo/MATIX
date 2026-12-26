import 'dart:io';

import 'package:audioplayers/audioplayers.dart';
import 'package:fake_async/fake_async.dart';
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
        expect(File(a.ruta).existsSync(), isTrue, reason: a.ruta);
      }
    });
  });

  group('bucle de ambiente', () {
    test('cruza dos pistas antes del final, en potencia constante', () {
      fakeAsync((f) {
        final pistas = [PistaGrabadora(), PistaGrabadora()];
        final b = BucleAmbiente(crearPista: (i) => pistas[i]);
        b.iniciar(AmbienteMatix.lluvia, 0.5);
        f.flushMicrotasks();
        expect(pistas[0].ruta, 'assets/sonido/ambientes/lluvia.m4a');
        expect(pistas[0].inicios, 1);
        expect(pistas[1].inicios, 0);
        f.elapse(const Duration(seconds: 3));
        expect(pistas[0].vol, closeTo(0.5, 1e-9), reason: 'entró del todo');

        // 2.5 s antes del final de la vuelta arranca la otra.
        f.elapse(const Duration(milliseconds: 24400));
        expect(pistas[1].inicios, 0);
        f.elapse(const Duration(milliseconds: 200));
        expect(pistas[1].inicios, 1);
        // A mitad del cruce la suma de potencias se mantiene.
        f.elapse(const Duration(milliseconds: 1250));
        final p = pistas[0].vol * pistas[0].vol + pistas[1].vol * pistas[1].vol;
        expect(p, closeTo(0.25, 0.02));
        f.elapse(const Duration(seconds: 2));
        // 1 al arrancar (detener previo) y 1 al salir del cruce.
        expect(pistas[0].paradas, 2, reason: 'la que sale se detiene');
        expect(pistas[1].vol, closeTo(0.5, 1e-9));

        // Y vuelve a la primera en la siguiente vuelta.
        f.elapse(const Duration(seconds: 27));
        expect(pistas[0].inicios, 2);

        b.detener();
        f.flushMicrotasks();
        expect(b.sonando, isFalse);
        f.elapse(const Duration(minutes: 2));
        expect(
          pistas[0].inicios + pistas[1].inicios,
          3,
          reason: 'ya no vuelve',
        );
      });
    });
  });

  group('pantalla Sonidos', () {
    setUp(() => SharedPreferences.setMockInitialValues({}));

    testWidgets('muestra estilo mixto y guarda el que elijas', (t) async {
      await t.pumpWidget(
        const ProviderScope(child: MaterialApp(home: SonidosScreen())),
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
      await t.pumpAndSettle();
      expect(find.byTooltip('Iniciar Lluvia'), findsOneWidget);
    });
  });
}

class PistaGrabadora implements PistaAmbiente {
  String? ruta;
  double vol = 0;
  int inicios = 0;
  int paradas = 0;
  @override
  Future<void> cargar(String r) async => ruta = r;
  @override
  Future<void> volumen(double v) async => vol = v;
  @override
  Future<void> desdeElInicio() async => inicios++;
  @override
  Future<void> parar() async => paradas++;
  @override
  Future<void> soltar() async {}
}
