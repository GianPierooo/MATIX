import 'package:flutter_test/flutter_test.dart';
import 'package:matix/config.dart';

/// Flag cerebro/Supabase del Plan sin servidor: por defecto todo va a
/// Supabase; solo las secciones listadas en MATIX_CEREBRO_SECCIONES siguen
/// en el cerebro.
void main() {
  test('lista vacía: todas las secciones van a Supabase', () {
    expect(MatixConfig.backendDe('tareas', ''), Backend.supabase);
  });

  test('sección listada vuelve al cerebro (espacios y mayúsculas da igual)',
      () {
    const lista = ' Tareas , finanzas,';
    expect(MatixConfig.backendDe('tareas', lista), Backend.cerebro);
    expect(MatixConfig.backendDe('FINANZAS', lista), Backend.cerebro);
    expect(MatixConfig.backendDe('eventos', lista), Backend.supabase);
  });

  test('sin defines, el build de tests no trae Supabase', () {
    expect(MatixConfig.tieneSupabase, isFalse);
  });

  test('sin IA: el cerebro está apagado por defecto (nada lo llama)', () {
    expect(MatixConfig.cerebroActivo, isFalse);
    expect(MatixConfig.usaSupabase('nutricion'), isTrue);
    expect(MatixConfig.usaSupabase('finanzas'), isTrue);
    expect(MatixConfig.usaSupabase('tareas'), isTrue);
  });
}
