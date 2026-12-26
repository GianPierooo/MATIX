/// Lo que la búsqueda global sabe de cada cosa del hub, sin importar el
/// área: el título, el texto extra donde también se busca, la fecha y el
/// monto para los filtros. Puro: la pantalla arma estos items desde los
/// providers y el buscador no conoce ninguna entidad.
library;

/// De qué área es (también es el filtro tocable y lo que se escribe:
/// "tareas vencidas", "gastos de más de 50").
enum TipoBusqueda {
  tarea('Tareas'),
  evento('Eventos'),
  movimiento('Plata'),
  pago('Pagos'),
  deuda('Deudas'),
  proyecto('Proyectos'),
  meta('Metas'),
  porque('Porqués'),
  apunte('Apuntes'),
  curso('Cursos'),
  comida('Comidas'),
  entreno('Entrenos');

  const TipoBusqueda(this.etiqueta);
  final String etiqueta;
}

class ItemBusqueda {
  const ItemBusqueda({
    required this.id,
    required this.tipo,
    required this.titulo,
    this.extras = const [],
    this.fecha,
    this.monto,
    this.hecho = false,
    this.ingreso = false,
  });

  final String id;
  final TipoBusqueda tipo;
  final String titulo;

  /// Nota, contenido, etiquetas, lugar, categoría, profesor... Pesan menos
  /// que el título.
  final List<String> extras;

  /// El instante que cuenta: vence (tarea), empieza (evento), día del
  /// movimiento, próximo pago...
  final DateTime? fecha;

  final double? monto;

  /// Tarea completada (o cosa cerrada): va al final.
  final bool hecho;

  /// Movimiento que es ingreso (no gasto).
  final bool ingreso;
}
