import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matix/features/modo_cama/application/conversacion_cama.dart';
import 'package:matix/features/modo_cama/application/puertos_cama.dart';
import 'package:matix/features/modo_cama/presentation/modo_cama_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fakes_cama.dart';

/// Datos inventados: nada de Gian.
final _ahora = DateTime(2026, 12, 26, 23, 12);
final _manana = (
  titulo: 'Clase de prueba',
  inicio: DateTime.utc(2026, 12, 27, 14), // 9 am en Lima
);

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
  );
}

Future<void> _abrir(
  WidgetTester tester,
  _Escena e, {
  Size size = const Size(390, 844),
  Map<String, Object> prefs = const {},
  GlobalKey? captura,
}) async {
  SharedPreferences.setMockInitialValues(prefs);
  tester.view.physicalSize = size * 3;
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        puertosCamaProvider.overrideWithValue(e.puertos),
        primeroMananaCamaProvider.overrideWith((_) async => _manana),
        relojCamaProvider.overrideWithValue(() => _ahora),
      ],
      child: MaterialApp(
        theme: ThemeData(fontFamily: 'Capturas'),
        home: RepaintBoundary(key: captura, child: const ModoCamaScreen()),
      ),
    ),
  );
  await tester.pump();
  await tester.pump();
}

/// Si CAPTURAS_CAMA apunta a una carpeta, guarda la pantalla ahí (PNG). En
/// el CI no se define y no hace nada.
final _dirCapturas = Platform.environment['CAPTURAS_CAMA'];

Future<void> _capturar(WidgetTester tester, GlobalKey k, String nombre) async {
  final dir = _dirCapturas;
  if (dir == null) return;
  await tester.runAsync(() async {
    final b = k.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final img = await b.toImage(pixelRatio: 2);
    final png = await img.toByteData(format: ui.ImageByteFormat.png);
    File('$dir/$nombre.png').writeAsBytesSync(png!.buffer.asUint8List());
  });
}

Future<void> _fuente() async {
  final dir = _dirCapturas;
  if (dir == null) return;
  final f = File(r'C:\Windows\Fonts\segoeui.ttf');
  if (!f.existsSync()) return;
  final l = FontLoader('Capturas')
    ..addFont(Future.value(ByteData.sublistView(f.readAsBytesSync())));
  await l.load();
}

Future<void> _cerrar(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(seconds: 1));
}

void main() {
  setUpAll(_fuente);

  testWidgets('vertical: la hora, lo de mañana y la ayuda', (tester) async {
    final k = GlobalKey();
    await _abrir(tester, _Escena(const []), captura: k);
    expect(find.text('11:12'), findsOneWidget);
    expect(find.text('pm'), findsOneWidget);
    expect(find.text('sábado 26'), findsOneWidget);
    expect(find.text('Mañana 9 am · Clase de prueba'), findsOneWidget);
    expect(find.text(kAyudaCama), findsOneWidget);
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

  testWidgets('horizontal: entra todo sin desbordarse', (tester) async {
    final e = _Escena([
      const OidoTexto('cuánto gasté hoy'),
    ], respuesta: 'Hoy gastaste S/ 42.50 en comida.');
    final k = GlobalKey();
    await _abrir(tester, e, size: const Size(844, 390), captura: k);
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
    await _abrir(
      tester,
      e,
      prefs: {
        'modo_cama_aprendido_v1':
            '[{"t":"qué tengo mañana","en":"2026-12-24T23:00:00.000"},'
            '{"t":"qué tengo mañana","en":"2026-12-25T23:05:00.000"}]',
      },
    );
    final chip = find.widgetWithText(OutlinedButton, 'qué tengo mañana');
    expect(chip, findsOneWidget);
    await tester.tap(chip);
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 500));
    }
    expect(e.preguntas, ['qué tengo mañana']);
    await _cerrar(tester);
  });
}
