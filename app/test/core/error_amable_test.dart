import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:matix/core/error_amable.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  test('sin internet: frase de conexion, sin texto tecnico', () {
    final t = explicarError(const SocketException('Failed host lookup'));
    expect(t, contains('internet'));
    expect(t, isNot(contains('SocketException')));
  });

  test('cliente http sin red tambien se reconoce por el texto', () {
    expect(
      explicarError(Exception('ClientException: Failed host lookup: x')),
      contains('internet'),
    );
  });

  test('timeout y base de datos', () {
    expect(explicarError(TimeoutException('x')), contains('Tardó'));
    expect(
      explicarError(const PostgrestException(message: 'duplicate key')),
      isNot(contains('duplicate')),
    );
  });

  test('cualquier otra cosa: generico, nunca el toString', () {
    final t = explicarError(StateError('Bad state: secreto interno'));
    expect(t, isNot(contains('secreto')));
    expect(explicarError(null), isNotEmpty);
  });
}
