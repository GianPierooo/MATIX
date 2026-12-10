import 'package:flutter/foundation.dart';

/// Una fase de plantilla: título y sus pasos iniciales.
@immutable
class FasePlantilla {
  const FasePlantilla(this.titulo, [this.pasos = const []]);
  final String titulo;
  final List<String> pasos;

  Map<String, dynamic> toJson() => {'titulo': titulo, 'pasos': pasos};
}

/// Plantilla de árbol por tipo de proyecto. Sin IA: es un punto de partida
/// que se aplica de una vez (RPC `arbol_aplicar_plantilla`, 0066) y luego se
/// edita a mano (renombrar, mover, agregar, borrar).
@immutable
class PlantillaArbol {
  const PlantillaArbol({
    required this.id,
    required this.nombre,
    required this.descripcion,
    required this.fases,
  });
  final String id;
  final String nombre;
  final String descripcion;
  final List<FasePlantilla> fases;

  /// Lo que se manda a la RPC.
  List<Map<String, dynamic>> toJson() => [for (final f in fases) f.toJson()];
}

/// Plantillas disponibles. La primera fase trae pasos concretos (lo que toca
/// ya); las siguientes, pocos, para detallarlas al acercarte.
const plantillasArbol = <PlantillaArbol>[
  PlantillaArbol(
    id: 'app',
    nombre: 'App o software',
    descripcion: 'De la idea a algo que usas de verdad',
    fases: [
      FasePlantilla('Definir', [
        'Escribir el problema en una frase',
        'Listar lo mínimo que debe hacer',
        'Bocetar las pantallas principales',
      ]),
      FasePlantilla('Construir', [
        'Armar la base del proyecto',
        'Hacer la primera función completa',
      ]),
      FasePlantilla('Probar', ['Usarlo una semana y anotar fallas']),
      FasePlantilla('Lanzar', ['Publicar la primera versión']),
    ],
  ),
  PlantillaArbol(
    id: 'estudio',
    nombre: 'Aprender o estudiar',
    descripcion: 'Un tema, curso o certificación',
    fases: [
      FasePlantilla('Mapear el tema', [
        'Elegir el material principal',
        'Dividir el temario en bloques',
        'Fijar horas por semana',
      ]),
      FasePlantilla('Estudiar por bloques', ['Terminar el primer bloque']),
      FasePlantilla('Practicar', ['Resolver ejercicios o un mini proyecto']),
      FasePlantilla('Evaluar', ['Hacer un examen de práctica']),
    ],
  ),
  PlantillaArbol(
    id: 'negocio',
    nombre: 'Negocio o venta',
    descripcion: 'Validar, vender y repetir',
    fases: [
      FasePlantilla('Validar', [
        'Definir a quién le vendes',
        'Hablar con 5 posibles clientes',
        'Poner precio',
      ]),
      FasePlantilla('Preparar la oferta', ['Armar la oferta y el material']),
      FasePlantilla('Vender', ['Conseguir el primer cliente']),
      FasePlantilla('Ordenar y crecer', ['Revisar números del mes']),
    ],
  ),
  PlantillaArbol(
    id: 'contenido',
    nombre: 'Contenido',
    descripcion: 'Videos, posts o una serie',
    fases: [
      FasePlantilla('Ideas', ['Anotar 10 ideas', 'Elegir las 3 mejores']),
      FasePlantilla('Guion y grabación', ['Escribir el primer guion']),
      FasePlantilla('Edición', ['Editar la primera pieza']),
      FasePlantilla('Publicar y medir', ['Publicar y revisar resultados']),
    ],
  ),
  PlantillaArbol(
    id: 'evento',
    nombre: 'Evento o viaje',
    descripcion: 'Algo con fecha que hay que organizar',
    fases: [
      FasePlantilla('Planear', [
        'Fijar fecha y presupuesto',
        'Hacer la lista de lo necesario',
      ]),
      FasePlantilla('Reservar y comprar', ['Reservar lo principal']),
      FasePlantilla('Último repaso', ['Confirmar todo la semana antes']),
    ],
  ),
  PlantillaArbol(
    id: 'simple',
    nombre: 'Simple',
    descripcion: 'Inicio, desarrollo y cierre',
    fases: [
      FasePlantilla('Inicio', ['Definir qué es terminado']),
      FasePlantilla('Desarrollo'),
      FasePlantilla('Cierre'),
    ],
  ),
];

/// Estado siguiente al tocar un paso: pendiente → en curso → hecho →
/// pendiente. Puro.
String siguienteEstadoNodo(String actual) => switch (actual) {
  'pendiente' => 'en_curso',
  'en_curso' => 'hecho',
  _ => 'pendiente',
};
