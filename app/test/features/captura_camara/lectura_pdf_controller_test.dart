import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matix/features/captura_camara/application/captura_controller.dart';
import 'package:matix/features/captura_camara/application/lectura_pdf_controller.dart';
import 'package:matix/features/captura_camara/data/lector_pdf_service.dart';
import 'package:matix/features/captura_camara/data/ocr_service.dart';
import 'package:matix/features/captura_camara/domain/destino_ocr.dart';
import 'package:matix/features/captura_camara/domain/renglones.dart';

/// Lectura de PDF sin el nativo: el lector y el OCR son de mentira y el PDF
/// es un archivo temporal cualquiera (el controlador solo mira que exista).

/// Una página: renglones con posición, o null = escaneada (sin texto).
typedef _Pag = List<String>?;

class _FakeLector implements LectorPdfService {
  _FakeLector(this.hojas, {this.clave, this.falla, this.alLeer});
  final List<_Pag> hojas;
  final String? clave;
  final ErrorPdf? falla;
  final void Function(int indice)? alLeer;
  final imagenes = <String>[];
  final clavesRecibidas = <String?>[];

  void _revisar(String? c) {
    clavesRecibidas.add(c);
    if (falla != null) throw FalloPdf(falla!);
    if (clave != null && c == null) throw const FalloPdf(ErrorPdf.clave);
    if (clave != null && c != clave) throw const FalloPdf(ErrorPdf.claveMala);
  }

  @override
  Future<int> paginas(String ruta, {String? clave}) async {
    _revisar(clave);
    return hojas.length;
  }

  @override
  Future<PaginaPdf> pagina(
    String ruta,
    int indice, {
    String? clave,
    bool texto = true,
    bool imagen = false,
  }) async {
    _revisar(clave);
    alLeer?.call(indice);
    final p = hojas[indice];
    String? img;
    if (imagen) {
      final f = File('${Directory.systemTemp.createTempSync('pag_').path}/p.jpg')
        ..writeAsBytesSync([1, 2, 3]);
      imagenes.add(f.path);
      img = f.path;
    }
    return PaginaPdf(
      fragmentos: [
        if (texto && p != null)
          for (var i = 0; i < p.length; i++)
            Fragmento(p[i], 40, 60.0 + i * 16, 200, 10),
      ],
      textoDisponible: true,
      imagen: img,
    );
  }

  @override
  Future<String?> recibidoInicial() async => null;

  @override
  void escuchar(void Function(String ruta) alRecibir) {}
}

class _FakeOcr implements OcrService {
  _FakeOcr(this.texto);
  final String texto;
  int llamadas = 0;
  @override
  Future<String> extraerTexto(String rutaImagen) async {
    llamadas++;
    return texto;
  }

  @override
  Future<void> dispose() async {}
}

String _pdfTemp() {
  final f = File('${Directory.systemTemp.createTempSync('pdf_').path}/x.pdf')
    ..writeAsBytesSync([0x25, 0x50, 0x44, 0x46]);
  return f.path;
}

ProviderContainer _contenedor(_FakeLector lector, {String ocr = ''}) {
  final c = ProviderContainer(
    overrides: [
      lectorPdfServiceProvider.overrideWithValue(lector),
      ocrServiceProvider.overrideWithValue(_FakeOcr(ocr)),
    ],
  );
  addTearDown(c.dispose);
  // autoDispose: lo mantenemos vivo durante el test.
  c.listen(lecturaPdfControllerProvider, (_, _) {});
  return c;
}

const _tareas = [
  'Pendientes',
  '- Comprar utiles para el ciclo',
  '- Llamar al tecnico de la lavadora',
];

void main() {
  test('PDF con texto: lo lee, lo clasifica y borra la copia', () async {
    final ruta = _pdfTemp();
    final c = _contenedor(_FakeLector([_tareas]));
    await c
        .read(lecturaPdfControllerProvider.notifier)
        .abrir(ruta: ruta, nombre: 'lista.pdf', esCopia: true);
    final e = c.read(lecturaPdfControllerProvider);
    expect(e.fase, FasePdf.listo);
    expect(e.texto, contains('Comprar utiles'));
    expect(e.destino, DestinoOcr.tareas);
    expect(e.aviso, isNull);
    expect(File(ruta).existsSync(), isFalse);
  });

  test('página escaneada: va al OCR, avisa y borra la imagen', () async {
    final lector = _FakeLector([_tareas, null]);
    final c = _contenedor(lector, ocr: 'Texto leido de la imagen de prueba');
    await c
        .read(lecturaPdfControllerProvider.notifier)
        .abrir(ruta: _pdfTemp(), nombre: 'mixto.pdf');
    final e = c.read(lecturaPdfControllerProvider);
    expect(e.fase, FasePdf.listo);
    expect(e.texto, contains('Texto leido de la imagen'));
    expect(e.aviso, contains('imagen'));
    expect(lector.imagenes, hasLength(1));
    expect(File(lector.imagenes.single).existsSync(), isFalse);
  });

  test('clave: la pide, avisa si es mala y abre con la buena', () async {
    final lector = _FakeLector([_tareas], clave: 'clave-de-prueba');
    final c = _contenedor(lector);
    final ctl = c.read(lecturaPdfControllerProvider.notifier);
    await ctl.abrir(ruta: _pdfTemp(), nombre: 'x.pdf');
    expect(c.read(lecturaPdfControllerProvider).fase, FasePdf.pideClave);
    expect(c.read(lecturaPdfControllerProvider).claveMala, isFalse);
    await ctl.conClave('otra');
    expect(c.read(lecturaPdfControllerProvider).fase, FasePdf.pideClave);
    expect(c.read(lecturaPdfControllerProvider).claveMala, isTrue);
    await ctl.conClave('clave-de-prueba');
    expect(c.read(lecturaPdfControllerProvider).fase, FasePdf.listo);
  });

  test('muchas páginas: elige el tramo y lee solo ese', () async {
    final lector = _FakeLector([
      for (var i = 1; i <= 40; i++) ['Capitulo $i del manual de prueba'],
    ]);
    final c = _contenedor(lector);
    final ctl = c.read(lecturaPdfControllerProvider.notifier);
    await ctl.abrir(ruta: _pdfTemp(), nombre: 'manual.pdf');
    var e = c.read(lecturaPdfControllerProvider);
    expect(e.fase, FasePdf.eligePaginas);
    expect((e.desde, e.hasta, e.total), (1, kMaxPaginasPdf, 40));
    await ctl.leer(31, 99);
    e = c.read(lecturaPdfControllerProvider);
    expect(e.fase, FasePdf.listo);
    expect(e.texto, contains('Capitulo 31'));
    expect(e.texto, isNot(contains('Capitulo 30 ')));
    expect(e.aviso, contains('de la página 31 a la 40 de 40'));
  });

  test('Cancelar: muestra lo leído hasta ahí', () async {
    late ProviderContainer c;
    final lector = _FakeLector(
      [for (var i = 1; i <= 5; i++) ['Pagina numero $i con texto de prueba']],
      alLeer: (i) {
        if (i == 1) c.read(lecturaPdfControllerProvider.notifier).cancelar();
      },
    );
    c = _contenedor(lector);
    await c
        .read(lecturaPdfControllerProvider.notifier)
        .abrir(ruta: _pdfTemp(), nombre: 'x.pdf');
    final e = c.read(lecturaPdfControllerProvider);
    expect(e.fase, FasePdf.listo);
    expect(e.texto, contains('Pagina numero 1'));
    expect(e.texto, isNot(contains('Pagina numero 3')));
    expect(e.aviso, contains('Cancelaste'));
  });

  test('dañado, muy pesado o sin archivo: mensaje claro, nunca mudo', () async {
    for (final (ruta, falla, espera) in [
      (_pdfTemp(), ErrorPdf.danado, 'dañado'),
      ('MUY_PESADO', null, '50 MB'),
      ('', null, 'ya no está'),
      (_pdfTemp(), ErrorPdf.claveNoSoportada, 'Android 15'),
    ]) {
      final c = _contenedor(_FakeLector([_tareas], falla: falla));
      await c
          .read(lecturaPdfControllerProvider.notifier)
          .abrir(ruta: ruta, nombre: 'x.pdf');
      final e = c.read(lecturaPdfControllerProvider);
      expect(e.fase, FasePdf.error, reason: espera);
      expect(e.error, contains(espera));
    }
  });

  test('sin texto en ninguna página: lo dice y deja escribir', () async {
    final c = _contenedor(_FakeLector([null, null]));
    await c
        .read(lecturaPdfControllerProvider.notifier)
        .abrir(ruta: _pdfTemp(), nombre: 'vacio.pdf');
    final e = c.read(lecturaPdfControllerProvider);
    expect(e.fase, FasePdf.listo);
    expect(e.texto, isEmpty);
    expect(e.aviso, contains('No encontré texto'));
  });

  group('LectorPdfService', () {
    const canal = MethodChannel('dev.matix.matix/pdf');
    TestWidgetsFlutterBinding.ensureInitialized();
    tearDown(
      () => TestDefaultBinaryMessengerBinding
          .instance.defaultBinaryMessenger
          .setMockMethodCallHandler(canal, null),
    );

    test('traduce los códigos del nativo', () async {
      for (final (codigo, tipo) in [
        ('CLAVE', ErrorPdf.clave),
        ('CLAVE_MALA', ErrorPdf.claveMala),
        ('CLAVE_NO_SOPORTADA', ErrorPdf.claveNoSoportada),
        ('MEMORIA', ErrorPdf.memoria),
        ('CUALQUIERA', ErrorPdf.danado),
      ]) {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(
              canal,
              (_) async => throw PlatformException(code: codigo),
            );
        await expectLater(
          LectorPdfService().paginas('x'),
          throwsA(isA<FalloPdf>().having((f) => f.tipo, 'tipo', tipo)),
        );
      }
    });

    test('lee los renglones con su posición y no manda clave vacía', () async {
      Object? args;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(canal, (call) async {
            args = call.arguments;
            return {
              'texto': [
                ['Hola', 1, 2, 3, 4],
              ],
              'textoDisponible': true,
              'imagen': null,
            };
          });
      final p = await LectorPdfService().pagina('x', 0);
      expect(p.fragmentos.single.texto, 'Hola');
      expect(p.fragmentos.single.alto, 4);
      expect((args as Map).containsKey('clave'), isFalse);
    });
  });
}
