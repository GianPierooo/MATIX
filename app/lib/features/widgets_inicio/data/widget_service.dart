import 'dart:convert' show jsonEncode;

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:workmanager/workmanager.dart';

import '../../../core/plataforma.dart';
import '../../eventos/domain/evento.dart';
import '../../horario/domain/plan_dia.dart';
import '../../tareas/domain/tarea.dart';
import '../domain/widget_datos.dart';
import '../application/widgets_matix.dart'
    show refrescarWidgetsNativos, trabajoSegundoPlano;
import '../domain/widget_hoy.dart';
import 'almacen_widgets.dart';

/// Puente app → widgets de pantalla de inicio ("Próximo" y "Hoy").
///
/// La app EMPUJA aquí el plan del día (ya determinista) al almacenamiento del
/// widget y dispara el refresco. El widget nativo (RemoteViews) solo lee esas
/// claves y pinta — sin lógica de negocio ni llamadas al cerebro desde el
/// nativo. Best-effort: el widget JAMÁS rompe la app (todo en try/catch).
class WidgetService {
  // Tarea periódica de WorkManager (refresco en background).
  static const tareaRefresco = 'matix-widget-refresco';
  static const _frecuencia = Duration(minutes: 90);

  /// Empuja el plan al widget y refresca. La SELECCIÓN es pura
  /// (`construirDatosWidget`); aquí solo persistimos + disparamos el update.
  static Future<void> actualizar(PlanDia? plan, DateTime ahora) async {
    if (!esAndroid) return;
    await _publicar(construirDatosWidget(plan, ahora));
  }

  /// Sin cerebro: arma el widget en local con las tareas y los eventos de hoy
  /// (misma lógica que la pantalla Hoy) y lo refresca si algo cambió.
  static Future<void> actualizarHoy({
    required List<Tarea> tareas,
    required List<Evento> eventosHoy,
    required DateTime ahora,
  }) async {
    if (!esAndroid) return;
    await _publicar(
      construirDatosWidgetHoy(
        tareas: tareas,
        eventosHoy: eventosHoy,
        ahora: ahora,
      ),
    );
  }

  static Future<void> _publicar(DatosWidget d) async {
    try {
      if (await guardarFoto(fotoDia(d))) await refrescarWidgetsNativos();
    } catch (e) {
      debugPrint('Widget: no pude actualizar ($e).');
    }
  }

  /// Las claves de Hoy y Siguiente, listas para la foto. PURO.
  static Map<String, String> fotoDia(DatosWidget d) => {
    'vacio': d.vacio ? '1' : '0',
    'sin_pendientes': d.sinPendientes ? '1' : '0',
    'fecha': d.fecha,
    'hoy_pose': d.pose,
    // Siguiente: lo que queda de hoy, con sus horas (el nativo cuenta hacia
    // atrás y pasa solo al que sigue cuando uno termina).
    'sig_json': jsonEncode([for (final x in d.siguientes) x.toJson()]),
    // Hoy (lista capada + overflow). El "+X más" lo arma el nativo combinando
    // este overflow con las filas que oculte por tamaño del widget.
    'hoy_count': '${d.hoy.length}',
    for (final (i, it) in d.hoy.indexed) ...{
      'hoy_${i}_hora': it.hora,
      'hoy_${i}_titulo': it.titulo,
      'hoy_${i}_sub': it.sub,
      'hoy_${i}_rel': i == 0 ? d.proximoRel : '',
      'hoy_${i}_color': it.colorHex,
      'hoy_${i}_payload': it.payload,
    },
    'hoy_overflow_n': '${d.overflow}',
  };

  /// Registra el refresco periódico en background (WorkManager). Intervalo
  /// sensato (90 min) y solo con red — no agresivo, cuida batería. Best-effort:
  /// si WorkManager no está disponible, la app sigue (el push on-change cubre el
  /// caso app-abierta). Solo Android.
  static Future<void> registrarRefrescoPeriodico() async {
    if (!esAndroid) return;
    try {
      await Workmanager().initialize(widgetWorkmanagerDispatcher);
      await Workmanager().registerPeriodicTask(
        tareaRefresco,
        tareaRefresco,
        frequency: _frecuencia,
        constraints: Constraints(networkType: NetworkType.connected),
        existingWorkPolicy: ExistingPeriodicWorkPolicy.keep,
      );
    } catch (e) {
      debugPrint('Widget: no pude registrar el refresco periódico ($e).');
    }
  }
}

/// Callback de WorkManager (isolate de background). Sube lo que se tocó en
/// los widgets y publica todos con la lógica de cada área
/// (`trabajoSegundoPlano`). TOP-LEVEL con
/// `@pragma('vm:entry-point')` para que el isolate lo invoque. Nunca lanza.
@pragma('vm:entry-point')
void widgetWorkmanagerDispatcher() {
  Workmanager().executeTask((task, inputData) async {
    try {
      await trabajoSegundoPlano();
    } catch (e) {
      debugPrint('Widget BG: refresco falló ($e).');
    }
    return true;
  });
}
