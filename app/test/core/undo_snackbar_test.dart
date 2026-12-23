import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matix/core/undo_snackbar.dart';
import 'package:matix/theme/matix_colors.dart';
import 'package:matix/theme/matix_theme.dart';

/// Cuántas veces se construyó: sube cada vez que alguien lo invalida.
var _construcciones = 0;
final _contadorProvider = Provider<int>((ref) => ++_construcciones);

/// Pantalla que muestra el aviso con Deshacer y luego se cierra (como Hoy al
/// cambiar de pestaña, o la hoja de Plata al guardar).
class _PantallaQueSeCierra extends ConsumerWidget {
  const _PantallaQueSeCierra({required this.alDeshacer});
  final void Function() alDeshacer;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(_contadorProvider);
    return Scaffold(
      body: TextButton(
        onPressed: () {
          mostrarSnackbarDeshacer(
            context,
            mensaje: 'Hecha: comprar pan',
            onUndo: (app) async {
              alDeshacer();
              app.invalidate(_contadorProvider);
            },
          );
          Navigator.of(context).pop();
        },
        child: const Text('completar'),
      ),
    );
  }
}

class _Inicio extends ConsumerWidget {
  const _Inicio({required this.alDeshacer});
  final void Function() alDeshacer;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final n = ref.watch(_contadorProvider);
    return Scaffold(
      body: Column(
        children: [
          Text('version $n'),
          TextButton(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => _PantallaQueSeCierra(alDeshacer: alDeshacer),
              ),
            ),
            child: const Text('abrir'),
          ),
        ],
      ),
    );
  }
}

void main() {
  setUp(() => _construcciones = 0);

  testWidgets(
    'Deshacer funciona aunque la pantalla que lo mostró ya se cerró',
    (tester) async {
      var deshecho = 0;
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(home: _Inicio(alDeshacer: () => deshecho++)),
        ),
      );
      expect(find.text('version 1'), findsOneWidget);

      await tester.tap(find.text('abrir'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('completar'));
      await tester.pumpAndSettle();
      // La pantalla que mostró el aviso ya no existe.
      expect(find.byType(_PantallaQueSeCierra), findsNothing);
      expect(find.text('Hecha: comprar pan'), findsOneWidget);

      await tester.tap(find.text('Deshacer'));
      await tester.pumpAndSettle();

      expect(deshecho, 1);
      expect(find.textContaining('No se pudo deshacer'), findsNothing);
      // Se refrescó con el contenedor de la app: Inicio ya muestra lo nuevo.
      expect(find.text('version 2'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('si deshacer falla, lo dice en vez de tragárselo', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => mostrarSnackbarDeshacer(
                  context,
                  mensaje: 'Borrada',
                  onUndo: (_) async => throw const SocketException('sin red'),
                ),
                child: const Text('borrar'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('borrar'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Deshacer'));
    await tester.pumpAndSettle();
    expect(find.textContaining('No se pudo deshacer'), findsOneWidget);
  });

  testWidgets('el aviso con botón se va solo (no queda pegado)', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => mostrarSnackbarDeshacer(
                  context,
                  mensaje: 'Tarea anotada',
                  onUndo: (_) async {},
                ),
                child: const Text('anotar'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('anotar'));
    await tester.pumpAndSettle();
    expect(find.text('Tarea anotada'), findsOneWidget);

    await tester.pump(duracionAvisoConAccion);
    await tester.pumpAndSettle();
    expect(find.text('Tarea anotada'), findsNothing);
  });

  test('todo aviso con botón vale persist: false y dura lo bastante', () {
    final a = avisoMatix('x', accion: 'Abrir', alTocar: () {});
    expect(a.persist, isFalse);
    expect(a.action, isNotNull);
    expect(a.duration, greaterThanOrEqualTo(const Duration(seconds: 5)));
    expect(avisoMatix('x').persist, isFalse);
  });

  test('en modo claro y oscuro el aviso se lee (contraste AA)', () {
    for (final b in Brightness.values) {
      MatixColors.usar(b);
      final c = coloresAviso(b == Brightness.dark);
      // El aviso no fuerza fondo propio: usa el del tema.
      expect(avisoMatix('x', accion: 'Deshacer', alTocar: () {})
          .backgroundColor, isNull);
      expect(_contraste(c.fondo, c.letra), greaterThanOrEqualTo(4.5),
          reason: '$b');
      expect(_contraste(c.fondo, c.accion), greaterThanOrEqualTo(3),
          reason: '$b');
    }
    MatixColors.usar(Brightness.light);
  });

  test('ningún SnackBar con botón se arma fuera del helper', () {
    final fuera = <String>[];
    for (final f in Directory('lib').listSync(recursive: true)) {
      if (f is! File || !f.path.endsWith('.dart')) continue;
      if (f.path.replaceAll('\\', '/').endsWith('core/undo_snackbar.dart')) {
        continue;
      }
      final s = f.readAsStringSync();
      if (s.contains('SnackBarAction(') || s.contains('onUndo: () ')) {
        fuera.add(f.path);
      }
    }
    expect(fuera, isEmpty);
  });
}

double _contraste(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  final (alto, bajo) = la > lb ? (la, lb) : (lb, la);
  return (alto + 0.05) / (bajo + 0.05);
}
