// "Pregúntale a Matix" (asistente sin IA): entradas con el flag, tarjetas,
// chips de corrección, Deshacer y los estados del chat.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matix/features/finanzas/application/finanzas_chat.dart';
import 'package:matix/features/matix/data/matix_chat_local.dart';
import 'package:matix/features/nutricion/application/nutricion_chat.dart';
import 'package:matix/features/matix/data/matix_chat_repository.dart';
import 'package:matix/features/matix/domain/mensaje.dart';
import 'package:matix/features/matix/domain/respuesta_asistente.dart';
import 'package:matix/features/matix/presentation/matix_chat_screen.dart';
import 'package:matix/features/matix/presentation/widgets/respuesta_asistente_widgets.dart';
import 'package:matix/features/matix/providers/asistente_providers.dart';
import 'package:matix/features/matix/providers/matix_chat_providers.dart';
import 'package:matix/features/matix/providers/navegacion_matix_provider.dart';
import 'package:matix/widgets/chat_pronto.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../asistente/fakes_asistente.dart';

Widget _app(Widget child, {bool asistente = true, ProviderContainer? c}) {
  final scope = c == null
      ? ProviderScope(
          overrides: [asistenteLocalProvider.overrideWithValue(asistente)],
          child: MaterialApp(home: Scaffold(body: child)),
        )
      : UncontrolledProviderScope(
          container: c,
          child: MaterialApp(home: Scaffold(body: child)),
        );
  return scope;
}

/// Repo de chat que devuelve lo que se le pida o lanza un error.
class _Repo implements MatixChatRepository {
  _Repo(this.responder);
  final Future<ChatTurno> Function(String mensaje) responder;
  final recibidos = <String>[];

  @override
  Future<ChatTurno> enviar({
    required List<Mensaje> historial,
    required String mensaje,
    List<String> imagenes = const [],
    String? documentoNombre,
    String? documentoTexto,
    String? idempotencyKey,
  }) {
    recibidos.add(mensaje);
    return responder(mensaje);
  }
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('entradas al chat', () {
    testWidgets('apagado: sigue "Pronto" y no abre nada', (t) async {
      late ProviderContainer c;
      await t.pumpWidget(
        ProviderScope(
          overrides: [asistenteLocalProvider.overrideWithValue(false)],
          child: MaterialApp(
            home: Scaffold(
              body: Consumer(
                builder: (ctx, ref, _) {
                  c = ProviderScope.containerOf(ctx);
                  return const Column(
                    children: [BotonChatPronto(), FilaChatPronto()],
                  );
                },
              ),
            ),
          ),
        ),
      );
      expect(find.text('Pronto'), findsOneWidget);
      expect(find.byTooltip('Conversar con Matix · Pronto'), findsOneWidget);
      await t.tap(find.byType(IconButton));
      await t.pump();
      expect(find.text(kChatPronto), findsOneWidget);
      expect(c.read(objetivoNavegacionProvider), isNull);
    });

    testWidgets('encendido: el botón de Hoy abre el asistente', (t) async {
      late ProviderContainer c;
      await t.pumpWidget(
        ProviderScope(
          overrides: [asistenteLocalProvider.overrideWithValue(true)],
          child: MaterialApp(
            home: Scaffold(
              body: Consumer(
                builder: (ctx, ref, _) {
                  c = ProviderScope.containerOf(ctx);
                  return const BotonChatPronto();
                },
              ),
            ),
          ),
        ),
      );
      expect(find.byTooltip('Pregúntale a Matix'), findsOneWidget);
      await t.tap(find.byType(IconButton));
      expect(c.read(objetivoNavegacionProvider), SeccionMatix.matix);
    });

    testWidgets('encendido: la fila de la hoja cierra la hoja y abre', (
      t,
    ) async {
      late ProviderContainer c;
      await t.pumpWidget(
        ProviderScope(
          overrides: [asistenteLocalProvider.overrideWithValue(true)],
          child: MaterialApp(
            home: Builder(
              builder: (ctx) {
                c = ProviderScope.containerOf(ctx);
                return Scaffold(
                  body: TextButton(
                    onPressed: () => showModalBottomSheet<void>(
                      context: ctx,
                      builder: (_) => const FilaChatPronto(),
                    ),
                    child: const Text('abrir'),
                  ),
                );
              },
            ),
          ),
        ),
      );
      await t.tap(find.text('abrir'));
      await t.pumpAndSettle();
      expect(find.text('Pregúntale a Matix'), findsOneWidget);
      expect(find.text('Pronto'), findsNothing);
      await t.tap(find.text('Pregúntale a Matix'));
      await t.pumpAndSettle();
      expect(find.text('Pregúntale a Matix'), findsNothing); // hoja cerrada
      expect(c.read(objetivoNavegacionProvider), SeccionMatix.matix);
    });
  });

  group('tarjetas', () {
    testWidgets('evento, lista y gasto se ven y navegan', (t) async {
      final c = ProviderContainer(
        overrides: [asistenteLocalProvider.overrideWithValue(true)],
      );
      addTearDown(c.dispose);
      await t.pumpWidget(
        _app(
          c: c,
          SingleChildScrollView(
            child: TarjetasRespuesta(
              tarjetas: [
                TarjetaEvento(
                  titulo: 'Dentista',
                  inicio: DateTime(2030, 1, 7, 10),
                  fin: DateTime(2030, 1, 7, 11, 30),
                  lugar: 'Miraflores',
                  enGoogle: true,
                ),
                const TarjetaLista(
                  titulo: 'Mañana',
                  items: [
                    ItemTarjeta(texto: 'Pagar la luz', atrasado: true),
                    ItemTarjeta(texto: 'Gym', detalle: '7 a. m.'),
                  ],
                  total: 4,
                ),
                const TarjetaGasto(
                  monto: 15,
                  descripcion: 'Almuerzo',
                  categoria: 'Comida',
                  cuenta: 'Yape',
                ),
              ],
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      expect(find.text('EVENTO · EN GOOGLE'), findsOneWidget);
      expect(find.textContaining('hasta las 11:30 a. m.'), findsOneWidget);
      expect(find.text('Miraflores'), findsOneWidget);
      expect(find.text('Atrasada'), findsOneWidget);
      expect(find.text('y 2 más'), findsOneWidget);
      expect(find.text('-S/ 15.00'), findsOneWidget);
      expect(find.text('Comida · Yape'), findsOneWidget);

      await t.tap(find.text('-S/ 15.00'));
      expect(c.read(objetivoNavegacionProvider), SeccionMatix.finanzas);
      await t.tap(find.text('Dentista'));
      expect(c.read(objetivoNavegacionProvider), SeccionMatix.calendario);
    });

    testWidgets('lista vacía dice su frase', (t) async {
      await t.pumpWidget(
        _app(
          const TarjetasRespuesta(
            tarjetas: [
              TarjetaLista(titulo: 'Hoy', items: [], vacio: 'Nada hoy.'),
            ],
          ),
        ),
      );
      await t.pumpAndSettle();
      expect(find.text('Nada hoy.'), findsOneWidget);
    });
  });

  testWidgets('chips de corrección mandan su mensaje', (t) async {
    final mandados = <String>[];
    await t.pumpWidget(
      _app(
        ChipsCorreccion(
          chips: const [
            ChipCorreccion(etiqueta: '5 a. m.', mensaje: 'mejor a las 5 am'),
            ChipCorreccion(etiqueta: 'Cambiar día', mensaje: 'cambia el día'),
          ],
          onTocar: mandados.add,
        ),
      ),
    );
    await t.pumpAndSettle();
    await t.tap(find.text('5 a. m.'));
    expect(mandados, ['mejor a las 5 am']);
  });

  testWidgets('Deshacer corre una sola vez y dice qué pasó', (t) async {
    var veces = 0;
    await t.pumpWidget(
      _app(
        BotonDeshacer(
          accion: DeshacerAccion(
            ejecutar: () async {
              veces++;
              return 'Listo, lo saqué de tu agenda.';
            },
          ),
        ),
      ),
    );
    await t.tap(find.text('Deshacer'));
    await t.pumpAndSettle();
    expect(veces, 1);
    expect(find.text('Listo, lo saqué de tu agenda.'), findsOneWidget);
    expect(find.text('Deshacer'), findsNothing);
  });

  testWidgets('bienvenida: ejemplos por tema, sin Plata si está oculta', (
    t,
  ) async {
    final mandados = <String>[];
    await t.pumpWidget(
      _app(BienvenidaAsistente(onTocar: mandados.add, temasOcultos: {'Plata'})),
    );
    await t.pumpAndSettle();
    expect(find.text('¿En qué te ayudo?'), findsOneWidget);
    expect(find.text('AGENDA'), findsOneWidget);
    expect(find.text('PLATA'), findsNothing);
    await t.tap(find.text('Qué tengo mañana'));
    expect(mandados, ['Qué tengo mañana']);
  });

  testWidgets('sin red: aviso calmado con Reintentar y Déjalo', (t) async {
    var reintentos = 0;
    var descartes = 0;
    await t.pumpWidget(
      _app(
        SinRedInline(
          onReintentar: () => reintentos++,
          onDescartar: () => descartes++,
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(find.text('Estás sin internet'), findsOneWidget);
    await t.tap(find.text('Reintentar'));
    await t.tap(find.text('Déjalo'));
    expect((reintentos, descartes), (1, 1));
  });

  group('conversación', () {
    ProviderContainer hacer(_Repo repo, {bool asistente = true}) {
      final c = ProviderContainer(
        overrides: [
          asistenteLocalProvider.overrideWithValue(asistente),
          matixChatRepositoryProvider.overrideWithValue(repo),
        ],
      );
      addTearDown(c.dispose);
      return c;
    }

    test(
      '"Oye Matix" se quita antes de entender, pero se ve lo dicho',
      () async {
        final repo = _Repo(
          (_) async => const ChatTurno(
            respuesta: 'ok',
            toolsUsadas: [],
            tablasCambiadas: [],
          ),
        );
        final c = hacer(repo);
        await c
            .read(chatMatixProvider.notifier)
            .enviar('Oye Matix, mis pendientes');
        expect(repo.recibidos, ['mis pendientes']);
        expect(
          c.read(chatMatixProvider).mensajes.first.contenido,
          'Oye Matix, mis pendientes',
        );
      },
    );

    test('con el asistente apagado no toca la frase', () async {
      final repo = _Repo(
        (_) async => const ChatTurno(
          respuesta: 'ok',
          toolsUsadas: [],
          tablasCambiadas: [],
        ),
      );
      final c = hacer(repo, asistente: false);
      await c.read(chatMatixProvider.notifier).enviar('Oye Matix, hola');
      expect(repo.recibidos, ['Oye Matix, hola']);
    });

    test(
      'las tarjetas, chips, Deshacer y "no entendí" llegan al mensaje',
      () async {
        final deshacer = DeshacerAccion(ejecutar: () async => 'ok');
        final repo = _Repo(
          (_) async => ChatTurno(
            respuesta: 'Agendé Dentista',
            toolsUsadas: const [],
            tablasCambiadas: const [],
            tarjetas: [
              TarjetaEvento(titulo: 'Dentista', inicio: DateTime(2030)),
            ],
            correcciones: const [
              ChipCorreccion(etiqueta: '5 a. m.', mensaje: 'a las 5 am'),
            ],
            deshacer: deshacer,
            noEntendido: true,
          ),
        );
        final c = hacer(repo);
        await c.read(chatMatixProvider.notifier).enviar('agenda dentista');
        final m = c.read(chatMatixProvider).mensajes.last;
        expect(m.tarjetas.single, isA<TarjetaEvento>());
        expect(m.correcciones.single.etiqueta, '5 a. m.');
        expect(m.deshacer, same(deshacer));
        expect(m.noEntendido, isTrue);
      },
    );

    test('sin internet: estado sinRed y se puede descartar', () async {
      final repo = _Repo(
        (_) async => throw Exception('ClientException: Failed host lookup'),
      );
      final c = hacer(repo);
      await c.read(chatMatixProvider.notifier).enviar('gasté 10 en taxi');
      final e = c.read(chatMatixProvider);
      expect(e.sinRed, isTrue);
      expect(e.errorUltimoEnvio, contains('sin internet'));
      c.read(chatMatixProvider.notifier).descartarError();
      expect(c.read(chatMatixProvider).sinRed, isFalse);
      expect(c.read(chatMatixProvider).errorUltimoEnvio, isNull);
    });

    test('un error que no es de red no se disfraza de sin internet', () async {
      final repo = _Repo((_) async => throw StateError('roto'));
      final c = hacer(repo);
      await c.read(chatMatixProvider.notifier).enviar('hola');
      expect(c.read(chatMatixProvider).sinRed, isFalse);
      expect(c.read(chatMatixProvider).errorUltimoEnvio, isNotNull);
    });
  });

  testWidgets(
    'pantalla: bienvenida, ejemplo a un toque y respuesta con tarjeta',
    (t) async {
      // Teléfono angosto (360 dp): nada se desborda.
      t.view.physicalSize = const Size(1080, 2400);
      t.view.devicePixelRatio = 3;
      addTearDown(t.view.reset);
      final repo = _Repo(
        (_) async => const ChatTurno(
          respuesta: 'Tienes 1 tarea pendiente: pagar la luz.',
          toolsUsadas: [],
          tablasCambiadas: [],
          tarjetas: [
            TarjetaLista(
              titulo: 'Pendientes',
              items: [ItemTarjeta(texto: 'pagar la luz')],
            ),
          ],
        ),
      );
      await t.pumpWidget(
        ProviderScope(
          overrides: [
            asistenteLocalProvider.overrideWithValue(true),
            matixChatRepositoryProvider.overrideWithValue(repo),
          ],
          child: const MaterialApp(home: MatixChatScreen()),
        ),
      );
      await t.pumpAndSettle();
      expect(find.text('Pregúntale a Matix'), findsOneWidget);
      expect(find.text('¿En qué te ayudo?'), findsOneWidget);
      expect(find.byTooltip('Leer las respuestas en voz alta'), findsOneWidget);

      await t.tap(find.text('Qué tengo mañana'));
      await t.pumpAndSettle();
      expect(repo.recibidos, ['Qué tengo mañana']);
      expect(
        find.text('Tienes 1 tarea pendiente: pagar la luz.'),
        findsOneWidget,
      );
      expect(find.text('PENDIENTES'), findsOneWidget);
      expect(find.text('¿En qué te ayudo?'), findsNothing);
    },
  );

  testWidgets('pantalla con el registro real: ejemplos de cada área y '
      'la lista de pendientes como tarjeta', (t) async {
    t.view.physicalSize = const Size(1080, 2400);
    t.view.devicePixelRatio = 2.6;
    addTearDown(t.view.reset);
    final tareas = MemTareas();
    await tareas.crear(titulo: 'pagar la luz');
    final chat = MatixChatLocal(
      tareas: tareas,
      crearApunte: (_) async => 'a1',
      extensiones: [
        FinanzasChat(
          movimientos: MemMovs(),
          catalogo: MemCat(),
          planificacion: MemPlan(),
        ),
        NutricionChat(repo: MemNutricion()),
      ],
    );
    await t.pumpWidget(
      ProviderScope(
        overrides: [
          asistenteLocalProvider.overrideWithValue(true),
          matixChatRepositoryProvider.overrideWithValue(chat),
        ],
        child: const MaterialApp(home: MatixChatScreen()),
      ),
    );
    await t.pumpAndSettle();
    expect(find.text('TAREAS'), findsOneWidget);
    expect(find.text('PLATA'), findsOneWidget);
    expect(find.text('COMIDA'), findsOneWidget);
    expect(find.text('Qué tareas tengo hoy'), findsOneWidget);
    expect(find.textContaining('borra'), findsNothing);

    await t.tap(find.text('Qué tareas tengo hoy'));
    await t.pumpAndSettle();
    // "pagar la luz" no tiene fecha: hoy no hay nada y la tarjeta lo dice.
    expect(find.text('PENDIENTES PARA HOY'), findsOneWidget);
    expect(find.text('Nada pendiente. Bien ahí.'), findsOneWidget);
  });

  test('leer respuestas: apagado por defecto y se recuerda', () async {
    final c = ProviderContainer();
    addTearDown(c.dispose);
    expect(c.read(leerRespuestasProvider), isFalse);
    await c.read(leerRespuestasProvider.notifier).alternar();
    expect(c.read(leerRespuestasProvider), isTrue);
    final p = await SharedPreferences.getInstance();
    expect(p.getBool(LeerRespuestasNotifier.clave), isTrue);
  });
}
