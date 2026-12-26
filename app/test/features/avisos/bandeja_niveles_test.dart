// La bandeja con niveles: cada tarjeta dice su nivel con texto e ícono (no
// solo color), lo urgente va arriba y lo atendido queda discreto. Con
// CAPTURAS=carpeta y FUENTES=carpeta deja un PNG en claro y en oscuro.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matix/core/comandos/fechas_es.dart' show limaAInstante;
import 'package:matix/core/notificaciones/plan_avisos.dart';
import 'package:matix/features/avisos/domain/bandeja.dart';
import 'package:matix/features/avisos/presentation/bandeja_screen.dart';
import 'package:matix/features/hoy/domain/aviso_hoy.dart';
import 'package:matix/features/hoy/providers/avisos_hoy_providers.dart';
import 'package:matix/theme/matix_colors.dart';

final _capturas = Platform.environment['CAPTURAS'];
final _borde = GlobalKey();

DateTime lima(int a, int m, int d, int h, [int min = 0]) =>
    limaAInstante(DateTime.utc(a, m, d, h, min));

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

Bandeja _bandeja() {
  final ahora = lima(2026, 12, 26, 20);
  SolicitudAviso s(
    int id,
    String t,
    String c,
    DateTime cuando,
    NivelAviso n, {
    CanalNotif canal = CanalNotif.recordatorios,
    AccionesAviso acciones = AccionesAviso.ninguna,
  }) => SolicitudAviso(
    id: id,
    canal: canal,
    titulo: t,
    cuerpo: c,
    cuando: cuando,
    nivel: n,
    acciones: acciones,
    payload: 'tarea:$id',
  );
  return armarBandeja(
    entregados: [
      s(
        1,
        '🏃 Correr 5 km',
        'Tu hábito de hoy.',
        lima(2026, 12, 26, 19, 30),
        NivelAviso.normal,
        canal: CanalNotif.ejercicio,
      ),
      s(
        2,
        'Pagar luz',
        'S/ 89.90 vence hoy.',
        lima(2026, 12, 26, 9),
        NivelAviso.urgente,
        canal: CanalNotif.pagos,
        acciones: AccionesAviso.pago,
      ),
      s(
        3,
        'Cita con el dentista 🦷',
        'En 1 hora.',
        lima(2026, 12, 26, 18),
        NivelAviso.importante,
        acciones: AccionesAviso.posponer,
      ),
      s(
        4,
        'Llamar al banco',
        'Ya se pasó la hora.',
        lima(2026, 12, 26, 17),
        NivelAviso.urgente,
        acciones: AccionesAviso.tarea,
      ),
      s(
        5,
        'Resumen de la mañana',
        'Hoy: Pagar luz, Llamar al banco y 2 más.',
        lima(2026, 12, 25, 7),
        NivelAviso.normal,
        canal: CanalNotif.resumen,
      ),
    ],
    bitacora: [
      (id: 4, accion: AccionNotif.hecho, en: lima(2026, 12, 26, 17, 5)),
    ],
    activas: null,
    ahora: ahora,
  );
}

Future<void> _montar(WidgetTester t, Brightness brillo) async {
  MatixColors.usar(brillo);
  addTearDown(() => MatixColors.usar(Brightness.light));
  t.view.physicalSize = const Size(400, 980);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(
    ProviderScope(
      overrides: [
        bandejaProvider.overrideWith((ref) async => _bandeja()),
        avisosHoyProvider.overrideWith(
          (ref) async => [
            AvisoHoy(
              id: 'p1',
              area: AreaAviso.values.first,
              prioridad: PrioridadAviso.urgente,
              titulo: 'Pagar internet vence hoy',
              detalle: 'S/ 99.00',
              accion: 'Ya pagué',
              alAccionar: () async {},
            ),
          ],
        ),
      ],
      child: RepaintBoundary(
        key: _borde,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: ThemeData(
            brightness: brillo,
            fontFamily: 'Roboto',
            scaffoldBackgroundColor: MatixColors.bg,
          ),
          home: const BandejaAvisosScreen(),
        ),
      ),
    ),
  );
  for (var i = 0; i < 12; i++) {
    await t.pump(const Duration(milliseconds: 250));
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
  setUpAll(_fuentes);

  for (final brillo in Brightness.values) {
    testWidgets('bandeja por nivel (${brillo.name})', (t) async {
      await _montar(t, brillo);
      // El nivel se lee con texto, no solo con color.
      expect(find.text('Urgente'), findsWidgets);
      expect(find.text('Importante'), findsOneWidget);
      expect(find.text('Normal'), findsWidgets);
      // Sin emojis al mostrar.
      expect(find.text('Correr 5 km'), findsOneWidget);
      expect(find.text('Cita con el dentista'), findsOneWidget);
      // Lo urgente sin atender va antes que lo normal; lo hecho, al final.
      final y = {
        for (final x in ['Pagar luz', 'Cita con el dentista', 'Correr 5 km'])
          x: t.getTopLeft(find.text(x)).dy,
      };
      expect(y['Pagar luz']! < y['Cita con el dentista']!, isTrue);
      expect(y['Cita con el dentista']! < y['Correr 5 km']!, isTrue);
      // La acción principal es un botón lleno.
      expect(find.widgetWithText(FilledButton, 'Ya pagué'), findsWidgets);
      await _foto(t, 'bandeja_${brillo.name}');
    });
  }
}
