import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/supabase/supabase_base.dart';

/// Config de un ritual: on/off + hora. `diaSemana` (ISO 1=lun … 7=dom)
/// solo lo usan los rituales SEMANALES (repaso); es null en los diarios
/// (briefing / cierre).
typedef RitualConfig = ({bool activo, int hora, int minuto, int? diaSemana});

/// La config de los rituales (briefing, cierre, repaso) vive en la tabla
/// `config_rituales` de Supabase. La app la lee y la edita directo, con la
/// anon key como el resto (sin servidor). Mientras un ritual esté activo
/// ahí, el push de la Edge Function lo manda y el teléfono salta su copia
/// local (ver `planSincronizado`).
class RitualesRepository {
  RitualesRepository(this._cliente);
  final SupabaseClient Function() _cliente;

  /// Devuelve la config de `ritual` ('briefing' | 'cierre' | 'repaso'), o
  /// null si la tabla no la tiene.
  Future<RitualConfig?> obtener(String ritual) async {
    final fila = await _cliente()
        .from('config_rituales')
        .select('ritual, activo, hora, minuto, dia_semana')
        .eq('ritual', ritual)
        .maybeSingle();
    return fila == null ? null : ritualDeFila(fila);
  }

  /// Actualiza el ritual. `diaSemana` solo se manda para rituales
  /// semanales (repaso); si es null, no se toca.
  Future<void> actualizar(
    String ritual, {
    required bool activo,
    required int hora,
    required int minuto,
    int? diaSemana,
  }) async {
    await _cliente()
        .from('config_rituales')
        .update(
          cambiosRitual(
            activo: activo,
            hora: hora,
            minuto: minuto,
            diaSemana: diaSemana,
          ),
        )
        .eq('ritual', ritual);
  }
}

/// Una fila de `config_rituales` como [RitualConfig]. Pura.
RitualConfig ritualDeFila(Map<String, dynamic> r) => (
  activo: r['activo'] as bool? ?? true,
  hora: (r['hora'] as num?)?.toInt() ?? 0,
  minuto: (r['minuto'] as num?)?.toInt() ?? 0,
  diaSemana: (r['dia_semana'] as num?)?.toInt(),
);

/// Columnas a cambiar. `dia_semana` solo si viene. Pura.
Map<String, dynamic> cambiosRitual({
  required bool activo,
  required int hora,
  required int minuto,
  int? diaSemana,
}) => {
  'activo': activo,
  'hora': hora,
  'minuto': minuto,
  'dia_semana': ?diaSemana,
};

final ritualesRepositoryProvider = Provider<RitualesRepository>(
  (ref) => RitualesRepository(() => ref.read(supabaseClientProvider)),
);
