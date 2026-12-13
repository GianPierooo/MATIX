import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matix/api/matix_client.dart';
import 'package:matix/core/error_amable.dart';
import 'package:matix/core/errores_legibles.dart';
import 'package:matix/features/apuntes/data/apuntes_repository.dart';
import 'package:matix/features/apuntes/domain/apunte.dart';
import 'package:matix/features/apuntes/presentation/editor_apunte_screen.dart';
import 'package:matix/features/apuntes/providers/apuntes_providers.dart';
import 'package:matix/features/universidad/data/supabase_errores.dart';

/// Repo de apuntes falso: `obtener` falla o devuelve un apunte fijo, y
/// cuenta cuántas veces se intentó guardar.
class _RepoFalso implements ApuntesRepository {
  _RepoFalso({this.fallaCarga = false});
  bool fallaCarga;
  int guardados = 0;

  Apunte get _apunte => Apunte.fromJson({
        'id': 'a1',
        'titulo': 'Clase de física',
        'contenido': 'Contenido real que no se debe perder',
        'etiquetas': ['uni'],
        'creado_en': '2026-12-01T10:00:00Z',
        'actualizado_en': '2026-12-01T10:00:00Z',
      });

  @override
  Future<Apunte> obtener(String id) async {
    if (fallaCarga) throw const SocketException('Failed host lookup');
    return _apunte;
  }

  @override
  Future<Apunte> actualizar(String id, Map<String, dynamic> cambios) async {
    guardados++;
    return _apunte;
  }

  @override
  Future<List<Apunte>> listar() async => [];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Widget _app(_RepoFalso repo) => ProviderScope(
      overrides: [apuntesRepoProvider.overrideWithValue(repo)],
      child: MaterialApp(
        home: Builder(
          builder: (ctx) => Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () => Navigator.of(ctx).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const EditorApunteScreen(apunteId: 'a1'),
                  ),
                ),
                child: const Text('abrir'),
              ),
            ),
          ),
        ),
      ),
    );

void main() {
  group('errores legibles', () {
    test('sin internet sale como mensaje claro, no como excepción cruda',
        () async {
      await expectLater(
        conErroresLegibles<void>(
          () async => throw const SocketException('Failed host lookup'),
        ),
        throwsA(
          isA<MatixApiException>()
              .having((e) => e.message, 'message', kSinConexion),
        ),
      );
    });

    test(
        'explicarError muestra el mensaje de Supabase y solo culpa al '
        'servidor cuando es el servidor', () {
      expect(
        explicarError(MatixApiException(409, 'Ya tienes 3 proyectos activos')),
        'Ya tienes 3 proyectos activos',
      );
      expect(
        explicarError(MatixApiException(0, 'x')),
        contains('servidor'),
      );
    });

    test('textoDeError nunca devuelve el texto crudo', () {
      expect(textoDeError(StateError('Bad state: algo')), kFalloGenerico);
      expect(textoDeError(const SocketException('x')), kSinConexion);
      expect(textoDeError(MatixApiException(409, 'Ya hay 3')), 'Ya hay 3');
    });
  });

  group('editor de apunte', () {
    testWidgets(
        'si la carga falla no muestra el formulario (no se puede pisar el '
        'apunte real con campos vacíos) y ofrece reintentar', (t) async {
      final repo = _RepoFalso(fallaCarga: true);
      await t.pumpWidget(_app(repo));
      await t.tap(find.text('abrir'));
      await t.pumpAndSettle();

      expect(find.text(kSinConexion), findsOneWidget);
      expect(find.text('Guardar'), findsNothing);
      expect(find.text('Reintentar'), findsOneWidget);

      repo.fallaCarga = false;
      await t.tap(find.text('Reintentar'));
      await t.pumpAndSettle();
      expect(find.text('Guardar'), findsOneWidget);
      expect(find.text('Clase de física'), findsOneWidget);
      expect(repo.guardados, 0);
    });

    testWidgets('al salir con cambios sin guardar pregunta antes',
        (t) async {
      final repo = _RepoFalso();
      await t.pumpWidget(_app(repo));
      await t.tap(find.text('abrir'));
      await t.pumpAndSettle();

      // Sin cambios: sale directo.
      await t.pageBack();
      await t.pumpAndSettle();
      expect(find.text('abrir'), findsOneWidget);

      await t.tap(find.text('abrir'));
      await t.pumpAndSettle();
      await t.enterText(find.byType(TextField).at(1), 'Texto nuevo largo');
      await t.pump();
      await t.pageBack();
      await t.pumpAndSettle();
      expect(find.text('¿Salir sin guardar?'), findsOneWidget);

      await t.tap(find.text('Seguir editando'));
      await t.pumpAndSettle();
      expect(find.text('Texto nuevo largo'), findsOneWidget);

      await t.pageBack();
      await t.pumpAndSettle();
      await t.tap(find.text('Salir'));
      await t.pumpAndSettle();
      expect(find.text('abrir'), findsOneWidget);
    });
  });
}
