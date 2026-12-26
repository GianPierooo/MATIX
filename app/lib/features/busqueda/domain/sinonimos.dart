/// Sinónimos de la búsqueda global: una tabla chica, a mano y a la vista.
/// Cada grupo son palabras que, para buscar, valen lo mismo (con palabras
/// peruanas). Lo que se encuentra por sinónimo va DESPUÉS de lo que se
/// encuentra por la palabra escrita. Para sumar uno, agrega una línea.
library;

import 'consulta_busqueda.dart' show raiz;
import '../../../core/comandos/fechas_es.dart' show normFecha;

const gruposDeSinonimos = <List<String>>[
  ['plata', 'dinero', 'efectivo', 'billete'],
  ['chamba', 'trabajo', 'empleo', 'chambear', 'trabajar'],
  ['cumple', 'cumpleaños'],
  ['doctor', 'médico', 'doctora', 'médica', 'consulta'],
  ['luz', 'electricidad', 'eléctrico'],
  ['súper', 'supermercado', 'mercado', 'market'],
  [
    'pasaje',
    'taxi',
    'uber',
    'cabify',
    'didi',
    'colectivo',
    'movilidad',
    'combi',
    'micro',
    'bus',
  ],
  ['celular', 'móvil', 'teléfono', 'cel'],
  ['jato', 'casa', 'hogar'],
  ['depa', 'departamento', 'depto'],
  ['tono', 'fiesta', 'juerga', 'reunión'],
  ['chela', 'cerveza', 'chelas'],
  ['profe', 'profesor', 'profesora'],
  ['cole', 'colegio'],
  ['gym', 'gimnasio'],
  ['carro', 'auto', 'coche'],
  ['almuerzo', 'menú', 'comida'],
  ['remedio', 'medicina', 'medicamento', 'pastilla'],
  ['botica', 'farmacia'],
  ['internet', 'wifi'],
  ['peli', 'película', 'cine'],
  ['mamá', 'madre', 'mami', 'má'],
  ['papá', 'padre', 'papi'],
  ['pata', 'amigo', 'causa', 'compa'],
  ['examen', 'parcial', 'prueba', 'práctica'],
  ['recibo', 'boleta', 'factura'],
];

/// Palabra (en raíz, sin tildes) → sus sinónimos (en raíz).
final Map<String, Set<String>> sinonimosDe = () {
  final m = <String, Set<String>>{};
  for (final g in gruposDeSinonimos) {
    final raices = {for (final w in g) raiz(normFecha(w))};
    for (final r in raices) {
      (m[r] ??= {}).addAll(raices.where((x) => x != r));
    }
  }
  return m;
}();
