import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/comandos/fechas_es.dart' show ahoraLima;
import '../data/lector_pdf_service.dart';
import '../domain/destino_ocr.dart';
import '../domain/lectura_local.dart';
import '../domain/renglones.dart';
import 'captura_controller.dart' show ocrServiceProvider;

/// Fases de la lectura de un PDF.
enum FasePdf { inicial, abriendo, pideClave, eligePaginas, leyendo, listo, error }

/// Más páginas que esto no se leen de una vez: se elige el tramo.
const kMaxPaginasPdf = 30;

/// Más de esto no se abre (mismo tope que el nativo al recibir).
const kMaxBytesPdf = 50 * 1024 * 1024;

@immutable
class EstadoPdf {
  const EstadoPdf({
    this.fase = FasePdf.inicial,
    this.nombre = '',
    this.total = 0,
    this.actual = 0,
    this.desde = 1,
    this.hasta = 1,
    this.texto = '',
    this.destino = DestinoOcr.apunte,
    this.aviso,
    this.error,
    this.claveMala = false,
  });

  final FasePdf fase;

  /// Nombre del archivo (para el título del apunte y la pantalla).
  final String nombre;
  final int total;

  /// Página que se está leyendo (desde 1).
  final int actual;
  final int desde;
  final int hasta;
  final String texto;
  final DestinoOcr destino;

  /// Algo que conviene revisar (páginas escaneadas, lectura parcial…).
  final String? aviso;
  final String? error;

  /// En [FasePdf.pideClave]: la última clave no sirvió.
  final bool claveMala;

  EstadoPdf copyWith({
    FasePdf? fase,
    int? total,
    int? actual,
    int? desde,
    int? hasta,
    String? texto,
    DestinoOcr? destino,
    String? aviso,
    String? error,
    bool? claveMala,
  }) => EstadoPdf(
    fase: fase ?? this.fase,
    nombre: nombre,
    total: total ?? this.total,
    actual: actual ?? this.actual,
    desde: desde ?? this.desde,
    hasta: hasta ?? this.hasta,
    texto: texto ?? this.texto,
    destino: destino ?? this.destino,
    aviso: aviso ?? this.aviso,
    error: error ?? this.error,
    claveMala: claveMala ?? this.claveMala,
  );
}

/// Abre un PDF y saca su texto en el teléfono, página por página:
/// - si la página trae texto legible, se usa ese texto (rearmado por
///   renglones con su posición, así columnas y tablas quedan por filas);
/// - si no (escaneada, texto ilegible o Android 14 o menos), la página se
///   pasa a imagen y se lee con el OCR de ML Kit; la imagen se borra al toque.
///
/// La clave vive solo en este objeto mientras dura la lectura: no se guarda
/// ni se registra. La copia temporal del archivo se borra al terminar.
class LecturaPdfController extends AutoDisposeNotifier<EstadoPdf> {
  String? _ruta;
  bool _esCopia = false;
  String? _clave;
  bool _cancelado = false;

  @override
  EstadoPdf build() {
    ref.onDispose(_soltar);
    return const EstadoPdf();
  }

  LectorPdfService get _lector => ref.read(lectorPdfServiceProvider);

  /// Empieza con el archivo en [ruta]. [esCopia]: la ruta es una copia
  /// temporal nuestra (compartido o elegido) y se borra al terminar.
  Future<void> abrir({
    required String ruta,
    required String nombre,
    bool esCopia = false,
  }) async {
    _soltar();
    _ruta = ruta;
    _esCopia = esCopia;
    _clave = null;
    _cancelado = false;
    state = EstadoPdf(fase: FasePdf.abriendo, nombre: nombre);
    if (ruta == 'MUY_PESADO') return _fallar(ErrorPdf.muyPesado);
    if (ruta.isEmpty) return _fallar(ErrorPdf.noExiste);
    try {
      final f = File(ruta);
      if (!f.existsSync()) return _fallar(ErrorPdf.noExiste);
      if (f.lengthSync() > kMaxBytesPdf) return _fallar(ErrorPdf.muyPesado);
    } catch (_) {
      return _fallar(ErrorPdf.noExiste);
    }
    await _contar();
  }

  /// Reintenta con la clave que escribió. No se guarda en ninguna parte.
  Future<void> conClave(String clave) async {
    if (clave.isEmpty) return;
    _clave = clave;
    state = state.copyWith(fase: FasePdf.abriendo);
    await _contar();
  }

  Future<void> _contar() async {
    try {
      final total = await _lector.paginas(_ruta!, clave: _clave);
      if (total <= 0) {
        return _terminar(
          '',
          aviso: 'El PDF no tiene páginas. Escribe a mano lo que necesitas.',
        );
      }
      if (total > kMaxPaginasPdf) {
        state = state.copyWith(
          fase: FasePdf.eligePaginas,
          total: total,
          desde: 1,
          hasta: kMaxPaginasPdf,
        );
        return;
      }
      await leer(1, total, totalDoc: total);
    } on FalloPdf catch (e) {
      if (e.tipo == ErrorPdf.clave || e.tipo == ErrorPdf.claveMala) {
        _clave = null;
        state = state.copyWith(
          fase: FasePdf.pideClave,
          claveMala: e.tipo == ErrorPdf.claveMala,
        );
        return;
      }
      _fallar(e.tipo);
    }
  }

  /// Lee de la página [desde] a la [hasta] (desde 1, inclusive), como mucho
  /// [kMaxPaginasPdf].
  Future<void> leer(int desde, int hasta, {int? totalDoc}) async {
    final total = totalDoc ?? state.total;
    final d = desde.clamp(1, total);
    final h = hasta.clamp(d, total).clamp(d, d + kMaxPaginasPdf - 1);
    _cancelado = false;
    state = state.copyWith(
      fase: FasePdf.leyendo,
      total: total,
      desde: d,
      hasta: h,
      actual: d,
    );
    final ocr = ref.read(ocrServiceProvider);
    final partes = <String>[];
    var escaneadas = 0;
    var leidas = 0;
    try {
      for (var i = d; i <= h; i++) {
        if (_cancelado) break;
        state = state.copyWith(actual: i);
        final p = await _lector.pagina(_ruta!, i - 1, clave: _clave);
        var texto = textoDePagina(p.fragmentos);
        if (!textoUsable(texto)) {
          // Escaneada (o texto ilegible): la página como imagen, al OCR.
          final img = await _lector.pagina(
            _ruta!,
            i - 1,
            clave: _clave,
            texto: false,
            imagen: true,
          );
          final ruta = img.imagen;
          if (ruta != null) {
            try {
              final leido = await ocr.extraerTexto(ruta);
              if (leido.trim().isNotEmpty) {
                texto = leido;
                escaneadas++;
              }
            } finally {
              _borrar(ruta);
            }
          }
        }
        if (_cancelado) break;
        if (texto.trim().isNotEmpty) partes.add(texto.trim());
        leidas++;
      }
    } on FalloPdf catch (e) {
      if (partes.isEmpty) return _fallar(e.tipo);
      // Algo se leyó: se muestra, con el aviso.
      return _terminar(
        partes.join('\n\n'),
        aviso: 'Leí hasta la página ${d + leidas - 1}; la siguiente no se '
            'pudo abrir. Revisa lo que salió.',
      );
    } catch (_) {
      if (partes.isEmpty) return _fallar(ErrorPdf.danado);
    }

    final avisos = <String>[];
    if (_cancelado && leidas < h - d + 1) {
      if (partes.isEmpty) {
        state = state.copyWith(fase: FasePdf.error, error: 'Cancelaste la lectura.');
        _soltar();
        return;
      }
      avisos.add('Cancelaste: te muestro lo leído hasta la página ${d + leidas - 1}.');
    }
    if (escaneadas > 0) {
      avisos.add(
        escaneadas == 1
            ? 'Una página era una imagen y la leí con el lector de fotos: '
                  'revisa montos y fechas.'
            : '$escaneadas páginas eran imágenes y las leí con el lector de '
                  'fotos: revisa montos y fechas.',
      );
    }
    if (total > h || d > 1) {
      avisos.add('Leí de la página $d a la $h de $total.');
    }
    final texto = partes.join('\n\n');
    if (texto.trim().isEmpty) {
      avisos.insert(
        0,
        'No encontré texto en el PDF (puede ser una imagen muy borrosa o '
        'estar en blanco). Escribe a mano lo que necesitas.',
      );
    }
    _terminar(texto, aviso: avisos.isEmpty ? null : avisos.join(' '));
  }

  /// Detiene la lectura después de la página en curso.
  void cancelar() => _cancelado = true;

  void _terminar(String texto, {String? aviso}) {
    final destino = texto.trim().isEmpty
        ? DestinoOcr.apunte
        : clasificarDocumento(texto, ahoraLima(DateTime.now()));
    state = EstadoPdf(
      fase: FasePdf.listo,
      nombre: state.nombre,
      total: state.total,
      actual: state.actual,
      desde: state.desde,
      hasta: state.hasta,
      texto: texto,
      destino: destino,
      aviso: aviso,
    );
    _soltar();
  }

  void _fallar(ErrorPdf e) {
    state = EstadoPdf(
      fase: FasePdf.error,
      nombre: state.nombre,
      error: mensajeErrorPdf(e),
    );
    _soltar();
  }

  /// Olvida la clave y borra la copia temporal, si era nuestra.
  void _soltar() {
    _clave = null;
    final r = _ruta;
    if (_esCopia && r != null) _borrar(r);
    _esCopia = false;
  }

  void _borrar(String ruta) {
    try {
      final f = File(ruta);
      if (f.existsSync()) f.deleteSync();
    } catch (_) {}
  }
}

final lecturaPdfControllerProvider =
    NotifierProvider.autoDispose<LecturaPdfController, EstadoPdf>(
      LecturaPdfController.new,
    );
