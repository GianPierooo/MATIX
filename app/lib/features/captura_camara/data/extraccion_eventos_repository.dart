import '../../../api/matix_client.dart';
import '../../../core/comandos/fechas_es.dart' show ahoraLima;
import '../domain/evento_propuesto.dart';
import '../domain/lectura_local.dart';

/// Llama al cerebro para convertir el texto de un sílabo/horario (OCR ya
/// corregido) en eventos propuestos (Cámara · sílabo).
///
/// SOLO viaja el texto: la imagen se quedó en el teléfono. El cerebro
/// NO persiste nada — devuelve candidatos (clases recurrentes + fechas
/// únicas) que el usuario revisa y confirma antes de crearse con el
/// calendario de siempre.
class ExtraccionEventosRepository {
  ExtraccionEventosRepository(this._client);
  final MatixClient _client;

  Future<List<EventoPropuesto>> extraer(String texto) async {
    final j = await _client.post(
      '/api/v1/matix/extraer-eventos',
      {'texto': texto},
    );
    final crudos = (j['eventos'] as List?) ?? const [];
    return crudos
        .cast<Map<String, dynamic>>()
        .map(EventoPropuesto.fromCerebro)
        .where((e) => e.titulo.isNotEmpty)
        .toList(growable: false);
  }
}

/// Sin cerebro: clases (día + hora) y fechas únicas, renglón por renglón.
class ExtraccionEventosLocal implements ExtraccionEventosRepository {
  @override
  MatixClient get _client => throw UnsupportedError('Sin cerebro.');
  ExtraccionEventosLocal({DateTime Function()? hoy}) : _hoy = hoy ?? _hoyLima;
  final DateTime Function() _hoy;
  static DateTime _hoyLima() {
    final p = ahoraLima();
    return DateTime(p.year, p.month, p.day);
  }

  @override
  Future<List<EventoPropuesto>> extraer(String texto) async => eventosDeTexto(texto, _hoy());
}
