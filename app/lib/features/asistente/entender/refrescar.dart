import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../apuntes/providers/apuntes_providers.dart';
import '../../cierre/providers/cierres_providers.dart';
import '../../eventos/providers/eventos_providers.dart';
import '../../finanzas/providers/movimientos_providers.dart';
import '../../nutricion/providers/nutricion_providers.dart';
import '../../ejercicio/providers/ejercicio_providers.dart';
import '../../metas/providers/metas_providers.dart';
import '../../metas/providers/porques_providers.dart';
import '../../sueno/providers/sueno_providers.dart';
import '../../memoria/data/memoria_repository.dart';
import '../../proyectos/providers/proyectos_providers.dart';
import '../../tareas/providers/tareas_providers.dart';

/// Refresca lo que se ve en pantalla después de guardar en [tablas]. Lo usan
/// el chat, la hoja de anotar y sus Deshacer.
void refrescarTablas(
  void Function(ProviderOrFamily) invalidar,
  Iterable<String> tablas,
) {
  for (final tabla in tablas) {
    switch (tabla) {
      case 'tareas':
        invalidar(tareasProvider);
      case 'eventos':
        invalidar(eventosProvider);
      case 'apuntes':
        invalidar(apuntesListProvider);
      case 'proyectos':
        invalidar(proyectosListProvider);
      case 'movimientos':
        invalidar(movimientosListProvider);
        invalidar(programadosProvider);
      case 'fin_programados':
        invalidar(programadosProvider);
      case 'fin_metas':
        invalidar(metasCompraProvider);
      case 'metas':
        invalidar(metasProvider);
      case 'fin_deudas':
        invalidar(deudasProvider);
      case 'memoria':
        invalidar(memoriaListProvider);
      case 'cierres_dia':
        invalidar(cierresListProvider);
      case 'nutri_registros':
      case 'nutri_agua':
        invalidar(resumenDiaProvider);
        invalidar(historialNutricionProvider);
      case 'nutri_peso':
        invalidar(pesosProvider);
      case 'sueno':
        invalidar(nochesSuenoProvider);
      case 'entrenos':
        invalidar(sesionesProvider);
      case 'porques':
        invalidar(porquesProvider);
      // Tabla desconocida → ignoramos en silencio; nuevas tablas
      // se agregan al cerebro y a este switch en el mismo paso.
    }
  }
}
