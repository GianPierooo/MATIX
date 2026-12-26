import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matix/core/sonido/motor_sonido.dart';
import 'package:matix/core/sonido/reglas_sonido.dart';
import 'package:matix/core/sonido/sonido_matix.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Motor de prueba: anota lo que le piden; puede fallar a pedido.
class MotorGrabador implements MotorSonido {
  final tocados = <(String, double)>[];
  int detenciones = 0;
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
      expect(r.decidir(EfectoMatix.guardado, ms(0), activo: true).suena, isTrue);
      expect(
        r.decidir(EfectoMatix.borrar, ms(100), activo: true).motivo,
        MotivoSilencio.ocupado,
      );
      // Ya terminó de oírse (230 ms): el siguiente suena.
      expect(r.decidir(EfectoMatix.borrar, ms(240), activo: true).suena, isTrue);
    });

    test('la celebración va sola, llegue antes o después', () {
      // Completar y la fiesta a la vez: la meta corta al completado.
      final r = ReglasSonido();
      expect(r.decidir(EfectoMatix.completado, ms(0), activo: true).suena,
          isTrue);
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
      expect(r.decidir(EfectoMatix.guardado, ms(1300), activo: true).suena,
          isTrue);
    });

    test('marcar muchas seguidas: tope de 4 en 4 s y luego vuelve', () {
      final r = ReglasSonido();
      var sonaron = 0;
      // 10 tareas, una cada 300 ms (más que lo que ocupa cada sonido).
      for (var i = 0; i < 10; i++) {
        if (r.decidir(EfectoMatix.completado, ms(i * 300), activo: true)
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
      expect(r.decidir(EfectoMatix.completado, ms(4100), activo: true).suena,
          isTrue);
    });

    test('el conteo del descanso no tiene tope: suena cada segundo', () {
      final r = ReglasSonido();
      for (var i = 0; i < 8; i++) {
        expect(r.decidir(EfectoMatix.conteo, ms(i * 1000), activo: true).suena,
            isTrue);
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
      final s = SonidoMatix(m, estilo: 'calido', reloj: () => t0)
        ..ajustes = const AjustesSonido(volumen: 0.5);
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
      // Al soltar la voz no ocupa nada lo que se cortó.
      expect(await s.tocar(EfectoMatix.dictadoFin), isNull);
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
      expect(m.tocados.single.$1, 'assets/sonido/cristal/guardado_3.wav');
      await s.cambiarVoz(EstadoVoz.hablando);
      expect(await s.escuchar(EfectoMatix.meta), isFalse);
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
          .cambiar(const AjustesSonido(efectos: false, volumen: 0.6));
      final c2 = ProviderContainer();
      addTearDown(c2.dispose);
      c2.read(ajustesSonidoProvider);
      await Future<void>.delayed(Duration.zero);
      final a = c2.read(ajustesSonidoProvider);
      expect(a.efectos, isFalse);
      expect(a.volumen, 0.6);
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
}
