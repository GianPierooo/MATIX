import '../core/plataforma.dart';

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter/services.dart' show PlatformException;
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

import '../features/push/application/asistencia_background.dart'
    show manejarTapAsistencia;
import '../features/push/application/rendicion_cuentas_background.dart'
    show manejarTapRendicionCuentas;
import '../features/push/domain/intensidad_notif.dart';

/// Handler de tap en BACKGROUND / app cerrada.
///
/// El plugin `flutter_local_notifications` lo llama en un isolate aparte
/// cuando el usuario toca un BOTÓN DE ACCIÓN de la notificación con la app
/// cerrada. Debe ser top-level con `@pragma('vm:entry-point')`. Decide qué
/// hacer según el `actionId` y el `payload`.
///
/// Caso rendición de cuentas: el `payload` viene como `rc:<tarea_id>` y el
/// `actionId` es `hecho`/`manana`/`mas_tarde`. Llamamos al cerebro vía HTTP
/// y NO abrimos la app — el botón actúa con la app cerrada.
@pragma('vm:entry-point')
void manejarTapNotificacionEnBackground(NotificationResponse resp) {
  final accion = resp.actionId;
  final payload = resp.payload;
  if (accion == null || payload == null) return;
  if (payload.startsWith('rc:')) {
    final tareaId = payload.substring('rc:'.length);
    // Fire-and-forget: el isolate de background tiene timeout corto. El handler
    // valida y llama al cerebro; nunca lanza.
    manejarTapRendicionCuentas(tareaId: tareaId, accion: accion);
  } else if (payload.startsWith('as:')) {
    final eventoId = payload.substring('as:'.length);
    manejarTapAsistencia(eventoId: eventoId, accion: accion);
  }
}

/// Servicio de notificaciones locales del Paso 11.
///
/// Modelo simple: el cerebro no envía push. La app programa una
/// `ScheduledNotification` por cada tarea / evento / evaluación que
/// tenga `recordar_en` no nulo, usando el `id` de la fila como
/// `notification_id` (estable, así puedo cancelar/reprogramar al
/// editar o completar).
///
/// Llamar a `inicializar()` UNA VEZ al arrancar la app (desde `main`).
/// El permiso runtime de Android 13+ se pide la primera vez que se
/// intenta programar — si el usuario lo niega, se devuelve `false` y
/// la app sigue funcionando sin notificación.
class NotificacionesService {
  NotificacionesService();

  static const _canalId = 'matix_recordatorios';
  static const _canalNombre = 'Recordatorios';
  static const _canalDescripcion =
      'Avisos antes de que venzan tareas, eventos y entregas.';

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();

  bool _inicializado = false;

  /// Zona horaria con la que quedó configurado el scheduling. Se resuelve
  /// del dispositivo en `inicializar()`; si no se puede leer, Lima.
  String _zonaHoraria = 'America/Lima';
  String get zonaHoraria => _zonaHoraria;

  /// Callback que dispara al tocar una notificación. El payload es
  /// el string que se le pasó al programar (Capa 8 reducida usa
  /// `'briefing'` para abrir la pantalla del briefing). Si el
  /// payload es null o no hay handler registrado, no pasa nada.
  void Function(String? payload)? _onTapHandler;

  /// Registra el handler que se invocará al tocar una notificación.
  /// Llamar desde `main`/`MatixApp.initState` con un callback que
  /// usa un `GlobalKey<NavigatorState>` para navegar.
  void registrarOnTap(void Function(String? payload) handler) {
    _onTapHandler = handler;
  }

  Future<void> inicializar() async {
    if (_inicializado) return;
    try {
      // 1) Timezone — sin esto, `zonedSchedule` no puede programar.
      tz_data.initializeTimeZones();
      // Matix vive en hora de Lima (regla del proyecto): todo se programa en
      // America/Lima aunque el teléfono tenga otra zona configurada.
      const zona = 'America/Lima';
      tz.setLocalLocation(tz.getLocation(zona));
      _zonaHoraria = zona;

      // 2) Plugin — con handler de tap para deep-links (briefing matutino,
      // futuras notificaciones contextuales).
      const initAndroid = AndroidInitializationSettings('@mipmap/ic_launcher');
      const settings = InitializationSettings(android: initAndroid);
      await _plugin.initialize(
        settings,
        onDidReceiveNotificationResponse: (resp) {
          // App en foreground: ¿es un botón de rendición de cuentas?
          final accion = resp.actionId;
          final payload = resp.payload;
          if (accion != null && payload != null && payload.startsWith('rc:')) {
            manejarTapRendicionCuentas(
              tareaId: payload.substring('rc:'.length),
              accion: accion,
            );
            return;
          }
          if (accion != null && payload != null && payload.startsWith('as:')) {
            manejarTapAsistencia(
              eventoId: payload.substring('as:'.length),
              accion: accion,
            );
            return;
          }
          _onTapHandler?.call(payload);
        },
        // App CERRADA / background: top-level handler para actions de notif.
        onDidReceiveBackgroundNotificationResponse:
            manejarTapNotificacionEnBackground,
      );

      // 3) Crear el canal explícitamente. Aunque el plugin lo crea al
      // primer `zonedSchedule`, hacerlo acá garantiza que exista (si no,
      // en algunos OEM la notificación no se muestra) y es idempotente.
      final android = _plugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >();
      // Tres canales por importancia: el heads-up y el full-screen los gobierna
      // la importancia del canal (no se puede subir por-noti en Android 8+), por
      // eso la intensidad elige canal. Idempotente.
      await android?.createNotificationChannel(
        const AndroidNotificationChannel(
          _canalId, // matix_recordatorios (alta) — heads-up
          _canalNombre,
          description: _canalDescripcion,
          importance: Importance.high,
        ),
      );
      await android?.createNotificationChannel(
        const AndroidNotificationChannel(
          canalSuave, // importancia default — notificación estándar, sin saltar
          'Avisos suaves',
          description: 'Avisos sin interrumpir, para la intensidad suave.',
          importance: Importance.defaultImportance,
        ),
      );
      await android?.createNotificationChannel(
        const AndroidNotificationChannel(
          canalCritico, // máxima — habilita el full-screen del modo máximo
          'Avisos críticos',
          description:
              'Lo crítico vencido: puede aparecer como alarma sobre la pantalla.',
          importance: Importance.max,
        ),
      );
    } catch (e) {
      // Nunca dejamos que un fallo de init (timezone, canal, o una caché
      // de notificaciones ilegible del plugin) tumbe al caller. La app
      // sigue; solo puede que no lleguen avisos hasta el próximo arranque.
      debugPrint('Notif: inicializar falló ($e). Sigo en modo degradado.');
    } finally {
      // Marcamos inicializado pase lo que pase: no reintentamos en loop.
      _inicializado = true;
    }
  }

  /// Pide los permisos relevantes para Android 13+. Devuelve `true` si
  /// el usuario los concedió (o si ya los tenía). En iOS / desktop /
  /// versiones de Android <13 devuelve `true` directamente.
  Future<bool> pedirPermisos() async {
    if (!esAndroid) return true;
    final android = _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    if (android == null) return false;
    final granted = await android.requestNotificationsPermission();
    return granted ?? false;
  }

  /// Pide el permiso de alarmas exactas (Android 12+). Sin él, las
  /// notificaciones `exacto: true` caen al modo inexacto. Abre la
  /// pantalla del sistema; en Android 13+ con `USE_EXACT_ALARM` el
  /// permiso ya viene concedido y esto suele ser innecesario.
  Future<bool> pedirPermisoAlarmasExactas() async {
    if (!esAndroid) return true;
    final android = _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    if (android == null) return false;
    final granted = await android.requestExactAlarmsPermission();
    return granted ?? false;
  }

  /// Programa una notificación que dispara en `cuando` (zona del
  /// usuario). Si ya existía una con el mismo `id`, la reemplaza.
  ///
  /// `exacto`: usa `exactAllowWhileIdle` para que dispare al minuto. Si
  /// el sistema rechaza la alarma exacta (permiso revocado en Android
  /// 12), reintenta en modo inexacto en vez de propagar el error.
  /// `payload`: string que recibe el handler de tap (deep link).
  ///
  /// Devuelve `true` si se programó. Si `cuando` ya pasó, devuelve
  /// `false` y no programa nada (no tiene sentido recordar algo que
  /// ya pasó).
  Future<bool> programar({
    required int id,
    required String titulo,
    required String cuerpo,
    required DateTime cuando,
    bool exacto = false,
    String? payload,
  }) async {
    if (!_inicializado) await inicializar();
    final ahora = tz.TZDateTime.now(tz.local);
    final zoned = tz.TZDateTime.from(cuando, tz.local);
    if (!zoned.isAfter(ahora)) return false;

    const detalles = NotificationDetails(
      android: AndroidNotificationDetails(
        _canalId,
        _canalNombre,
        channelDescription: _canalDescripcion,
        importance: Importance.high,
        priority: Priority.high,
      ),
    );

    Future<void> agendar(AndroidScheduleMode modo) => _plugin.zonedSchedule(
      id,
      titulo,
      cuerpo,
      zoned,
      detalles,
      androidScheduleMode: modo,
      // El parámetro es requerido por el API aunque solo aplica a iOS
      // antes de iOS 10 (legacy). Como solo apuntamos Android, da
      // igual el valor — usamos el equivalente al reloj del sistema.
      uiLocalNotificationDateInterpretation:
          UILocalNotificationDateInterpretation.absoluteTime,
      payload: payload,
      // Sin `matchDateTimeComponents` — la repetición no se gestiona
      // aquí (la repetición de tareas la maneja el cerebro creando una
      // nueva fila al completar; este servicio solo programa instantes
      // puntuales).
    );

    final modo = exacto
        ? AndroidScheduleMode.exactAllowWhileIdle
        : AndroidScheduleMode.inexactAllowWhileIdle;
    try {
      try {
        await agendar(modo);
      } on PlatformException {
        // El permiso de alarma exacta puede estar revocado: degradamos a
        // inexacta para que el aviso igual llegue (con menos precisión).
        if (!exacto) rethrow;
        await agendar(AndroidScheduleMode.inexactAllowWhileIdle);
      }
    } catch (e) {
      // Falla de plataforma no recuperable del plugin (p.ej. la caché de
      // notificaciones quedó ilegible: "Missing type parameter"). NO la
      // propagamos: la tarea/bloque que nos llamó debe crearse igual —
      // solo no llega este aviso. El resto de notifs se reparan solas en
      // la próxima programación.
      debugPrint('Notif: no pude programar $id ($e). Sigo sin avisar.');
      return false;
    }
    return true;
  }

  /// Programa una notificación SEMANAL el día [diaSemana] (1 = lunes,
  /// 7 = domingo) a [hora]:[minuto], hora local (Lima). Mismo trato que
  /// [programarDiaria]: idempotente por `id` y sin abortar si falla.
  Future<void> programarSemanal({
    required int id,
    required String titulo,
    required String cuerpo,
    required int diaSemana,
    required int hora,
    required int minuto,
    String? payload,
  }) async {
    if (!_inicializado) await inicializar();
    final ahora = tz.TZDateTime.now(tz.local);
    var primera = tz.TZDateTime(
      tz.local,
      ahora.year,
      ahora.month,
      ahora.day,
      hora,
      minuto,
    );
    while (primera.weekday != diaSemana || !primera.isAfter(ahora)) {
      primera = primera.add(const Duration(days: 1));
    }
    const detalles = NotificationDetails(
      android: AndroidNotificationDetails(
        _canalId,
        _canalNombre,
        channelDescription: _canalDescripcion,
        importance: Importance.high,
        priority: Priority.high,
      ),
    );
    try {
      await _plugin.zonedSchedule(
        id,
        titulo,
        cuerpo,
        primera,
        detalles,
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        uiLocalNotificationDateInterpretation:
            UILocalNotificationDateInterpretation.absoluteTime,
        matchDateTimeComponents: DateTimeComponents.dayOfWeekAndTime,
        payload: payload,
      );
    } catch (e) {
      debugPrint('Notif: no pude programar la semanal $id ($e).');
    }
  }

  /// Programa una notificación que se repite **cada día a la misma
  /// hora local**. Idempotente: re-programar con el mismo `id`
  /// sustituye la programación previa.
  ///
  /// Se usa para recordatorios fijos del usuario (p.ej. el cierre del
  /// día a las 21:30). Si la app pasa a segundo plano o se reinicia
  /// el teléfono, Android la dispara igual (los receivers del plugin
  /// se registran en el manifest).
  Future<void> programarDiaria({
    required int id,
    required String titulo,
    required String cuerpo,
    required int hora,
    required int minuto,
    String? payload,
  }) async {
    if (!_inicializado) await inicializar();
    final ahora = tz.TZDateTime.now(tz.local);
    var primera = tz.TZDateTime(
      tz.local,
      ahora.year,
      ahora.month,
      ahora.day,
      hora,
      minuto,
    );
    // Si la hora de hoy ya pasó, programar para mañana.
    if (!primera.isAfter(ahora)) {
      primera = primera.add(const Duration(days: 1));
    }

    const detalles = NotificationDetails(
      android: AndroidNotificationDetails(
        _canalId,
        _canalNombre,
        channelDescription: _canalDescripcion,
        importance: Importance.high,
        priority: Priority.high,
      ),
    );

    try {
      await _plugin.zonedSchedule(
        id,
        titulo,
        cuerpo,
        primera,
        detalles,
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        uiLocalNotificationDateInterpretation:
            UILocalNotificationDateInterpretation.absoluteTime,
        // Repite cada día a la misma hora — el plugin la vuelve a
        // disparar sin que tengamos que reprogramarla.
        matchDateTimeComponents: DateTimeComponents.time,
        payload: payload,
      );
    } catch (e) {
      // Igual que `programar`: no abortamos al caller por una falla del
      // plugin (caché ilegible, OEM raro). El ajuste que la disparó
      // (p.ej. el cierre diario) queda guardado igual.
      debugPrint('Notif: no pude programar la diaria $id ($e).');
    }
  }

  /// Detalles del canal de alta importancia (lo comparten el aviso
  /// inmediato y los programados).
  NotificationDetails _detallesAlta() => const NotificationDetails(
    android: AndroidNotificationDetails(
      _canalId,
      _canalNombre,
      channelDescription: _canalDescripcion,
      importance: Importance.high,
      priority: Priority.high,
    ),
  );

  /// Muestra una notificación **inmediata** (no programada). Es para
  /// diagnóstico: si esta aparece, el canal + el permiso de
  /// notificaciones están bien, y el problema (si lo hay) está en el
  /// AGENDADO (alarma exacta / batería del OEM), no en mostrar.
  Future<void> mostrarAhora({
    required int id,
    required String titulo,
    required String cuerpo,
    String? payload,
  }) async {
    if (!_inicializado) await inicializar();
    try {
      await _plugin.show(id, titulo, cuerpo, _detallesAlta(), payload: payload);
    } catch (e) {
      debugPrint('Notif: no pude mostrar ahora ($e).');
    }
  }

  /// Muestra una notificación con BOTONES DE ACCIÓN.
  ///
  /// `acciones` es la lista de IDs en orden visible. Cada ID debe estar en
  /// `_ETIQUETAS_ACCIONES` (mapeadas a texto legible). El handler de tap
  /// (foreground y background) recibe `actionId` + `payload` y decide qué
  /// hacer — funciona con la app cerrada.
  ///
  /// Usado por la rendición de cuentas: "hecho" / "mas_tarde" / "manana".
  Future<void> mostrarConAcciones({
    required int id,
    required String titulo,
    required String cuerpo,
    required List<String> acciones,
    required String payload,
    IntensidadNotif intensidad = IntensidadNotif.intenso,
    bool critico = false,
    bool abrirAppAlTap = false,
  }) async {
    if (!_inicializado) await inicializar();
    final botones = <AndroidNotificationAction>[];
    for (final a in acciones) {
      final etiqueta = _etiquetasAcciones[a];
      if (etiqueta == null) continue;
      botones.add(
        AndroidNotificationAction(
          a,
          etiqueta,
          // `showsUserInterface` controla CÓMO se entrega el tap:
          //  - false (default): el tap va al BroadcastReceiver interno del plugin
          //    que spawna un isolate y llama al handler de background. En MagicOS
          //    ese receiver puede ser matado por el SO y el tap se pierde — el
          //    usuario reporta "le doy pero no se selecciona". Es lo que el
          //    diagnóstico está para detectar.
          //  - true: el tap abre la app (singleTop reusa la instancia viva) y
          //    `onDidReceiveNotificationResponse` (foreground) dispara con el
          //    actionId. Ruta confiable cuando el SO mata el background isolate.
          // Para la PRUEBA del diagnóstico usamos true: queremos asegurar la
          // evidencia de que la cadena del actionId funciona. Para producción
          // dejamos false (no abrir la app por cada tap), pero el card in-app
          // sigue cubriendo el caso donde el tap se pierde.
          showsUserInterface: abrirAppAlTap,
          cancelNotification: true,
        ),
      );
    }
    // La intensidad elige el mecanismo Android (canal/heads-up/persistente/
    // full-screen). Mapeo PURO en `intensidad_notif.dart`.
    final m = mecanismoDe(intensidad, critico: critico);
    final importancia = m.canal == canalSuave
        ? Importance.defaultImportance
        : (m.canal == canalCritico ? Importance.max : Importance.high);
    final detalles = NotificationDetails(
      android: AndroidNotificationDetails(
        m.canal,
        _nombreCanal(m.canal),
        channelDescription: _canalDescripcion,
        importance: importancia,
        priority: m.headsUp ? Priority.high : Priority.defaultPriority,
        actions: botones,
        // Persistente (intenso/máximo): no se desliza; se va al resolver con un
        // botón (cancelNotification:true).
        ongoing: m.persistente,
        // Full-screen (máximo + crítico): aparece sobre lo que uses, como alarma.
        fullScreenIntent: m.fullScreen,
        category: m.fullScreen ? AndroidNotificationCategory.alarm : null,
        // Cuerpo expandible (la lista de tareas puede ser larga).
        styleInformation: BigTextStyleInformation(cuerpo),
      ),
    );
    try {
      await _plugin.show(id, titulo, cuerpo, detalles, payload: payload);
    } catch (e) {
      debugPrint('Notif: no pude mostrar con acciones ($e).');
    }
  }

  String _nombreCanal(String canal) {
    if (canal == canalSuave) return 'Avisos suaves';
    if (canal == canalCritico) return 'Avisos críticos';
    return _canalNombre;
  }

  /// Mapa de IDs → etiqueta visible del botón. Sincronizado con el cerebro:
  /// `rendicion_cuentas.py` (tareas) y `asistencia_eventos.py` (eventos).
  static const _etiquetasAcciones = <String, String>{
    // Tareas — "¿Hiciste X?": directo, de un toque, sin reproche.
    'hecho': 'Sí',
    'mas_tarde': 'No, más tarde',
    'manana': 'No, mañana',
    // Asistencia — "¿Fuiste a X?".
    'si_fui': 'Sí fui',
    'no_fui': 'No fui',
    'reprogramar': 'Reprogramar',
  };

  /// Cuántas notificaciones hay programadas (diagnóstico). 0 si la lectura
  /// falla.
  Future<int> contarPendientes() async => (await pendientes()).length;

  /// Cancela la notificación con ese `id` (no falla si no existía).
  ///
  /// Internamente el plugin lee su caché de notificaciones programadas
  /// (Gson). Si esa lectura revienta — pasó al aplicar el plan del día
  /// con una build minificada sin reglas R8: "Missing type parameter" —
  /// NO propagamos: cancelar un aviso nunca debe tumbar el flujo que nos
  /// llamó (crear el bloque, completar la tarea…).
  Future<void> cancelar(int id) async {
    if (!_inicializado) await inicializar();
    try {
      await _plugin.cancel(id);
    } catch (e) {
      debugPrint('Notif: no pude cancelar $id ($e). Sigo.');
    }
  }

  /// Cancela todas las notificaciones programadas. Útil al cerrar
  /// sesión o al hacer reset completo.
  Future<void> cancelarTodo() async {
    if (!_inicializado) await inicializar();
    try {
      await _plugin.cancelAll();
    } catch (e) {
      debugPrint('Notif: no pude cancelar todo ($e). Sigo.');
    }
  }

  /// Lista los ids actualmente programados (útil para diagnóstico y
  /// para una eventual reconciliación contra los `recordar_en` de la
  /// BD). Ante una falla del plugin devuelve lista vacía en vez de
  /// propagar.
  Future<List<int>> pendientes() async {
    if (!_inicializado) await inicializar();
    try {
      final pend = await _plugin.pendingNotificationRequests();
      return pend.map((p) => p.id).toList(growable: false);
    } catch (e) {
      debugPrint('Notif: no pude listar pendientes ($e).');
      return const [];
    }
  }
}

/// Provider singleton del servicio. La inicialización (carga de
/// timezones + plugin) se hace lazy en el primer uso.
final notificacionesServiceProvider = Provider<NotificacionesService>(
  (ref) => NotificacionesService(),
);
