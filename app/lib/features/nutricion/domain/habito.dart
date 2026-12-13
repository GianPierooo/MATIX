import 'registro.dart';

/// Hábitos de nutrición como meta (tablas `nutri_habitos` y
/// `nutri_habito_checks`, migración 0086): "3 comidas caseras al día", "sin
/// gaseosa entre semana". Se marcan con un toque. Puro, sin IA.

enum DiasHabito {
  diario('diario', 'Todos los días'),
  entreSemana('entre_semana', 'Entre semana'),
  finDeSemana('fin_de_semana', 'Fin de semana');

  const DiasHabito(this.valor, this.etiqueta);
  final String valor;
  final String etiqueta;

  static DiasHabito desdeValor(String? v) => DiasHabito.values.firstWhere(
    (d) => d.valor == v,
    orElse: () => DiasHabito.diario,
  );

  /// Si el hábito aplica el día [d].
  bool aplica(DateTime d) {
    final finde =
        d.weekday == DateTime.saturday || d.weekday == DateTime.sunday;
    return switch (this) {
      DiasHabito.diario => true,
      DiasHabito.entreSemana => !finde,
      DiasHabito.finDeSemana => finde,
    };
  }
}

class HabitoNutri {
  const HabitoNutri({
    required this.id,
    required this.nombre,
    this.vecesDia = 1,
    this.dias = DiasHabito.diario,
    this.orden = 0,
  });

  factory HabitoNutri.fromJson(Map<String, dynamic> j) => HabitoNutri(
    id: j['id'] as String,
    nombre: j['nombre'] as String,
    vecesDia: (j['veces_dia'] as num?)?.toInt() ?? 1,
    dias: DiasHabito.desdeValor(j['dias'] as String?),
    orden: (j['orden'] as num?)?.toInt() ?? 0,
  );

  final String id;
  final String nombre;
  final int vecesDia;
  final DiasHabito dias;
  final int orden;
}

/// Un check: el hábito [habitoId] cumplido [veces] el día [fecha] (Lima).
class CheckHabito {
  const CheckHabito({
    required this.habitoId,
    required this.fecha,
    this.veces = 1,
  });

  factory CheckHabito.fromJson(Map<String, dynamic> j) => CheckHabito(
    habitoId: j['habito_id'] as String,
    fecha: soloDia(DateTime.parse(j['fecha'] as String)),
    veces: (j['veces'] as num?)?.toInt() ?? 1,
  );

  final String habitoId;
  final DateTime fecha;
  final int veces;
}

/// Cuántas veces marcaste [h] el día [dia].
int vecesDe(HabitoNutri h, List<CheckHabito> checks, DateTime dia) {
  final d = soloDia(dia);
  for (final c in checks) {
    if (c.habitoId == h.id && c.fecha == d) return c.veces;
  }
  return 0;
}

/// Lo que queda tras un toque: suma una vez; al pasarse del máximo vuelve a
/// cero (así un toque de más se corrige con otro toque).
int siguienteVeces(int actual, int vecesDia) =>
    actual >= vecesDia ? 0 : actual + 1;

/// Días seguidos (de los que aplica) cumpliendo [h], hacia atrás desde ayer;
/// hoy suma si ya lo cumpliste, y si no, no rompe la racha.
int rachaHabito(
  HabitoNutri h,
  List<CheckHabito> checks,
  DateTime hoy, {
  int maxDias = 90,
}) {
  bool cumple(DateTime d) => vecesDe(h, checks, d) >= h.vecesDia;
  final hd = soloDia(hoy);
  var n = h.dias.aplica(hd) && cumple(hd) ? 1 : 0;
  var d = hd.subtract(const Duration(days: 1));
  for (var i = 0; i < maxDias; i++) {
    if (h.dias.aplica(d)) {
      if (!cumple(d)) break;
      n++;
    }
    d = d.subtract(const Duration(days: 1));
  }
  return n;
}

/// Ideas para empezar (se pueden editar al crear).
const habitosSugeridos = [
  (nombre: '3 comidas caseras', veces: 3, dias: DiasHabito.diario),
  (nombre: 'Sin gaseosa', veces: 1, dias: DiasHabito.entreSemana),
  (nombre: 'Fruta en el desayuno', veces: 1, dias: DiasHabito.diario),
  (nombre: 'Verduras en el almuerzo', veces: 1, dias: DiasHabito.diario),
  (
    nombre: 'Nada de comer después de las 10 pm',
    veces: 1,
    dias: DiasHabito.diario,
  ),
];

/// Fila para insertar un hábito.
Map<String, dynamic> filaHabito({
  required String nombre,
  required int vecesDia,
  required DiasHabito dias,
  int orden = 0,
}) => {
  'nombre': nombre.trim(),
  'veces_dia': vecesDia.clamp(1, 10),
  'dias': dias.valor,
  'orden': orden,
};
