import 'package:supabase_flutter/supabase_flutter.dart';

/// Cuándo te pagan (0122): día de pago, el segundo día si cobras por
/// quincena y si tu pago es irregular. Una sola fila en `fin_config_plata`,
/// así no se pierde al cambiar de teléfono.
typedef ConfigPago = ({int? dia, int? dia2, bool irregular});

abstract class ConfigPlataRepository {
  Future<ConfigPago?> leer();
  Future<void> guardar(ConfigPago c);
}

/// Fila de `fin_config_plata`. Pura para testear. Irregular borra los días.
Map<String, dynamic> filaConfigPago(ConfigPago c) => {
  'id': true,
  'dia_pago': c.irregular ? null : c.dia,
  'dia_pago_2': c.irregular || c.dia == null ? null : c.dia2,
  'pago_irregular': c.irregular,
  'actualizado_en': DateTime.now().toUtc().toIso8601String(),
};

ConfigPago configPagoDe(Map<String, dynamic> j) => (
  dia: (j['dia_pago'] as num?)?.toInt(),
  dia2: (j['dia_pago_2'] as num?)?.toInt(),
  irregular: j['pago_irregular'] as bool? ?? false,
);

class ConfigPlataRepositorySupabase implements ConfigPlataRepository {
  ConfigPlataRepositorySupabase(this._cliente);
  final SupabaseClient Function() _cliente;

  @override
  Future<ConfigPago?> leer() async {
    final fila = await _cliente()
        .from('fin_config_plata')
        .select()
        .eq('id', true)
        .maybeSingle();
    return fila == null ? null : configPagoDe(fila);
  }

  @override
  Future<void> guardar(ConfigPago c) =>
      _cliente().from('fin_config_plata').upsert(filaConfigPago(c));
}

/// Modo cerebro o tests: solo el teléfono.
class ConfigPlataRepositoryVacio implements ConfigPlataRepository {
  const ConfigPlataRepositoryVacio();
  @override
  Future<ConfigPago?> leer() async => null;
  @override
  Future<void> guardar(ConfigPago c) async {}
}
