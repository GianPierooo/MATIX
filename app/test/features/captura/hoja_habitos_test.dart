// Los hábitos en la hoja de anotar: se entienden como en el chat, se muestran
// antes de guardar, se deshacen, y lo dudoso se pregunta.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matix/core/comandos/fechas_es.dart' as fechas;
import 'package:matix/features/captura/presentation/tarjeta_habito.dart';
import 'package:matix/features/matix/providers/navegacion_matix_provider.dart';
import 'package:matix/features/metas/providers/metas_providers.dart';

import '../asistente/voz_chat.dart' show HabitosDia, ahoraBanco;
import 'captura_varias_test.dart' show MundoHoja;

void main() {
  late HabitosDia hs;
  late MundoHoja m;
  setUp(() {
    fechas.relojDePrueba = () => fechas.limaAInstante(ahoraBanco);
    hs = HabitosDia();
    m = MundoHoja(mas: [metasRepositoryProvider.overrideWithValue(hs)]);
  });
  tearDown(() => fechas.relojDePrueba = null);

  testWidgets('marca el hábito y Deshacer lo desmarca', (t) async {
    await m.abrir(t);
    await m.escribir(t, 'ya hice inglés');
    expect(find.byType(TarjetaHabito), findsOneWidget);
    expect(hs.hechos, isEmpty);
    await m.tocar(t, 'Guardar hábito');
    expect(hs.hechos.single, (clave: 'ingles', dia: '2026-12-17', minimo: false));
    await m.tocar(t, 'Deshacer');
    expect(hs.hechos, isEmpty);
  });

  testWidgets('hábito y gasto en la misma frase: van los dos', (t) async {
    await m.abrir(t);
    await m.escribir(t, 'ayer leí y gasté 15 en taxi');
    await m.tocar(t, 'Guardar 2 cosas');
    expect(hs.hechos.single.dia, '2026-12-16');
    expect(m.movs.lista.single.monto, 15);
  });

  testWidgets('cambia la hora y Deshacer la devuelve', (t) async {
    await m.abrir(t);
    await m.escribir(t, 'cambia el aviso de leer para las 10 y media');
    await m.tocar(t, 'Guardar hábito');
    expect(hs.horas, {'leer': '22:30'});
    await m.tocar(t, 'Deshacer');
    expect(hs.horas, isEmpty);
  });

  testWidgets('la duda se pregunta: sin contestar no se guarda nada', (t) async {
    await m.abrir(t);
    await m.escribir(t, 'creo que hice inglés ayer');
    expect(t.widget<TarjetaHabito>(find.byType(TarjetaHabito)).pregunta, isTrue);
    expect(hs.hechos, isEmpty);
    await t.tap(find.descendant(of: find.byType(TarjetaHabito), matching: find.byType(OutlinedButton)).first);
    await t.pump(const Duration(seconds: 1));
    await m.tocar(t, 'Guardar hábito');
    expect(hs.hechos.single, (clave: 'ingles', dia: '2026-12-16', minimo: false));
  });

  testWidgets('«No es un hábito» lo suelta y no marca nada', (t) async {
    await m.abrir(t);
    await m.escribir(t, 'ya medité');
    await m.tocar(t, 'No es un hábito');
    expect(find.byType(TarjetaHabito), findsNothing);
    expect(hs.hechos, isEmpty);
  });

  testWidgets('abre Inglés sin guardar nada', (t) async {
    await m.abrir(t);
    final abiertas = <SeccionMatix>[];
    final sub = ProviderScope.containerOf(t.element(find.byType(Scaffold).first), listen: false)
        .listen(objetivoNavegacionProvider, (_, s) => s == null ? null : abiertas.add(s));
    await m.escribir(t, 'ponme a repasar inglés');
    await m.tocar(t, 'Abrir Inglés');
    expect(abiertas, [SeccionMatix.ingles]);
    expect(hs.hechos, isEmpty);
    expect(m.tareas.filas, isEmpty);
    sub.close();
  });
}
