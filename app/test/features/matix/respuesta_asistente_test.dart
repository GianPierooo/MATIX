// Contrato de "Pregúntale a Matix": llamado, montos y listas.
import 'package:flutter_test/flutter_test.dart';
import 'package:matix/features/matix/domain/respuesta_asistente.dart';

void main() {
  group('quitarLlamado', () {
    test('saca "Oye Matix" y sus variantes del inicio', () {
      expect(quitarLlamado('Oye Matix, qué tengo mañana'), 'qué tengo mañana');
      expect(quitarLlamado('oye matix qué tengo mañana'), 'qué tengo mañana');
      expect(quitarLlamado('Matix: gasté 15 en taxi'), 'gasté 15 en taxi');
      expect(quitarLlamado('Hey Matix! mis pendientes'), 'mis pendientes');
      expect(quitarLlamado('ok matix, anota: pan'), 'anota: pan');
    });

    test('no toca frases sin llamado ni palabras que empiezan igual', () {
      expect(quitarLlamado('qué tengo mañana'), 'qué tengo mañana');
      expect(quitarLlamado('matixito lindo'), 'matixito lindo');
      expect(quitarLlamado('dile a Matix que...'), 'dile a Matix que...');
    });

    test('solo el llamado queda vacío', () {
      expect(quitarLlamado('Oye Matix'), '');
    });
  });

  test('monto del gasto con signo y dos decimales', () {
    expect(
      const TarjetaGasto(monto: 15, descripcion: 'almuerzo').montoTexto,
      '-S/ 15.00',
    );
    expect(
      const TarjetaGasto(
        monto: 1200.5,
        descripcion: 'sueldo',
        ingreso: true,
      ).montoTexto,
      '+S/ 1200.50',
    );
  });

  test('la lista cuenta lo que no muestra', () {
    const items = [ItemTarjeta(texto: 'a'), ItemTarjeta(texto: 'b')];
    expect(const TarjetaLista(titulo: 'x', items: items).resto, 0);
    expect(const TarjetaLista(titulo: 'x', items: items, total: 5).resto, 3);
  });
}
