// Datos inventados. La voz, el oído y el guardado son de mentira.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:matix/features/idiomas/application/grabadora.dart';
import 'package:matix/features/idiomas/application/ingles_providers.dart';
import 'package:matix/features/idiomas/data/idiomas_repository.dart';
import 'package:matix/features/idiomas/domain/repaso.dart';
import 'package:matix/features/idiomas/presentation/escuchar_screen.dart';
import 'package:matix/features/idiomas/presentation/frases_screen.dart';
import 'package:matix/features/idiomas/presentation/ingles_screen.dart';
import 'package:matix/features/idiomas/presentation/minuto_screen.dart';
import 'package:matix/features/idiomas/presentation/repite_screen.dart';
import 'package:matix/features/matix/data/dictado_nativo_service.dart';
import 'package:matix/features/metas/data/metas_repository.dart';
import 'package:matix/features/metas/domain/meta.dart';
import 'package:matix/features/metas/providers/metas_providers.dart';
import 'package:matix/theme/matix_theme.dart';

class _Repo extends Fake implements IdiomasRepository {
  final guardadas = <Tarjeta>[];
  final hechas = <Practica>[];
  final lista = <Fuente>[];
  bool falla = false;

  @override
  Future<List<Tarjeta>> tarjetas() async => [...guardadas];
  @override
  Future<void> guardarTarjeta(Tarjeta t) async {
    if (falla) throw Exception('sin red');
    guardadas
      ..removeWhere((x) => x.llave == t.llave)
      ..add(t);
  }

  @override
  Future<void> agregarFrase(String es, String texto, DateTime hoy) async =>
      guardadas.add(
        Tarjeta(id: es, es: es, texto: texto, toca: hoy, empezada: hoy),
      );
  @override
  Future<List<Practica>> practicas() async => [...hechas.reversed];
  @override
  Future<void> anotarPractica(
    TipoPractica tipo,
    DateTime hoy, {
    int cuenta = 0,
    String? tema,
    String? notas,
    String? archivo,
  }) async => hechas.add(
    Practica(
      id: '${hechas.length}',
      dia: hoy,
      tipo: tipo,
      cuenta: cuenta,
      tema: tema,
      archivo: archivo,
    ),
  );
  @override
  Future<List<Fuente>> fuentes() async => [...lista];
  @override
  Future<void> marcarEscuchada(Fuente f, int entendi, DateTime hoy) async {
    lista[lista.indexOf(f)] = Fuente(
      id: f.id,
      titulo: f.titulo,
      enlace: f.enlace,
      veces: f.veces + 1,
      entendi: entendi,
    );
  }
}

class _Metas extends Fake implements MetasGeneralesRepository {
  MetaCompleta? meta;
  int avances = 0;
  Map<String, dynamic>? fila;
  @override
  Future<List<MetaCompleta>> listar() async => [?meta];
  @override
  Future<String> crear(Map<String, dynamic> f) async {
    fila = f;
    meta = MetaCompleta(Meta.fromJson({'id': 'm', ...f}), const [], const []);
    return 'm';
  }

  @override
  Future<String> registrarAvance(
    String id, {
    required DateTime dia,
    double cantidad = 1,
    String? nota,
  }) async {
    avances++;
    meta = MetaCompleta(meta!.meta, [
      ...meta!.avances,
      AvanceMeta(id: '$avances', metaId: id, fecha: dia),
    ], const []);
    return '$avances';
  }
}

class _Voz implements VozIngles {
  final dichas = <String>[];
  bool hay = true;
  @override
  Future<bool> decir(String t, {bool lento = false}) async {
    dichas.add(t);
    return hay;
  }

  @override
  Future<void> callar() async {}
}

class _Oido extends Fake implements DictadoNativoService {
  String oye = '';
  @override
  FinDictado? fin;
  @override
  final enVivo = ValueNotifier('');
  @override
  Future<String> escuchar({Duration limite = Duration.zero, Duration? siHabla}) async => oye;
  @override
  Future<String> terminarSesion({Duration espera = Duration.zero}) async => '';
}

class _Graba extends Fake implements Grabadora {
  String? archivo;
  bool permiso = true;
  int descartes = 0;
  @override
  Future<bool> empezar(String a) async {
    archivo = a;
    return permiso;
  }

  @override
  Future<void> parar() async {}
  @override
  Future<void> descartar() async => descartes++;
}

late _Repo repo;
late _Metas metas;
late _Voz voz;
late _Oido oido;
late _Graba graba;
final _foto = GlobalKey();

Future<void> _abrir(WidgetTester t, Widget w) async {
  t.view.physicalSize = const Size(1170, 2532);
  t.view.devicePixelRatio = 3;
  addTearDown(t.view.reset);
  await t.pumpWidget(
    ProviderScope(
      overrides: [
        idiomasRepositoryProvider.overrideWithValue(repo),
        metasRepositoryProvider.overrideWithValue(metas),
        vozInglesProvider.overrideWithValue(voz),
        oidoInglesProvider.overrideWithValue((_) => oido),
        grabadoraProvider.overrideWith((_) => graba),
      ],
      child: RepaintBoundary(
        key: _foto,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: buildMatixTheme(Brightness.light),
          home: w,
        ),
      ),
    ),
  );
  await t.pumpAndSettle();
}

/// Con FOTOS=<carpeta> guarda la pantalla para revisarla a ojo.
Future<void> _saca(WidgetTester t, String nombre) async {
  final d = Platform.environment['FOTOS'];
  if (d == null) return;
  final b = _foto.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  await t.runAsync(() async {
    final img = await b.toImage(pixelRatio: 2);
    final png = await img.toByteData(format: ui.ImageByteFormat.png);
    File('$d/$nombre.png').writeAsBytesSync(png!.buffer.asUint8List());
  });
}

Future<void> _letras() async {
  final raiz = Platform.environment['FLUTTER_ROOT'];
  if (Platform.environment['FOTOS'] == null || raiz == null) return;
  final d = '$raiz/bin/cache/artifacts/material_fonts';
  Future<ByteData> lee(String f) async =>
      ByteData.sublistView(File('$d/$f').readAsBytesSync());
  final r = FontLoader('Roboto')
    ..addFont(lee('Roboto-Regular.ttf'))
    ..addFont(lee('Roboto-Bold.ttf'));
  final i = FontLoader('MaterialIcons')
    ..addFont(lee('MaterialIcons-Regular.otf'));
  await r.load();
  await i.load();
}

void main() {
  setUpAll(() async {
    await initializeDateFormatting('es');
    await _letras();
  });
  setUp(() {
    repo = _Repo();
    metas = _Metas();
    voz = _Voz();
    oido = _Oido();
    graba = _Graba();
  });

  Future<void> yaEmpezo() async {
    await metas.crear({
      ...Meta.fila(
        titulo: 'Inglés',
        tipo: TipoMeta.habito,
        inicio: hoyMetas(),
        vecesSemana: 7,
        diasSemana: const [1, 2, 3, 4, 5, 6, 7],
      ),
      'clave': 'ingles',
    });
  }

  testWidgets('empieza: crea la meta de 60 días con su hora', (t) async {
    await _abrir(t, const InglesScreen());
    await _saca(t, '1-empezar');
    await t.tap(find.text('Cenar'));
    await t.pump();
    await t.tap(find.text('Empezar hoy'));
    await t.pumpAndSettle();
    final f = metas.fila!;
    expect(f['clave'], 'ingles');
    expect(f['despues_de'], 'cenar');
    expect(f['aviso_hora'], '20:30');
    expect(f['dias_semana'], hasLength(7));
    final m = metas.meta!.meta;
    expect(m.fechaLimite!.difference(m.inicio).inDays, 59);
    expect(find.text('Día 1 de 60'), findsOneWidget);
    await _saca(t, '2-panel');
  });

  testWidgets('la sesión guarda, lo que no sale vuelve y cuenta el día', (
    t,
  ) async {
    await yaEmpezo();
    await _abrir(t, const InglesScreen());
    await t.tap(find.textContaining('Empezar, unos'));
    await t.pumpAndSettle();
    expect(find.text('1 de 5'), findsOneWidget);
    await _saca(t, '3-frase');
    await t.tap(find.text('Ver y escuchar'));
    await t.pumpAndSettle();
    expect(voz.dichas, hasLength(1));
    await _saca(t, '4-frase-abierta');
    await t.tap(find.text('No me salió'));
    await t.pumpAndSettle();
    expect(find.text('2 de 6'), findsOneWidget);
    for (var i = 0; i < 4; i++) {
      await t.tap(find.text('Ver y escuchar'));
      await t.pumpAndSettle();
      await t.tap(find.text('Me salió'));
      await t.pumpAndSettle();
    }
    expect(metas.avances, 0);
    // La que no salió, otra vez: no se guarda de nuevo.
    expect(find.text('Otra vez'), findsOneWidget);
    await t.tap(find.text('Ver y escuchar'));
    await t.pumpAndSettle();
    await t.tap(find.text('Me salió'));
    await t.pump(const Duration(seconds: 3));
    await t.pumpAndSettle();
    expect(find.text('5 frases hoy'), findsOneWidget);
    expect(repo.guardadas, hasLength(5));
    expect(repo.guardadas.first.fallos, 1);
    expect(metas.avances, 1);
    await t.tap(find.text('Terminar aquí'));
    await t.pumpAndSettle();
    expect(find.text('Listo por hoy'), findsOneWidget);
    await _saca(t, '5-panel-hecho');
  });

  testWidgets('si no puede guardar, no avanza y lo dice', (t) async {
    await yaEmpezo();
    repo.falla = true;
    await _abrir(t, const InglesScreen());
    await t.tap(find.textContaining('Empezar, unos'));
    await t.pumpAndSettle();
    await t.tap(find.text('Ver y escuchar'));
    await t.pumpAndSettle();
    await t.tap(find.text('Me salió'));
    await t.pumpAndSettle();
    expect(find.text('1 de 5'), findsOneWidget);
    expect(find.textContaining('No pude guardarla'), findsOneWidget);
  });

  testWidgets('repite: marca lo que se entendió y avisa si no oye', (t) async {
    final f = sesionDeHoy(const [], hoyMetas()).take(1).toList();
    await _abrir(t, RepiteScreen(frases: f));
    expect(voz.dichas.single, f.single.texto);
    oido.oye = 'can you say again';
    await t.tap(find.text('Repetir'));
    await t.pumpAndSettle();
    expect(find.textContaining('El teléfono entendió 4 de 6'), findsOneWidget);
    await _saca(t, '6-repite');
    oido
      ..oye = ''
      ..fin = FinDictado.sinInternet;
    await t.tap(find.text('Otra vez'));
    await t.pumpAndSettle();
    expect(find.textContaining('Descarga el inglés'), findsOneWidget);
    await t.tap(find.text('Terminar'));
    await t.pumpAndSettle();
    expect(find.text('Repetiste 1 vez en voz alta.'), findsOneWidget);
    expect(metas.avances, 0, reason: 'una sola no gana el día');
  });

  testWidgets('sin voz en inglés dice qué descargar', (t) async {
    voz.hay = false;
    final f = sesionDeHoy(const [], hoyMetas()).take(1).toList();
    await _abrir(t, RepiteScreen(frases: f));
    expect(find.textContaining('no tiene la voz en inglés'), findsOneWidget);
  });

  testWidgets('tu minuto: sin permiso lo dice; muy corto no se guarda', (
    t,
  ) async {
    graba.permiso = false;
    await _abrir(t, const MinutoScreen());
    await t.tap(find.text('Grabar'));
    await t.pumpAndSettle();
    expect(find.textContaining('Falta el permiso'), findsOneWidget);
    graba.permiso = true;
    await t.tap(find.text('Grabar'));
    await t.pump();
    expect(find.text('Terminar'), findsOneWidget);
    await t.tap(find.text('Terminar'));
    await t.pumpAndSettle();
    expect(graba.descartes, 1);
    expect(repo.hechas, isEmpty);
  });

  testWidgets('tu minuto, escuchar y frases con datos', (t) async {
    for (final (i, d) in [21, 14, 7].indexed) {
      final h = hoyMetas();
      repo.hechas.add(
        Practica(
          id: 'p$i',
          dia: DateTime.utc(h.year, h.month, h.day - d),
          tipo: TipoPractica.minuto,
          cuenta: 40 + i * 9,
          tema: 'Cómo es un día normal',
          archivo: 'a',
        ),
      );
    }
    await _abrir(t, const MinutoScreen());
    expect(find.text('El primero'), findsOneWidget);
    await _saca(t, '7-minuto');

    repo.lista.add(const Fuente(id: '1', titulo: 'Podcast de prueba'));
    await _abrir(t, const EscucharScreen());
    await t.tap(find.text('Ya lo escuché'));
    await t.pumpAndSettle();
    await t.tap(find.text('Más de la mitad'));
    await t.pumpAndSettle();
    expect(find.textContaining('Es tu nivel'), findsOneWidget);
    await _saca(t, '8-escuchar');

    await _abrir(t, const FrasesScreen());
    await t.tap(find.text('Agregar'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField).at(0), 'Trabajo con barberías');
    await t.enterText(find.byType(TextField).at(1), 'I work with barbershops');
    await t.tap(find.text('Agregar a mi repaso'));
    await t.pumpAndSettle();
    expect(find.text('I work with barbershops'), findsOneWidget);
    await _saca(t, '9-frases');
  });
}
