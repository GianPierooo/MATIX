// Capturas de la ronda 3 (CAPTURAS=carpeta, FUENTES=carpeta): la barra de
// notificaciones simulada de un martes de oficina (lo que suena y lo que
// entra callado) y la bandeja con la pregunta "¿Bajo este aviso?". Datos de
// la semana simulada (inventados).
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matix/core/comandos/fechas_es.dart';
import 'package:matix/core/notificaciones/plan_avisos.dart';
import 'package:matix/features/avisos/application/aprender_avisos_app.dart';
import 'package:matix/features/avisos/domain/aprender_avisos.dart';
import 'package:matix/features/avisos/domain/bandeja.dart';
import 'package:matix/features/avisos/presentation/bandeja_screen.dart';
import 'package:matix/features/hoy/providers/avisos_hoy_providers.dart';
import 'package:matix/theme/matix_colors.dart';

import 'semana_simulada.dart';

final _capturas = Platform.environment['CAPTURAS'];
final _borde = GlobalKey();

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

String _hora(DateTime t) {
  final p = ahoraLima(t);
  final h = p.hour % 12 == 0 ? 12 : p.hour % 12;
  return '$h:${p.minute.toString().padLeft(2, '0')} ${p.hour < 12 ? 'a. m.' : 'p. m.'}';
}

/// Una barra de notificaciones de Android dibujada a mano (no es la del
/// sistema): lo que sonó con campana, lo callado con la campana tachada.
class _Barra extends StatelessWidget {
  const _Barra({required this.titulo, required this.avisos});
  final String titulo;
  final List<Disparo> avisos;

  @override
  Widget build(BuildContext context) {
    final oscuro = Theme.of(context).brightness == Brightness.dark;
    final fondo = oscuro ? const Color(0xFF1B1B1F) : const Color(0xFFE9E7EF);
    final tarjeta = oscuro ? const Color(0xFF2B2A31) : Colors.white;
    final tenue = oscuro ? Colors.white60 : Colors.black54;
    return ColoredBox(
      color: fondo,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(12, 16, 12, 16),
        children: [
          Text(titulo, style: TextStyle(fontSize: 13, color: tenue)),
          const SizedBox(height: 10),
          for (final d in avisos)
            Container(
              margin: const EdgeInsets.only(bottom: 6),
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
              decoration: BoxDecoration(
                color: tarjeta,
                borderRadius: BorderRadius.circular(18),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  CircleAvatar(
                    radius: 14,
                    backgroundColor: MatixColors.accent,
                    child: const Text(
                      'M',
                      style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                        fontSize: 13,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              'Matix · ${_hora(d.cuando)}',
                              style: TextStyle(fontSize: 12, color: tenue),
                            ),
                            const SizedBox(width: 6),
                            Icon(
                              d.s.callado
                                  ? Icons.notifications_off_outlined
                                  : Icons.notifications_active_outlined,
                              size: 14,
                              color: d.s.callado ? tenue : MatixColors.accent,
                            ),
                            if (d.s.callado) ...[
                              const SizedBox(width: 3),
                              Text(
                                'callado',
                                style: TextStyle(fontSize: 12, color: tenue),
                              ),
                            ],
                          ],
                        ),
                        const SizedBox(height: 2),
                        Text(
                          sinEmojis(d.s.titulo),
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 14,
                          ),
                        ),
                        Text(
                          sinEmojis(d.s.cuerpo),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 13, color: tenue),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

Future<void> _montar(WidgetTester t, Brightness brillo, Widget hijo) async {
  MatixColors.usar(brillo);
  addTearDown(() => MatixColors.usar(Brightness.light));
  t.view.physicalSize = const Size(400, 1300);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(
    RepaintBoundary(
      key: _borde,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          brightness: brillo,
          fontFamily: 'Roboto',
          colorSchemeSeed: MatixColors.accent,
          scaffoldBackgroundColor: MatixColors.bg,
        ),
        home: hijo,
      ),
    ),
  );
  for (var i = 0; i < 12; i++) {
    await t.pump(const Duration(milliseconds: 250));
  }
}

void main() {
  setUpAll(_fuentes);
  final semana = semanaCompleta();

  for (final brillo in Brightness.values) {
    testWidgets('barra de un martes de oficina (${brillo.name})', (t) async {
      final mar = lineaDelDia(1, semana).reversed.toList();
      await _montar(
        t,
        brillo,
        Scaffold(
          body: _Barra(
            titulo:
                'Martes 5 de enero, 10 p. m. · ${mar.length} avisos del día',
            avisos: mar,
          ),
        ),
      );
      expect(find.textContaining('Matix ·'), findsWidgets);
      await _foto(t, 'barra_martes_${brillo.name}');
    });

    testWidgets('bandeja con "¿Bajo este aviso?" (${brillo.name})', (t) async {
      final jue = lineaDelDia(3, semana);
      final ahora = lima(diaN(3), 18);
      final entregados = [
        for (final d in jue)
          if (!d.cuando.isAfter(ahora)) d.s.copyWith(cuando: d.cuando),
      ];
      final cuenta = CuentaAviso(
        veces: [
          for (var i = 0; i < 6; i++)
            (cuando: lima(diaN(3), 15), atendido: false),
        ],
        hasta: lima(diaN(3), 15),
        titulo: 'Otro vaso de agua',
        hora: 15 * 60,
      );
      await _montar(
        t,
        brillo,
        ProviderScope(
          overrides: [
            bandejaProvider.overrideWith(
              (ref) async => armarBandeja(
                entregados: entregados,
                bitacora: const [],
                activas: null,
                ahora: ahora,
              ),
            ),
            avisosHoyProvider.overrideWith((ref) async => const []),
            preguntaAvisoProvider.overrideWith(
              (ref) async => (tipo: kClaveAgua, cuenta: cuenta, desde: null),
            ),
          ],
          child: const BandejaAvisosScreen(),
        ),
      );
      expect(find.text('¿Bajo "Otro vaso de agua"?'), findsOneWidget);
      expect(find.text('Sí, callado'), findsOneWidget);
      await _foto(t, 'bandeja_pregunta_${brillo.name}');
    });
  }
}
