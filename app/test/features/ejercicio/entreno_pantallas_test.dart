import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matix/features/ejercicio/domain/carrera.dart';
import 'package:matix/features/ejercicio/domain/propuesta_hoy.dart';
import 'package:matix/features/ejercicio/presentation/cierre_salida.dart';
import 'package:matix/features/ejercicio/presentation/hoy_entreno.dart';
import 'package:matix/features/ejercicio/presentation/salida_vivo_screen.dart';
import 'package:matix/features/eventos/providers/eventos_providers.dart';
import 'package:matix/features/sueno/providers/sueno_providers.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:matix/core/comandos/fechas_es.dart' show ahoraLima;
import 'package:matix/features/ejercicio/application/avisos_entreno.dart';
import 'package:matix/features/ejercicio/application/coach_entreno.dart';
import 'package:matix/features/ejercicio/data/ejercicio_repository.dart';
import 'package:matix/features/ejercicio/domain/plan_semanal.dart';
import 'package:matix/features/ejercicio/domain/rutina.dart';
import 'package:matix/features/ejercicio/domain/sesion.dart';
import 'package:matix/features/ejercicio/domain/temporizador.dart';
import 'package:matix/features/ejercicio/presentation/box_screen.dart';
import 'package:matix/features/ejercicio/presentation/entreno_screen.dart';
import 'package:matix/features/ejercicio/presentation/entreno_vivo_screen.dart';
import 'package:matix/features/ejercicio/providers/ejercicio_providers.dart';

class _RepoFalso implements EjercicioRepository {
  _RepoFalso({
    List<Rutina> rutinasIni = const [],
    this.planIni = PlanSemanal.vacio,
    this.bloque,
  }) : rutinasIni = [...rutinasIni];
  final List<Rutina> rutinasIni;
  PlanSemanal planIni;
  bool boxActivo = false;
  final int? bloque;
  final guardadas = <Sesion>[];
  final metas = <String>[];

  @override
  Future<List<Rutina>> rutinas() async => rutinasIni;
  @override
  Future<PlanSemanal> plan() async => planIni;
  @override
  Future<List<Sesion>> sesionesEntre(DateTime d, DateTime h) async => guardadas;
  @override
  Future<Sesion> guardarSesion(Sesion s) async {
    guardadas.add(s);
    return s;
  }

  @override
  Future<Map<String, int>> niveles() async => const {};
  @override
  Future<ConfigEjercicio> config() async =>
      ConfigEjercicio(boxActivo: boxActivo, bloque: bloque);
  @override
  Future<void> ponerBoxActivo(bool activo) async => boxActivo = activo;
  @override
  Future<Rutina> guardarRutina(Rutina r) async {
    final nueva = Rutina(
      id: 'n${rutinasIni.length}',
      nombre: r.nombre,
      enfoque: r.enfoque,
      ejercicios: r.ejercicios,
      plantilla: r.plantilla,
    );
    rutinasIni.add(nueva);
    return nueva;
  }

  @override
  Future<void> guardarPlan(List<DiaPlan> dias) async =>
      planIni = PlanSemanal(dias);
  @override
  Future<void> guardarRounds(ConfigRounds c) async {}
  @override
  Future<void> avanceMeta(String clave, DateTime d, {String? nota}) async =>
      metas.add(clave);

  DateTime? suave;
  @override
  Future<void> ponerSemanaSuave(DateTime? lunes) async => suave = lunes;

  @override
  dynamic noSuchMethod(Invocation i) => throw UnimplementedError();
}

class _VozFalsa implements VozEntreno {
  final dicho = <String>[];
  bool encendida = false;
  @override
  Future<void> decir(String texto) async => dicho.add(texto);
  @override
  Future<void> callar() async {}
  @override
  Future<void> pantallaEncendida(bool si) async => encendida = si;
}

class _AvisosFalso implements AvisosEntreno {
  final llamadas = <String>[];
  @override
  Future<void> finDescanso(DateTime fin, String siguiente) async =>
      llamadas.add('descanso');
  @override
  Future<void> finTrote(DateTime fin, String siguiente) async =>
      llamadas.add('trote');
  @override
  Future<void> quitarDescanso() async => llamadas.add('quitar');
  @override
  Future<void> campanas(ConfigRounds c, DateTime inicio) async =>
      llamadas.add('campanas');
  @override
  Future<void> quitarCampanas() async => llamadas.add('quitarCampanas');
  @override
  Future<void> hoyToca(
    PlanSemanal plan,
    DateTime ahoraLima,
    String Function(DiaPlan) nombreDe,
    int Function(DiaPlan) minutosDe, {
    bool hechoHoy = false,
  }) async => llamadas.add('hoyToca');
}

Widget _app(
  _RepoFalso repo,
  _AvisosFalso avisos,
  Widget hijo, {
  _VozFalsa? voz,
}) => ProviderScope(
  overrides: [
    ejercicioRepoProvider.overrideWithValue(repo),
    avisosEntrenoProvider.overrideWithValue(avisos),
    vozEntrenoProvider.overrideWithValue(voz ?? _VozFalsa()),
    suenoAnocheProvider.overrideWith((_) async => null),
    eventosProvider.overrideWith((_) async => const []),
    horarioSuenoProvider.overrideWith((_) async => throw 'sin horario'),
  ],
  child: MaterialApp(home: hijo),
);

void main() {
  const empuje = Rutina(
    id: 'r1',
    nombre: 'Empuje',
    enfoque: Enfoque.empuje,
    ejercicios: [EjercicioRutina(nombre: 'Fondos', series: 3)],
  );

  Future<void> montar(WidgetTester t, Widget w) async {
    SharedPreferences.setMockInitialValues({});
    t.view.physicalSize = const Size(400, 1600);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(w);
    for (var i = 0; i < 8; i++) {
      await t.pump(const Duration(milliseconds: 300));
    }
  }

  Future<void> esperar(WidgetTester t) async {
    for (var i = 0; i < 8; i++) {
      await t.pump(const Duration(milliseconds: 300));
    }
  }

  const tab = Scaffold(body: EntrenoTab());

  testWidgets('sin plan ni historial: hay algo concreto para hoy', (t) async {
    final repo = _RepoFalso(bloque: 2);
    await montar(t, _app(repo, _AvisosFalso(), tab));
    // De noche la propuesta es movilidad; de día, trote y barras.
    expect(find.text('Empezar'), findsOneWidget);
    expect(find.text('Lo que harás'), findsOneWidget);
    expect(find.text('Tu semana'), findsOneWidget);
    expect(find.text('Elige tu plan'), findsNothing);
    // Nada se escribe solo.
    expect(repo.guardadas, isEmpty);
    expect(repo.planIni.vacioDeEntrenos, isTrue);
  });

  testWidgets('"Hoy no puedo" y deshacerlo, en un toque', (t) async {
    await montar(t, _app(_RepoFalso(bloque: 2), _AvisosFalso(), tab));
    await t.scrollUntilVisible(
      find.text('Hoy no puedo'),
      200,
      scrollable: find
          .descendant(
            of: find.byType(AjustesDeHoy),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await t.tap(find.text('Hoy no puedo'));
    await esperar(t);
    expect(find.text('Hoy no va'), findsOneWidget);
    await t.tap(find.text('Al final sí puedo'));
    await esperar(t);
    expect(find.text('Hoy no va'), findsNothing);
    expect(find.text('Empezar'), findsOneWidget);
  });

  testWidgets('"Ya lo hice" guarda trote, barras y sensación juntos', (
    t,
  ) async {
    final repo = _RepoFalso(bloque: 2);
    const p = Propuesta(
      tipo: TipoPropuesta.fuerza,
      titulo: 'Trote y barras',
      motivo: '',
      ida: 7,
      vuelta: 5,
      minutosFuerza: 15,
      ejercicios: [
        EjercicioRutina(
          nombre: 'Dominada',
          progresion: 'dominada',
          nivel: 2,
          series: 2,
        ),
        EjercicioRutina(
          nombre: 'Flexión normal',
          progresion: 'flexion',
          nivel: 2,
          series: 3,
        ),
      ],
    );
    await montar(
      t,
      _app(
        repo,
        _AvisosFalso(),
        Scaffold(
          body: Builder(
            builder: (c) => TextButton(
              onPressed: () => mostrarYaLoHice(c, p),
              child: const Text('abrir'),
            ),
          ),
        ),
      ),
    );
    await t.tap(find.text('abrir'));
    await esperar(t);
    // Las flexiones no las hizo.
    await t.tap(find.text('Flexión normal'));
    await t.tap(find.text('Duro'));
    await t.enterText(find.byType(TextField), '2,4');
    await t.pump();
    await t.tap(find.text('Guardar'));
    await esperar(t);
    final s = repo.guardadas.single;
    expect(s.tipo, TipoSesion.calistenia);
    expect(s.carrera!.minutos, 12);
    expect(s.carrera!.km, 2.4);
    expect(s.sensacion, Sensacion.duro);
    expect(s.series.length, 2);
    // No se inventan repeticiones.
    expect(s.series.every((x) => x.reps == null), isTrue);
    await t.pump(const Duration(seconds: 5));
  });

  testWidgets('la salida en vivo empieza trotando y se puede cerrar', (
    t,
  ) async {
    final repo = _RepoFalso(bloque: 2);
    final avisos = _AvisosFalso();
    const p = Propuesta(
      tipo: TipoPropuesta.trote,
      titulo: 'Trote suave',
      motivo: '',
      ida: 15,
    );
    await montar(t, _app(repo, avisos, const SalidaVivoScreen(propuesta: p)));
    expect(find.text('Trotando'), findsOneWidget);
    expect(find.text('Meta 15 min'), findsOneWidget);
    expect(avisos.llamadas, contains('trote'));
    await t.tap(find.text('Pausar'));
    await t.pump();
    expect(find.text('En pausa'), findsOneWidget);
    await t.tap(find.text('Terminé el trote'));
    await esperar(t);
    expect(find.text('¿Cómo se sintió?'), findsOneWidget);
    // El reloj de la prueba no corre: se corrige a mano.
    await t.tap(find.byTooltip('Más trote'));
    await t.tap(find.text('Bien'));
    await t.pump();
    await t.tap(find.text('Guardar'));
    await esperar(t);
    final s = repo.guardadas.single;
    expect(s.tipo, TipoSesion.otro);
    expect(s.carrera!.minutos, 1);
    expect(s.sensacion, Sensacion.bien);
    await t.pump(const Duration(seconds: 5));
  });

  testWidgets('con plan propio, hoy sale la rutina del plan', (t) async {
    final hoy = ahoraLima().weekday;
    final repo = _RepoFalso(
      rutinasIni: const [empuje],
      planIni: PlanSemanal([
        DiaPlan(dia: hoy, rutinaId: 'r1', hora: 23, minuto: 59),
      ]),
    );
    final avisos = _AvisosFalso();
    await montar(t, _app(repo, avisos, tab));
    // De noche (menos de 90 min para dormir) manda la movilidad.
    final tarde = ahoraLima().hour * 60 + ahoraLima().minute > 20 * 60 + 29;
    expect(find.text(tarde ? 'Movilidad' : 'Empuje'), findsWidgets);
    expect(avisos.llamadas, contains('hoyToca'));
  });

  testWidgets('el final de la lista queda sobre la barra del sistema', (
    t,
  ) async {
    t.view.viewPadding = const FakeViewPadding(bottom: 48);
    await montar(t, _app(_RepoFalso(bloque: 2), _AvisosFalso(), tab));
    final lista = t.widget<ListView>(find.byType(ListView).first);
    expect(
      lista.padding!.resolve(TextDirection.ltr).bottom,
      greaterThanOrEqualTo(48 + 24),
    );
  });

  testWidgets('los planes fijos son opcionales y se activan de un toque', (
    t,
  ) async {
    final repo = _RepoFalso(bloque: 2);
    await montar(t, _app(repo, _AvisosFalso(), const MasEntrenoScreen()));
    expect(find.text('Si prefieres un plan fijo'), findsOneWidget);
    // En el Bloque 2, el recomendado es el Bloque 2 completo.
    expect(find.text('PARA TU NIVEL'), findsOneWidget);
    expect(find.text('Bloque 2 completo · 6 días'), findsOneWidget);
    expect(find.text('Bloque 2 en 4 días · 4 días'), findsOneWidget);
    expect(find.text('Base en 3 días · 3 días'), findsOneWidget);
    // Nada se activa solo.
    expect(repo.planIni.vacioDeEntrenos, isTrue);
    await t.tap(find.text('Usar este plan').first);
    await esperar(t);
    await t.pump(const Duration(seconds: 3));
    expect(repo.planIni.diasPorSemana, 6);
    expect(repo.planIni.delDia(7), isNull);
    expect(repo.rutinasIni.length, 6);
    expect(
      repo.planIni.activos.every(
        (d) => repo.rutinasIni.any((r) => r.id == d.rutinaId),
      ),
      isTrue,
    );
    expect(find.text('Si prefieres un plan fijo'), findsNothing);
  });

  testWidgets('Entreno box apagado: sin box hasta que lo prendes', (t) async {
    final hoy = ahoraLima().weekday;
    final repo = _RepoFalso(
      rutinasIni: const [empuje],
      planIni: PlanSemanal([
        DiaPlan(dia: hoy, tipo: TipoDia.box, hora: 23, minuto: 59),
      ]),
    );
    await montar(t, _app(repo, _AvisosFalso(), const MasEntrenoScreen()));
    expect(repo.planIni.dias.single.tipo, TipoDia.box);
    expect(find.text('Box'), findsNothing);
    await t.scrollUntilVisible(
      find.text('Entreno box'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await t.tap(find.text('Entreno box'));
    await esperar(t);
    expect(repo.boxActivo, isTrue);
    expect(find.text('Box'), findsWidgets);
  });

  testWidgets('entreno en vivo: registra, descansa, avisa y guarda', (t) async {
    final repo = _RepoFalso();
    final avisos = _AvisosFalso();
    final voz = _VozFalsa();
    await t.pumpWidget(
      _app(
        repo,
        avisos,
        voz: voz,
        const EntrenoVivoScreen(
          enfoque: Enfoque.tiron,
          titulo: 'Tirón',
          ejercicios: [
            EjercicioRutina(
              nombre: 'Dominada',
              series: 2,
              repsMax: 10,
              descansoSeg: 60,
            ),
          ],
        ),
      ),
    );
    await t.pump();
    // Primero el calentamiento (se puede saltar) y la pantalla encendida.
    expect(find.text('Calentamiento · 5 min'), findsOneWidget);
    expect(find.text('Dominadas escapulares: 8'), findsOneWidget);
    expect(voz.encendida, isTrue);
    await t.tap(find.text('Empezar ya'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 400));
    expect(voz.dicho.last, contains('Vamos: Dominada, serie 1 de 2'));
    // Cambiar por una alternativa con el equipo de casa, y volver.
    await t.tap(find.text('Cambiar'));
    await t.pumpAndSettle();
    expect(find.text('Cambiar Dominada'), findsOneWidget);
    expect(find.text('Más fácil'), findsOneWidget);
    await t.tapAt(const Offset(10, 10));
    await t.pumpAndSettle();
    expect(find.text('Dominada'), findsOneWidget);
    expect(find.text('Serie 1 de 2 · meta 8'), findsOneWidget);
    await t.tap(find.bySemanticsLabel('Menos'));
    await t.pump();
    await t.tap(find.text('Serie hecha: 7 reps'));
    await t.pump();
    expect(find.text('Descanso'), findsOneWidget);
    expect(avisos.llamadas, contains('descanso'));
    await t.tap(find.text('Al fallo'));
    await t.pump();
    // La app está en modo claro y la pantalla es oscura: letra legible.
    expect(t.widget<Text>(find.text('Justo')).style?.color, Colors.white);
    expect(
      t.widget<Text>(find.text('Al fallo')).style?.color,
      const Color(0xFF141722),
    );
    await t.tap(find.text('Saltar descanso'));
    await t.pump(const Duration(milliseconds: 400));
    expect(find.text('Serie 2 de 2 · meta 8'), findsOneWidget);
    // La segunda serie arranca con lo de la primera.
    await t.tap(find.text('Serie hecha: 7 reps'));
    await t.pump();
    await t.pump(const Duration(seconds: 2));
    expect(find.text('Entreno completo'), findsWidgets);
    expect(repo.guardadas.single.series.map((s) => s.reps), [7, 7]);
    expect(repo.guardadas.single.series.first.rir, 0);
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 2));
  });

  testWidgets('box: rounds con campanas y registro que suma a la meta', (
    t,
  ) async {
    final repo = _RepoFalso();
    final avisos = _AvisosFalso();
    await t.pumpWidget(_app(repo, avisos, const BoxScreen()));
    await t.pumpAndSettle();
    expect(find.text('Combos cantados'), findsOneWidget);
    expect(find.text('Velocidad'), findsOneWidget);
    await t.scrollUntilVisible(
      find.text('Empezar'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await t.tap(find.text('Empezar'));
    await t.pump(const Duration(milliseconds: 300));
    expect(find.text('PREPÁRATE'), findsOneWidget);
    expect(avisos.llamadas, contains('campanas'));
    // El temporizador va contra el reloj real (su lógica se prueba en
    // ejercicio_logica_test); aquí basta con que arranque y se pueda parar.
    await t.tap(find.text('Terminar'));
    await t.pumpAndSettle();
    expect(find.text('Guardar sesión de box'), findsOneWidget);
    await t.tap(find.text('Guardar'));
    await t.pumpAndSettle();
    expect(repo.guardadas.single.tipo, TipoSesion.box);
    expect(repo.metas, ['box']);
    expect(avisos.llamadas, contains('quitarCampanas'));
  });

  test('el resumen solo dice completo si hiciste todas las series', () {
    expect(tituloResumen(23, 23).titulo, 'Entreno completo');
    expect(tituloResumen(23, 23).nota, isNull);
    final poco = tituloResumen(2, 23);
    expect(poco.titulo, 'Hiciste 2 de 23 series');
    expect(poco.nota, contains('cuenta para tu semana'));
    expect(tituloResumen(14, 23).nota, 'Buen trabajo. Cuenta para tu semana.');
  });

  test('el lastre del entreno en vivo va con punto, como en toda la app', () {
    expect(textoLastre(72.5), '+72.5 kg de lastre');
    expect(textoLastre(10), '+10 kg de lastre');
    expect(textoLastre(0), 'Sin lastre');
  });
}
