import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/renglones.dart';

/// Por qué no se pudo abrir o leer un PDF. Cada uno tiene su mensaje claro en
/// [mensajeErrorPdf]; nunca se queda mudo.
enum ErrorPdf {
  /// Pide clave y no se dio.
  clave,

  /// La clave no abre el archivo.
  claveMala,

  /// Pide clave y este Android (menor a 15) no sabe abrir PDF con clave.
  claveNoSoportada,

  /// No es un PDF o está dañado.
  danado,

  /// El archivo ya no está (se borró la copia temporal).
  noExiste,

  /// Más de 50 MB.
  muyPesado,

  /// El teléfono se quedó sin memoria con una página enorme.
  memoria,

  /// Esta plataforma no tiene el lector (web, escritorio).
  sinSoporte,
}

class FalloPdf implements Exception {
  const FalloPdf(this.tipo);
  final ErrorPdf tipo;
  @override
  String toString() => 'FalloPdf($tipo)';
}

String mensajeErrorPdf(ErrorPdf e) => switch (e) {
  ErrorPdf.clave => 'Este PDF tiene clave.',
  ErrorPdf.claveMala => 'Esa clave no abre el PDF. Revísala e inténtalo otra vez.',
  ErrorPdf.claveNoSoportada =>
    'Este PDF tiene clave y tu Android no deja abrirlo así (hace falta '
        'Android 15 o más). Ábrelo en tu app de PDF, guárdalo sin clave y '
        'compártelo de nuevo.',
  ErrorPdf.danado =>
    'No pude abrir el archivo: no parece un PDF o está dañado. Prueba '
        'descargándolo otra vez.',
  ErrorPdf.noExiste => 'El archivo ya no está. Vuelve a elegirlo o compartirlo.',
  ErrorPdf.muyPesado =>
    'El PDF pesa más de 50 MB y es mucho para leerlo en el teléfono. '
        'Comparte solo las páginas que necesitas.',
  ErrorPdf.memoria =>
    'Una página es demasiado grande para leerla. Prueba con menos páginas.',
  ErrorPdf.sinSoporte => 'Aquí no puedo leer PDF. Hazlo desde el teléfono.',
};

/// Una página leída: el texto con su posición (si el PDF lo trae y la
/// plataforma lo da) y, si se pidió, la página como imagen temporal.
class PaginaPdf {
  const PaginaPdf({
    required this.fragmentos,
    required this.textoDisponible,
    this.imagen,
  });

  final List<Fragmento> fragmentos;

  /// false en Android 14 o menos: ahí el texto no se puede sacar y toda
  /// página se lee con el OCR.
  final bool textoDisponible;
  final String? imagen;
}

/// Puente con el lector nativo (`LectorPdf.kt` en Android, `LectorPdf.swift`
/// en iPhone). La clave se pasa en cada llamada y no se guarda en ninguna
/// parte; nada del contenido se registra.
class LectorPdfService {
  LectorPdfService({MethodChannel? canal})
    : _canal = canal ?? const MethodChannel('dev.matix.matix/pdf');

  final MethodChannel _canal;

  /// Cuántas páginas tiene. Lanza [FalloPdf].
  Future<int> paginas(String ruta, {String? clave}) async {
    final r = await _llamar('info', {'ruta': ruta, 'clave': ?clave});
    return ((r as Map?)?['paginas'] as num?)?.toInt() ?? 0;
  }

  /// Lee la página [indice] (desde 0). Lanza [FalloPdf].
  Future<PaginaPdf> pagina(
    String ruta,
    int indice, {
    String? clave,
    bool texto = true,
    bool imagen = false,
  }) async {
    final r = await _llamar('pagina', {
      'ruta': ruta,
      'clave': ?clave,
      'indice': indice,
      'texto': texto,
      'imagen': imagen,
    }) as Map?;
    final crudo = (r?['texto'] as List?) ?? const [];
    return PaginaPdf(
      fragmentos: [
        for (final f in crudo)
          if (f is List && f.length >= 5)
            Fragmento(
              '${f[0]}',
              (f[1] as num).toDouble(),
              (f[2] as num).toDouble(),
              (f[3] as num).toDouble(),
              (f[4] as num).toDouble(),
            ),
      ],
      textoDisponible: r?['textoDisponible'] == true,
      imagen: r?['imagen'] as String?,
    );
  }

  /// El PDF con el que se abrió la app (compartido o "abrir con"), una sola
  /// vez. '' si llegó pero no se pudo copiar; null si no llegó ninguno.
  Future<String?> recibidoInicial() async {
    try {
      return await _canal.invokeMethod<String>('recibidoInicial');
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }

  /// Avisa cada PDF que llega con la app abierta (ruta, '' o 'MUY_PESADO').
  void escuchar(void Function(String ruta) alRecibir) {
    _canal.setMethodCallHandler((call) async {
      if (call.method == 'onPdfRecibido') alRecibir('${call.arguments ?? ''}');
      return null;
    });
  }

  Future<Object?> _llamar(String metodo, Map<String, Object?> args) async {
    try {
      return await _canal.invokeMethod<Object?>(metodo, args);
    } on MissingPluginException {
      throw const FalloPdf(ErrorPdf.sinSoporte);
    } on PlatformException catch (e) {
      throw FalloPdf(switch (e.code) {
        'CLAVE' => ErrorPdf.clave,
        'CLAVE_MALA' => ErrorPdf.claveMala,
        'CLAVE_NO_SOPORTADA' => ErrorPdf.claveNoSoportada,
        'NO_EXISTE' => ErrorPdf.noExiste,
        'MEMORIA' => ErrorPdf.memoria,
        _ => ErrorPdf.danado,
      });
    }
  }
}

final lectorPdfServiceProvider = Provider<LectorPdfService>(
  (ref) => LectorPdfService(),
);
