// Uso diario: captura rápida, mover a hoy/mañana y rollover local.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:matix/core/comandos/fechas_es.dart';
import 'package:matix/features/tareas/data/tareas_repository.dart';
import 'package:matix/features/tareas/presentation/widgets/captura_tarea_rapida.dart';
import 'package:matix/features/tareas/presentation/widgets/deslizar_tarea.dart';
import 'package:matix/features/tareas/providers/tareas_providers.dart';
import 'package:matix/features/tareas/domain/captura_tarea.dart';
import 'package:matix/features/tareas/domain/mover_tareas.dart';
import 'package:matix/features/tareas/domain/tarea.dart';

Tarea _t(String id, DateTime? vence, {int veces = 0, bool hecha = false}) =>
    Tarea(
      id: id,
      titulo: 'Tarea $id',
      venceEn: vence,
      completada: hecha,
      vecesReprogramada: veces,
      creadaEn: DateTime.utc(2026),
      actualizadaEn: DateTime.utc(2026),
    );

void main() {
  setUpAll(() => initializeDateFormatting('es'));
  group('widgets', widgets);

  group('posponer', () {
    // Jueves 10-dic-2026, 10:00 Lima = 15:00 UTC.
    final ahora = DateTime.utc(2026, 12, 10, 15);
    test('atrasada de ayer: a hoy, con su hora si aún no pasó', () {
      final t = _t('a', DateTime.utc(2026, 12, 9, 22)); // ayer 17:00
      expect(diaPosponer(t, ahora), DateTime.utc(2026, 12, 10));
      expect(posponeAHoy(t, ahora), isTrue);
      final c = cambiosPosponer(t, ahora);
      expect(c['vence_en'], DateTime.utc(2026, 12, 10, 22).toIso8601String());
      expect(c['veces_reprogramada'], 1);
    });
    test('de hoy (aunque ya venció): a mañana', () {
      final t = _t('a', DateTime.utc(2026, 12, 10, 13)); // hoy 8:00
      expect(diaPosponer(t, ahora), DateTime.utc(2026, 12, 11));
      expect(posponeAHoy(t, ahora), isFalse);
    });
    test('futura: un día después; sin fecha: mañana', () {
      final t = _t('a', DateTime.utc(2026, 12, 14, 15));
      expect(diaPosponer(t, ahora), DateTime.utc(2026, 12, 15));
      expect(diaPosponer(_t('b', null), ahora), DateTime.utc(2026, 12, 11));
    });
  });
  // Jueves 10-dic-2026, 10:00 Lima = 15:00 UTC.
  final ahora = DateTime.utc(2026, 12, 10, 15);

  group('captura rápida', () {
    test('título y fecha con hora clara', () {
      final c = interpretarCaptura('llamar a Ana mañana a las 5pm', ahora);
      expect(c.titulo, 'llamar a Ana');
      expect(c.venceEn, DateTime.utc(2026, 12, 11, 22)); // 17:00 Lima
      expect(c.horaSupuesta, isFalse);
    });

    test('"el lunes" y "mañana 5pm" en una línea', () {
      final l = interpretarCaptura('avance del informe el lunes', ahora);
      expect(l.titulo, 'avance del informe');
      expect(l.venceEn, isNotNull);
      expect(ahoraLima(l.venceEn!).weekday, DateTime.monday);
      final m = interpretarCaptura('llamar al banco mañana 5pm', ahora);
      expect(m.titulo, 'llamar al banco');
      expect(m.venceEn, DateTime.utc(2026, 12, 11, 22));
    });

    test('"el jueves" dicho un jueves: el que viene, no sin fecha', () {
      final c = interpretarCaptura('enviar avance el jueves', ahora);
      expect(c.titulo, 'enviar avance');
      expect(c.venceEn, DateTime.utc(2026, 12, 17, 14));
      final h = interpretarCaptura('enviar avance el jueves a las 5pm', ahora);
      expect(h.venceEn, DateTime.utc(2026, 12, 10, 22), reason: 'aún es hoy');
    });

    test('sin fecha: solo título', () {
      final c = interpretarCaptura('comprar leche', ahora);
      expect(c.titulo, 'comprar leche');
      expect(c.venceEn, isNull);
    });

    test('"a las 5" sin meridiano: supone la tarde y ofrece la mañana', () {
      final c = interpretarCaptura('pagar luz mañana a las 5', ahora);
      expect(c.titulo, 'pagar luz');
      expect(c.horaSupuesta, isTrue);
      expect(c.venceEn, DateTime.utc(2026, 12, 11, 22));
      expect(c.alternativa!.venceEn, DateTime.utc(2026, 12, 11, 10));
    });

    test('"a las 9" sin meridiano: supone la mañana', () {
      final c = interpretarCaptura('gym mañana a las 9', ahora);
      expect(c.venceEn, DateTime.utc(2026, 12, 11, 14));
      expect(c.alternativa!.venceEn, DateTime.utc(2026, 12, 12, 2));
    });

    test('"hoy" sin hora: para el final del día', () {
      final c = interpretarCaptura('comprar pan hoy', ahora);
      expect(c.titulo, 'comprar pan');
      expect(c.venceEn, DateTime.utc(2026, 12, 11, 4, 59)); // 23:59 Lima
    });
  });

  group('mover a hoy / mañana', () {
    test('mañana conserva la hora y suma una reprogramación', () {
      // Vencía ayer 8 p. m. Lima.
      final t = _t('x', DateTime.utc(2026, 12, 10, 1), veces: 1);
      final c = cambiosMover(t, DestinoRapido.manana, ahora);
      expect(c['vence_en'], '2026-12-12T01:00:00.000Z'); // 11-dic 20:00 Lima
      expect(c['veces_reprogramada'], 2);
      expect(c['bloque_fin'], isNull);
    });

    test('hoy con la hora aún por venir conserva la hora', () {
      final t = _t('x', DateTime.utc(2026, 12, 10, 1)); // 20:00 Lima
      final c = cambiosMover(t, DestinoRapido.hoy, ahora);
      expect(c['vence_en'], '2026-12-11T01:00:00.000Z'); // hoy 20:00 Lima
    });

    test('yaEstaPara detecta que no hay nada que mover', () {
      final t = _t('x', DateTime.utc(2026, 12, 10, 22)); // hoy 5 p. m.
      expect(yaEstaPara(t, DestinoRapido.hoy, ahora), isTrue);
      expect(yaEstaPara(t, DestinoRapido.manana, ahora), isFalse);
    });

    test('deshacer devuelve los valores de antes', () {
      final t = _t('x', DateTime.utc(2026, 12, 9, 15), veces: 2);
      final d = cambiosDeshacerMover(t);
      expect(d['vence_en'], '2026-12-09T15:00:00.000Z');
      expect(d['veces_reprogramada'], 2);
    });
  });

  group('rollover local', () {
    test('recientes = vencidas de hasta 30 días, sin las viejas ni hechas', () {
      final lista = [
        _t('ayer', ahora.subtract(const Duration(days: 1))),
        _t('vieja', ahora.subtract(const Duration(days: 90))),
        _t('hecha', ahora.subtract(const Duration(days: 2)), hecha: true),
        _t('futura', ahora.add(const Duration(days: 1))),
        _t('semana', ahora.subtract(const Duration(days: 7))),
      ];
      expect(vencidasRecientes(lista, ahora).map((t) => t.id), [
        'semana',
        'ayer',
      ]);
    });

    test('aviso honesto por repeticiones y por cantidad', () {
      expect(avisoArrastre([_t('a', null)]), isNull);
      expect(
        avisoArrastre([_t('a', null, veces: 3)]),
        contains('ya la moviste 3 veces'),
      );
      expect(
        avisoArrastre(List.generate(5, (i) => _t('$i', null))),
        contains('arrastrando 5 cosas'),
      );
    });
  });
}

class _FakeRepo extends Fake implements TareasRepository {
  final creadas = <String, DateTime?>{};
  final proyectos = <String, String?>{};
  final cambios = <String, Map<String, dynamic>>{};

  @override
  Future<Tarea> crear({
    required String titulo,
    String? nota,
    DateTime? venceEn,
    Prioridad prioridad = Prioridad.media,
    String? categoriaId,
    String? cursoId,
    String? proyectoId,
    Repeticion? repeticion,
    int? repeticionDia,
    DateTime? recordarEn,
  }) async {
    creadas[titulo] = venceEn;
    proyectos[titulo] = proyectoId;
    return _t('nueva', venceEn);
  }

  @override
  Future<Tarea> actualizar(String id, Map<String, dynamic> c) async {
    cambios[id] = c;
    return _t(id, null);
  }

  final completadas = <String, bool>{};

  @override
  Future<Tarea> marcarCompletada(String id, {required bool completada}) async {
    completadas[id] = completada;
    return _t(id, null, hecha: completada);
  }
}

void widgets() {
  late _FakeRepo repo;
  Widget app(Widget child) => ProviderScope(
    overrides: [
      tareasRepositoryProvider.overrideWithValue(repo),
      tareasProvider.overrideWith((ref) async => const <Tarea>[]),
    ],
    child: MaterialApp(home: Scaffold(body: child)),
  );

  setUp(() => repo = _FakeRepo());

  testWidgets('captura rápida crea la tarea con su fecha', (t) async {
    await t.pumpWidget(app(const CapturaTareaRapida()));
    await t.enterText(find.byType(TextField), 'pagar luz mañana a las 5pm');
    await t.pump();
    expect(find.textContaining('«pagar luz» para mañana'), findsOneWidget);
    await t.testTextInput.receiveAction(TextInputAction.done);
    await t.pumpAndSettle();
    expect(repo.creadas.keys, ['pagar luz']);
    expect(repo.creadas['pagar luz'], isNotNull);
  });

  testWidgets('captura dentro de un proyecto lo asocia', (t) async {
    await t.pumpWidget(app(const CapturaTareaRapida(proyectoId: 'p1')));
    await t.enterText(find.byType(TextField), 'enviar avance el lunes');
    await t.testTextInput.receiveAction(TextInputAction.done);
    await t.pumpAndSettle();
    expect(repo.proyectos['enviar avance'], 'p1');
    expect(repo.creadas['enviar avance'], isNotNull);
  });

  testWidgets('deslizar a la derecha la completa, con deshacer', (t) async {
    final tarea = _t('h', DateTime.now().toUtc().add(const Duration(hours: 3)));
    await t.pumpWidget(
      app(
        DeslizarTarea(
          tarea: tarea,
          child: const SizedBox(height: 60, width: 400, child: Text('fila')),
        ),
      ),
    );
    await t.drag(find.text('fila'), const Offset(300, 0));
    await t.pumpAndSettle();
    expect(repo.completadas['h'], isTrue);
    expect(find.textContaining('hecha'), findsOneWidget);
    await t.tap(find.text('Deshacer'));
    await t.pumpAndSettle();
    expect(repo.completadas['h'], isFalse);
  });

  testWidgets('deslizar a la izquierda pospone (atrasada: a hoy)', (t) async {
    final tarea = _t(
      'x',
      DateTime.now().toUtc().subtract(const Duration(days: 1)),
    );
    await t.pumpWidget(
      app(
        DeslizarTarea(
          tarea: tarea,
          child: const SizedBox(height: 60, width: 400, child: Text('fila')),
        ),
      ),
    );
    await t.drag(find.text('fila'), const Offset(-300, 0));
    await t.pumpAndSettle();
    expect(repo.cambios['x']!['veces_reprogramada'], 1);
    expect(find.text('fila'), findsOneWidget);
  });
}
