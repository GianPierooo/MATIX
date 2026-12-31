import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:matix/core/comandos/fechas_es.dart';
import 'package:matix/features/nutricion/data/nutricion_repository.dart';
import 'package:matix/features/nutricion/domain/alimento.dart';
import 'package:matix/features/nutricion/domain/guardada.dart';
import 'package:matix/features/nutricion/domain/perfil.dart';
import 'package:matix/features/nutricion/domain/habito.dart';
import 'package:matix/features/nutricion/domain/recomendar_comida.dart';
import 'package:matix/features/nutricion/domain/registro.dart';
import 'package:matix/features/nutricion/presentation/comida_compacta.dart';
import 'package:matix/features/nutricion/presentation/nutricion_screen.dart';
import 'package:matix/features/nutricion/presentation/widgets_nutricion.dart';
import 'package:matix/features/nutricion/providers/nutricion_providers.dart';

import 'recomendar_comida_test.dart' show catalogoSemilla;

class _RepoFalso implements NutricionRepository {
  _RepoFalso({
    this.registros = const [],
    this.falla = false,
    this.alimentos = const [],
  });
  final List<RegistroComida> registros;
  final bool falla;
  final List<Alimento> alimentos;
  final agua = <RegistroAgua>[];
  final insertadas = <Map<String, dynamic>>[];
  final borrados = <String>[];
  var habitosLista = <HabitoNutri>[];
  final marcas = <String, int>{};

  @override
  Future<List<HabitoNutri>> habitos() async => habitosLista;

  @override
  Future<List<CheckHabito>> checksHabitos(DateTime d, DateTime h) async => [
    for (final e in marcas.entries)
      CheckHabito(habitoId: e.key, fecha: soloDia(ahoraLima()), veces: e.value),
  ];

  @override
  Future<void> marcarHabito(String id, DateTime fecha, int veces) async {
    if (veces == 0) {
      marcas.remove(id);
    } else {
      marcas[id] = veces;
    }
  }

  final gustosHechos = <String>[];

  @override
  Future<Map<String, Gusto>> gustos() async => const {};

  @override
  Future<void> sumarGusto(
    String clave, {
    int aceptadas = 0,
    int descartadas = 0,
  }) async => gustosHechos.add('$clave $aceptadas $descartadas');

  final desmarcados = <String>[];

  @override
  Future<void> borrarRegistro(String id) async => borrados.add(id);

  @override
  Future<List<String>> desmarcarPlanDeRegistro(String registroId) async {
    desmarcados.add(registroId);
    return const ['plan1'];
  }

  @override
  Future<List<RegistroComida>> insertarRegistros(
    List<Map<String, dynamic>> filas,
  ) async {
    insertadas.addAll(filas);
    return [
      for (final f in filas)
        RegistroComida.fromJson({...f, 'id': 'n${insertadas.length}'}),
    ];
  }

  @override
  Future<List<ComidaGuardada>> guardadas() async => const [];

  @override
  Future<List<RegistroComida>> registrosEntre(DateTime d, DateTime h) async {
    if (falla) throw Exception('sin red');
    return registros;
  }

  @override
  Future<List<RegistroAgua>> aguaEntre(DateTime d, DateTime h) async => agua;

  @override
  Future<RegistroAgua> agregarAgua(int ml, DateTime en) async {
    final a = RegistroAgua(id: 'w${agua.length}', registradoEn: en, ml: ml);
    agua.add(a);
    return a;
  }

  @override
  Future<PerfilNutricion> perfil() async => const PerfilNutricion();

  @override
  Future<List<RegistroPeso>> pesos({int limite = 120}) async => const [];

  @override
  Future<List<Alimento>> catalogo() async => alimentos;

  @override
  dynamic noSuchMethod(Invocation i) => throw UnimplementedError();
}

Widget _app(NutricionRepository repo) => ProviderScope(
  overrides: [nutricionRepoProvider.overrideWithValue(repo)],
  child: const MaterialApp(home: NutricionScreen()),
);

void main() {
  setUpAll(() => initializeDateFormatting('es'));

  testWidgets('pestaña Comida compacta: tres anillos, +vaso y Tus metas', (
    t,
  ) async {
    await t.pumpWidget(
      ProviderScope(
        overrides: [nutricionRepoProvider.overrideWithValue(_RepoFalso())],
        child: const MaterialApp(
          home: Scaffold(body: SingleChildScrollView(child: ComidaCompacta())),
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(find.text('Calorías'), findsOneWidget);
    expect(find.text('Proteína'), findsOneWidget);
    expect(find.text('Agua'), findsOneWidget);
    expect(find.text('Registrar otra cosa'), findsOneWidget);
    expect(find.text('Todo el día y tus metas'), findsOneWidget);
    expect(find.textContaining('Aún no anotas nada hoy'), findsOneWidget);
    await t.ensureVisible(find.text('+250 ml'));
    await t.tap(find.text('+250 ml'));
    await t.pumpAndSettle();
    expect(find.textContaining('0,3 L de'), findsOneWidget);
  });

  testWidgets('sugiere qué comer, pasa a otra y registra de un toque', (
    t,
  ) async {
    final repo = _RepoFalso(alimentos: catalogoSemilla());
    t.view.physicalSize = const Size(400, 1600);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      ProviderScope(
        overrides: [nutricionRepoProvider.overrideWithValue(repo)],
        child: const MaterialApp(
          home: Scaffold(body: SingleChildScrollView(child: ComidaCompacta())),
        ),
      ),
    );
    await t.pumpAndSettle();
    await t.tap(find.text('Almuerzo'));
    await t.pumpAndSettle();
    expect(find.text('Para tu almuerzo'), findsOneWidget);
    await t.tap(find.text('Dame otra'));
    await t.pumpAndSettle();
    expect(repo.gustosHechos.single, endsWith(' 0 1'));
    final pasada = repo.gustosHechos.single.split(' ').first;
    // Nada se registra por mirar.
    expect(repo.insertadas, isEmpty);
    await t.tap(find.text('Lo comí'));
    await t.pumpAndSettle();
    expect(repo.insertadas, isNotEmpty);
    expect(repo.insertadas.every((f) => f['comida'] == 'almuerzo'), isTrue);
    expect(repo.gustosHechos.last, endsWith(' 1 0'));
    expect(repo.gustosHechos.last, isNot(startsWith('$pasada ')));
  });

  testWidgets('pestaña Comida muestra lo que comiste hoy', (t) async {
    final repo = _RepoFalso(
      registros: [
        RegistroComida(
          id: 'r1',
          comidoEn: DateTime.now().toUtc(),
          comida: Comida.almuerzo,
          nombre: 'Lomo saltado con arroz',
          porcion: '1 plato',
          macros: const Macros(kcal: 662, proteina: 23),
        ),
      ],
    );
    await t.pumpWidget(
      ProviderScope(
        overrides: [nutricionRepoProvider.overrideWithValue(repo)],
        child: const MaterialApp(
          home: Scaffold(body: SingleChildScrollView(child: ComidaCompacta())),
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(find.text('Lo que comiste hoy'), findsOneWidget);
    expect(find.text('ALMUERZO · 662 kcal'), findsOneWidget);
    expect(find.text('Lomo saltado con arroz'), findsOneWidget);
    expect(find.textContaining('Aún no anotas nada hoy'), findsNothing);
  });

  testWidgets('día vacío: comidas sin registros y meta de referencia', (
    t,
  ) async {
    await t.pumpWidget(_app(_RepoFalso()));
    await t.pumpAndSettle();
    expect(find.text('Hoy'), findsOneWidget);
    expect(find.textContaining('Anotar '), findsNWidgets(4));
    expect(find.textContaining('Completa tu perfil'), findsOneWidget);
  });

  testWidgets('con datos: muestra el registro y suma kcal', (t) async {
    final repo = _RepoFalso(
      registros: [
        RegistroComida(
          id: 'r1',
          comidoEn: DateTime.now().toUtc(),
          comida: Comida.almuerzo,
          nombre: 'Lomo saltado con arroz',
          porcion: '1 plato',
          macros: const Macros(kcal: 662, proteina: 23),
        ),
      ],
    );
    await t.pumpWidget(_app(repo));
    await t.pumpAndSettle();
    expect(find.text('Lomo saltado con arroz'), findsOneWidget);
    expect(find.text('662 kcal'), findsOneWidget);
    expect(find.textContaining('Anotar '), findsNWidgets(3));
  });

  testWidgets('borrar un registro devuelve su ítem del plan a pendiente', (
    t,
  ) async {
    final repo = _RepoFalso(
      registros: [
        RegistroComida(
          id: 'r1',
          comidoEn: DateTime.now().toUtc(),
          comida: Comida.almuerzo,
          nombre: 'Lomo saltado con arroz',
          macros: const Macros(kcal: 662),
        ),
      ],
    );
    await t.pumpWidget(_app(repo));
    await t.pumpAndSettle();
    await t.ensureVisible(find.text('Lomo saltado con arroz'));
    await t.pumpAndSettle();
    await t.tap(find.text('Lomo saltado con arroz'));
    await t.pumpAndSettle();
    await t.tap(find.text('Borrar Lomo saltado con arroz'));
    await t.pumpAndSettle();
    expect(repo.desmarcados, ['r1']);
    expect(repo.borrados, ['r1']);
    expect(find.text('Borré Lomo saltado con arroz'), findsOneWidget);
  });

  testWidgets('error: mensaje y reintentar', (t) async {
    await t.pumpWidget(_app(_RepoFalso(falla: true)));
    await t.pumpAndSettle();
    expect(find.textContaining('No pude cargar tu día'), findsOneWidget);
    expect(find.text('Reintentar'), findsOneWidget);
  });

  testWidgets('un toque suma un vaso de agua', (t) async {
    final repo = _RepoFalso();
    await t.pumpWidget(_app(repo));
    await t.pumpAndSettle();
    await t.ensureVisible(find.text('250 ml'));
    await t.pumpAndSettle();
    await t.tap(find.text('250 ml'));
    await t.pumpAndSettle();
    expect(repo.agua.single.ml, 250);
    expect(find.text('Agua: 250 de 2200 ml'), findsOneWidget);
  });

  testWidgets('un toque en un favorito lo registra con Deshacer', (t) async {
    final repo = _RepoFalso(
      alimentos: const [
        Alimento(id: 'palta', nombre: 'Palta', kcal: 160, favorito: true),
      ],
    );
    await t.pumpWidget(_app(repo));
    await t.pumpAndSettle();
    expect(find.textContaining('UN TOQUE'), findsOneWidget);
    await t.tap(find.text('Palta · 160'));
    await t.pumpAndSettle();
    expect(repo.insertadas.single['alimento_id'], 'palta');
    expect(find.textContaining('Registrado: Palta'), findsOneWidget);
  });

  testWidgets('el anillo cuenta las kcal y dice cuánto falta', (t) async {
    final repo = _RepoFalso(
      registros: [
        RegistroComida(
          id: 'r1',
          comidoEn: DateTime.now().toUtc(),
          comida: Comida.almuerzo,
          nombre: 'Lomo',
          macros: const Macros(kcal: 500),
        ),
      ],
    );
    await t.pumpWidget(_app(repo));
    await t.pumpAndSettle();
    expect(find.byType(AnilloKcal), findsOneWidget);
    expect(find.text('500'), findsOneWidget);
    expect(find.textContaining(RegExp(r'^faltan \d+$')), findsOneWidget);
  });

  testWidgets('tocar la tarjeta de agua también suma un vaso', (t) async {
    final repo = _RepoFalso();
    await t.pumpWidget(_app(repo));
    await t.pumpAndSettle();
    await t.ensureVisible(find.text('Agua: 0 de 2200 ml'));
    await t.pumpAndSettle();
    await t.tap(find.text('Agua: 0 de 2200 ml'));
    await t.pumpAndSettle();
    expect(repo.agua.length, 1);
    expect(find.byIcon(Icons.water_drop), findsOneWidget);
  });

  testWidgets('metas del día: anillos de proteína y agua', (t) async {
    await t.pumpWidget(_app(_RepoFalso()));
    await t.pumpAndSettle();
    expect(find.byType(AnilloMeta), findsNWidgets(2));
    expect(find.text('0,0 L'), findsOneWidget);
  });

  testWidgets('hábito: un toque suma una vez (1 de 3)', (t) async {
    final repo = _RepoFalso()
      ..habitosLista = [
        const HabitoNutri(id: 'h1', nombre: '3 comidas caseras', vecesDia: 3),
      ];
    await t.pumpWidget(_app(repo));
    await t.pumpAndSettle();
    await t.ensureVisible(find.text('3 comidas caseras'));
    await t.pumpAndSettle();
    expect(find.text('0 de 3'), findsOneWidget);
    await t.tap(find.text('3 comidas caseras'));
    await t.pumpAndSettle();
    expect(repo.marcas['h1'], 1);
    expect(find.text('1 de 3'), findsOneWidget);
  });
}
