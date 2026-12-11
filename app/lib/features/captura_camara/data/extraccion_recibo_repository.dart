import '../../../core/comandos/fechas_es.dart' show ahoraLima;
import '../../finanzas/domain/catalogo_finanzas.dart';
import '../domain/lector_recibo.dart';
import '../domain/recibo_propuesto.dart';

/// Convierte el texto de un recibo o de una captura de Yape/Plin en un
/// movimiento propuesto. Nada se guarda aquí: la hoja de revisión decide.
abstract class ExtraccionReciboRepository {
  Future<ReciboPropuesto> extraer(String texto);
}

/// En el teléfono, sin red ni IA ([leerRecibo]). El catálogo de Finanzas
/// sirve para sugerir categoría y cuenta; si no carga, se lee igual.
class ExtraccionReciboLocal implements ExtraccionReciboRepository {
  ExtraccionReciboLocal({
    required Future<List<CategoriaFin>> Function() categorias,
    required Future<List<Cuenta>> Function() cuentas,
    DateTime Function()? hoy,
  }) : _categorias = categorias,
       _cuentas = cuentas,
       _hoy = hoy ?? _hoyLima;

  final Future<List<CategoriaFin>> Function() _categorias;
  final Future<List<Cuenta>> Function() _cuentas;
  final DateTime Function() _hoy;

  static DateTime _hoyLima() {
    final p = ahoraLima();
    return DateTime(p.year, p.month, p.day);
  }

  @override
  Future<ReciboPropuesto> extraer(String texto) async {
    List<CategoriaFin> cats = const [];
    List<Cuenta> cuentas = const [];
    try {
      cats = await _categorias();
    } catch (_) {}
    try {
      cuentas = await _cuentas();
    } catch (_) {}
    return leerRecibo(
      texto,
      arbol: ArbolCategorias(cats),
      cuentas: cuentas,
      hoy: _hoy(),
    );
  }
}
