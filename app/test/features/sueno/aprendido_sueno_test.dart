import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matix/core/aprender/aprender_providers.dart';
import 'package:matix/core/aprender/memoria.dart';
import 'package:matix/core/aprender/motor.dart';
import 'package:matix/core/comandos/fechas_es.dart';
import 'package:matix/features/aprender/providers/lo_que_sabe_providers.dart';
import 'package:matix/features/modo_cama/data/lo_aprendido_cama.dart';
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

  group('la hora en que te acuestas (plan gradual)', () {
    test('se ve, sin corregir a mano, y no toca tu objetivo', () async {
      SharedPreferences.setMockInitialValues({});
      final c = contenedor(noches(5));
      final plan = await c.read(ajusteSuenoProvider.future);
      expect(plan, isNotNull);
      // Lo aprendido arma la meta de la noche; tu objetivo sigue a las 10 pm.
      expect(minutoLima(plan!.objetivo), 22 * 60);
      final s = sabidoSueno(plan).single;
      expect(s.texto, 'Estos días te acuestas cerca de la 1 am');
      expect(s.porque, contains('tu objetivo no cambia'));
      expect(s.sePuedeCorregir, isFalse);
      expect(s.pregunta, isNull);
    });

    test('en pausa no hay plan gradual; al reanudar vuelve', () async {
      SharedPreferences.setMockInitialValues({});
      final c = contenedor(noches(5));
      await c.read(memoriaAprenderProvider.notifier).listo;
      await c
          .read(memoriaAprenderProvider.notifier)
          .pausar(AreaAprender.sueno, true);
      expect(await c.read(ajusteSuenoProvider.future), isNull);
      await c
          .read(memoriaAprenderProvider.notifier)
          .pausar(AreaAprender.sueno, false);
      expect(await c.read(ajusteSuenoProvider.future), isNotNull);
    });

    test('olvidar: las noches de antes dejan de contar', () async {
      SharedPreferences.setMockInitialValues({});
      final c = contenedor(noches(5));
      await c.read(memoriaAprenderProvider.notifier).listo;
      await c.read(memoriaAprenderProvider.notifier).olvidar(temaAcostarse);
      expect(await c.read(ajusteSuenoProvider.future), isNull);
      expect(sabidoSueno(null), isEmpty);
    });

    test('olvidar todo también', () {
      final ahora = DateTime.now().toUtc();
      final m = const Memoria().olvidarTodo(ahora);
      expect(nochesParaAprender(noches(5), m), isEmpty);
      expect(nochesParaAprender(noches(5), const Memoria()), hasLength(5));
      expect(
        nochesParaAprender(noches(5), const Memoria(pausaTotal: true)),
        isNull,
      );
    });
  });
}
