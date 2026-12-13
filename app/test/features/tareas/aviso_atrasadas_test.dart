import 'package:flutter_test/flutter_test.dart';
import 'package:matix/features/tareas/domain/aviso_atrasadas.dart';
import 'package:matix/features/tareas/domain/tarea.dart';

Tarea _t(String id, DateTime? vence, {bool hecha = false}) => Tarea(
  id: id,
  titulo: 'T$id',
  venceEn: vence,
  completada: hecha,
  creadaEn: DateTime.utc(2026, 12, 1),
  actualizadaEn: DateTime.utc(2026, 12, 1),
);

void main() {
  // Domingo 13-dic-2026, 10:00 en Lima.
  final ahora = DateTime.utc(2026, 12, 13, 15);

  test('sin atrasadas no hay aviso', () {
    expect(textoAvisoAtrasadas([_t('1', null)], ahora), isNull);
    expect(
      textoAvisoAtrasadas([_t('1', DateTime.utc(2026, 12, 14))], ahora),
      isNull,
    );
    expect(
      textoAvisoAtrasadas([
        _t('1', DateTime.utc(2026, 12, 10), hecha: true),
      ], ahora),
      isNull,
    );
  });

  test('cuenta las atrasadas y nombra la más vieja', () {
    final a = textoAvisoAtrasadas([
      _t('1', DateTime.utc(2026, 12, 12, 20)), // ayer en Lima
      _t('2', DateTime.utc(2026, 12, 9, 20)), // hace 4 días
    ], ahora)!;
    expect(a.cuantas, 2);
    expect(a.titulo, '2 tareas atrasadas');
    expect(a.detalle, 'La más vieja: «T2», de hace 4 días.');
  });

  test('una sola, de ayer', () {
    final a = textoAvisoAtrasadas([
      _t('1', DateTime.utc(2026, 12, 12, 20)),
    ], ahora)!;
    expect(a.titulo, '1 tarea atrasada');
    expect(a.detalle, '«T1», de ayer.');
  });
}
