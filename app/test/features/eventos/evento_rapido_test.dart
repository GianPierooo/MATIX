// Crear un evento en dos toques: la hoja rápida sugiere la hora, entiende la
// fecha escrita en el título (parser determinista de Tareas) y avisa 10 min
// antes por defecto.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:matix/features/eventos/data/eventos_repository.dart';
import 'package:matix/features/eventos/domain/borrador_evento.dart';
import 'package:matix/features/eventos/domain/evento.dart';
import 'package:matix/features/eventos/domain/recurrencia.dart';
import 'package:matix/features/eventos/presentation/evento_rapido_sheet.dart';
import 'package:matix/features/eventos/presentation/nuevo_evento_screen.dart';
import 'package:matix/features/universidad/providers/universidad_providers.dart';
import 'package:matix/features/eventos/providers/eventos_providers.dart';

class _FakeRepo implements EventosRepository {
  @override
  void Function()? alCambiar;

  final creados = <Map<String, dynamic>>[];

  @override
  Future<Evento> crear({
    required String titulo,
    String? descripcion,
    required DateTime iniciaEn,
    DateTime? terminaEn,
    bool todoElDia = false,
    String? ubicacion,
    String? cursoId,
    String? proyectoId,
    String? color,
    int? recordatorioOffsetMin,
    ReglaRecurrencia? regla,
  }) async {
    creados.add({
      'titulo': titulo,
      'inicia': iniciaEn,
      'termina': terminaEn,
      'aviso': recordatorioOffsetMin,
      'regla': regla,
      'ubicacion': ubicacion,
      'todoElDia': todoElDia,
    });
    return Evento(
      id: 'n1',
      titulo: titulo,
      iniciaEn: iniciaEn,
      creadoEn: DateTime(2026),
      actualizadoEn: DateTime(2026),
    );
  }

  @override
  Future<List<Evento>> listar() async => const [];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  setUpAll(() async => initializeDateFormatting('es', null));

  group('lógica pura', () {
    test('hora sugerida: hoy la siguiente en punto, otro día las 9', () {
      final ahora = DateTime(2026, 12, 10, 14, 20);
      expect(
        inicioSugerido(DateTime(2026, 12, 10), ahora),
        DateTime(2026, 12, 10, 15),
      );
      expect(
        inicioSugerido(DateTime(2026, 12, 12), ahora),
        DateTime(2026, 12, 12, 9),
      );
      expect(
        inicioSugerido(DateTime(2026, 12, 10), DateTime(2026, 12, 10, 23, 40)),
        DateTime(2026, 12, 10, 23),
      );
    });

    test('lee la fecha del título y deja el nombre limpio', () {
      // 10:00 en Lima = 15:00 UTC.
      final ahora = DateTime.utc(2026, 12, 10, 15);
      final l = leerTitulo('dentista mañana a las 5pm', ahora);
      expect(l.titulo, 'Dentista');
      expect(l.inicio!.toUtc(), DateTime.utc(2026, 12, 11, 22));
    });

    test('a las 3 sin a. m./p. m.: la tarde, con la otra lectura', () {
      final l = leerTitulo('reunión a las 3', DateTime.utc(2026, 12, 10, 15));
      expect(l.titulo, 'Reunión');
      expect(l.inicio!.toUtc(), DateTime.utc(2026, 12, 10, 20));
      expect(l.alternativa, isNotNull);
    });

    test('rango y repetición', () {
      final ahora = DateTime.utc(2026, 12, 10, 15);
      final r = leerTitulo('taller mañana de 3 a 5pm', ahora);
      expect(r.titulo, 'Taller');
      expect(r.fin!.difference(r.inicio!), const Duration(hours: 2));
      final c = leerTitulo('yoga cada lunes a las 7am', ahora);
      expect(c.titulo, 'Yoga');
      expect(c.regla!.diasSemana, {1});
      expect(c.repeticion, 'cada lunes');
    });

    test('lo que no se lee queda tal cual', () {
      final l = leerTitulo('reunión más tarde', DateTime.utc(2026, 12, 10, 15));
      expect(l.titulo, 'reunión más tarde');
      expect(l.inicio, isNull);
    });

    test('duraciones legibles', () {
      expect(etiquetaDuracion(30), '30 min');
      expect(etiquetaDuracion(60), '1 h');
      expect(etiquetaDuracion(90), '1 h 30');
    });
  });

  Future<_FakeRepo> abrir(WidgetTester tester, DateTime ahora) async {
    final repo = _FakeRepo();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [eventosRepositoryProvider.overrideWithValue(repo)],
        child: MaterialApp(
          home: Scaffold(
            body: EventoRapidoSheet(dia: ahora, ahora: ahora),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return repo;
  }

  testWidgets('escribir y Guardar: 1 h, a la siguiente hora, aviso 10 min', (
    tester,
  ) async {
    final ahora = DateTime(2026, 12, 10, 14, 20);
    final repo = await abrir(tester, ahora);
    await tester.enterText(find.byType(TextField), 'Llamar al banco');
    await tester.tap(find.text('Guardar'));
    await tester.pumpAndSettle();

    final c = repo.creados.single;
    expect(c['titulo'], 'Llamar al banco');
    expect(c['inicia'], DateTime(2026, 12, 10, 15));
    expect(c['termina'], DateTime(2026, 12, 10, 16));
    expect(c['aviso'], 10);
  });

  testWidgets('la fecha del texto manda y se avisa lo que se entendió', (
    tester,
  ) async {
    final ahora = DateTime(2026, 12, 10, 14, 20);
    final repo = await abrir(tester, ahora);
    await tester.enterText(find.byType(TextField), 'dentista mañana a las 5pm');
    await tester.pump();
    expect(find.textContaining('Entendí'), findsOneWidget);

    // Quita el aviso por defecto.
    await tester.tap(find.textContaining('Aviso'));
    await tester.tap(find.text('30 min'));
    await tester.tap(find.text('Guardar'));
    await tester.pumpAndSettle();

    final c = repo.creados.single;
    expect(c['titulo'], 'Dentista');
    final ini = (c['inicia'] as DateTime).toUtc();
    expect(ini, DateTime.utc(2026, 12, 11, 22));
    expect(
      (c['termina'] as DateTime).difference(c['inicia'] as DateTime),
      const Duration(minutes: 30),
    );
    expect(c['aviso'], isNull);
  });

  testWidgets('sin título no guarda', (tester) async {
    final repo = await abrir(tester, DateTime(2026, 12, 10, 9));
    await tester.tap(find.text('Guardar'));
    await tester.pumpAndSettle();
    expect(find.text('Ponle un nombre al evento.'), findsOneWidget);
    expect(repo.creados, isEmpty);
  });

  testWidgets('desde un hueco libre: la hora y la duración vienen puestas', (
    tester,
  ) async {
    final ahora = DateTime(2026, 12, 10, 9);
    final repo = _FakeRepo();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [eventosRepositoryProvider.overrideWithValue(repo)],
        child: MaterialApp(
          home: Scaffold(
            body: EventoRapidoSheet(
              dia: ahora,
              ahora: ahora,
              inicio: DateTime(2026, 12, 10, 16, 30),
              duracionMin: 30,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Gimnasio');
    await tester.tap(find.text('Guardar'));
    await tester.pumpAndSettle();
    final c = repo.creados.single;
    expect(c['inicia'], DateTime(2026, 12, 10, 16, 30));
    expect(c['termina'], DateTime(2026, 12, 10, 17));
  });

  group('Más opciones conserva lo elegido en la hoja', () {
    Future<_FakeRepo> abrirDesdeBoton(WidgetTester tester) async {
      final repo = _FakeRepo();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            eventosRepositoryProvider.overrideWithValue(repo),
            cursosListProvider.overrideWith((ref) async => const []),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (c) => TextButton(
                  onPressed: () => abrirEventoRapido(c),
                  child: const Text('abrir'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('abrir'));
      await tester.pumpAndSettle();
      return repo;
    }

    Future<void> crearEnFormulario(WidgetTester tester) async {
      await tester.tap(find.text('Más opciones'));
      await tester.pumpAndSettle();
      expect(find.byType(NuevoEventoScreen), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Crear evento'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.text('Crear evento'));
      await tester.pumpAndSettle();
    }

    testWidgets('la repetición (frecuencia, intervalo y día) viaja', (
      tester,
    ) async {
      final repo = await abrirDesdeBoton(tester);
      await tester.enterText(
        find.byType(TextField),
        'Gimnasio cada 2 semanas el sábado a las 9am',
      );
      await tester.pump();
      await tester.tap(find.text('Más opciones'));
      await tester.pumpAndSettle();
      // El formulario abre con la repetición, no en "No se repite".
      expect(find.text('Semanal (elijo días)'), findsOneWidget);
      expect(find.text('Cada 2 semanas'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Crear evento'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.text('Crear evento'));
      await tester.pumpAndSettle();

      final c = repo.creados.single;
      expect(c['titulo'], 'Gimnasio');
      final regla = c['regla'] as ReglaRecurrencia;
      expect(regla.frecuencia, FrecuenciaRecurrencia.semanal);
      expect(regla.intervalo, 2);
      expect(regla.diasSemana, {6});
      expect(regla.fin, FinRecurrencia.nunca);
      final ini = c['inicia'] as DateTime;
      expect(ini.weekday, DateTime.saturday);
      expect(ini.toUtc().hour, 14); // 9 a. m. en Lima
      expect(c['aviso'], 10);
    });

    testWidgets('duración, sin aviso y sin repetición viajan', (tester) async {
      final repo = await abrirDesdeBoton(tester);
      await tester.enterText(find.byType(TextField), 'Gimnasio');
      await tester.tap(find.text('30 min'));
      await tester.tap(find.textContaining('Aviso'));
      await tester.pump();
      await crearEnFormulario(tester);

      final c = repo.creados.single;
      expect(c['titulo'], 'Gimnasio');
      expect(
        (c['termina'] as DateTime).difference(c['inicia'] as DateTime),
        const Duration(minutes: 30),
      );
      expect(c['aviso'], isNull);
      expect(c['regla'], isNull);
      expect(c['todoElDia'], isFalse);
      expect(c['ubicacion'], isNull);
    });

    testWidgets('el formulario directo arranca con lugar y todo el día', (
      tester,
    ) async {
      final repo = _FakeRepo();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            eventosRepositoryProvider.overrideWithValue(repo),
            cursosListProvider.overrideWith((ref) async => const []),
          ],
          child: MaterialApp(
            home: NuevoEventoScreen(
              tituloInicial: 'Feriado',
              inicioInicial: DateTime(2026, 12, 25),
              ubicacionInicial: 'Casa',
              todoElDiaInicial: true,
              sinAvisoInicial: true,
              reglaInicial: const ReglaRecurrencia(
                frecuencia: FrecuenciaRecurrencia.mensual,
                intervalo: 3,
                fin: FinRecurrencia.conteo,
                conteo: 4,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Crear evento'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.text('Crear evento'));
      await tester.pumpAndSettle();
      final c = repo.creados.single;
      expect(c['ubicacion'], 'Casa');
      expect(c['todoElDia'], isTrue);
      expect(c['aviso'], isNull);
      expect(
        c['regla'],
        const ReglaRecurrencia(
          frecuencia: FrecuenciaRecurrencia.mensual,
          intervalo: 3,
          fin: FinRecurrencia.conteo,
          conteo: 4,
        ),
      );
    });
  });
}
