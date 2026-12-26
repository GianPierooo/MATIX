import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:matix/core/reloj.dart';
import 'package:matix/features/eventos/domain/evento.dart';
import 'package:matix/features/eventos/providers/eventos_providers.dart';
import 'package:matix/features/hoy/domain/animo_matix.dart';
import 'package:matix/features/hoy/domain/hoy.dart';
import 'package:matix/features/hoy/presentation/hoy_screen.dart';
import 'package:matix/features/hoy/presentation/matix_hoy.dart';
import 'package:matix/features/hoy/providers/avisos_hoy_providers.dart';
import 'package:matix/features/tareas/domain/tarea.dart';
import 'package:matix/features/tareas/providers/tareas_providers.dart';
import 'package:matix/features/sueno/application/recuperar_sueno.dart';
import 'package:matix/features/sueno/domain/recuperar_sueno.dart';
import 'package:matix/screens/home_shell.dart';
import 'package:matix/widgets/matix_animado.dart';
import 'package:matix/theme/matix_colors.dart';
import 'package:matix/theme/matix_spacing.dart';
import 'package:matix/widgets/matix_personaje.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _RelojFijo extends RelojMinuto {
  _RelojFijo(this.t);
  final DateTime t;
  @override
  DateTime build() => t;
}

// Lima = UTC-5.
DateTime lima(int h, [int m = 0, int dia = 11]) =>
    DateTime.utc(2026, 12, dia, h + 5, m);

Tarea _t(
  String id,
  String titulo, {
  DateTime? vence,
  bool hecha = false,
  DateTime? hechaEn,
}) => Tarea(
  id: id,
  titulo: titulo,
  venceEn: vence,
  completada: hecha,
  completadaEn: hechaEn,
  creadaEn: DateTime.utc(2026),
  actualizadaEn: DateTime.utc(2026),
);

EstadoMatixHoy _estado(DateTime ahora, List<Tarea> todas) => estadoMatixHoy(
  ahora: ahora,
  pendientesHoy: tareasParaHoy(todas, ahora),
  hechasHoy: completadasHoy(todas, ahora),
  atrasadas: atrasadas(todas, ahora),
  siguiente: siguienteDeHoy(const [], tareasParaHoy(todas, ahora), ahora),
);

Future<void> _hoy(
  WidgetTester t, {
  required DateTime hora,
  List<Tarea> tareas = const [],
  Size tam = const Size(390, 844),
  double abajo = 34,
  bool sinMovimiento = false,
  SugerenciaSueno? sueno,
}) async {
  MatixHoy.reiniciarEntrada();
  SharedPreferences.setMockInitialValues({});
  t.view.physicalSize = tam;
  t.view.devicePixelRatio = 1;
  t.view.viewPadding = FakeViewPadding(top: 47, bottom: abajo);
  t.view.padding = FakeViewPadding(top: 47, bottom: abajo);
  addTearDown(t.view.reset);
  if (sinMovimiento) {
    t.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(t.platformDispatcher.clearAccessibilityFeaturesTestValue);
  }
  await t.pumpWidget(
    ProviderScope(
      overrides: [
        relojMinutoProvider.overrideWith(() => _RelojFijo(hora)),
        tareasProvider.overrideWith((ref) async => tareas),
        eventosProvider.overrideWith((ref) async => const <Evento>[]),
        avisosHoyProvider.overrideWith((ref) async => const []),
        recuperarSuenoProvider.overrideWith((ref) async => sueno),
      ],
      child: MaterialApp(
        home: Scaffold(
          extendBody: true,
          body: const HoyScreen(),
          bottomNavigationBar: barraNavegacionParaPrueba(),
        ),
      ),
    ),
  );
  for (var i = 0; i < 20; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  setUpAll(() => initializeDateFormatting('es'));

  group('ánimo de Matix (puro)', () {
    test('de mañana saluda y dice cuántas cosas hay', () {
      final e = _estado(lima(8), [
        _t('a', 'Pagar la luz', vence: lima(23)),
        _t('b', 'Leer', vence: lima(23)),
      ]);
      expect(e.animo, AnimoMatix.saluda);
      expect(e.frases.first, 'Hoy tienes 2 cosas. Empieza por la más corta.');
    });

    test('de tarde, atento y con lo que toca y cuándo', () {
      final e = _estado(lima(15), [
        _t('a', 'Llamar al banco', vence: lima(15, 45)),
      ]);
      expect(e.animo, AnimoMatix.atento);
      expect(e.frases.first, 'Llamar al banco, en 45 min.');
    });

    test('se preocupa con lo de esta semana que se pasó', () {
      final e = _estado(lima(15), [
        _t('a', 'Renovar el DNI', vence: lima(10, 0, 9)),
      ]);
      expect(e.animo, AnimoMatix.preocupado);
      expect(e.frases.first, startsWith('Se te pasó: Renovar el DNI.'));
    });

    test('lo atrasado de hace meses no lo deja preocupado', () {
      final e = _estado(lima(15), [
        _t(
          'a',
          'Algo viejo',
          vence: lima(10, 0, 1).subtract(const Duration(days: 60)),
        ),
      ]);
      expect(e.animo, AnimoMatix.atento);
    });

    test('celebra cuando cierras todo lo de hoy', () {
      final e = _estado(lima(16), [
        _t('a', 'Pagar', vence: lima(12), hecha: true, hechaEn: lima(11)),
        _t('b', 'Leer', vence: lima(20), hecha: true, hechaEn: lima(14)),
      ]);
      expect(e.animo, AnimoMatix.celebra);
      expect(e.frases.first, 'Cerraste las 2 de hoy. Te ganaste un respiro.');
    });

    test('de noche duerme, aunque haya pendientes', () {
      final e = _estado(lima(23), [_t('a', 'Leer', vence: lima(23, 30))]);
      expect(e.animo, AnimoMatix.duerme);
      expect(e.frases, contains(startsWith('Quedaron 1 pendiente')));
    });

    test('sin nada: día libre', () {
      final e = _estado(lima(15), const []);
      expect(e.frases, [
        'Día libre por ahora. Si algo se te ocurre, anótalo abajo.',
      ]);
    });

    test('un título largo se corta para caber', () {
      final e = _estado(lima(15), [
        _t(
          'a',
          'Una tarea con un nombre larguísimo que no entra',
          vence: lima(16),
        ),
      ]);
      expect(e.frases.first.length, lessThan(60));
      expect(e.frases.first, contains('…'));
    });
  });

  group('Matix en Hoy', () {
    testWidgets('grande, con saludo y una frase con tus datos', (t) async {
      await _hoy(
        t,
        hora: lima(8),
        tareas: [_t('a', 'Pagar la luz', vence: lima(23))],
      );
      expect(find.byType(MatixHoy), findsOneWidget);
      expect(find.text('Buenos días'), findsOneWidget);
      expect(
        find.text('Hoy tienes 1 cosa. Empieza por la más corta.'),
        findsOneWidget,
      );
      expect(t.getSize(find.byType(MatixHoy)).height, lessThan(190));
    });

    testWidgets('al tocarlo cambia la frase y vuelve a la primera', (t) async {
      await _hoy(
        t,
        hora: lima(15),
        tareas: [_t('a', 'Llamar al banco', vence: lima(15, 45))],
      );
      expect(find.text('Llamar al banco, en 45 min.'), findsOneWidget);
      await t.tap(find.byType(MatixHoy));
      for (var i = 0; i < 10; i++) {
        await t.pump(const Duration(milliseconds: 100));
      }
      expect(find.text('Llamar al banco, en 45 min.'), findsNothing);
      expect(find.textContaining('Hoy tienes 1 cosa'), findsOneWidget);
      // De tarde, tu porqué del día va al final, con su acceso.
      await t.tap(find.byType(MatixHoy));
      for (var i = 0; i < 10; i++) {
        await t.pump(const Duration(milliseconds: 100));
      }
      expect(find.text('Mis porqués'), findsOneWidget);
      await t.tap(find.byType(MatixHoy));
      for (var i = 0; i < 10; i++) {
        await t.pump(const Duration(milliseconds: 100));
      }
      expect(find.text('Llamar al banco, en 45 min.'), findsOneWidget);
      expect(find.text('Mis porqués'), findsNothing);
    });

    testWidgets('de noche duerme', (t) async {
      await _hoy(t, hora: lima(23));
      expect(
        find.descendant(
          of: find.byType(MatixHoy),
          matching: find.byWidgetPredicate(
            (w) => w is MatixPersonaje && w.gesto == GestoMatix.duerme,
          ),
        ),
        findsOneWidget,
      );
    });

    testWidgets('con algo atrasado se preocupa', (t) async {
      await _hoy(
        t,
        hora: lima(15),
        tareas: [_t('a', 'Renovar el DNI', vence: lima(10, 0, 9))],
      );
      expect(
        find.descendant(
          of: find.byType(MatixHoy),
          matching: find.byWidgetPredicate(
            (w) => w is MatixPersonaje && w.gesto == GestoMatix.sorpresa,
          ),
        ),
        findsOneWidget,
      );
    });

    testWidgets('con reducir movimiento queda quieto (nada que animar)', (
      t,
    ) async {
      await _hoy(t, hora: lima(23), sinMovimiento: true);
      // Sin animaciones en curso: se asienta del todo.
      await t.pumpAndSettle();
      expect(find.byType(MatixHoy), findsOneWidget);
      expect(find.text('z'), findsNothing);
    });

    for (final (tam, abajo) in const [
      (Size(390, 844), 34.0),
      (Size(360, 800), 24.0),
      (Size(320, 568), 0.0),
    ]) {
      testWidgets(
        '${tam.width.round()}x${tam.height.round()}: lo primero del día se '
        've sin deslizar',
        (t) async {
          for (final b in Brightness.values) {
            MatixColors.usar(b);
            addTearDown(() => MatixColors.usar(Brightness.light));
            await _hoy(
              t,
              hora: lima(15),
              tam: tam,
              abajo: abajo,
              tareas: [_t('a', 'Llamar al banco', vence: lima(15, 45))],
            );
            expect(t.takeException(), isNull);
            // La tarjeta AHORA (lo primero del día) empieza bien arriba de
            // la barra "Anota algo", con espacio para verse.
            final barra = t.getRect(find.text('Anota algo…')).top;
            final ahora = t.getRect(find.text('Llamar al banco').first).top;
            expect(
              ahora,
              lessThan(barra - 40),
              reason: 'la tarjeta de ahora queda tapada (${b.name})',
            );
            expect(
              t.getRect(find.byType(MatixHoy)).bottom,
              lessThan(
                tam.height -
                    MatixLayout.altoBarra(t.element(find.byType(MatixHoy))),
              ),
            );
          }
        },
      );
    }

    testWidgets('un solo Matix en la pantalla, también de noche', (t) async {
      for (final hora in [lima(8), lima(21)]) {
        await _hoy(
          t,
          hora: hora,
          tareas: [_t('a', 'Leer', vence: lima(23, 30))],
        );
        // En Hoy (la barra de abajo tiene su propio botón de Matix).
        final personajes = find.descendant(
          of: find.byType(HoyScreen),
          matching: find.byWidgetPredicate(
            (w) => w is MatixPersonaje || w is MatixAnimado,
          ),
        );
        final fuera = personajes.evaluate().where(
          (e) => find
              .ancestor(
                of: find.byElementPredicate((x) => x == e),
                matching: find.byType(MatixHoy),
              )
              .evaluate()
              .isEmpty,
        );
        // El de "jalar para recargar" está invisible hasta que jalas.
        final visibles = fuera.where((e) {
          final op = e.findAncestorWidgetOfExactType<AnimatedOpacity>();
          return op == null || op.opacity > 0;
        });
        expect(visibles, isEmpty, reason: 'otro Matix fuera de la tarjeta');
      }
    });

    testWidgets('cerrar todo: sin "Terminaste todo" aparte, lo dice Matix', (
      t,
    ) async {
      await _hoy(
        t,
        hora: lima(16),
        tareas: [
          _t('a', 'Pagar', vence: lima(12), hecha: true, hechaEn: lima(11)),
        ],
      );
      expect(find.textContaining('Terminaste todo'), findsNothing);
      expect(find.textContaining('Cerraste lo de hoy'), findsOneWidget);
    });

    testWidgets('día cerrado: en vez del vacío, lo de mañana y el cierre', (
      t,
    ) async {
      await _hoy(
        t,
        hora: lima(16),
        tareas: [
          _t('a', 'Pagar', vence: lima(12), hecha: true, hechaEn: lima(11)),
          _t('m', 'Entregar el trabajo', vence: lima(10, 0, 12)),
          _t('p', 'Lo de pasado', vence: lima(10, 0, 13)),
        ],
      );
      expect(find.text('MAÑANA · 1'), findsOneWidget);
      expect(find.text('Entregar el trabajo'), findsOneWidget);
      expect(find.text('Lo de pasado'), findsNothing);
      expect(find.text('Cerrar el día ahora'), findsOneWidget);
    });

    testWidgets('día cerrado sin nada mañana: lo dice sin inventar', (t) async {
      await _hoy(
        t,
        hora: lima(16),
        tareas: [
          _t('a', 'Pagar', vence: lima(12), hecha: true, hechaEn: lima(11)),
        ],
      );
      expect(find.text('Mañana está libre por ahora.'), findsOneWidget);
    });

    test('tareasParaManana: solo las de mañana en Lima, sin las hechas', () {
      final ts = [
        _t('a', 'Hoy', vence: lima(20)),
        _t('b', 'Mañana tarde', vence: lima(18, 0, 12)),
        _t('c', 'Mañana temprano', vence: lima(0, 30, 12)),
        _t('d', 'Hecha', vence: lima(9, 0, 12), hecha: true, hechaEn: lima(9)),
        _t('e', 'Pasado', vence: lima(9, 0, 13)),
      ];
      expect(tareasParaManana(ts, lima(23, 50)).map((t) => t.titulo), [
        'Mañana temprano',
        'Mañana tarde',
      ]);
    });

    testWidgets('completar algo con la pantalla abierta: celebra al toque', (
      t,
    ) async {
      final hoy = MatixHoy(
        saludo: 'Hola',
        estado: const EstadoMatixHoy(
          animo: AnimoMatix.atento,
          frases: ['Hoy tienes 2 cosas.'],
        ),
        hechasHoy: 0,
      );
      await t.pumpWidget(MaterialApp(home: Scaffold(body: hoy)));
      await t.pump(const Duration(seconds: 3));
      expect(find.byType(MatixAnimado), findsNothing);
      await t.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: MatixHoy(
              saludo: 'Hola',
              estado: EstadoMatixHoy(
                animo: AnimoMatix.atento,
                frases: ['Llevas 1 de 2 de hoy.'],
              ),
              hechasHoy: 1,
            ),
          ),
        ),
      );
      await t.pump();
      final anim = t.widget<MatixAnimado>(find.byType(MatixAnimado));
      expect(anim.estado, EstadoMatix.celebra);
    });

    testWidgets('entra con intención una sola vez por apertura', (t) async {
      MatixHoy.reiniciarEntrada();
      const w = MatixHoy(
        saludo: 'Hola',
        estado: EstadoMatixHoy(animo: AnimoMatix.atento, frases: ['x']),
      );
      await t.pumpWidget(const MaterialApp(home: Scaffold(body: w)));
      await t.pump();
      expect(
        t.widget<MatixAnimado>(find.byType(MatixAnimado)).estado,
        EstadoMatix.entrada,
      );
      await t.pump(const Duration(seconds: 3));
      await t.pumpWidget(const MaterialApp(home: SizedBox()));
      await t.pumpWidget(const MaterialApp(home: Scaffold(body: w)));
      await t.pump();
      // La segunda vez ya no entra: pose tranquila.
      expect(find.byType(MatixAnimado), findsNothing);
    });

    testWidgets('la tarjeta de recuperar sueño va debajo de AHORA', (t) async {
      await _hoy(
        t,
        hora: lima(13),
        tareas: [_t('a', 'Llamar al banco', vence: lima(13, 30))],
        sueno: const SugerenciaSueno(
          tipo: TipoSugerencia.acostarseAntes,
          titulo: 'Hoy acuéstate antes',
          detalle: 'Anoche dormiste poco.',
        ),
      );
      final ahora = t.getRect(find.text('Llamar al banco').first);
      final sueno = t.getRect(find.text('Hoy acuéstate antes'));
      expect(sueno.top, greaterThan(ahora.bottom));
    });
  });
}
