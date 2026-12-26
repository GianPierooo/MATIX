import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:matix/features/hoy/domain/hoy.dart' show pared;
import 'package:matix/core/reloj.dart';
import 'package:matix/features/eventos/domain/evento.dart';
import 'package:matix/features/eventos/providers/eventos_providers.dart';
import 'package:matix/features/sueno/domain/horario_sueno.dart';
import 'package:matix/features/sueno/providers/sueno_providers.dart';
import 'package:matix/features/tareas/domain/tarea.dart';
import 'package:matix/features/tareas/providers/tareas_providers.dart';
import 'package:matix/screens/agenda_screen.dart';
import 'package:matix/theme/matix_colors.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// La Agenda viva con datos inventados (nada personal): lo que pasa ahora,
/// lo que sigue, el hueco que se corta a la hora de dormir, la tarea que
/// cabe en un hueco, los títulos sin emojis y las rutinas juntas.
///
/// Con CAPTURAS=carpeta y FUENTES=carpeta (Roboto-Regular.ttf,
/// Roboto-Bold.ttf, MaterialIcons-Regular.otf) deja un PNG por tema.
final _capturas = Platform.environment['CAPTURAS'];
final _borde = GlobalKey();

class _RelojFijo extends RelojMinuto {
  _RelojFijo(this.t);
  final DateTime t;
  @override
  DateTime build() => t;
}

// Hoy en Lima, y un instante de hoy a la hora [h]:[m] de Lima.
final _hoyL = pared(DateTime.now());
DateTime _lima(int dias, int h, [int m = 0]) =>
    DateTime.utc(_hoyL.year, _hoyL.month, _hoyL.day + dias, h + 5, m);
final _base = DateTime.utc(2026, 1, 1);

Evento _ev(String id, String titulo, DateTime ini, int min) => Evento(
  id: id,
  titulo: titulo,
  iniciaEn: ini,
  terminaEn: ini.add(Duration(minutes: min)),
  creadoEn: _base,
  actualizadoEn: _base,
);

List<Evento> _eventos() => [
  _ev('a', '☕ Desayuno', _lima(0, 8), 30),
  _ev('b', 'Reunión de equipo', _lima(0, 10), 60),
  _ev('c', 'Gimnasio', _lima(0, 12), 60),
  _ev('d', '🛌 A DORMIR', _lima(0, 23, 30), 30),
  for (var d = 1; d <= 6; d++) ...[
    _ev('w$d', '☀️ Despertar', _lima(d, 7), 10),
    _ev('s$d', '🛌 A DORMIR', _lima(d, 23, 30), 30),
  ],
  // A las 3 pm de Lima: no cruza la medianoche de UTC (el CI corre en UTC y
  // los días se arman con la hora del teléfono).
  _ev('x', 'Clase de inglés', _lima(2, 15), 90),
];

List<Tarea> _tareas() => [
  Tarea(
    id: 't1',
    titulo: 'Ordenar recibos',
    venceEn: _lima(0, 0),
    prioridad: Prioridad.alta,
    creadaEn: _base,
    actualizadaEn: _base,
  ),
];

Future<void> _fuentes() async {
  final dir = Platform.environment['FUENTES'];
  if (_capturas == null || dir == null) return;
  Future<ByteData> f(String n) async =>
      ByteData.sublistView(File('$dir/$n').readAsBytesSync());
  await (FontLoader(
    'MaterialIcons',
  )..addFont(f('MaterialIcons-Regular.otf'))).load();
  await (FontLoader('Roboto')
        ..addFont(f('Roboto-Regular.ttf'))
        ..addFont(f('Roboto-Bold.ttf')))
      .load();
}

Future<void> _montar(WidgetTester t, Brightness b) async {
  SharedPreferences.setMockInitialValues({});
  MatixColors.usar(b);
  addTearDown(() => MatixColors.usar(Brightness.light));
  t.view.physicalSize = const Size(390, 1400);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(
    ProviderScope(
      overrides: [
        relojMinutoProvider.overrideWith(() => _RelojFijo(_lima(0, 10, 35))),
        tareasProvider.overrideWith((ref) async => _tareas()),
        eventosProvider.overrideWith((ref) async => _eventos()),
        horarioSuenoProvider.overrideWith(
          (ref) async => HorarioSueno.igual(
            const DiaSueno(dormir: 22 * 60, despertar: 7 * 60),
          ),
        ),
      ],
      child: RepaintBoundary(
        key: _borde,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: ThemeData(
            brightness: b,
            fontFamily: 'Roboto',
            scaffoldBackgroundColor: MatixColors.bg,
          ),
          home: const AgendaScreen(),
        ),
      ),
    ),
  );
  for (var i = 0; i < 20; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _foto(WidgetTester t, String nombre) async {
  final dir = _capturas;
  if (dir == null) return;
  await t.runAsync(() async {
    final r =
        _borde.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final img = await r.toImage(pixelRatio: 2);
    final b = await img.toByteData(format: ui.ImageByteFormat.png);
    File('$dir/$nombre.png').writeAsBytesSync(b!.buffer.asUint8List());
  });
}

void main() {
  setUpAll(() async {
    await initializeDateFormatting('es');
  });

  for (final b in Brightness.values) {
    testWidgets('Agenda viva (${b.name})', (t) async {
      await t.runAsync(_fuentes);
      await _montar(t, b);
      expect(t.takeException(), isNull);

      // Lo que pasa ahora y lo que sigue.
      expect(find.text('Ahora · termina en 25 min'), findsOneWidget);
      expect(find.text('Empieza en 1 h 25 min'), findsOneWidget);
      // Sin emojis en lo que se ve.
      expect(find.textContaining('🛌'), findsNothing);
      expect(find.textContaining('☕'), findsNothing);
      expect(find.text('Desayuno'), findsOneWidget);
      // El hueco que se corta por dormir lo dice.
      expect(
        find.textContaining('Libre hasta tu hora de dormir'),
        findsOneWidget,
      );
      // Una tarea pendiente que cabe en un hueco.
      expect(find.text('Avanza «Ordenar recibos» aquí'), findsOneWidget);
      // Cada tipo con su ícono (no solo color).
      expect(find.byIcon(Icons.work_outline), findsOneWidget);
      expect(find.byIcon(Icons.favorite_border), findsOneWidget);

      await _foto(t, 'agenda_viva_${b.name}');
    });
  }

  testWidgets('los días que solo traen rutinas no llenan la lista', (t) async {
    await _montar(t, Brightness.light);
    // Mañana solo trae Despertar y A dormir: no sale como día aparte; el
    // de la clase sí, con las rutinas juntas en una línea.
    expect(find.textContaining('Clase de inglés'), findsOneWidget);
    // El orden depende de la zona del teléfono (en UTC, A dormir cae pasada
    // la medianoche): solo se mira que vayan juntas en una línea.
    expect(
      find.textContaining(
        RegExp(
          r'^Rutina · .*Despertar.*A DORMIR|^Rutina · .*A DORMIR.*Despertar',
        ),
      ),
      findsOneWidget,
    );
  });
}
