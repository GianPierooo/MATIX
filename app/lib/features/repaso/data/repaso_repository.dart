import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../api/matix_client.dart';
import '../../universidad/data/supabase_errores.dart';

/// Una tarea que se pasó de fecha (parte del repaso semanal). Lleva
/// `id` para poder reprogramarla desde el repaso.
class TareaVencidaRepaso {
  const TareaVencidaRepaso({
    required this.id,
    required this.titulo,
    this.contexto,
    this.venceEn,
  });

  final String id;
  final String titulo;
  final String? contexto;
  final String? venceEn;

  factory TareaVencidaRepaso.fromJson(Map<String, dynamic> j) =>
      TareaVencidaRepaso(
        id: j['id'].toString(),
        titulo: (j['titulo'] as String?) ?? '',
        contexto: j['contexto'] as String?,
        venceEn: j['vence_en'] as String?,
      );
}

/// Repaso semanal sintetizado por Matix (`GET /briefing/repaso-semanal`).
/// `resumen` y `focos` los redacta el LLM; el resto son datos del hub.
class RepasoSemanal {
  const RepasoSemanal({
    required this.semanaDesde,
    required this.semanaHasta,
    required this.resumen,
    required this.focos,
    required this.completadas,
    required this.vencidas,
    required this.eventos,
    required this.apuntesNuevos,
  });

  final String semanaDesde;
  final String semanaHasta;
  final String resumen;
  final List<String> focos;
  final int completadas;
  final List<TareaVencidaRepaso> vencidas;
  final int eventos;
  final int apuntesNuevos;

  factory RepasoSemanal.fromJson(Map<String, dynamic> j) => RepasoSemanal(
    semanaDesde: (j['semana_desde'] as String?) ?? '',
    semanaHasta: (j['semana_hasta'] as String?) ?? '',
    resumen: (j['resumen'] as String?) ?? '',
    focos: ((j['focos'] as List?) ?? const [])
        .map((e) => e.toString())
        .toList(growable: false),
    completadas: (j['completadas'] as num?)?.toInt() ?? 0,
    vencidas: ((j['vencidas'] as List?) ?? const [])
        .map((e) => TareaVencidaRepaso.fromJson(e as Map<String, dynamic>))
        .toList(growable: false),
    eventos: (j['eventos'] as num?)?.toInt() ?? 0,
    apuntesNuevos: (j['apuntes_nuevos'] as num?)?.toInt() ?? 0,
  );
}

/// Repaso semanal. Flag: `MatixConfig.usaSupabase('repaso')`.
abstract class RepasoRepository {
  Future<RepasoSemanal> obtener();
}

/// Implementación vieja: el cerebro sintetiza con el LLM.
class RepasoRepositoryCerebro implements RepasoRepository {
  RepasoRepositoryCerebro(this._client);
  final MatixClient _client;

  @override
  Future<RepasoSemanal> obtener() async {
    final j = await _client.getOne('/api/v1/briefing/repaso-semanal');
    return RepasoSemanal.fromJson(j);
  }
}

/// Implementación nueva, SIN IA: los datos salen de la RPC `repaso_semanal`
/// (0055) y el resumen y los focos se arman con plantillas
/// ([redactarRepaso]).
class RepasoRepositorySupabase implements RepasoRepository {
  RepasoRepositorySupabase(this._db);
  final SupabaseClient _db;

  @override
  Future<RepasoSemanal> obtener() => conErroresLegibles(() async {
    final data = await _db.rpc('repaso_semanal');
    return repasoDesdeRpc(Map<String, dynamic>.from(data as Map));
  });
}

/// Convierte la respuesta de la RPC en el [RepasoSemanal] de siempre,
/// redactando resumen y focos. Pura (testeable).
RepasoSemanal repasoDesdeRpc(Map<String, dynamic> j) {
  final completadas = (j['completadas'] as num?)?.toInt() ?? 0;
  final eventos = (j['eventos'] as num?)?.toInt() ?? 0;
  final vencidas = ((j['vencidas'] as List?) ?? const [])
      .map(
        (e) => TareaVencidaRepaso.fromJson(Map<String, dynamic>.from(e as Map)),
      )
      .toList(growable: false);
  final enRiesgo = ((j['proyectos_en_riesgo'] as List?) ?? const [])
      .map((e) => e.toString())
      .toList(growable: false);
  final (resumen, focos) = redactarRepaso(
    completadas: completadas,
    vencidas: vencidas.length,
    eventos: eventos,
    proyectosEnRiesgo: enRiesgo,
  );
  return RepasoSemanal(
    semanaDesde: (j['semana_desde'] as String?) ?? '',
    semanaHasta: (j['semana_hasta'] as String?) ?? '',
    resumen: resumen,
    focos: focos,
    completadas: completadas,
    vencidas: vencidas,
    eventos: eventos,
    apuntesNuevos: (j['apuntes_nuevos'] as num?)?.toInt() ?? 0,
  );
}

/// Resumen y hasta 3 focos de la semana, con plantillas (port del
/// `_fallback` de `cerebro/app/briefing/repaso_semanal.py`, más el foco de
/// proyectos estancados). Balance honesto, sin reproche. Pura.
(String, List<String>) redactarRepaso({
  required int completadas,
  required int vencidas,
  required int eventos,
  List<String> proyectosEnRiesgo = const [],
}) {
  final partes = <String>[
    if (completadas > 0)
      'Esta semana cerraste $completadas ${completadas == 1 ? 'tarea' : 'tareas'}'
    else
      'Esta semana no marcaste tareas completadas, y está bien',
    if (eventos > 0) 'tuviste $eventos ${eventos == 1 ? 'evento' : 'eventos'}',
    if (vencidas > 0)
      '$vencidas ${vencidas == 1 ? 'quedó' : 'quedaron'} sin cerrar, '
          'las puedes reprogramar sin drama',
  ];
  final oraciones = [
    for (final p in partes) p[0].toUpperCase() + p.substring(1),
  ];
  final resumen = '${oraciones.join('. ')}.';

  final focos = <String>[
    if (vencidas > 0) 'Reprograma o suelta lo que se pasó de fecha.',
    if (proyectosEnRiesgo.length == 1)
      'Dale un empujoncito a ${proyectosEnRiesgo.first}, lleva días sin avance.'
    else if (proyectosEnRiesgo.length > 1)
      'Retoma tus proyectos quietos: ${proyectosEnRiesgo.take(3).join(', ')}.',
    'Elige de 1 a 3 cosas que de verdad importen para esta semana.',
  ];
  return (resumen, focos.take(3).toList(growable: false));
}
