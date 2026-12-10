import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matix/features/proyectos/data/proyectos_repository.dart';
import 'package:matix/features/proyectos/domain/plantillas_arbol.dart';
import 'package:matix/features/proyectos/domain/proyecto.dart';
import 'package:matix/features/proyectos/presentation/widgets/arbol_editable.dart';
import 'package:matix/features/proyectos/providers/proyectos_providers.dart';

/// Repo en memoria: solo el árbol.
class _FakeRepo extends ProyectosRepository {
  final nodos = <Map<String, dynamic>>[];
  var _n = 0;

  List<NodoArbol> get _arbol => nodos.map(NodoArbol.fromJson).toList();

  @override
  Future<List<NodoArbol>> arbol(String id) async => _arbol;

  @override
  Future<int> aplicarPlantilla(
    String proyectoId,
    List<Map<String, dynamic>> fases,
  ) async {
    var i = 0;
    for (final f in fases) {
      final fid = 'n${_n++}';
      nodos.add({'id': fid, 'titulo': f['titulo'], 'orden': i++});
      var j = 0;
      for (final p in (f['pasos'] as List)) {
        nodos.add({
          'id': 'n${_n++}',
          'parent_id': fid,
          'titulo': p,
          'orden': j++,
        });
      }
    }
    return nodos.length;
  }

  @override
  Future<void> editarNodo(String nodoId, Map<String, dynamic> cambios) async {
    nodos.firstWhere((n) => n['id'] == nodoId).addAll(cambios);
  }

  @override
  Future<void> agregarNodo(
    String proyectoId,
    String? parentId,
    String titulo,
  ) async {
    nodos.add({
      'id': 'n${_n++}',
      'parent_id': parentId,
      'titulo': titulo,
      'orden': 99,
    });
  }

  @override
  Future<List<Proyecto>> listar() async => const [];
  @override
  Future<Proyecto> obtener(String id) => throw UnimplementedError();
  @override
  Future<Proyecto> crear({
    required String nombre,
    String? descripcion,
    EstadoProyecto estado = EstadoProyecto.activo,
    int? prioridad,
    String? lineaMeta,
    String? tareaSiguienteId,
    String? color,
  }) => throw UnimplementedError();
  @override
  Future<Proyecto> actualizar(String id, Map<String, dynamic> cambios) =>
      throw UnimplementedError();
  @override
  Future<void> borrar(String id) async {}
}

Widget _app(_FakeRepo repo) => ProviderScope(
  overrides: [proyectosRepositoryProvider.overrideWithValue(repo)],
  child: const MaterialApp(
    home: Scaffold(
      body: SingleChildScrollView(child: ArbolEditable(proyectoId: 'p')),
    ),
  ),
);

void main() {
  group('plantillas', () {
    test('todas tienen fases con título y sin pasos vacíos', () {
      final ids = <String>{};
      for (final p in plantillasArbol) {
        expect(ids.add(p.id), isTrue, reason: 'id repetido ${p.id}');
        expect(p.fases, isNotEmpty);
        expect(
          p.fases.first.pasos,
          isNotEmpty,
          reason: '${p.nombre}: la primera fase debe traer pasos',
        );
        for (final f in p.fases) {
          expect(f.titulo.trim(), isNotEmpty);
          expect(f.pasos.every((s) => s.trim().isNotEmpty), isTrue);
        }
      }
    });

    test('toJson es lo que espera la RPC', () {
      expect(plantillasArbol.last.toJson().first, {
        'titulo': 'Inicio',
        'pasos': ['Definir qué es terminado'],
      });
    });

    test('ciclo de estado de un paso', () {
      expect(siguienteEstadoNodo('pendiente'), 'en_curso');
      expect(siguienteEstadoNodo('en_curso'), 'hecho');
      expect(siguienteEstadoNodo('hecho'), 'pendiente');
    });
  });

  testWidgets('sin plan: aplicar plantilla y marcar un paso', (tester) async {
    final repo = _FakeRepo();
    await tester.pumpWidget(_app(repo));
    await tester.pumpAndSettle();

    expect(find.text('Usar plantilla'), findsOneWidget);
    await tester.tap(find.text('Usar plantilla'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Simple'));
    await tester.pumpAndSettle();

    expect(find.text('Inicio'), findsOneWidget);
    expect(find.text('Definir qué es terminado'), findsOneWidget);
    expect(find.text('0/1'), findsOneWidget);

    // Tocar el paso dos veces: en curso → hecho.
    await tester.tap(find.text('Definir qué es terminado'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Definir qué es terminado'));
    await tester.pumpAndSettle();
    expect(find.text('1/1'), findsOneWidget);
    expect(
      repo.nodos.firstWhere(
        (n) => n['titulo'] == 'Definir qué es terminado',
      )['estado'],
      'hecho',
    );
  });

  testWidgets('agregar un paso a una fase', (tester) async {
    final repo = _FakeRepo()
      ..nodos.add({'id': 'f', 'titulo': 'Desarrollo', 'orden': 0});
    await tester.pumpWidget(_app(repo));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Paso'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Escribir capítulo 1');
    await tester.tap(find.text('Agregar'));
    await tester.pumpAndSettle();

    expect(find.text('Escribir capítulo 1'), findsOneWidget);
  });
}
