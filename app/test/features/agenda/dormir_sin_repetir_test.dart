import 'package:flutter_test/flutter_test.dart';
import 'package:matix/features/agenda/domain/linea_tiempo.dart';
import 'package:matix/features/eventos/domain/evento.dart';

// Lima = UTC-5.
DateTime lima(int h, [int m = 0]) => DateTime.utc(2026, 12, 25, h + 5, m);

ItemAgenda ev(String titulo, DateTime ini) => ItemAgenda.evento(
  Evento(
    id: titulo,
    titulo: titulo,
    iniciaEn: ini,
    terminaEn: ini.add(const Duration(minutes: 5)),
    creadoEn: DateTime.utc(2026),
    actualizadoEn: DateTime.utc(2026),
  ),
);

void main() {
  final suena = lima(22);
  test('un evento para dormir cerca de la hora de Sueño quita el repetido', () {
    expect(
      hayEventoDeDormir([
        ev('A DORMIR — directo a la cama', lima(23, 30)),
      ], suena),
      isTrue,
    );
    expect(hayEventoDeDormir([ev('Acostarme', lima(21))], suena), isTrue);
  });

  test('sin evento para dormir, o lejos de la hora, se muestra el bloque', () {
    expect(hayEventoDeDormir([ev('Reunión', lima(23))], suena), isFalse);
    expect(
      hayEventoDeDormir([ev('Comprar almohada para dormir', lima(10))], suena),
      isFalse,
    );
    expect(hayEventoDeDormir(const [], suena), isFalse);
  });
}
