import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matix/theme/matix_colors.dart';
import 'package:matix/theme/matix_theme.dart';

/// Todos los roles de color de un esquema, con su nombre.
Map<String, Color> _roles(ColorScheme c) => {
  'primary': c.primary,
  'onPrimary': c.onPrimary,
  'primaryContainer': c.primaryContainer,
  'onPrimaryContainer': c.onPrimaryContainer,
  'primaryFixed': c.primaryFixed,
  'primaryFixedDim': c.primaryFixedDim,
  'onPrimaryFixed': c.onPrimaryFixed,
  'onPrimaryFixedVariant': c.onPrimaryFixedVariant,
  'secondary': c.secondary,
  'onSecondary': c.onSecondary,
  'secondaryContainer': c.secondaryContainer,
  'onSecondaryContainer': c.onSecondaryContainer,
  'secondaryFixed': c.secondaryFixed,
  'secondaryFixedDim': c.secondaryFixedDim,
  'onSecondaryFixed': c.onSecondaryFixed,
  'onSecondaryFixedVariant': c.onSecondaryFixedVariant,
  'tertiary': c.tertiary,
  'onTertiary': c.onTertiary,
  'tertiaryContainer': c.tertiaryContainer,
  'onTertiaryContainer': c.onTertiaryContainer,
  'tertiaryFixed': c.tertiaryFixed,
  'tertiaryFixedDim': c.tertiaryFixedDim,
  'onTertiaryFixed': c.onTertiaryFixed,
  'onTertiaryFixedVariant': c.onTertiaryFixedVariant,
  'error': c.error,
  'onError': c.onError,
  'errorContainer': c.errorContainer,
  'onErrorContainer': c.onErrorContainer,
  'surface': c.surface,
  'onSurface': c.onSurface,
  'surfaceDim': c.surfaceDim,
  'surfaceBright': c.surfaceBright,
  'surfaceContainerLowest': c.surfaceContainerLowest,
  'surfaceContainerLow': c.surfaceContainerLow,
  'surfaceContainer': c.surfaceContainer,
  'surfaceContainerHigh': c.surfaceContainerHigh,
  'surfaceContainerHighest': c.surfaceContainerHighest,
  'onSurfaceVariant': c.onSurfaceVariant,
  'outline': c.outline,
  'outlineVariant': c.outlineVariant,
  'inverseSurface': c.inverseSurface,
  'onInverseSurface': c.onInverseSurface,
  'inversePrimary': c.inversePrimary,
};

double _contraste(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  final (hi, lo) = la > lb ? (la, lb) : (lb, la);
  return (hi + 0.05) / (lo + 0.05);
}

void main() {
  // Blanco y negro puros no delatan nada: también son de la marca.
  final neutros = {const Color(0xFFFFFFFF), const Color(0xFF000000)};
  final deFabrica = {
    ..._roles(const ColorScheme.light()).values,
    ..._roles(const ColorScheme.dark()).values,
  }.difference(neutros);

  for (final modo in Brightness.values) {
    group('esquema ${modo.name}', () {
      setUp(() => MatixColors.usar(modo));
      tearDown(() => MatixColors.usar(Brightness.light));

      test('ningún rol se queda con el color de fábrica de Material', () {
        final quedan = _roles(esquemaMatix()).entries
            .where((e) => deFabrica.contains(e.value))
            .map((e) => e.key)
            .toList();
        expect(quedan, isEmpty, reason: 'roles de fábrica: $quedan');
        // El turquesa que se veía en los segmentos elegidos.
        expect(
          _roles(esquemaMatix()).values,
          isNot(contains(const Color(0xFF03DAC6))),
        );
      });

      test('cada fondo con su texto llega a 4.5:1', () {
        final c = esquemaMatix();
        final pares = {
          'secondaryContainer': (c.secondaryContainer, c.onSecondaryContainer),
          'primaryContainer': (c.primaryContainer, c.onPrimaryContainer),
          'tertiaryContainer': (c.tertiaryContainer, c.onTertiaryContainer),
          'errorContainer': (c.errorContainer, c.onErrorContainer),
          'tertiary': (c.tertiary, c.onTertiary),
          'secondaryFixed': (c.secondaryFixed, c.onSecondaryFixed),
          'primaryFixedDim': (c.primaryFixedDim, c.onPrimaryFixedVariant),
          'inverseSurface': (c.inverseSurface, c.onInverseSurface),
        };
        for (final e in pares.entries) {
          expect(
            _contraste(e.value.$1, e.value.$2),
            greaterThanOrEqualTo(4.5),
            reason: e.key,
          );
        }
      });
    });
  }
}
