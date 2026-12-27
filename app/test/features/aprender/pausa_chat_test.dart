// De punta a punta: el botón Pausar de "Lo que Matix sabe de ti" contra el
// chat de verdad, con el mismo repositorio que usa la app.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:matix/core/aprender/aprender_providers.dart';
import 'package:matix/core/aprender/memoria.dart';
import 'package:matix/core/aprender/motor.dart';
import 'package:matix/features/aprender/presentation/lo_que_sabe_screen.dart';
import 'package:matix/features/asistente/aprendizaje/aprendizaje_providers.dart';
import 'package:matix/features/asistente/aprendizaje/aprendizaje_repository.dart'
    show TipoAlias;
import 'package:matix/features/asistente/aprendizaje/palabras.dart';
import 'package:matix/features/asistente/conversar/conversar_providers.dart';
import 'package:matix/features/asistente/conversar/habitos.dart';
import 'package:matix/features/finanzas/domain/catalogo_finanzas.dart';
import 'package:matix/features/finanzas/domain/movimiento.dart';
import 'package:matix/features/finanzas/providers/movimientos_providers.dart';
import 'package:matix/features/tareas/domain/tarea.dart';
import 'package:matix/features/tareas/providers/tareas_providers.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../asistente/voz_chat.dart';

const _entendi = 'Entendí «pasaje» donde oí «paje»';

List<Override> get _sinDatos => [
  movimientosListProvider.overrideWith((_) async => const <Movimiento>[]),
  tareasProvider.overrideWith((_) async => const <Tarea>[]),
  categoriasFinProvider.overrideWith((_) async => const <CategoriaFin>[]),
  cuentasFinProvider.overrideWith((_) async => const <Cuenta>[]),
  loAprendidoProvider.overrideWith((_) async => const <Aprendido>[]),
];

void main() {
  setUpAll(() => initializeDateFormatting('es'));

  testWidgets('pausar, corregir, no usar ni aprender, y reanudar', (t) async {
    SharedPreferences.setMockInitialValues({});
    t.view.physicalSize = const Size(390, 844);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final c = ProviderContainer(overrides: _sinDatos);
    addTearDown(c.dispose);
    final repo = c.read(aprendizajeRepoProvider);

    /// Una charla nueva cada vez: lo dicho antes no cuenta, lo aprendido sí.
    Future<String> digo(List<String> frases) async {
      final m = MundoVoz(conversa: true, confirma: true, aprende: repo);
      for (final f in frases) {
        await m.correr(f);
      }
      return m.ultimo.respuesta;
    }

    Future<void> toca(String boton) async {
      await t.pumpWidget(
        UncontrolledProviderScope(
          container: c,
          child: const MaterialApp(home: LoQueSabeScreen()),
        ),
      );
      await t.pumpAndSettle();
      await t.tap(find.text(boton));
      await t.pumpAndSettle();
      await t.pumpWidget(const SizedBox());
      await t.pumpAndSettle();
    }

    // Aprende "paje" con dos correcciones y ya la usa sola.
    await digo(['gasté 5 en paje', 'no, quise decir pasaje']);
    await digo(['gasté 8 en paje', 'no, quise decir pasaje']);
    expect(await digo(['gasté 3 en paje']), contains(_entendi));

    await toca('Pausar');
    expect(c.read(memoriaAprenderProvider).pausadas, {AreaAprender.chat});

    // En pausa: ni la usa ni la sugiere.
    final callado = await digo(['gasté 4 en paje']);
    expect(callado, isNot(contains('pasaje')));
    // La corrección vale para esa frase, pero no enseña nada.
    expect(
      await digo(['gasté 6 en tasi', 'no, quise decir taxi']),
      contains('Corregido'),
    );
    await digo(['gasté 7 en tasi', 'no, quise decir taxi']);

    await toca('Reanudar');
    expect(c.read(memoriaAprenderProvider).pausadas, isEmpty);
    expect([for (final p in palabrasDe(repo)) p.oida], ['paje']);
    expect(await digo(['gasté 9 en paje']), contains(_entendi));
    expect(await digo(['gasté 9 en tasi']), isNot(contains('oí «tasi»')));

    // Ya sin pausa, la misma corrección sí enseña.
    await digo(['gasté 6 en tasi', 'no, quise decir taxi']);
    expect([for (final p in palabrasDe(repo)) p.oida], contains('tasi'));
  });

  test('enseñar una palabra en pausa dice que todavía no se usa', () async {
    SharedPreferences.setMockInitialValues({});
    const frase = 'cuando diga paje es pasaje';
    for (final pausada in [true, false]) {
      final p = await SharedPreferences.getInstance();
      await p.clear();
      await p.setString(
        MemoriaAprenderNotifier.clavePrefs,
        Memoria(pausadas: {if (pausada) AreaAprender.chat}).aTexto(),
      );
      final c = ProviderContainer();
      final repo = c.read(aprendizajeRepoProvider);
      final m = MundoVoz(conversa: true, confirma: true, aprende: repo);
      await m.correr(frase);
      final r = m.ultimo.respuesta;
      expect(r, contains('«paje»'));
      expect(r, pausada ? contains('todavía no lo uso') : startsWith('Listo'));
      expect(r, pausada ? isNot(contains('Listo')) : isNot(contains('pausa')));
      // Y es verdad: la frase siguiente la usa o no.
      await m.correr('gasté 4 en paje');
      expect(
        m.ultimo.respuesta,
        pausada ? isNot(contains(_entendi)) : contains(_entendi),
      );
      c.dispose();
    }
  });

  test('recién abierta la app, la primera frase ya respeta la pausa', () async {
    SharedPreferences.setMockInitialValues({});
    final antes = ProviderContainer();
    await antes
        .read(aprendizajeRepoProvider)
        .aprender(TipoAlias.empate, 'oi paje', 'oido:pasaje', suma: 2);
    antes.dispose();
    for (final pausada in [true, false]) {
      final p = await SharedPreferences.getInstance();
      await p.setString(
        MemoriaAprenderNotifier.clavePrefs,
        Memoria(pausadas: {if (pausada) AreaAprender.chat}).aTexto(),
      );
      final c = ProviderContainer();
      final m = MundoVoz(
        conversa: true,
        confirma: true,
        aprende: c.read(aprendizajeRepoProvider),
      );
      await m.correr('gasté 4 en paje');
      expect(
        m.ultimo.respuesta,
        pausada ? isNot(contains('pasaje')) : contains(_entendi),
      );
      c.dispose();
    }
  });
}
