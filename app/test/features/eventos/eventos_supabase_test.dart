// Calendario sin cerebro (Plan_Sin_Servidor, Fase 2): excepciones de la
// serie, ocurrencias que recuerdan su serie, alcance al editar/borrar una
// ocurrencia y las piezas puras del repositorio de Supabase.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:matix/api/matix_client.dart';
import 'package:matix/features/eventos/data/eventos_repository.dart';
import 'package:matix/features/eventos/domain/evento.dart';
import 'package:matix/features/eventos/domain/recurrencia.dart';
import 'package:matix/features/eventos/presentation/alcance_serie_dialog.dart';
import 'package:matix/features/eventos/presentation/nuevo_evento_screen.dart';
import 'package:matix/features/eventos/providers/eventos_providers.dart';
import 'package:matix/features/universidad/providers/universidad_providers.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

Map<String, dynamic> _serieJson({List<String>? excepciones, int? conteo}) => {
      'id': 'serie-1',
      'titulo': 'Gimnasio',
      'inicia_en': '2026-12-07T15:00:00Z', // lunes 10:00 Lima
      'termina_en': '2026-12-07T16:00:00Z',
      'todo_el_dia': false,
      'recurrencia_freq': 'semanal',
      'recurrencia_dias_semana': [1, 3, 5],
      'recurrencia_fin_tipo': conteo == null ? 'nunca' : 'conteo',
      'recurrencia_conteo': conteo,
      'recurrencia_excepciones': excepciones,
      'creado_en': '2026-12-01T00:00:00Z',
      'actualizado_en': '2026-12-01T00:00:00Z',
    };

class _FakeRepo implements EventosRepository {
  @override
  void Function()? alCambiar;

  final llamadas = <Map<String, dynamic>>[];

  @override
  Future<Evento> actualizar(
    String id,
    Map<String, dynamic> cambios, {
    AlcanceSerie alcance = AlcanceSerie.todaSerie,
    DateTime? fecha,
  }) async {
    llamadas.add({
      'op': 'actualizar',
      'id': id,
      'cambios': cambios,
      'alcance': alcance,
      'fecha': fecha,
    });
    return Evento.fromJson(_serieJson());
  }

  @override
  Future<void> borrar(
    String id, {
    AlcanceSerie alcance = AlcanceSerie.todaSerie,
    DateTime? fecha,
  }) async {
    llamadas.add({'op': 'borrar', 'id': id, 'alcance': alcance, 'fecha': fecha});
  }

  @override
  Future<List<Evento>> listar() async => const [];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  setUpAll(() async => initializeDateFormatting('es', null));

  group('excepciones de la serie', () {
    test('la fecha excluida no aparece y las demás sí', () {
      final e = Evento.fromJson(_serieJson(excepciones: ['2026-12-09']));
      expect(e.regla!.excepciones, {DateTime(2026, 12, 9)});
      expect(e.ocurreEn(DateTime(2026, 12, 7)), isTrue);
      expect(e.ocurreEn(DateTime(2026, 12, 9)), isFalse);
      expect(e.ocurreEn(DateTime(2026, 12, 11)), isTrue);
    });

    test('la excepción sigue contando para el conteo (igual que el cerebro)',
        () {
      // 3 ocurrencias: lun 7, mié 9 (excluida), vie 11. El lunes 14 ya no.
      final e = Evento.fromJson(
        _serieJson(excepciones: ['2026-12-09'], conteo: 3),
      );
      final occ = ocurrenciasEntre(
        regla: e.regla!,
        inicioSerie: e.iniciaEn.toLocal(),
        desde: DateTime(2026, 12, 1),
        hasta: DateTime(2026, 12, 31),
      );
      expect(occ.map((d) => d.day), [7, 11]);
    });
  });

  test('una ocurrencia recuerda su serie (y no se anida)', () {
    final serie = Evento.fromJson(_serieJson());
    final occ = serie.copyConInicio(DateTime.utc(2026, 12, 9, 15));
    expect(occ.esOcurrencia, isTrue);
    expect(occ.serie, same(serie));
    expect(occ.regla, isNull);
    expect(occ.copyConInicio(DateTime.utc(2026, 12, 11, 15)).serie,
        same(serie));
    expect(serie.esOcurrencia, isFalse);
  });

  test('editar toda la serie desde una ocurrencia no mueve el ancla de día',
      () {
    final d = desplazarSerie(
      inicioSerie: DateTime(2026, 12, 7, 10),
      inicioOcurrencia: DateTime(2026, 12, 9, 10),
      nuevoInicio: DateTime(2026, 12, 9, 11, 30),
      nuevoFin: DateTime(2026, 12, 9, 12, 30),
    );
    expect(d.inicia, DateTime(2026, 12, 7, 11, 30));
    expect(d.termina, DateTime(2026, 12, 7, 12, 30));
  });

  group('repositorio de Supabase (piezas puras)', () {
    test('parámetros de las RPC', () {
      final p = EventosRepositorySupabase.paramsEditar(
        'e1',
        {'titulo': 'x'},
        AlcanceSerie.soloEsta,
        DateTime(2026, 12, 9, 10),
      );
      expect(p, {
        'p_id': 'e1',
        'p_cambios': {'titulo': 'x'},
        'p_alcance': 'solo_esta',
        'p_fecha': '2026-12-09',
      });
      expect(
        EventosRepositorySupabase.paramsEliminar(
            'e1', AlcanceSerie.todaSerie, null),
        {'p_id': 'e1', 'p_alcance': 'toda_serie', 'p_fecha': null},
      );
    });

    test('fila nueva: recordar_en derivado del offset y regla incluida', () {
      final f = EventosRepository.filaNueva(
        titulo: 'Examen',
        iniciaEn: DateTime.utc(2026, 12, 15, 14),
        recordatorioOffsetMin: 60,
        regla: const ReglaRecurrencia(frecuencia: FrecuenciaRecurrencia.diaria),
      );
      expect(f['inicia_en'], '2026-12-15T14:00:00.000Z');
      expect(f['recordar_en'], '2026-12-15T13:00:00.000Z');
      expect(f['recurrencia_freq'], 'diaria');
      expect(f.containsKey('recurrencia_excepciones'), isFalse);
    });

    test('errores PT400/PT404 de la base llegan legibles', () {
      final e400 = traducirErrorEventos(const PostgrestException(
          message: 'Dime cuántas veces se repite.', code: 'PT400'));
      expect(e400.statusCode, 400);
      expect(e400.message, 'Dime cuántas veces se repite.');
      final e404 = traducirErrorEventos(const PostgrestException(
          message: 'Ese evento ya no está en el hub.', code: 'PT404'));
      expect(e404, isA<MatixApiException>());
      expect(e404.statusCode, 404);
    });
  });

  group('pantalla: ocurrencia de una serie', () {
    Future<_FakeRepo> abrir(WidgetTester tester) async {
      final repo = _FakeRepo();
      final occ = Evento.fromJson(_serieJson())
          .copyConInicio(DateTime.utc(2026, 12, 9, 15));
      await tester.pumpWidget(ProviderScope(
        overrides: [
          cursosListProvider.overrideWith((ref) async => const []),
          eventosRepositoryProvider.overrideWithValue(repo),
        ],
        child: MaterialApp(home: NuevoEventoScreen(evento: occ)),
      ));
      await tester.pumpAndSettle();
      return repo;
    }

    testWidgets('guardar pregunta el alcance y "solo este" no toca la regla',
        (tester) async {
      final repo = await abrir(tester);
      // La regla de la serie se ve en el formulario.
      expect(find.text('Semanal (elijo días)'), findsOneWidget);

      await tester.scrollUntilVisible(find.text('Guardar cambios'), 300,
          scrollable: find.byType(Scrollable).first);
      await tester.tap(find.text('Guardar cambios'));
      await tester.pumpAndSettle();
      expect(find.text('Solo este'), findsOneWidget);
      await tester.tap(find.text('Solo este'));
      await tester.pumpAndSettle();

      final ll = repo.llamadas.single;
      expect(ll['op'], 'actualizar');
      expect(ll['id'], 'serie-1');
      expect(ll['alcance'], AlcanceSerie.soloEsta);
      expect(fechaIso(ll['fecha'] as DateTime), '2026-12-09');
      final cambios = ll['cambios'] as Map<String, dynamic>;
      expect(cambios.keys.where((k) => k.startsWith('recurrencia')), isEmpty);
      expect(cambios['inicia_en'], '2026-12-09T15:00:00.000Z');
    });

    testWidgets('toda la serie conserva el ancla y manda la regla',
        (tester) async {
      final repo = await abrir(tester);
      await tester.scrollUntilVisible(find.text('Guardar cambios'), 300,
          scrollable: find.byType(Scrollable).first);
      await tester.tap(find.text('Guardar cambios'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Todos los de la serie'));
      await tester.pumpAndSettle();

      final cambios = repo.llamadas.single['cambios'] as Map<String, dynamic>;
      expect(cambios['inicia_en'], '2026-12-07T15:00:00.000Z');
      expect(cambios['recurrencia_freq'], 'semanal');
    });

    testWidgets('borrar pregunta el alcance', (tester) async {
      final repo = await abrir(tester);
      await tester.tap(find.byTooltip('Borrar'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Este y los siguientes'));
      await tester.pumpAndSettle();

      final ll = repo.llamadas.single;
      expect(ll['op'], 'borrar');
      expect(ll['alcance'], AlcanceSerie.estaYFuturas);
      expect(fechaIso(ll['fecha'] as DateTime), '2026-12-09');
    });

    testWidgets('editar "Este y los siguientes" manda la fecha y la regla',
        (tester) async {
      final repo = await abrir(tester);
      await tester.scrollUntilVisible(find.text('Guardar cambios'), 300,
          scrollable: find.byType(Scrollable).first);
      await tester.tap(find.text('Guardar cambios'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Este y los siguientes'));
      await tester.pumpAndSettle();

      final ll = repo.llamadas.single;
      expect(ll['op'], 'actualizar');
      expect(ll['alcance'], AlcanceSerie.estaYFuturas);
      expect(fechaIso(ll['fecha'] as DateTime), '2026-12-09');
      final cambios = ll['cambios'] as Map<String, dynamic>;
      // La serie nueva nace en la ocurrencia, con la misma regla.
      expect(cambios['inicia_en'], '2026-12-09T15:00:00.000Z');
      expect(cambios['recurrencia_freq'], 'semanal');
      expect(cambios['recurrencia_intervalo'], 1);
    });

    for (final (texto, alcance, fecha) in [
      ('Solo este', AlcanceSerie.soloEsta, '2026-12-09'),
      ('Todos los de la serie', AlcanceSerie.todaSerie, '2026-12-09'),
    ]) {
      testWidgets('borrar "$texto"', (tester) async {
        final repo = await abrir(tester);
        await tester.tap(find.byTooltip('Borrar'));
        await tester.pumpAndSettle();
        await tester.tap(find.text(texto));
        await tester.pumpAndSettle();

        final ll = repo.llamadas.single;
        expect(ll['op'], 'borrar');
        expect(ll['id'], 'serie-1');
        expect(ll['alcance'], alcance);
        expect(fechaIso(ll['fecha'] as DateTime), fecha);
      });
    }

    testWidgets('cancelar el diálogo no guarda nada', (tester) async {
      final repo = await abrir(tester);
      await tester.tap(find.byTooltip('Borrar'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();
      expect(repo.llamadas, isEmpty);
    });
  });
}
