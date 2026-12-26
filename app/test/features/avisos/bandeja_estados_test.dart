// La bandeja vacía, con pocos y con muchos avisos (textos nuevos de la
// semana simulada, datos inventados). Con CAPTURAS=carpeta y FUENTES=carpeta
// deja un PNG de cada una en claro y en oscuro.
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
import 'package:matix/features/hoy/providers/avisos_hoy_providers.dart';
import 'package:matix/theme/matix_colors.dart';

final _capturas = Platform.environment['CAPTURAS'];
final _borde = GlobalKey();

DateTime _l(int d, int h, [int m = 0]) =>
    limaAInstante(DateTime.utc(2027, 1, d, h, m));

final _ahora = _l(6, 18);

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

SolicitudAviso _s(
  int id,
  String t,
  String c,
  DateTime cuando,
  NivelAviso n, {
  CanalNotif canal = CanalNotif.recordatorios,
  AccionesAviso acciones = AccionesAviso.ninguna,
  String? payload,
}) => SolicitudAviso(
  id: id,
  canal: canal,
  titulo: t,
  cuerpo: c,
  cuando: cuando,
  nivel: n,
  acciones: acciones,
  payload: payload ?? 'tarea:$id',
);

final _pocos = [
  _s(
    1,
    'Paga Luz hoy',
    'S/ 120.00. Si ya lo hiciste, toca Ya pagué.',
    _l(6, 9),
    NivelAviso.urgente,
    canal: CanalNotif.pagos,
    acciones: AccionesAviso.pago,
    payload: 'pago:1',
  ),
  _s(
    2,
    '2 cosas para esta tarde',
    'Toma un vaso de agua y ¿Ya almorzaste?',
    _l(6, 13),
    NivelAviso.normal,
    canal: CanalNotif.nutricion,
    payload: 'hoy',
  ),
];

final _muchos = [
  ..._pocos,
  _s(
    3,
    'Buenos días',
    'Hoy tienes 1 evento. Lo primero: Oficina a las 9:00 am.',
    _l(6, 7),
    NivelAviso.normal,
    canal: CanalNotif.resumen,
    payload: 'manana',
  ),
  _s(
    4,
    '¿Ya desayunaste?',
    'Anótalo en Nutrición de un toque.',
    _l(6, 8, 30),
    NivelAviso.normal,
    canal: CanalNotif.nutricion,
    payload: 'nutricion',
  ),
  _s(
    5,
    'Oficina',
    'Empieza en 15 min, a las 9:00 am.',
    _l(6, 8, 45),
    NivelAviso.importante,
    acciones: AccionesAviso.posponer,
    payload: 'evento:5',
  ),
  _s(
    6,
    'Mañana vence lo de Carlos',
    'Toca para ver el detalle en Matix.',
    _l(6, 9),
    NivelAviso.importante,
    canal: CanalNotif.pagos,
    payload: 'deuda:6',
  ),
  _s(
    7,
    'Toma un vaso de agua',
    'Y súmalo en Nutrición.',
    _l(6, 15),
    NivelAviso.normal,
    canal: CanalNotif.nutricion,
    payload: 'nutricion',
  ),
  _s(
    8,
    'Ordena 5 tareas que se pasaron',
    'Renovar DNI, Comprar pilas, Revisar correo y 2 más. Elige cuál va hoy.',
    _l(6, 17),
    NivelAviso.importante,
    canal: CanalNotif.vencidas,
    payload: 'hoy',
  ),
  _s(
    9,
    'Enviar informe',
    'Vence hoy a las 12:00 pm.',
    _l(5, 10),
    NivelAviso.importante,
    acciones: AccionesAviso.tarea,
  ),
  _s(
    10,
    'Paga Luz mañana',
    'S/ 120.00. Cuando lo hagas, toca Ya pagué y listo.',
    _l(5, 9),
    NivelAviso.importante,
    canal: CanalNotif.pagos,
    acciones: AccionesAviso.pago,
    payload: 'pago:10',
  ),
  _s(
    11,
    '¿Cerramos el día?',
    'Anota tres cosas que sí hiciste. Son dos minutos.',
    _l(5, 21, 30),
    NivelAviso.normal,
    canal: CanalNotif.resumen,
    payload: 'cierre_dia',
  ),
];

Future<void> _montar(
  WidgetTester t,
  Brightness brillo,
  List<SolicitudAviso> entregados,
) async {
  MatixColors.usar(brillo);
  addTearDown(() => MatixColors.usar(Brightness.light));
  t.view.physicalSize = const Size(400, 1100);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(
    ProviderScope(
      overrides: [
        bandejaProvider.overrideWith(
          (ref) async => armarBandeja(
            entregados: entregados,
            bitacora: [
              if (entregados.length > 2)
                (id: 9, accion: AccionNotif.hecho, en: _l(5, 11)),
            ],
            activas: null,
            ahora: _ahora,
          ),
        ),
        avisosHoyProvider.overrideWith((ref) async => const []),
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
    testWidgets('bandeja vacía (${brillo.name})', (t) async {
      await _montar(t, brillo, const []);
      expect(find.byType(Card), findsNothing);
      await _foto(t, 'bandeja_vacia_${brillo.name}');
    });

    testWidgets('bandeja con pocos (${brillo.name})', (t) async {
      await _montar(t, brillo, _pocos);
      expect(find.text('Paga Luz hoy'), findsOneWidget);
      expect(find.text('2 cosas para esta tarde'), findsOneWidget);
      await _foto(t, 'bandeja_pocos_${brillo.name}');
    });

    testWidgets('bandeja con muchos (${brillo.name})', (t) async {
      await _montar(t, brillo, _muchos);
      expect(find.text('Paga Luz hoy'), findsOneWidget);
      await _foto(t, 'bandeja_muchos_${brillo.name}');
    });
  }
}
