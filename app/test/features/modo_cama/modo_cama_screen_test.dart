import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matix/features/modo_cama/application/ambientes_cama.dart';
import 'package:matix/features/modo_cama/application/conversacion_cama.dart';
import 'package:matix/features/modo_cama/application/puertos_cama.dart';
import 'package:matix/features/modo_cama/domain/pantalla_cama.dart'
    show kAvisoSalir;
import 'package:matix/features/modo_cama/domain/sueno_cama.dart';
import 'package:matix/features/modo_cama/presentation/matix_vivo.dart';
import 'package:matix/features/modo_cama/presentation/modo_cama_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fakes_cama.dart';

/// Datos inventados: nada de Gian.
final _ahora = DateTime(2026, 12, 26, 23, 12);
final _manana = (
  titulo: 'Clase de prueba',
  inicio: DateTime.utc(2026, 12, 27, 14), // 9 am en Lima
);

/// Dos pedidos recientes a esta hora: salen como sugerencias.
const _aprendido = {
  'modo_cama_aprendido_v1':
      '[{"t":"qué tengo mañana","en":"2026-12-24T23:00:00.000"},'
      '{"t":"qué tengo mañana","en":"2026-12-25T23:05:00.000"},'
      '{"t":"cómo dormí esta semana","en":"2026-12-24T22:40:00.000"},'
      '{"t":"cómo dormí esta semana","en":"2026-12-25T23:20:00.000"}]',
};

class _Escena {
  _Escena(
    List<Object> cola, {
    this.respuesta = 'Mañana a las 9 tienes tu clase.',
  }) {
    voz = FakeVoz();
    oido = FakeOido(voz, cola);
  }

  late final FakeVoz voz;
  late final FakeOido oido;
  final String respuesta;
  final preguntas = <String>[];

  PuertosCama get puertos => PuertosCama(
    oido: oido,
    voz: voz,
    preguntar: (d) async {
      preguntas.add(d);
      return RespuestaCama(respuesta);
    },
    meVoyADormir: () async {},
    guardarCierre: (_, _) async {},
    anotar: (_) async {},
    // Alarma mañana a las 6 am (Lima).
    sueno: () async => SuenoCama(alarma: DateTime.utc(2026, 12, 27, 11)),
  );
}

class FakePantalla implements PantallaCama {
  int encendida = 0;
  int soltada = 0;

  @override
  Future<void> encender() async => encendida++;

  @override
  Future<void> soltar() async => soltada++;
}

List<Override> _overrides(
  PuertosCama p, {
  ConversacionCama? c,
  PantallaCama? pantalla,
}) => [
  puertosCamaProvider.overrideWithValue(p),
  pantallaCamaProvider.overrideWithValue(pantalla ?? FakePantalla()),
  primeroMananaCamaProvider.overrideWith((_) async => _manana),
  relojCamaProvider.overrideWithValue(() => _ahora),
  if (c != null) conversacionCamaProvider.overrideWith((_) => c),
];

Future<void> _abrir(
  WidgetTester tester,
  _Escena e, {
  Size size = const Size(390, 844),
  Map<String, Object> prefs = const {},
  GlobalKey? captura,
  PantallaCama? pantalla,
}) async {
  SharedPreferences.setMockInitialValues(prefs);
  tester.view.physicalSize = size * 3;
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: _overrides(e.puertos, pantalla: pantalla),
      child: MaterialApp(
        theme: _tema,
        home: RepaintBoundary(key: captura, child: const ModoCamaScreen()),
      ),
    ),
  );
  await _cargarImagenes(tester);
}

/// Las imágenes de Matix se decodifican fuera del reloj falso de la prueba.
Future<void> _cargarImagenes(WidgetTester tester) async {
  await tester.pump();
  await tester.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 400)),
  );
  await tester.pump();
  await tester.pump();
}

// ── Capturas (solo con CAPTURAS_CAMA; en el CI no se define) ─────────────

final _dirCapturas = Platform.environment['CAPTURAS_CAMA'];
final _fuentesMaterial =
    Platform.environment['FUENTES_MATERIAL'] ??
    r'C:\Users\gianp\develop\flutter\bin\cache\artifacts\material_fonts';

ThemeData get _tema =>
    _dirCapturas == null ? ThemeData() : ThemeData(fontFamily: 'Roboto');

/// Para las capturas: Roboto y los íconos reales. Si falta la fuente, falla
/// (nada de cuadritos en lugar de íconos).
Future<void> _cargarFuentes() async {
  if (_dirCapturas == null) return;
  Future<ByteData> leer(String archivo) async {
    final f = File('$_fuentesMaterial${Platform.pathSeparator}$archivo');
    if (!f.existsSync()) {
      throw StateError(
        'Falta la fuente ${f.path}. Define FUENTES_MATERIAL con la carpeta '
        'material_fonts de Flutter.',
      );
    }
    return ByteData.sublistView(f.readAsBytesSync());
  }

  await (FontLoader(
    'MaterialIcons',
  )..addFont(leer('materialicons-regular.otf'))).load();
  await (FontLoader('Roboto')
        ..addFont(leer('roboto-regular.ttf'))
        ..addFont(leer('roboto-light.ttf'))
        ..addFont(leer('roboto-bold.ttf')))
      .load();
}

Future<void> _capturar(
  WidgetTester tester,
  GlobalKey k,
  String nombre, {
  double escala = 2,
}) async {
  final dir = _dirCapturas;
  if (dir == null) return;
  await tester.runAsync(() async {
    final b = k.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final img = await b.toImage(pixelRatio: escala);
    final png = await img.toByteData(format: ui.ImageByteFormat.png);
    File('$dir/$nombre.png').writeAsBytesSync(png!.buffer.asUint8List());
  });
}

Future<void> _cerrar(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(seconds: 1));
}

// ── Lámina: las 4 fases con las sugerencias aprendidas ───────────────────

ConversacionCama _enFase(EstadoCama e) {
  final c = ConversacionCama(_Escena(const []).puertos);
  c.estado.value = e;
  return c;
}

final _fases = <(String, EstadoCama)>[
  (
    'Escuchando',
    const EstadoCama(fase: FaseCama.escuchando, dijiste: 'qué tengo mañana'),
  ),
  (
    'Pensando',
    const EstadoCama(fase: FaseCama.pensando, dijiste: 'qué tengo mañana'),
  ),
  (
    'Hablando',
    const EstadoCama(
      fase: FaseCama.hablando,
      dijiste: 'qué tengo mañana',
      matix: 'Mañana a las 9 tienes tu clase de prueba. Después, libre.',
    ),
  ),
  ('Dormido', const EstadoCama(matix: kAyudaCama)),
  ('Aviso sin internet', EstadoCama(matix: kSinReconocedor)),
  (
    'Letra grande',
    const EstadoCama(
      fase: FaseCama.hablando,
      dijiste: 'qué tengo mañana',
      matix:
          'Mañana tienes 4 cosas: Clase de prueba a las 9 am. Y 3 cosas '
          'más. ¿Sigo?',
    ),
  ),
];

Widget _panel(String nombre, EstadoCama e, Size tam) => Padding(
  padding: const EdgeInsets.all(12),
  child: Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      Text(
        'Fase: $nombre',
        style: const TextStyle(color: Colors.white70, fontSize: 22),
      ),
      const SizedBox(height: 8),
      DecoratedBox(
        decoration: BoxDecoration(
          border: Border.all(color: Colors.white24, width: 2),
        ),
        child: SizedBox.fromSize(
          size: tam,
          child: Builder(
            builder: (context) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(size: tam, padding: EdgeInsets.zero),
              child: ProviderScope(
                overrides: _overrides(_Escena(const []).puertos, c: _enFase(e)),
                child: const ModoCamaScreen(),
              ),
            ),
          ),
        ),
      ),
    ],
  ),
);

Future<void> _lamina(
  WidgetTester tester, {
  required Size panel,
  required int columnas,
  required String nombre,
}) async {
  SharedPreferences.setMockInitialValues(_aprendido);
  final filas = (_fases.length / columnas).ceil();
  final total = Size(
    columnas * (panel.width + 28) + 24,
    filas * (panel.height + 64) + 24,
  );
  tester.view.physicalSize = total;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final k = GlobalKey();
  await tester.pumpWidget(
    MaterialApp(
      theme: _tema,
      debugShowCheckedModeBanner: false,
      home: RepaintBoundary(
        key: k,
        child: Material(
          color: const Color(0xFF202020),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Wrap(
              children: [for (final (n, e) in _fases) _panel(n, e, panel)],
            ),
          ),
        ),
      ),
    ),
  );
  await _cargarImagenes(tester);
  expect(tester.takeException(), isNull);
  for (final n in ['Te escucho', 'Pensando', 'Dormido']) {
    expect(find.text(n), findsWidgets, reason: n);
  }
  // Las sugerencias aprendidas salen en reposo, listas para empezar.
  expect(find.widgetWithText(OutlinedButton, 'qué tengo mañana'), findsWidgets);
  expect(
    find.widgetWithText(OutlinedButton, 'cómo dormí esta semana'),
    findsWidgets,
  );
  await _capturar(tester, k, nombre, escala: 1.5);
  await _cerrar(tester);
}

void main() {
  setUpAll(_cargarFuentes);

  testWidgets('vertical: la hora, lo de mañana, Matix y la ayuda', (
    tester,
  ) async {
    final k = GlobalKey();
    await _abrir(tester, _Escena(const []), captura: k);
    expect(find.text('11:12'), findsOneWidget);
    expect(find.text('pm'), findsOneWidget);
    expect(find.text('sábado 26'), findsOneWidget);
    expect(find.text('Mañana 9 am'), findsOneWidget);
    expect(find.text('Clase de prueba'), findsOneWidget);
    expect(find.text(kAyudaCama), findsOneWidget);
    expect(find.text('Dormido'), findsOneWidget);
    expect(
      find.byWidgetPredicate(
        (w) => w is Semantics && w.properties.label == 'Matix, dormido',
      ),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
    await _capturar(tester, k, 'modo_cama_vertical');
    await _cerrar(tester);
  });

  testWidgets('un toque conversa: responde en letras grandes', (tester) async {
    final e = _Escena([const OidoTexto('qué tengo mañana')]);
    final k = GlobalKey();
    await _abrir(tester, e, captura: k);
    await tester.tapAt(const Offset(200, 500));
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 500));
    }
    expect(e.preguntas, ['qué tengo mañana']);
    expect(find.text('Mañana a las 9 tienes tu clase.'), findsOneWidget);
    expect(e.oido.escuchoMientrasHablaba, isFalse);
    await _capturar(tester, k, 'modo_cama_respuesta');
    await _cerrar(tester);
  });

  testWidgets('horizontal: entra todo, el título en una línea', (tester) async {
    final e = _Escena([
      const OidoTexto('cuánto gasté hoy'),
    ], respuesta: 'Hoy gastaste S/ 42.50 en comida.');
    final k = GlobalKey();
    await _abrir(tester, e, size: const Size(844, 390), captura: k);
    final titulo = tester.renderObject<RenderParagraph>(
      find.text('Clase de prueba'),
    );
    // Una sola línea: el alto no pasa de una línea de su letra.
    expect(titulo.size.height, lessThan(titulo.text.style!.fontSize! * 1.6));
    await tester.tapAt(const Offset(400, 200));
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 500));
    }
    expect(tester.takeException(), isNull);
    // La plata se oculta en pantalla por defecto.
    expect(find.text('Hoy gastaste S/ ••• en comida.'), findsOneWidget);
    expect(find.textContaining('42.50'), findsNothing);
    await _capturar(tester, k, 'modo_cama_horizontal');
    await _cerrar(tester);
  });

  testWidgets('espejo y girar 180° para proyectar', (tester) async {
    final k = GlobalKey();
    await _abrir(
      tester,
      _Escena(const []),
      size: const Size(844, 390),
      prefs: {'modo_cama_espejo': true, 'modo_cama_girar': true},
      captura: k,
    );
    expect(
      find.byWidgetPredicate(
        (w) => w is Transform && w.transform.storage[0] == -1,
      ),
      findsWidgets,
    );
    expect(
      find.byWidgetPredicate((w) => w is RotatedBox && w.quarterTurns == 2),
      findsOneWidget,
    );
    await _capturar(tester, k, 'modo_cama_espejo');
    await _cerrar(tester);
  });

  testWidgets('sugerencias de esta hora arriba; tocarla la pide', (
    tester,
  ) async {
    final e = _Escena([const OidoTexto('')]);
    await _abrir(tester, e, prefs: _aprendido);
    final chip = find.widgetWithText(OutlinedButton, 'qué tengo mañana');
    expect(chip, findsOneWidget);
    await tester.tap(chip);
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 500));
    }
    expect(e.preguntas, ['qué tengo mañana']);
    await _cerrar(tester);
  });

  testWidgets('lámina vertical: las 4 fases y las sugerencias', (tester) async {
    await _lamina(
      tester,
      panel: const Size(390, 844),
      columnas: 3,
      nombre: 'lamina_modo_cama_vertical',
    );
  });

  testWidgets('lámina horizontal: las 4 fases y las sugerencias', (
    tester,
  ) async {
    await _lamina(
      tester,
      panel: const Size(844, 390),
      columnas: 2,
      nombre: 'lamina_modo_cama_horizontal',
    );
  });

  testWidgets('la noche: guía, en vivo, madrugada y mañana', (tester) async {
    Future<void> foto(
      String nombre,
      DateTime ahora,
      EstadoCama e, {
      String? sonido,
      Size tam = const Size(390, 844),
      String? texto,
    }) async {
      SharedPreferences.setMockInitialValues({});
      tester.view.physicalSize = tam;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final k = GlobalKey();
      final esc = _Escena(const []);
      final p = PuertosCama(
        oido: esc.oido,
        voz: esc.voz,
        preguntar: (_) async => const RespuestaCama(''),
        meVoyADormir: () async {},
        guardarCierre: (_, _) async {},
        anotar: (_) async {},
        sueno: () async => SuenoCama(
          horaDormir: DateTime.utc(2026, 12, 27, 3), // 10 pm
          alarma: DateTime.utc(2026, 12, 27, 11),
        ),
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            puertosCamaProvider.overrideWithValue(p),
            pantallaCamaProvider.overrideWithValue(FakePantalla()),
            primeroMananaCamaProvider.overrideWith((_) async => _manana),
            relojCamaProvider.overrideWithValue(() => ahora),
            ambienteCamaSonandoProvider.overrideWithValue(sonido),
            conversacionCamaProvider.overrideWith((_) => _enFase(e)),
          ],
          child: MaterialApp(
            theme: _tema,
            debugShowCheckedModeBanner: false,
            home: RepaintBoundary(key: k, child: const ModoCamaScreen()),
          ),
        ),
      );
      await _cargarImagenes(tester);
      await tester.pump(const Duration(seconds: 3));
      expect(tester.takeException(), isNull, reason: nombre);
      if (texto != null) {
        expect(find.textContaining(texto), findsOneWidget, reason: nombre);
      }
      await _capturar(tester, k, nombre);
      await _cerrar(tester);
    }

    const ayuda = EstadoCama(matix: kAyudaCama);
    await foto(
      'noche_cerca',
      DateTime(2026, 12, 26, 21, 40),
      ayuda,
      sonido: 'noche',
      texto: 'Te quedan 20 minutos',
    );
    await foto(
      'noche_tarde',
      DateTime(2026, 12, 26, 22, 30),
      ayuda,
      sonido: 'lluvia',
      texto: 'cuéntame algo',
    );
    await foto(
      'noche_respira',
      DateTime(2026, 12, 26, 22, 35),
      const EstadoCama(fase: FaseCama.guia, matix: 'Toma aire', inhala: true),
      sonido: 'mar',
      texto: 'Toma aire',
    );
    await foto(
      'noche_en_vivo',
      DateTime(2026, 12, 26, 22, 10),
      const EstadoCama(
        fase: FaseCama.escuchando,
        dijiste: 'acuérdame mañana de comprar pan',
      ),
      texto: 'acuérdame mañana',
    );
    await foto(
      'noche_madrugada',
      DateTime(2026, 12, 27, 3, 10),
      ayuda,
      texto: 'Todavía es de noche',
    );
    await foto(
      'noche_manana',
      DateTime(2026, 12, 27, 6, 20),
      ayuda,
      texto: 'Hoy 9 am',
    );
    await foto(
      'noche_techo',
      DateTime(2026, 12, 26, 22, 30),
      ayuda,
      sonido: 'mar',
      tam: const Size(844, 390),
    );
    // Teléfono chico.
    await foto(
      'noche_chico',
      DateTime(2026, 12, 26, 22, 30),
      ayuda,
      tam: const Size(360, 640),
    );
  });

  group('nada salta', () {
    for (final tam in [const Size(390, 844), const Size(844, 390)]) {
      testWidgets('hora, Matix y texto en su lugar en las 4 fases ($tam)', (
        tester,
      ) async {
        SharedPreferences.setMockInitialValues(_aprendido);
        tester.view.physicalSize = tam;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final lugares = <String, List<Offset>>{};
        for (final (_, e) in _fases.take(4)) {
          await tester.pumpWidget(
            ProviderScope(
              overrides: _overrides(_Escena(const []).puertos, c: _enFase(e)),
              child: const MaterialApp(home: ModoCamaScreen()),
            ),
          );
          await tester.pump(const Duration(seconds: 1));
          void anotar(String k, Finder f) =>
              (lugares[k] ??= []).add(tester.getCenter(f));
          anotar('hora', find.text('11:12'));
          anotar('matix', find.byType(MatixVivo));
          anotar('nombre', find.text(aspectoMatix(e.fase).nombre));
          await _cerrar(tester);
        }
        for (final MapEntry(:key, :value) in lugares.entries) {
          expect(value.toSet(), hasLength(1), reason: '$key se movió: $value');
        }
      });
    }
  });

  group('a ciegas', () {
    testWidgets('un toque en la esquina conversa; mantener abre los ajustes', (
      tester,
    ) async {
      final e = _Escena([const OidoTexto('gracias')]);
      await _abrir(tester, e);
      await tester.tap(find.byIcon(Icons.tune));
      await tester.pump(const Duration(seconds: 2));
      expect(find.text('Salir del Modo cama'), findsNothing);
      expect(e.oido.limites, hasLength(1));
      await tester.longPress(find.byIcon(Icons.tune));
      await tester.pumpAndSettle();
      expect(find.text('Salir del Modo cama'), findsOneWidget);
      await _cerrar(tester);
    });

    testWidgets('atrás una vez avisa; dos veces sale', (tester) async {
      SharedPreferences.setMockInitialValues({});
      final nav = GlobalKey<NavigatorState>();
      await tester.pumpWidget(
        ProviderScope(
          overrides: _overrides(_Escena(const []).puertos),
          child: MaterialApp(
            navigatorKey: nav,
            home: Builder(
              builder: (context) => TextButton(
                onPressed: () => abrirModoCama(context),
                child: const Text('abrir'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('abrir'));
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await tester.pump();
      expect(find.text(kAvisoSalir), findsOneWidget);
      expect(find.byType(ModoCamaScreen), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(ModoCamaScreen), findsNothing);
      await _cerrar(tester);
    });
  });

  group('toda la noche', () {
    testWidgets('8 horas: suelta la pantalla, no repinta y no deja nada', (
      tester,
    ) async {
      final pantalla = FakePantalla();
      final e = _Escena([const OidoTexto('buenas noches')]);
      await _abrir(tester, e, pantalla: pantalla);
      expect(pantalla.encendida, 1);
      await tester.tapAt(const Offset(200, 500));
      for (var i = 0; i < 4; i++) {
        await tester.pump(const Duration(milliseconds: 500));
      }
      expect(find.text('Dormido'), findsOneWidget);
      await tester.pump(const Duration(seconds: 5));
      final antes = MatixVivo.cuadros;
      // 8 horas, minuto a minuto.
      for (var m = 0; m < 8 * 60; m++) {
        await tester.pump(const Duration(minutes: 1));
      }
      expect(pantalla.soltada, 1, reason: 'se suelta a los 20 min de dormir');
      // Solo los pocos repintados al oscurecer y al soltar, no 60 por segundo.
      expect(MatixVivo.cuadros - antes, lessThan(40));
      // Un toque la vuelve a prender, sin escuchar.
      await tester.tapAt(const Offset(200, 500));
      await tester.pump(const Duration(seconds: 1));
      expect(pantalla.encendida, 2);
      expect(e.oido.limites, hasLength(1));
      await _cerrar(tester);
      // Al salir: pantalla suelta, micrófono y voz cortados.
      expect(pantalla.soltada, 2);
      expect(e.oido.cancelados, greaterThan(0));
      expect(e.voz.detenida, greaterThan(0));
    });

    testWidgets('llamada o alarma: se calla, suelta el micrófono y no vuelve '
        'a escuchar solo', (tester) async {
      final oido = Completer<Oido>();
      final e = _Escena([oido]);
      await _abrir(tester, e);
      await tester.tapAt(const Offset(200, 500));
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('Te escucho'), findsOneWidget);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump(const Duration(seconds: 1));
      expect(e.oido.cancelados, greaterThan(0));
      expect(e.voz.detenida, greaterThan(0));
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      oido.complete(const OidoTexto('qué tengo mañana'));
      await tester.pump(const Duration(seconds: 2));
      expect(find.text('Dormido'), findsOneWidget);
      expect(e.preguntas, isEmpty);
      expect(e.oido.limites, hasLength(1));
      await _cerrar(tester);
    });

    testWidgets('la alarma de mañana se ve bajo la hora', (tester) async {
      await _abrir(tester, _Escena(const []));
      expect(find.text('Alarma 6 am'), findsOneWidget);
      await _cerrar(tester);
    });

    testWidgets('pasada su hora solo se ofrece irse a dormir', (tester) async {
      SharedPreferences.setMockInitialValues(_aprendido);
      final e = _Escena(const []);
      final p = PuertosCama(
        oido: e.oido,
        voz: e.voz,
        preguntar: (_) async => const RespuestaCama(''),
        meVoyADormir: () async {},
        guardarCierre: (_, _) async {},
        anotar: (_) async {},
        sueno: () async =>
            SuenoCama(horaDormir: DateTime.utc(2026, 12, 27, 3)), // 10 pm
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: _overrides(p),
          child: const MaterialApp(home: ModoCamaScreen()),
        ),
      );
      await tester.pump(const Duration(seconds: 1));
      expect(find.widgetWithText(OutlinedButton, kSugerenciaDormir), findsOne);
      expect(find.text('qué tengo mañana'), findsNothing);
      await _cerrar(tester);
    });
  });
}
