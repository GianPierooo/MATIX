import 'package:flutter_test/flutter_test.dart';
import 'package:matix/features/nutricion/domain/motivo_error.dart';

void main() {
  test('sin internet no muestra el texto técnico', () {
    final m = motivoError(
      Exception(
        'ClientException with SocketException: Failed host lookup: '
        'algo.supabase.co',
      ),
    );
    expect(m, contains('no hay internet'));
    expect(m, isNot(contains('supabase')));
  });

  test('error de la base: resume con el código', () {
    final m = motivoError(
      Exception('PostgrestException(message: x, code: 42501, details: y)'),
    );
    expect(m, contains('código 42501'));
    expect(m, isNot(contains('details')));
  });

  test('cualquier otro: mensaje genérico', () {
    expect(motivoError(StateError('raro')), startsWith('Algo falló'));
  });
}
