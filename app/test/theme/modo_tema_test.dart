import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matix/theme/matix_colors.dart';
import 'package:matix/theme/modo_tema.dart';

double _contraste(Color a, Color b) {
  final la = a.computeLuminance(), lb = b.computeLuminance();
  final hi = la > lb ? la : lb, lo = la > lb ? lb : la;
  return (hi + 0.05) / (lo + 0.05);
}

void main() {
  tearDown(() => MatixColors.usar(Brightness.light));

  test('Claro por defecto y "Sistema" sigue al teléfono', () {
    expect(ModoTema.desde(null), ModoTema.claro);
    expect(ModoTema.desde('raro'), ModoTema.claro);
    expect(ModoTema.desde('oscuro'), ModoTema.oscuro);
    expect(ModoTema.sistema.brillo(Brightness.dark), Brightness.dark);
    expect(ModoTema.claro.brillo(Brightness.dark), Brightness.light);
  });

  test('la paleta clara pasa AA sobre blanco y sobre el fondo', () {
    const p = MatixColors.clara;
    for (final c in [p.text, p.muted, p.accent, p.green, p.red, p.amber,
      p.purple, p.pink, p.teal]) {
      expect(_contraste(c, p.card), greaterThanOrEqualTo(4.5), reason: '$c');
      expect(_contraste(c, p.bg), greaterThanOrEqualTo(4.3), reason: '$c');
    }
  });

  test('usar() cambia la paleta activa', () {
    MatixColors.usar(Brightness.dark);
    expect(MatixColors.esOscuro, isTrue);
    expect(MatixColors.bg, MatixColors.oscura.bg);
    MatixColors.usar(Brightness.light);
    expect(MatixColors.esOscuro, isFalse);
    expect(MatixColors.bg, MatixColors.clara.bg);
  });

  test('legible oscurece colores guardados solo en claro', () {
    const verde = Color(0xFF21D07A);
    MatixColors.usar(Brightness.light);
    expect(_contraste(MatixColors.legible(verde), Colors.white),
        greaterThanOrEqualTo(4.5));
    MatixColors.usar(Brightness.dark);
    expect(MatixColors.legible(verde), verde);
  });
}
