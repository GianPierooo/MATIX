import 'package:flutter_test/flutter_test.dart';
import 'package:matix/features/matix/data/extension_chat_local.dart';
import 'package:matix/features/matix/data/matix_chat_local.dart';
import 'package:matix/features/matix/data/matix_chat_repository.dart';
import 'package:matix/features/nutricion/application/nutricion_chat.dart';
import 'package:matix/features/nutricion/data/nutricion_repository.dart';
import 'package:matix/features/nutricion/domain/alimento.dart';
import 'package:matix/features/nutricion/domain/perfil.dart';
import 'package:matix/features/nutricion/domain/registro.dart';
import 'package:matix/features/tareas/data/tareas_repository.dart';

/// Repo en memoria: guarda lo que se inserta.
class _Repo implements NutricionRepository {
  final registros = <RegistroComida>[];
  final agua = <RegistroAgua>[];
  final pesosG = <DateTime, double>{};
  var _n = 0;

  /// Simulan quedarse sin internet al leer o al escribir.
  var leerFalla = false;
  var escribirFalla = false;
  static final _sinRed = Exception('ClientException: Failed host lookup');

  static Alimento _a(
    String id,
    String nombre,
    List<String> sin,
    double kcal,
    double prot,
    String porcion,
    double g,
  ) => Alimento(
    id: id,
    nombre: nombre,
    kcal: kcal,
    proteina: prot,
    sinonimos: sin,
    porciones: [Porcion(id: 'p$id', nombre: porcion, gramos: g)],
  );

  final cat = [
    _a('lomo', 'Lomo saltado con arroz', ['lomo'], 147, 5, '1 plato', 450),
    _a('pan', 'Pan francés', ['pan'], 290, 9, '1 unidad', 35),
    _a('pani', 'Pan integral', [], 250, 10, '1 tajada', 30),
    _a('palta', 'Palta', ['aguacate'], 160, 2, '1/4 unidad', 50),
    _a('leche', 'Leche entera', [], 61, 3, '1 vaso', 250),
    _a('ley', 'Leche evaporada', [], 134, 7, '1 cda', 15),
  ];

  @override
  Future<List<Alimento>> catalogo() async => cat;

  @override
  Future<List<RegistroComida>> insertarRegistros(
    List<Map<String, dynamic>> filas,
  ) async {
    if (escribirFalla) throw _sinRed;
    final rs = [
      for (final f in filas) RegistroComida.fromJson({...f, 'id': 'r${_n++}'}),
    ];
    registros.addAll(rs);
    return rs;
  }

  @override
  Future<List<RegistroComida>> registrosEntre(DateTime d, DateTime h) async =>
      leerFalla
      ? throw _sinRed
      : registros
            .where((r) => !r.comidoEn.isBefore(d) && r.comidoEn.isBefore(h))
            .toList();

  @override
  Future<List<RegistroAgua>> aguaEntre(DateTime d, DateTime h) async =>
      leerFalla ? throw _sinRed : agua;

  @override
  Future<RegistroAgua> agregarAgua(int ml, DateTime en) async {
    if (escribirFalla) throw _sinRed;
    final a = RegistroAgua(id: 'a${_n++}', registradoEn: en, ml: ml);
    agua.add(a);
    return a;
  }

  @override
  Future<void> guardarPeso(DateTime fecha, double kg) async =>
      pesosG[fecha] = kg;

  @override
  Future<List<RegistroPeso>> pesos({int limite = 120}) async => const [];

  @override
  Future<PerfilNutricion> perfil() async => const PerfilNutricion();

  @override
  dynamic noSuchMethod(Invocation i) => throw UnimplementedError();
}

class _SinTareas implements TareasRepository {
  @override
  dynamic noSuchMethod(Invocation i) => throw UnimplementedError();
}

class _Eco implements ExtensionChatLocal {
  @override
  String get ayuda => '«eco».';
  @override
  Future<ChatTurno?> intentar(String m) async => m == 'eco'
      ? const ChatTurno(respuesta: 'eco', toolsUsadas: [], tablasCambiadas: [])
      : null;
}

void main() {
  // 13:00 en Lima.
  final ahora = DateTime.utc(2026, 12, 10, 18);
  late _Repo repo;
  late NutricionChat chat;

  setUp(() {
    repo = _Repo();
    chat = NutricionChat(repo: repo, relojUtc: () => ahora);
  });

  test('almorcé lomo saltado registra con copia de kcal', () async {
    final t = (await chat.intentar('Almorcé lomo saltado'))!;
    expect(repo.registros.single.nombre, 'Lomo saltado con arroz');
    expect(repo.registros.single.comida, Comida.almuerzo);
    expect(repo.registros.single.macros.kcal, 661.5);
    expect(t.respuesta, startsWith('Anoté en el almuerzo: Lomo saltado'));
    expect(t.respuesta, contains('Tu meta').or(contains('Hoy vas')));
    expect(t.tablasCambiadas, ['nutri_registros']);
  });

  test('pan con palta se parte y la cantidad va al primero', () async {
    await chat.intentar('desayuné 2 panes con palta');
    expect(repo.registros.map((r) => r.nombre), ['Pan francés', 'Palta']);
    expect(repo.registros.first.cantidad, 2);
    expect(repo.registros.first.comida, Comida.desayuno);
  });

  test('dudoso: pregunta con opciones y registra lo elegido', () async {
    final t = (await chat.intentar('tomé un vaso de leche'))!;
    expect(t.opciones, isNotNull);
    expect(t.opciones!.opciones, contains('Leche entera'));
    expect(t.opciones!.opciones.last, 'Ninguno');
    expect(repo.registros, isEmpty);
    await chat.intentar('Leche entera');
    expect(repo.registros.single.nombre, 'Leche entera');
    expect(repo.registros.single.porcion, '1 vaso');
  });

  test('"Ninguno" no registra y lo dice', () async {
    await chat.intentar('tomé un vaso de leche');
    final t = (await chat.intentar('ninguno'))!;
    expect(repo.registros, isEmpty);
    expect(t.respuesta, contains('No encontré'));
  });

  test('no encontrado sugiere el registro rápido', () async {
    final t = (await chat.intentar('almorcé sushi acevichado'))!;
    expect(repo.registros, isEmpty);
    expect(t.respuesta, contains('registro rápido'));
    // Sin comida dicha y sin nada conocido: no es de Nutrición.
    expect(await chat.intentar('tomé nota de llamar al banco'), isNull);
  });

  test('lo mismo que ayer copia la comida de ayer', () async {
    await NutricionChat(
      repo: repo,
      relojUtc: () => ahora.subtract(const Duration(days: 1)),
    ).intentar('almorcé lomo saltado');
    final t = (await chat.intentar('almorcé lo mismo que ayer'))!;
    expect(repo.registros, hasLength(2));
    expect(t.respuesta, startsWith('Copié lo de ayer'));
    final sinAyer = (await chat.intentar('cené lo mismo que ayer'))!;
    expect(
      sinAyer.respuesta,
      startsWith('Ayer no registraste nada en la cena'),
    );
  });

  test('agua, peso y consulta', () async {
    final a = (await chat.intentar('tomé 2 vasos de agua'))!;
    expect(repo.agua.single.ml, 500);
    expect(a.respuesta, 'Sumé 500 ml de agua. Hoy llevas 500 de 2200 ml.');

    final p = (await chat.intentar('peso 63,5'))!;
    expect(repo.pesosG.values.single, 63.5);
    expect(p.respuesta, contains('63.5 kg'));

    final c = (await chat.intentar('cuánto llevo hoy'))!;
    expect(c.respuesta, contains('Agua: 500'));
  });

  test('lo que no es de nutrición devuelve null', () async {
    expect(await chat.intentar('crea tarea pagar la luz'), isNull);
  });

  test('MatixChatLocal pregunta primero a las extensiones', () async {
    final m = MatixChatLocal(tareas: _SinTareas(), extensiones: [_Eco()]);
    final t = await m.enviar(historial: const [], mensaje: 'eco');
    expect(t.respuesta, 'eco');
    final ayuda = await m.enviar(historial: const [], mensaje: 'blablabla');
    expect(ayuda.respuesta, endsWith('También: «eco».'));
  });

  group('sin internet', () {
    test('si falla guardar, lo dice y no lanza', () async {
      repo.escribirFalla = true;
      final t = (await chat.intentar('almorcé lomo saltado'))!;
      expect(t.respuesta, NutricionChat.sinConexion);
      expect(t.tablasCambiadas, isEmpty);
      expect(repo.registros, isEmpty);
    });

    test('si guarda pero falla la lectura de después, confirma igual '
        '(no invita a reintentar y duplicar)', () async {
      repo.leerFalla = true;
      final t = (await chat.intentar('almorcé lomo saltado'))!;
      expect(repo.registros, hasLength(1));
      expect(t.respuesta, startsWith('Anoté en el almuerzo: Lomo saltado'));
      expect(t.respuesta, isNot(contains('  ')));
      expect(t.tablasCambiadas, ['nutri_registros']);
    });

    test('agua: guarda aunque no pueda leer el total', () async {
      repo.leerFalla = true;
      final t = (await chat.intentar('tomé 2 vasos de agua'))!;
      expect(repo.agua, hasLength(1));
      expect(t.respuesta, 'Sumé 500 ml de agua.');
    });

    test('cuánto llevo sin internet responde algo útil', () async {
      repo.leerFalla = true;
      final t = (await chat.intentar('cuánto llevo hoy'))!;
      expect(t.respuesta, contains('sin internet'));
    });
  });
}

extension on Matcher {
  Matcher or(Matcher otro) => anyOf(this, otro);
}
