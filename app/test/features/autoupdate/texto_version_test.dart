import 'package:flutter_test/flutter_test.dart';
import 'package:matix/features/autoupdate/providers/update_providers.dart';

void main() {
  test('la versión muestra el APK solo si no coincide con el Dart', () {
    expect(textoVersion(465, '465'), 'versión 465');
    expect(textoVersion(465, null), 'versión 465');
    expect(textoVersion(465, '448'), 'versión 465 · APK 448');
  });
}
