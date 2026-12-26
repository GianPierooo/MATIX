import '../../../core/comandos/fechas_es.dart' show ahoraLima;
import '../domain/evento_propuesto.dart';
import '../domain/lectura_local.dart';

/// Convierte el texto de un sílabo u horario (OCR ya corregido) en eventos
/// propuestos que el usuario revisa y confirma antes de crearse.
abstract class ExtraccionEventosRepository {
  Future<List<EventoPropuesto>> extraer(String texto);
}

/// clases (día + hora) y fechas únicas, renglón por renglón.
class ExtraccionEventosLocal implements ExtraccionEventosRepository {
  ExtraccionEventosLocal({DateTime Function()? hoy}) : _hoy = hoy ?? _hoyLima;
  final DateTime Function() _hoy;
  static DateTime _hoyLima() {
    final p = ahoraLima();
    return DateTime(p.year, p.month, p.day);
  }

  @override
  Future<List<EventoPropuesto>> extraer(String texto) async => eventosDeTexto(texto, _hoy());
}
