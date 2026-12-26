import 'dart:async';

import 'package:flutter/foundation.dart' show debugPrint, kIsWeb;
import 'package:flutter/services.dart' show PlatformException;
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

import '../core/plataforma.dart';
import 'comandos/fechas_es.dart' show ahoraLima, limaAInstante;
import '../features/push/application/asistencia_background.dart'
    show manejarTapAsistencia;
import '../features/push/application/rendicion_cuentas_background.dart'
    show manejarTapRendicionCuentas;
import '../features/push/domain/intensidad_notif.dart';
import 'notificaciones/acciones_notif.dart';
import 'notificaciones/plan_avisos.dart';
import 'notificaciones/preferencias_notif.dart' show HoraDia;
import 'notificaciones/registro_avisos.dart';
import '../theme/matix_colors.dart';

export 'notificaciones/plan_avisos.dart'
    show CanalNotif, SolicitudAviso, AccionesAviso, RepiteAviso, GrupoAviso;

/// Handler de tap en BACKGROUND / app cerrada.
///
/// El plugin lo llama en un isolate aparte cuando el usuario toca un BOTÓN
/// de la notificación con la app cerrada. Debe ser top-level con
/// `@pragma('vm:entry-point')`.
///
/// - Botones de Matix (`n_hecho`, `n_posponer`, `n_10`…): ver
///   `notificaciones/acciones_notif.dart`. Funcionan sin abrir la app.
/// - Rendición de cuentas / asistencia (push viejo del cerebro): se mantienen.
@pragma('vm:entry-point')
Future<void> manejarTapNotificacionEnBackground(
  NotificationResponse resp,
) async {
  final accion = resp.actionId;
  final payload = resp.payload;
  if (accion == null) return;
  if (esAccionMatix(accion)) {
    await atenderAccionNotif(
      accion: accion,
      notifId: resp.id,
      payload: payload,
      opcion: resp.input,
      enFondo: true,
    );
    return;
  }
  if (payload == null) return;
  if (payload.startsWith('rc:')) {
    await manejarTapRendicionCuentas(
      tareaId: payload.substring('rc:'.length),
      accion: accion,
    );
  } else if (payload.startsWith('as:')) {
    manejarTapAsistencia(
      eventoId: payload.substring('as:'.length),
      accion: accion,
    );
  }
}

/// Estado de los permisos que hacen falta para que los avisos lleguen.
/// `null` = no se pudo leer (o no aplica en esta plataforma).
class EstadoPermisosNotif {
  const EstadoPermisosNotif({
    this.notificaciones,
    this.alarmasExactas,
    this.bateria,
  });

  /// Permiso de mostrar notificaciones (Android 13+ / iPhone).
  final bool? notificaciones;

  /// Alarmas exactas (Android 12+): sin esto, llegan con minutos de retraso.
  final bool? alarmasExactas;

  /// Batería sin restricciones (Android): los OEM como Honor matan la app.
  final bool? bateria;

  bool get todoBien =>
      notificaciones != false && alarmasExactas != false && bateria != false;
}

/// Servicio de notificaciones LOCALES de Matix: sin servidor, sin red al
/// momento de avisar. El teléfono las dispara aunque la app esté cerrada y
/// el sistema las vuelve a programar al reiniciar (receivers en el
/// AndroidManifest; en iPhone las guarda el propio iOS).
///
/// Todo pasa por [registrar]: la solicitud se guarda en el registro del
/// teléfono y se entrega al sistema respetando el canal (encendido o no),
/// las horas de silencio y el tope de 64 del iPhone. Ver
/// `notificaciones/plan_avisos.dart` para la lógica (pura y testeada).
class NotificacionesService {
  NotificacionesService();

  static const _canalPorDefecto = CanalNotif.recordatorios;

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();

  bool _inicializado = false;

  /// Matix vive en hora de Lima (regla del proyecto).
  String _zonaHoraria = 'America/Lima';
  String get zonaHoraria => _zonaHoraria;

  void Function(String? payload)? _onTapHandler;
  void Function()? _onAccionHandler;
  void Function(String accion, int? notifId, String? payload)? _onBotonApp;

  /// Handler al tocar una notificación (abre la pantalla del item).
  void registrarOnTap(void Function(String? payload) handler) {
    _onTapHandler = handler;
  }

  /// Se llama después de atender un botón con la app abierta (para refrescar
  /// lo que se ve).
  void registrarOnAccion(void Function() handler) {
    _onAccionHandler = handler;
  }

  /// Botones que abren la app ([AccionNotif.abrenApp]: Posponer…, Ver y
  /// ordenar, Mover a hoy). Lo registra main.dart.
  void registrarOnBotonApp(
    void Function(String accion, int? notifId, String? payload) h,
  ) {
    _onBotonApp = h;
  }

  static List<DarwinNotificationCategory> _categoriasIos() {
    DarwinNotificationAction a(String id, String t) =>
        DarwinNotificationAction.plain(id, t);
    final elegir = DarwinNotificationAction.plain(
      AccionNotif.elegir,
      AccionNotif.etiquetaElegir,
      options: {DarwinNotificationActionOption.foreground},
    );
    DarwinNotificationAction abre(String id, String t) =>
        DarwinNotificationAction.plain(
          id,
          t,
          options: {DarwinNotificationActionOption.foreground},
        );
    return [
      DarwinNotificationCategory(
        'matix_vencidas',
        actions: [
          abre(AccionNotif.verVencidas, 'Ver y ordenar'),
          abre(AccionNotif.moverHoy, 'Mover a hoy'),
        ],
      ),
      DarwinNotificationCategory(
        'matix_tarea',
        actions: [
          a(AccionNotif.hecho, AccionNotif.etiquetaHecho),
          a(AccionNotif.unaHora, AccionNotif.opcionHora),
          elegir,
        ],
      ),
      DarwinNotificationCategory(
        'matix_pago',
        actions: [
          abre(AccionNotif.pague, AccionNotif.etiquetaPague),
          a(AccionNotif.manana, AccionNotif.opcionManana),
        ],
      ),
      DarwinNotificationCategory(
        'matix_cobro',
        actions: [
          abre(AccionNotif.pague, AccionNotif.etiquetaRecibi),
          a(AccionNotif.manana, AccionNotif.opcionManana),
        ],
      ),
      DarwinNotificationCategory(
        'matix_dormir',
        actions: [abre(AccionNotif.dormir, AccionNotif.etiquetaDormir)],
      ),
      DarwinNotificationCategory(
        'matix_posponer',
        actions: [
          a(AccionNotif.diezMin, AccionNotif.opcionDiez),
          a(AccionNotif.unaHora, AccionNotif.opcionHora),
          elegir,
        ],
      ),
    ];
  }

  Future<void> inicializar() async {
    if (_inicializado || kIsWeb) return;
    try {
      tz_data.initializeTimeZones();
      const zona = 'America/Lima';
      tz.setLocalLocation(tz.getLocation(zona));
      _zonaHoraria = zona;

      final settings = InitializationSettings(
        android: const AndroidInitializationSettings('@drawable/ic_stat_matix'),
        // iPhone: NO pedimos permiso al arrancar (lo pide la primera vez
        // que se programa algo, o el botón de Ajustes > Notificaciones).
        iOS: DarwinInitializationSettings(
          requestAlertPermission: false,
          requestBadgePermission: false,
          requestSoundPermission: false,
          notificationCategories: _categoriasIos(),
        ),
      );
      await _plugin.initialize(
        settings,
        onDidReceiveNotificationResponse: _alResponder,
        onDidReceiveBackgroundNotificationResponse:
            manejarTapNotificacionEnBackground,
      );
      await _crearCanales();
    } catch (e) {
      // Un fallo de init no tumba la app: solo puede que no lleguen avisos
      // hasta el próximo arranque.
      debugPrint('Notif: inicializar falló ($e). Sigo en modo degradado.');
    } finally {
      _inicializado = true;
    }
  }

  Future<void> _alResponder(NotificationResponse resp) async {
    final accion = resp.actionId;
    final payload = resp.payload;
    await soltarInsistencia(resp.id);
    if (AccionNotif.abrenApp.contains(accion)) {
      await RegistroAvisos.anotarAccion(resp.id, accion!);
      _onBotonApp?.call(accion, resp.id, payload);
      return;
    }
    if (accion != null && esAccionMatix(accion)) {
      await atenderAccionNotif(
        accion: accion,
        notifId: resp.id,
        payload: payload,
        opcion: resp.input,
        enFondo: false,
        servicio: this,
      );
      _onAccionHandler?.call();
      return;
    }
    if (accion != null && payload != null && payload.startsWith('rc:')) {
      await manejarTapRendicionCuentas(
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
    await RegistroAvisos.anotarAccion(resp.id, 'abrir');
    _onTapHandler?.call(payload);
  }

  /// Lo atendiste (lo tocaste o usaste un botón): su insistencia ya no va.
  /// Si lo que tocaste ya era la insistencia, no hay nada más que soltar.
  Future<void> soltarInsistencia(int? id) async {
    if (id == null) return;
    await _cancelarEnSistema(idInsistencia(id));
  }

  /// Abre la pantalla de un payload (la bandeja lo usa al tocar un aviso).
  void abrirPayload(String? payload) => _onTapHandler?.call(payload);

  /// Lo mismo que tocar un botón de la notificación (la bandeja).
  Future<void> atenderBoton(String accion, int id, String? payload) async {
    if (AccionNotif.abrenApp.contains(accion)) {
      _onBotonApp?.call(accion, id, payload);
      return;
    }
    await atenderAccionNotif(
      accion: accion,
      notifId: id,
      payload: payload,
      enFondo: false,
      servicio: this,
    );
    _onAccionHandler?.call();
  }

  /// Ids de lo que sigue en la barra de notificaciones (Android). `null`
  /// si no se puede saber.
  Future<Set<int>?> activas() async {
    final android = _android;
    if (android == null) return null;
    try {
      final l = await android.getActiveNotifications();
      return {for (final n in l) ?n.id};
    } catch (_) {
      return null;
    }
  }

  /// Si la app se abrió por tocar una notificación (estaba cerrada), su
  /// payload; si no, `null`. Se lee una sola vez al arrancar. Si se abrió
  /// con "Posponer…", avisa al handler de [registrarOnElegir] y da `null`.
  Future<String?> payloadDeApertura() async {
    if (!_inicializado) await inicializar();
    try {
      final d = await _plugin.getNotificationAppLaunchDetails();
      if (d == null || !d.didNotificationLaunchApp) return null;
      final r = d.notificationResponse;
      if (r == null) return null;
      final a = r.actionId;
      if (a != null && AccionNotif.abrenApp.contains(a)) {
        _onBotonApp?.call(a, r.id, r.payload);
        return null;
      }
      await soltarInsistencia(r.id);
      // Otro botón con la app cerrada ya lo atendió el isolate de fondo.
      if (r.actionId != null) return null;
      await RegistroAvisos.anotarAccion(r.id, 'abrir');
      return r.payload;
    } catch (_) {
      return null;
    }
  }

  AndroidFlutterLocalNotificationsPlugin? get _android => esAndroid
      ? _plugin
            .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin
            >()
      : null;

  IOSFlutterLocalNotificationsPlugin? get _ios => esIos
      ? _plugin
            .resolvePlatformSpecificImplementation<
              IOSFlutterLocalNotificationsPlugin
            >()
      : null;

  static Importance _importancia(CanalNotif c) => switch (c) {
    CanalNotif.recordatorios => Importance.high,
    CanalNotif.ejercicio => Importance.high,
    CanalNotif.sueno => Importance.high,
    CanalNotif.nutricion => Importance.low,
    _ => Importance.defaultImportance,
  };

  Future<void> _crearCanales() async {
    final android = _android;
    if (android == null) return;
    for (final c in CanalNotif.values) {
      await android.createNotificationChannel(
        AndroidNotificationChannel(
          c.id,
          c.nombre,
          description: c.descripcion,
          importance: _importancia(c),
        ),
      );
    }
    // Canales del push viejo (intensidad): se mantienen para no romperlo.
    await android.createNotificationChannel(
      const AndroidNotificationChannel(
        canalSuave,
        'Avisos suaves',
        description: 'Avisos sin interrumpir, para la intensidad suave.',
        importance: Importance.defaultImportance,
      ),
    );
    await android.createNotificationChannel(
      const AndroidNotificationChannel(
        canalCritico,
        'Avisos críticos',
        description:
            'Lo crítico vencido: puede aparecer como alarma sobre la pantalla.',
        importance: Importance.max,
      ),
    );
  }

  // ─── Permisos ─────────────────────────────────────────────────────────

  /// Pide el permiso de notificaciones (Android 13+ / iPhone). `true` si
  /// quedó concedido.
  Future<bool> pedirPermisos() async {
    if (kIsWeb) return false;
    if (!_inicializado) await inicializar();
    try {
      if (esIos) {
        final ok = await _ios?.requestPermissions(
          alert: true,
          badge: true,
          sound: true,
        );
        return ok ?? false;
      }
      final android = _android;
      if (android == null) return true;
      return await android.requestNotificationsPermission() ?? false;
    } catch (e) {
      debugPrint('Notif: no pude pedir permiso ($e).');
      return false;
    }
  }

  /// Pide alarmas exactas (Android 12+). En algunos teléfonos el plugin no
  /// abre nada: para esos está el canal nativo del diagnóstico.
  Future<bool> pedirPermisoAlarmasExactas() async {
    final android = _android;
    if (android == null) return true;
    try {
      return await android.requestExactAlarmsPermission() ?? false;
    } catch (_) {
      return false;
    }
  }

  Future<EstadoPermisosNotif> estadoPermisos() async {
    if (kIsWeb) return const EstadoPermisosNotif();
    if (!_inicializado) await inicializar();
    try {
      if (esIos) {
        final o = await _ios?.checkPermissions();
        return EstadoPermisosNotif(notificaciones: o?.isEnabled);
      }
      final android = _android;
      if (android == null) return const EstadoPermisosNotif();
      bool? bateria;
      try {
        bateria =
            (await Permission.ignoreBatteryOptimizations.status).isGranted;
      } catch (_) {}
      return EstadoPermisosNotif(
        notificaciones: await android.areNotificationsEnabled(),
        alarmasExactas: await android.canScheduleExactNotifications(),
        bateria: bateria,
      );
    } catch (e) {
      debugPrint('Notif: no pude leer permisos ($e).');
      return const EstadoPermisosNotif();
    }
  }

  // ─── Registro y entrega ───────────────────────────────────────────────

  /// Programa (o reemplaza, mismo id) un aviso. Devuelve `true` si quedó
  /// entregado al sistema ahora mismo (si el tipo está apagado o cae en el
  /// silencio con política "omitir", queda solo registrado).
  Future<bool> registrar(SolicitudAviso s) async {
    if (kIsWeb) return false;
    if (!_inicializado) await inicializar();
    final reg = await RegistroAvisos.leer();
    reg[s.id] = s;
    await RegistroAvisos.guardar(reg);
    if (esIos || _dependeDeOtros(s)) {
      // iPhone (tope de 64), avisos que se agrupan o con tope diario: se
      // recalcula todo para que entre lo que corresponde.
      await _aplicar(reg);
      return true;
    }
    final prefs = await RegistroAvisos.preferencias();
    _montos = prefs.montosEnAvisos;
    final lista = materializar(
      [s],
      prefs,
      DateTime.now(),
      hechos: await RegistroAvisos.hechos(),
      sueno: await RegistroAvisos.franjasSueno(),
      ocupado: await RegistroAvisos.franjasOcupado(),
    );
    if (lista.isEmpty) {
      await _cancelarEnSistema(s.id);
      await RegistroAvisos.anotarEntregados(
        const [],
        reemplazarFuturo: false,
        soltarFuturos: {s.id},
      );
      return false;
    }
    await RegistroAvisos.anotarEntregados(
      lista,
      reemplazarFuturo: false,
      soltarFuturos: {s.id},
    );
    return _entregar(lista.first);
  }

  /// Casi todo depende de los demás (se junta con lo cercano, cuenta para
  /// el tope de lo Normal, insiste si es Urgente, se arma día por día si se
  /// repite): se recalcula todo. Solo lo de prioridad va directo.
  static bool _dependeDeOtros(SolicitudAviso s) => !s.prioridad;

  /// Registra varios de una vez (una sola pasada por el sistema).
  Future<void> registrarVarios(Iterable<SolicitudAviso> lista) async {
    if (kIsWeb) return;
    if (!_inicializado) await inicializar();
    final reg = await RegistroAvisos.leer();
    for (final s in lista) {
      reg[s.id] = s;
    }
    await RegistroAvisos.guardar(reg);
    await _aplicar(reg);
  }

  /// Ya hiciste lo que recuerda [clave] ('nutricion-agua',
  /// 'nutricion-almuerzo'…): sus avisos no suenan antes de [hasta] (por
  /// defecto, el fin del día de hoy en Lima).
  Future<void> yaLoHice(String clave, {DateTime? hasta}) async {
    if (kIsWeb) return;
    final fin = hasta ?? finDelDiaLima(DateTime.now());
    await RegistroAvisos.marcarHecho(clave, fin);
    await reaplicar();
  }

  /// Reemplaza TODOS los avisos del sincronizador con [plan]. Los pospuestos
  /// de tareas que ya no están pendientes se sueltan.
  Future<void> sincronizar(
    List<SolicitudAviso> plan, {
    Set<String>? tareasPendientes,
  }) async {
    if (kIsWeb) return;
    if (!_inicializado) await inicializar();
    final reg = await RegistroAvisos.leer();
    final nuevos = {for (final s in plan) s.id: s};
    final quitar = <int>[];
    reg.forEach((id, s) {
      if (s.grupo == GrupoAviso.sync && !nuevos.containsKey(id)) {
        quitar.add(id);
      } else if (s.grupo == GrupoAviso.pospuesto &&
          tareasPendientes != null &&
          !pospuestoVigente(s, tareasPendientes)) {
        quitar.add(id);
      }
    });
    for (final id in quitar) {
      reg.remove(id);
      await _cancelarEnSistema(id);
    }
    reg.addAll(nuevos);
    await RegistroAvisos.guardar(reg);
    await _aplicar(reg);
  }

  /// Reemplaza solo los avisos del sincronizador con ids en [quitar] por
  /// [nuevos] (sin tocar el resto del plan). Lo usa "Listo, hecho" en el
  /// fondo para sacar la tarea del aviso de la tarde, la noche y el cierre.
  Future<void> reemplazarAvisos(
    Set<int> quitar,
    List<SolicitudAviso> nuevos,
  ) async {
    if (kIsWeb) return;
    if (!_inicializado) await inicializar();
    final reg = await RegistroAvisos.leer();
    for (final id in quitar) {
      if (reg.remove(id) != null) await _cancelarEnSistema(id);
    }
    reg.addAll({for (final s in nuevos) s.id: s});
    await RegistroAvisos.guardar(reg);
    await _aplicar(reg);
  }

  /// Vuelve a entregar todo según las preferencias de ahora (al cambiar un
  /// interruptor, las horas de silencio, o al abrir la app).
  Future<void> reaplicar() async {
    if (kIsWeb) return;
    if (!_inicializado) await inicializar();
    await _aplicar(await RegistroAvisos.leer());
  }

  Future<void> _aplicar(Map<int, SolicitudAviso> reg) async {
    final prefs = await RegistroAvisos.preferencias();
    _montos = prefs.montosEnAvisos;
    final ahora = DateTime.now();
    final lista = materializar(
      reg.values,
      prefs,
      ahora,
      tope: esIos ? kTopeIos : null,
      hechos: await RegistroAvisos.hechos(),
      sueno: await RegistroAvisos.franjasSueno(),
      ocupado: await RegistroAvisos.franjasOcupado(),
      aprendido: await RegistroAvisos.aprendido(),
      pasados: await RegistroAvisos.entregados(),
    );
    final entregar = {for (final s in lista) s.id};
    // Lo del registro y lo que se programó antes con otro id (cada día de
    // un repetido, juntos, insistencias) y ya no va.
    final antes = {
      ...reg.keys,
      for (final s in await RegistroAvisos.entregados())
        if (s.cuando.isAfter(ahora)) s.id,
    };
    for (final id in antes) {
      if (!entregar.contains(id)) await _cancelarEnSistema(id);
    }
    await RegistroAvisos.anotarEntregados(lista);
    for (final s in lista) {
      await _entregar(s);
    }
  }

  /// ¿Montos y nombres de deudas a la vista? (lo último que se leyó de las
  /// preferencias; de fábrica, no).
  bool _montos = false;

  NotificationDetails _detalles(SolicitudAviso s) {
    final c = s.canal;
    final txt = textoNotificacion(s, montos: _montos);
    final nivel = s.nivel;
    // El color tiñe el ícono y el nombre de la app en la notificación; el
    // texto "Urgente"/"Importante" va al lado para no depender del color.
    final color = switch (nivel) {
      NivelAviso.urgente => MatixColors.clara.red,
      NivelAviso.importante => MatixColors.clara.amber,
      NivelAviso.normal => MatixColors.clara.accent,
    };
    final etiqueta = nivel == NivelAviso.normal ? null : nivel.etiqueta;
    final lineas = txt.lineas?.map(sinEmojis).toList();
    final titulo = sinEmojis(txt.titulo);
    final botones = <AndroidNotificationAction>[
      if (s.acciones == AccionesAviso.tarea)
        const AndroidNotificationAction(
          AccionNotif.hecho,
          AccionNotif.etiquetaHecho,
          cancelNotification: true,
        ),
      if (s.acciones == AccionesAviso.posponer)
        const AndroidNotificationAction(
          AccionNotif.diezMin,
          AccionNotif.opcionDiez,
          cancelNotification: true,
        ),
      if (s.acciones == AccionesAviso.tarea ||
          s.acciones == AccionesAviso.posponer) ...const [
        AndroidNotificationAction(
          AccionNotif.unaHora,
          AccionNotif.opcionHora,
          cancelNotification: true,
        ),
        // Abre la app con la hoja Posponer (más opciones).
        AndroidNotificationAction(
          AccionNotif.elegir,
          AccionNotif.etiquetaElegir,
          cancelNotification: true,
          showsUserInterface: true,
        ),
      ],
      if (s.acciones == AccionesAviso.pago ||
          s.acciones == AccionesAviso.cobro) ...[
        AndroidNotificationAction(
          AccionNotif.pague,
          s.acciones == AccionesAviso.pago
              ? AccionNotif.etiquetaPague
              : AccionNotif.etiquetaRecibi,
          cancelNotification: true,
          // Abre la confirmación: la plata no se anota sola.
          showsUserInterface: true,
        ),
        const AndroidNotificationAction(
          AccionNotif.manana,
          AccionNotif.opcionManana,
          cancelNotification: true,
        ),
      ],
      if (s.acciones == AccionesAviso.dormir)
        const AndroidNotificationAction(
          AccionNotif.dormir,
          AccionNotif.etiquetaDormir,
          cancelNotification: true,
          showsUserInterface: true,
        ),
      if (s.acciones == AccionesAviso.vencidas) ...const [
        AndroidNotificationAction(
          AccionNotif.verVencidas,
          'Ver y ordenar',
          cancelNotification: true,
          showsUserInterface: true,
        ),
        AndroidNotificationAction(
          AccionNotif.moverHoy,
          'Mover a hoy',
          cancelNotification: true,
          showsUserInterface: true,
        ),
      ],
    ];
    return NotificationDetails(
      android: AndroidNotificationDetails(
        c.id,
        c.nombre,
        channelDescription: c.descripcion,
        // La importancia la manda el canal (sus ajustes en el teléfono no se
        // tocan); la prioridad cuenta en Android 7 o menos.
        importance: _importancia(c),
        priority: switch (nivel) {
          NivelAviso.urgente => Priority.max,
          NivelAviso.importante => Priority.high,
          NivelAviso.normal =>
            c == CanalNotif.recordatorios
                ? Priority.high
                : Priority.defaultPriority,
        },
        color: color,
        subText: etiqueta,
        category: c == CanalNotif.recordatorios
            ? AndroidNotificationCategory.reminder
            : null,
        // Estilo grande: la lista completa si es un aviso agrupado; si no,
        // el texto entero (sin cortarse en una línea).
        styleInformation: lineas != null && lineas.length > 1
            ? InboxStyleInformation(
                lineas.take(6).toList(),
                contentTitle: titulo,
                summaryText: lineas.length > 6
                    ? 'y ${lineas.length - 6} más'
                    : null,
              )
            : BigTextStyleInformation(
                sinEmojis(txt.cuerpo),
                contentTitle: titulo,
              ),
        actions: botones,
        // Toca y se va; los botones también la cierran.
        autoCancel: true,
        // Callado: entra a la barra sin sonido ni vibración (el canal no se
        // toca; Android lo permite por notificación).
        silent: s.callado,
      ),
      iOS: DarwinNotificationDetails(
        threadIdentifier: c.id,
        categoryIdentifier: switch (s.acciones) {
          AccionesAviso.tarea => 'matix_tarea',
          AccionesAviso.posponer => 'matix_posponer',
          AccionesAviso.vencidas => 'matix_vencidas',
          AccionesAviso.pago => 'matix_pago',
          AccionesAviso.cobro => 'matix_cobro',
          AccionesAviso.dormir => 'matix_dormir',
          AccionesAviso.ninguna => null,
        },
        presentSound: c != CanalNotif.nutricion && !s.callado,
        // timeSensitive pide un permiso de Apple (entitlement) que la app no
        // tiene: lo urgente va como "active" y se distingue por el subtítulo.
        subtitle: etiqueta,
        interruptionLevel: c == CanalNotif.nutricion
            ? InterruptionLevel.passive
            : InterruptionLevel.active,
      ),
    );
  }

  /// Entrega una solicitud YA materializada al sistema.
  Future<bool> _entregar(SolicitudAviso s) async {
    final zoned = tz.TZDateTime.from(s.cuando, tz.local);
    if (s.repite == RepiteAviso.ninguna &&
        !zoned.isAfter(tz.TZDateTime.now(tz.local))) {
      return false;
    }
    final detalles = _detalles(s);
    final txt = textoNotificacion(s, montos: _montos);
    Future<void> agendar(AndroidScheduleMode modo) => _plugin.zonedSchedule(
      s.id,
      sinEmojis(txt.titulo),
      sinEmojis(txt.cuerpo),
      zoned,
      detalles,
      androidScheduleMode: modo,
      uiLocalNotificationDateInterpretation:
          UILocalNotificationDateInterpretation.absoluteTime,
      payload: s.payload,
      matchDateTimeComponents: switch (s.repite) {
        RepiteAviso.diaria => DateTimeComponents.time,
        RepiteAviso.semanal => DateTimeComponents.dayOfWeekAndTime,
        RepiteAviso.ninguna => null,
      },
    );
    try {
      try {
        await agendar(
          s.exacto
              ? AndroidScheduleMode.exactAllowWhileIdle
              : AndroidScheduleMode.inexactAllowWhileIdle,
        );
      } on PlatformException {
        // Sin permiso de alarma exacta: que llegue igual, con menos precisión.
        if (!s.exacto) rethrow;
        await agendar(AndroidScheduleMode.inexactAllowWhileIdle);
      }
      return true;
    } catch (e) {
      debugPrint('Notif: no pude programar ${s.id} ($e). Sigo sin avisar.');
      return false;
    }
  }

  Future<void> _cancelarEnSistema(int id) async {
    try {
      await _plugin.cancel(id);
    } catch (e) {
      debugPrint('Notif: no pude cancelar $id ($e). Sigo.');
    }
  }

  // ─── API de siempre (la usan las secciones) ───────────────────────────

  /// Programa un aviso único en [cuando]. Mismo id = reemplaza. `false` si
  /// ya pasó, si su tipo está apagado o si no se pudo.
  Future<bool> programar({
    required int id,
    required String titulo,
    required String cuerpo,
    required DateTime cuando,
    bool exacto = false,
    String? payload,
    CanalNotif canal = _canalPorDefecto,
    AccionesAviso acciones = AccionesAviso.ninguna,
  }) async {
    if (!cuando.isAfter(DateTime.now())) return false;
    return registrar(
      SolicitudAviso(
        id: id,
        canal: canal,
        titulo: titulo,
        cuerpo: cuerpo,
        cuando: cuando,
        payload: payload,
        acciones: acciones,
        exacto: exacto,
      ),
    );
  }

  /// Como [programar], pero suena sí o sí a su hora y exacto: sin horas de
  /// silencio, sin silencio de sueño, sin tope diario y sin agrupar. Para el
  /// fin del descanso y la campana de rounds.
  Future<bool> programarConPrioridad({
    required int id,
    required String titulo,
    required String cuerpo,
    required DateTime cuando,
    String? payload,
    CanalNotif canal = CanalNotif.ejercicio,
    AccionesAviso acciones = AccionesAviso.ninguna,
  }) async {
    if (!cuando.isAfter(DateTime.now())) return false;
    return registrar(
      SolicitudAviso(
        id: id,
        canal: canal,
        titulo: titulo,
        cuerpo: cuerpo,
        cuando: cuando,
        payload: payload,
        acciones: acciones,
        prioridad: true,
      ),
    );
  }

  /// Aviso que se repite cada día a la misma hora de Lima.
  Future<void> programarDiaria({
    required int id,
    required String titulo,
    required String cuerpo,
    required int hora,
    required int minuto,
    String? payload,
    CanalNotif canal = _canalPorDefecto,
    String? clave,
  }) async {
    await registrar(
      SolicitudAviso(
        id: id,
        canal: canal,
        titulo: titulo,
        cuerpo: cuerpo,
        cuando: proximasHoras(DateTime.now(), HoraDia(hora, minuto), 1).first,
        repite: RepiteAviso.diaria,
        payload: payload,
        exacto: false,
        clave: clave,
      ),
    );
  }

  /// Aviso semanal: [diaSemana] (1 = lunes … 7 = domingo) a esa hora.
  Future<void> programarSemanal({
    required int id,
    required String titulo,
    required String cuerpo,
    required int diaSemana,
    required int hora,
    required int minuto,
    String? payload,
    CanalNotif canal = CanalNotif.resumen,
    String? clave,
  }) async {
    final candidatas = proximasHoras(DateTime.now(), HoraDia(hora, minuto), 8);
    final primera = candidatas.firstWhere(
      (x) => ahoraLima(x).weekday == diaSemana,
      orElse: () => candidatas.first,
    );
    await registrar(
      SolicitudAviso(
        id: id,
        canal: canal,
        titulo: titulo,
        cuerpo: cuerpo,
        cuando: primera,
        repite: RepiteAviso.semanal,
        payload: payload,
        exacto: false,
        clave: clave,
      ),
    );
  }

  /// Notificación INMEDIATA (prueba de Ajustes, push en primer plano).
  Future<void> mostrarAhora({
    required int id,
    required String titulo,
    required String cuerpo,
    String? payload,
    CanalNotif canal = _canalPorDefecto,
    AccionesAviso acciones = AccionesAviso.ninguna,
    List<String>? lineas,
  }) async {
    if (kIsWeb) return;
    if (!_inicializado) await inicializar();
    final s = SolicitudAviso(
      id: id,
      canal: canal,
      titulo: titulo,
      cuerpo: cuerpo,
      cuando: DateTime.now(),
      payload: payload,
      acciones: acciones,
      lineas: lineas,
    );
    final txt = textoNotificacion(s, montos: _montos);
    try {
      await _plugin.show(
        id,
        sinEmojis(txt.titulo),
        sinEmojis(txt.cuerpo),
        _detalles(s),
        payload: payload,
      );
      await RegistroAvisos.anotarEntregados([s], reemplazarFuturo: false);
    } catch (e) {
      debugPrint('Notif: no pude mostrar ahora ($e).');
    }
  }

  /// Notificación con botones del push viejo (rendición de cuentas y
  /// asistencia). Se mantiene tal cual para no romper ese flujo.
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
    final botones = <AndroidNotificationAction>[
      for (final a in acciones)
        if (_etiquetasAcciones[a] != null)
          AndroidNotificationAction(
            a,
            _etiquetasAcciones[a]!,
            showsUserInterface: abrirAppAlTap,
            cancelNotification: true,
          ),
    ];
    final m = mecanismoDe(intensidad, critico: critico);
    final importancia = m.canal == canalSuave
        ? Importance.defaultImportance
        : (m.canal == canalCritico ? Importance.max : Importance.high);
    final detalles = NotificationDetails(
      android: AndroidNotificationDetails(
        m.canal,
        _nombreCanal(m.canal),
        channelDescription: CanalNotif.recordatorios.descripcion,
        importance: importancia,
        priority: m.headsUp ? Priority.high : Priority.defaultPriority,
        actions: botones,
        ongoing: m.persistente,
        fullScreenIntent: m.fullScreen,
        category: m.fullScreen ? AndroidNotificationCategory.alarm : null,
        styleInformation: BigTextStyleInformation(cuerpo),
      ),
    );
    try {
      await _plugin.show(
        id,
        sinEmojis(titulo),
        sinEmojis(cuerpo),
        detalles,
        payload: payload,
      );
    } catch (e) {
      debugPrint('Notif: no pude mostrar con acciones ($e).');
    }
  }

  String _nombreCanal(String canal) {
    if (canal == canalSuave) return 'Avisos suaves';
    if (canal == canalCritico) return 'Avisos críticos';
    return CanalNotif.recordatorios.nombre;
  }

  static const _etiquetasAcciones = <String, String>{
    'hecho': 'Sí',
    'mas_tarde': 'No, más tarde',
    'manana': 'No, mañana',
    'si_fui': 'Sí fui',
    'no_fui': 'No fui',
    'reprogramar': 'Reprogramar',
  };

  Future<int> contarPendientes() async => (await pendientes()).length;

  /// Cancela el aviso y lo saca del registro (no falla si no existía).
  Future<void> cancelar(int id) async {
    if (kIsWeb) return;
    if (!_inicializado) await inicializar();
    final reg = await RegistroAvisos.leer();
    if (reg.remove(id) != null) await RegistroAvisos.guardar(reg);
    await _cancelarEnSistema(id);
    await RegistroAvisos.anotarEntregados(
      const [],
      reemplazarFuturo: false,
      soltarFuturos: {id},
    );
  }

  /// Cancela todo (sistema y registro).
  Future<void> cancelarTodo() async {
    if (kIsWeb) return;
    if (!_inicializado) await inicializar();
    await RegistroAvisos.guardar({});
    await RegistroAvisos.anotarEntregados(const []);
    try {
      await _plugin.cancelAll();
    } catch (e) {
      debugPrint('Notif: no pude cancelar todo ($e). Sigo.');
    }
  }

  /// Notificaciones a la vista ahora mismo (id y, en iPhone, payload). Si
  /// el sistema no deja leerlas, ninguna (así el push se muestra igual).
  Future<List<({int? id, String? payload})>> visibles() async {
    if (kIsWeb) return const [];
    if (!_inicializado) await inicializar();
    try {
      final l = await _plugin.getActiveNotifications();
      return [for (final n in l) (id: n.id, payload: n.payload)];
    } catch (e) {
      debugPrint('Notif: no pude leer las visibles ($e).');
      return const [];
    }
  }

  /// Ids programados ahora mismo en el sistema.
  Future<List<int>> pendientes() async {
    if (kIsWeb) return const [];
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

/// Último instante del día de Lima de [ahora] (las 23:59:59).
DateTime finDelDiaLima(DateTime ahora) {
  final p = ahoraLima(ahora);
  return limaAInstante(DateTime.utc(p.year, p.month, p.day, 23, 59, 59));
}

final notificacionesServiceProvider = Provider<NotificacionesService>(
  (ref) => NotificacionesService(),
);
