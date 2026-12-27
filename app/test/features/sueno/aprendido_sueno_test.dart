import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matix/core/aprender/aprender_providers.dart';
import 'package:matix/core/aprender/memoria.dart';
import 'package:matix/core/aprender/motor.dart';
import 'package:matix/core/comandos/fechas_es.dart';
import 'package:matix/features/aprender/providers/lo_que_sabe_providers.dart';
import 'package:matix/features/modo_cama/data/lo_aprendido_cama.dart';
import 'package:matix/features/sueno/application/acciones_sueno.dart'
    show nochesDeRutina;
import 'package:matix/features/sueno/application/recuperar_sueno.dart';
import 'package:matix/features/sueno/domain/aprendido_sueno.dart';
import 'package:matix/features/sueno/domain/horario_sueno.dart';
import 'package:matix/features/sueno/domain/registro_sueno.dart';
import 'package:matix/features/sueno/providers/sueno_providers.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Las últimas [n] noches, acostándose a la 1 am de Lima (datos inventados).
List<NocheSueno> noches(int n) {
  final hoy = ahoraLima();
  return [
    for (var i = 1; i <= n; i++)
      () {
        final dia = DateTime.utc(hoy.year, hoy.month, hoy.day - i);
        final ac = limaAInstante(
          DateTime.utc(dia.year, dia.month, dia.day + 1, 1),
        );
        return NocheSueno(
          noche: dia,
          acostado: ac,
          despertado: ac.add(const Duration(hours: 7)),
        );
      }(),
  ];
}

ProviderContainer contenedor(List<NocheSueno> ns) {
  final c = ProviderContainer(
    overrides: [
      horarioSuenoProvider.overrideWith((_) async => HorarioSueno({})),
      nochesSuenoProvider.overrideWith((_) async => ns),
    ],
  );
  addTearDown(c.dispose);
  return c;
}

/// Pedidos del Modo cama guardados con la versión anterior (inventados).
String pedidosViejos() {
  final hoy = ahoraLima();
  return jsonEncode([
    for (var i = 1; i <= 3; i++)
      {
        't': 'qué tengo mañana',
        'en': DateTime.utc(
          hoy.year,
          hoy.month,
          hoy.day - i,
          23,
        ).toIso8601String(),
      },
  ]);
}

void main() {
  group('migración del Modo cama al aprendizaje común', () {
    test(
      'lo tenía apagado: queda Sueño en pausa, sin preguntar, una vez',
      () async {
        SharedPreferences.setMockInitialValues({
          kAprenderCamaViejo: false,
          'modo_cama_aprendido_v1': pedidosViejos(),
        });
        final c = contenedor(const []);
        final l = await c.read(loAprendidoCamaProvider.future);
        // Lo que había pedido se queda.
        expect(l, hasLength(3));
        final m = c.read(memoriaAprenderProvider);
        expect(m.estaPausada(AreaAprender.sueno), isTrue);
        expect(m.pausaTotal, isFalse);
        final p = await SharedPreferences.getInstance();
        expect(p.getBool(kAprenderCamaMigrado), isTrue);
        expect(p.containsKey(kAprenderCamaViejo), isFalse);

        // Si después lo reanuda, la migración no lo vuelve a pausar.
        await c
            .read(memoriaAprenderProvider.notifier)
            .pausar(AreaAprender.sueno, false);
        final c2 = contenedor(const []);
        await c2.read(loAprendidoCamaProvider.future);
        await c2.read(memoriaAprenderProvider.notifier).listo;
        expect(
          c2.read(memoriaAprenderProvider).estaPausada(AreaAprender.sueno),
          isFalse,
        );
      },
    );

    test(
      'lo tenía prendido: lo aprendido se ve en Lo que Matix sabe de ti',
      () async {
        SharedPreferences.setMockInitialValues({
          'modo_cama_aprendido_v1': pedidosViejos(),
        });
        final c = contenedor(const []);
        await c.read(loAprendidoCamaProvider.future);
        await c.read(memoriaAprenderProvider.notifier).listo;
        expect(
          c.read(memoriaAprenderProvider).estaPausada(AreaAprender.sueno),
          isFalse,
        );
        final s = c.read(todoLoSabidoProvider);
        expect(
          s.where((x) => x.area == AreaAprender.sueno).map((x) => x.texto),
          contains(
            'En la cama sueles pedir «qué tengo mañana» cerca de las 11 pm',
          ),
        );
      },
    );

    test('en pausa no se anota lo que pides', () async {
      SharedPreferences.setMockInitialValues({});
      final c = contenedor(const []);
      await c.read(loAprendidoCamaProvider.future);
      await c
          .read(memoriaAprenderProvider.notifier)
          .pausar(AreaAprender.sueno, true);
      await c.read(loAprendidoCamaProvider.notifier).anotar('qué tengo mañana');
      expect(await c.read(loAprendidoCamaProvider.future), isEmpty);
      await c
          .read(memoriaAprenderProvider.notifier)
          .pausar(AreaAprender.sueno, false);
      await c.read(loAprendidoCamaProvider.notifier).anotar('qué tengo mañana');
      expect(await c.read(loAprendidoCamaProvider.future), hasLength(1));
    });
  });

  group('el plan gradual no depende de lo aprendido', () {
    /// El plan y las horas de la rutina de las próximas noches, para comparar.
    Future<List<DateTime>> planYRutina(ProviderContainer c) async {
      final plan = (await c.read(ajusteSuenoProvider.future))!;
      final rutina = nochesDeRutina(
        HorarioSueno({}),
        plan,
        DateTime.now().toUtc(),
      );
      return [plan.metaHoy, plan.objetivo, for (final n in rutina) n.inicio];
    }

    Future<void> cambiar(
      ProviderContainer c,
      Future<void> Function(MemoriaAprenderNotifier m) f,
    ) async {
      final m = c.read(memoriaAprenderProvider.notifier);
      await m.listo;
      await f(m);
      c.invalidate(ajusteSuenoProvider);
    }

    test(
      'igual con Sueño en pausa, con todo en pausa y tras olvidar',
      () async {
        SharedPreferences.setMockInitialValues({});
        final c = contenedor(noches(5));
        final antes = await planYRutina(c);
        // Lo aprendido arma la meta; tu objetivo sigue a las 10 pm.
        expect(minutoLima(antes[1]), 22 * 60);

        for (final paso in <Future<void> Function(MemoriaAprenderNotifier)>[
          (m) => m.pausar(AreaAprender.sueno, true),
          (m) => m.pausarTodo(true),
          (m) async {
            await m.pausarTodo(false);
            await m.pausar(AreaAprender.sueno, false);
            await m.olvidar(temaAcostarse);
          },
          (m) => m.olvidarTodo(),
        ]) {
          await cambiar(c, paso);
          expect(await planYRutina(c), antes);
        }
      },
    );

    test('igual tras migrar con el interruptor viejo apagado', () async {
      SharedPreferences.setMockInitialValues({});
      final antes = await planYRutina(contenedor(noches(5)));
      SharedPreferences.setMockInitialValues({kAprenderCamaViejo: false});
      final c = contenedor(noches(5));
      await c.read(loAprendidoCamaProvider.future);
      expect(
        c.read(memoriaAprenderProvider).estaPausada(AreaAprender.sueno),
        isTrue,
      );
      c.invalidate(ajusteSuenoProvider);
      expect(await planYRutina(c), antes);
    });
  });

  group('la tarjeta "Estos días te acuestas…" (solo informativa)', () {
    final ahora = DateTime.utc(2026, 12, 26, 15);

    test('se ve con el porqué y no se corrige a mano', () async {
      SharedPreferences.setMockInitialValues({});
      final plan = await contenedor(noches(5)).read(ajusteSuenoProvider.future);
      final s = sabidoSueno(plan, const Memoria(), ahora).single;
      expect(s.texto, 'Estos días te acuestas cerca de la 1 am');
      expect(s.porque, contains('Quitarla de aquí no cambia el plan'));
      expect(s.sePuedeCorregir, isFalse);
      expect(s.pregunta, isNull);
    });

    test('la pausa y la X solo la ocultan (la X por 30 días)', () async {
      SharedPreferences.setMockInitialValues({});
      final plan = await contenedor(noches(5)).read(ajusteSuenoProvider.future);
      const m = Memoria();
      expect(
        sabidoSueno(plan, m.pausar(AreaAprender.sueno, true), ahora),
        isEmpty,
      );
      expect(sabidoSueno(plan, m.pausarTodo(true), ahora), isEmpty);
      final x = m.olvidar(temaAcostarse, ahora);
      expect(
        sabidoSueno(plan, x, ahora.add(const Duration(days: 29))),
        isEmpty,
      );
      expect(
        sabidoSueno(plan, x, ahora.add(const Duration(days: 31))),
        hasLength(1),
      );
      expect(sabidoSueno(null, m, ahora), isEmpty);
    });
  });
}
