// Revisión de vencidas viejas: lógica pura + flujo de la pantalla con
// repos falsos (archivar, hecha, mantener, deshacer, archivar todas).
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:matix/features/cursos/domain/sesion_clase.dart';
import 'package:matix/features/eventos/domain/evento.dart';
import 'package:matix/features/eventos/providers/eventos_providers.dart';
import 'package:matix/features/nudges/data/nudges_repository.dart';
import 'package:matix/features/planificador/application/plan_dia_controller.dart';
import 'package:matix/features/planificador/data/planificador_prefs.dart';
import 'package:matix/features/universidad/providers/universidad_providers.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:matix/features/tareas/data/archivo_tareas_repository.dart';
import 'package:matix/features/tareas/data/tareas_repository.dart';
import 'package:matix/features/tareas/domain/tarea.dart';
import 'package:matix/features/tareas/domain/vencidas_viejas.dart';
import 'package:matix/features/tareas/presentation/revision_vencidas_screen.dart';
import 'package:matix/features/tareas/providers/tareas_providers.dart';

Tarea _t(
  String id,
  DateTime? vence, {
  bool hecha = false,
  DateTime? recordar,
  DateTime? bloqueFin,
}) => Tarea(
  id: id,
  titulo: 'Tarea $id',
  venceEn: vence,
  recordarEn: recordar,
  completada: hecha,
  bloqueFin: bloqueFin,
  creadaEn: DateTime.utc(2026),
  actualizadaEn: DateTime.utc(2026),
);

class _FakeTareas extends Fake implements TareasRepository {
  final completadas = <String>[];
  final reabiertas = <String>[];
  final cambios = <String, Map<String, dynamic>>{};
  final borradas = <String>{};
  final restauradas = <String>[];

  @override
  Future<void> borrar(String id) async => borradas.add(id);

  @override
  Future<Tarea> restaurar(String id) async {
    borradas.remove(id);
    restauradas.add(id);
    return _t(id, null);
  }

  @override
  Future<Tarea> marcarCompletada(String id, {required bool completada}) async {
    (completada ? completadas : reabiertas).add(id);
    return _t(id, null, hecha: completada);
  }

  @override
  Future<Tarea> actualizar(String id, Map<String, dynamic> c) async {
    cambios[id] = c;
    return _t(id, null);
  }
}

class _FakeNudges extends Fake implements NudgesRepository {}

class _FakeArchivo extends Fake implements ArchivoTareasRepository {
  final archivadas = <String>{};
  final desarchivadas = <String>[];

  @override
  Future<int> archivar(List<String> ids) async {
    archivadas.addAll(ids);
    return ids.length;
  }

  @override
  Future<int> desarchivar(List<String> ids) async {
    desarchivadas.addAll(ids);
    archivadas.removeAll(ids);
    return ids.length;
  }

  @override
  Future<List<Tarea>> listar() async => const [];
}

void main() {
  // 10-dic-2026 17:00 Lima = 22:00 UTC.
  final ahora = DateTime.utc(2026, 12, 10, 22);

  group('lógica pura', () {
    test('vieja = pendiente con plazo de hace más de 30 días', () {
      final lista = [
        _t('reciente', ahora.subtract(const Duration(days: 3))),
        _t('vieja', ahora.subtract(const Duration(days: 180))),
        _t('borde', ahora.subtract(const Duration(days: 31))),
        _t('hecha', ahora.subtract(const Duration(days: 90)), hecha: true),
        _t('sinfecha', null),
      ];
      expect(vencidasViejas(lista, ahora).map((t) => t.id), ['vieja', 'borde']);
      expect(vencidasViejas(lista, ahora, dias: 90).map((t) => t.id), [
        'vieja',
      ]);
    });

    test('un bloque del plan de hoy la saca de las viejas', () {
      final t = _t(
        'x',
        ahora.subtract(const Duration(days: 100)),
        bloqueFin: ahora.add(const Duration(hours: 1)),
      );
      expect(esVencidaVieja(t, ahora), isFalse);
    });

    test('días y frase', () {
      final t = _t('x', DateTime.utc(2026, 6, 13, 15)); // 13-jun 10 a. m. Lima
      expect(diasVencida(t, ahora), 180);
      expect(fraseVencida(180), 'Venció hace unos 6 meses');
      expect(fraseVencida(1), 'Venció ayer');
      expect(fraseVencida(45), 'Venció hace 45 días');
    });

    test(
      'reprogramar a mañana conserva la hora de Lima y mueve el recordatorio',
      () {
        // Vencía 13-jun 10:00 Lima, recordaba 1 h antes.
        final t = _t(
          'x',
          DateTime.utc(2026, 6, 13, 15),
          recordar: DateTime.utc(2026, 6, 13, 14),
        );
        final r = reprogramarA(t, DateTime.utc(2026, 12, 11), ahora);
        expect(r.venceEn, DateTime.utc(2026, 12, 11, 15)); // 10:00 Lima
        expect(r.recordarEn, DateTime.utc(2026, 12, 11, 14));
      },
    );

    test('reprogramar a hoy con hora ya pasada la deja a las 11:59 p. m.', () {
      final t = _t(
        'x',
        DateTime.utc(2026, 6, 13, 15),
        recordar: DateTime.utc(2026, 6, 13, 14),
      );
      final r = reprogramarA(t, DateTime.utc(2026, 12, 10), ahora);
      expect(r.venceEn, DateTime.utc(2026, 12, 11, 4, 59)); // 23:59 Lima
      expect(r.recordarEn, isNotNull);
      expect(r.recordarEn!.isAfter(ahora), isTrue);
    });

    test('los cambios quitan el bloque viejo del plan del día', () {
      final c = cambiosReprogramar(
        _t('x', DateTime.utc(2026, 6, 13, 15)),
        DateTime.utc(2026, 12, 11),
        ahora,
      );
      expect(c.containsKey('bloque_fin'), isTrue);
      expect(c['bloque_fin'], isNull);
      expect(c['vence_en'], '2026-12-11T15:00:00.000Z');
    });
  });

  group('pantalla', () {
    setUpAll(() => initializeDateFormatting('es'));

    late _FakeTareas tareas;
    late _FakeArchivo archivo;
    late List<Tarea> lista;

    Widget app() => ProviderScope(
      overrides: [
        tareasProvider.overrideWith(
          (ref) async => lista
              .where(
                (t) =>
                    !archivo.archivadas.contains(t.id) &&
                    !tareas.borradas.contains(t.id),
              )
              .toList(),
        ),
        tareasRepositoryProvider.overrideWithValue(tareas),
        archivoTareasRepositoryProvider.overrideWithValue(archivo),
        eventosProvider.overrideWith((ref) async => const <Evento>[]),
        sesionesClaseProvider.overrideWith(
          (ref) async => const <SesionClase>[],
        ),
        disponibilidadProvider.overrideWith(
          (ref) => DisponibilidadController(PlanificadorPrefs(), _FakeNudges()),
        ),
      ],
      child: const MaterialApp(home: RevisionVencidasScreen()),
    );

    setUp(() {
      SharedPreferences.setMockInitialValues({});
      tareas = _FakeTareas();
      archivo = _FakeArchivo();
      final base = DateTime.now().toUtc();
      lista = [
        _t('a', base.subtract(const Duration(days: 200))),
        _t('b', base.subtract(const Duration(days: 120))),
        _t('c', base.subtract(const Duration(days: 40))),
        _t('hoy', base.add(const Duration(hours: 2))),
      ];
    });

    testWidgets('una por una: ya no va, hecha, saltar', (t) async {
      await t.pumpWidget(app());
      await t.pumpAndSettle();
      expect(find.text('Tarea a'), findsOneWidget);
      expect(find.text('1 de 3 · decide rápido, sin culpa'), findsOneWidget);

      await t.tap(find.text('Ya no va'));
      await t.pumpAndSettle();
      expect(tareas.borradas, {'a'});
      expect(find.text('Tarea b'), findsOneWidget);
      expect(find.text('2 de 3 · decide rápido, sin culpa'), findsOneWidget);

      await t.tap(find.text('Ya la hice'));
      await t.pumpAndSettle();
      expect(tareas.completadas, ['b']);
      expect(find.text('Tarea c'), findsOneWidget);

      await t.tap(find.text('Saltar por ahora'));
      await t.pumpAndSettle();
      expect(
        find.text('Listo, revisaste todas. Buen trabajo.'),
        findsOneWidget,
      );
    });

    testWidgets('deshacer la papelera la devuelve a la revisión', (t) async {
      await t.pumpWidget(app());
      await t.pumpAndSettle();
      await t.tap(find.text('Ya no va'));
      await t.pumpAndSettle();
      await t.tap(find.text('Deshacer'));
      await t.pumpAndSettle();
      expect(tareas.restauradas, ['a']);
      expect(find.text('Tarea a'), findsOneWidget);
    });

    testWidgets('Siguiente hueco libre: bloque futuro y deshacer', (t) async {
      await t.pumpWidget(app());
      await t.pumpAndSettle();
      await t.tap(find.text('Siguiente hueco libre'));
      await t.pumpAndSettle();
      final c = tareas.cambios['a']!;
      final ini = DateTime.parse(c['bloque_inicio'] as String);
      expect(ini.isAfter(DateTime.now()), isTrue);
      expect(c['vence_en'], c['bloque_fin']);
      expect(c['veces_reprogramada'], 1);
      expect(find.text('Tarea b'), findsOneWidget);
      await t.tap(find.text('Deshacer'));
      await t.pumpAndSettle();
      expect(tareas.cambios['a']!['bloque_inicio'], isNull);
      expect(find.text('Tarea a'), findsOneWidget);
    });

    testWidgets('Hoy la reprograma con vence_en nuevo', (t) async {
      await t.pumpWidget(app());
      await t.pumpAndSettle();
      await t.tap(find.text('Hoy'));
      await t.pumpAndSettle();
      expect(tareas.cambios['a']!['vence_en'], isNotNull);
      expect(find.text('Tarea b'), findsOneWidget);
    });

    testWidgets('archivar todas las de más de 90 días', (t) async {
      await t.pumpWidget(app());
      await t.pumpAndSettle();
      await t.tap(find.byType(PopupMenuButton<String>));
      await t.pumpAndSettle();
      await t.tap(find.text('Archivar todas las de más de...'));
      await t.pumpAndSettle();
      await t.tap(find.text('90 días'));
      await t.pumpAndSettle();
      expect(archivo.archivadas, {'a', 'b'});
      expect(find.text('Archivé 2 tareas.'), findsOneWidget);
      expect(find.text('Tarea c'), findsOneWidget);

      await t.tap(find.text('Deshacer'));
      await t.pumpAndSettle();
      expect(archivo.desarchivadas.toSet(), {'a', 'b'});
    });
  });
}
