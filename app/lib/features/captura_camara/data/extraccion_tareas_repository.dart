import '../domain/lectura_local.dart';
import '../domain/tarea_propuesta.dart';

/// Convierte el texto del OCR (ya corregido) en tareas propuestas que el
/// usuario revisa y confirma. Lista vacía es un resultado válido.
abstract class ExtraccionTareasRepository {
  Future<List<TareaPropuesta>> extraer(String texto);
}

/// una tarea por renglón, con su fecha si la dice.
class ExtraccionTareasLocal implements ExtraccionTareasRepository {
  ExtraccionTareasLocal({DateTime Function()? ahora}) : _ahora = ahora ?? DateTime.now;
  final DateTime Function() _ahora;
  @override
  Future<List<TareaPropuesta>> extraer(String texto) async => tareasDeTexto(texto, _ahora());
}
