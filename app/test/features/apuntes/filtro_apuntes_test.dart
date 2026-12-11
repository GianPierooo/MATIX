import 'package:flutter_test/flutter_test.dart';
import 'package:matix/features/apuntes/domain/apunte.dart';
import 'package:matix/features/apuntes/domain/filtro_apuntes.dart';

Apunte _a(String t, String c, List<String> e) {
  final f = DateTime.utc(2026, 12, 1);
  return Apunte(
    id: t,
    titulo: t,
    contenido: c,
    etiquetas: e,
    creadoEn: f,
    actualizadoEn: f,
  );
}

void main() {
  final l = [
    _a('Ideas para Logimatix', 'tarjeta gratis', ['Trabajo']),
    _a('Rutina de calistenia', 'lunes empuje', ['Salud']),
    _a('Reunión', 'café con Ana', ['Trabajo', 'Personal']),
  ];

  test('etiquetas de la más usada a la menos', () {
    expect(etiquetasDe(l), ['Trabajo', 'Personal', 'Salud']);
  });

  test('filtra por texto sin tildes y por etiqueta', () {
    expect(filtrarApuntes(l, texto: 'reunion').single.titulo, 'Reunión');
    expect(filtrarApuntes(l, texto: 'CAFE').length, 1);
    expect(filtrarApuntes(l, etiqueta: 'Trabajo').length, 2);
    expect(filtrarApuntes(l, texto: 'ideas', etiqueta: 'Salud'), isEmpty);
    expect(filtrarApuntes(l).length, 3);
  });
}
