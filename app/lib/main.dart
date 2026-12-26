import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'api/matix_client.dart';
import 'config.dart';
import 'core/notificaciones/acciones_notif.dart'
    show posponerAvisoA, tituloDeAviso;
import 'core/notificaciones/plan_avisos.dart' show AccionNotif;
import 'core/idioma_app.dart';
import 'core/undo_snackbar.dart';
import 'features/eventos/presentation/calendario_screen.dart';
import 'features/ejercicio/presentation/entreno_screen.dart';
import 'features/sueno/application/acciones_sueno.dart';
import 'features/sueno/presentation/sueno_screen.dart';
import 'features/asistente/conversar/como_te_fue_sheet.dart';
import 'features/avisos/application/mover_vencidas_hoy.dart';
import 'core/notificaciones_service.dart';
import 'widgets/hoja_posponer.dart' show elegirPosponer;
import 'core/providers.dart';
import 'core/supabase/supabase_base.dart';
import 'features/finanzas/presentation/finanzas_screen.dart';
import 'features/finanzas/presentation/programados_screen.dart';
import 'features/finanzas/providers/movimientos_providers.dart'
    show movimientosListProvider, programadosProvider;
import 'features/matix/providers/asistente_providers.dart'
    show asistenteLocalProvider;
import 'features/apuntes/presentation/editor_apunte_screen.dart';
import 'features/apuntes/providers/apuntes_providers.dart';
import 'features/briefing/presentation/briefing_screen.dart';
import 'features/cierre/presentation/cierre_dia_screen.dart';
import 'features/cierre/presentation/cierre_screen.dart';
import 'features/manana/presentation/resumen_manana_screen.dart';
import 'features/semana/presentation/tu_semana_screen.dart';
import 'features/repaso/presentation/repaso_semanal_screen.dart';
import 'features/compartir/data/share_intent_service.dart';
import 'features/eventos/presentation/nuevo_evento_screen.dart';
import 'features/eventos/providers/eventos_providers.dart';
import 'features/hoy/domain/hoy.dart' show pared;
import 'features/horario/providers/horario_providers.dart';
import 'features/matix/data/captura_apunte_repository.dart';
import 'features/matix/data/tts_service.dart';
import 'features/matix/presentation/manos_libres_screen.dart';
import 'features/matix/providers/captura_apunte_providers.dart';
import 'features/matix/providers/manos_libres_providers.dart';
import 'features/matix/providers/navegacion_matix_provider.dart';
import 'features/proyectos/presentation/detalle_proyecto_screen.dart';
import 'features/push/application/push_service.dart';
import 'features/wakeword/data/wakeword_log.dart';
import 'features/wakeword/data/wakeword_prefs.dart';
import 'features/wakeword/domain/voz_overlay.dart';
import 'features/wakeword/providers/wakeword_providers.dart';
import 'features/tareas/presentation/nueva_tarea_screen.dart';
import 'features/tareas/providers/tareas_providers.dart';
import 'features/tareas/presentation/revision_vencidas_screen.dart';
import 'features/metas/presentation/detalle_meta_screen.dart';
import 'features/nutricion/presentation/peso_screen.dart';
import 'features/avisos/application/sincronizador_avisos.dart';
import 'features/widgets_inicio/data/widget_service.dart';
import 'features/widgets_inicio/application/widgets_matix.dart';
import 'features/captura/domain/clasificar_captura.dart' show TipoCaptura;
import 'features/captura/presentation/captura_sheet.dart' show abrirCaptura;
import 'features/hoy/providers/avisos_hoy_providers.dart' show avisosHoyProvider;
import 'features/sueno/providers/sueno_providers.dart'
    show horarioSuenoProvider, nochesSuenoProvider;
import 'features/nutricion/providers/nutricion_providers.dart'
    show hoyLima, resumenDiaProvider;
import 'features/metas/providers/metas_providers.dart'
    show metaMasAtrasadaProvider;
import 'features/finanzas/providers/plata_providers.dart'
    show disponibleHoyProvider;
import 'features/widgets_inicio/domain/widget_hoy.dart'
    show hastaMedianocheLima;
import 'features/widgets_inicio/domain/widget_datos.dart'
    show tareaIdDeCompletar;
import 'core/hub_refresh.dart';
import 'screens/home_shell.dart';
import 'theme/matix_colors.dart';
import 'theme/matix_theme.dart';
import 'theme/modo_tema.dart';
import 'package:home_widget/home_widget.dart';
import 'core/error_amable.dart';
import 'features/bienvenida/presentation/arranque.dart';
import 'features/cuerpo/presentation/cuerpo_screen.dart';
import 'features/metas/presentation/mis_metas_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Sin esto, `DateFormat('...', 'es')` lanza LocaleDataException en
  // dispositivos que no traen pre-cargado el locale español.
  await initializeDateFormatting('es', null);

  // Firebase: solo `core`. Con `google-services.json` en
  // android/app/, `Firebase.initializeApp()` lee la config nativa
  // sin necesidad de pasar `options:`. Esto sirve para que el APK
  // quede asociado al proyecto Firebase y App Distribution lo
  // distribuya correctamente (la app "App Tester" del teléfono
  // identifica builds por appId, no necesita la inicialización
  // para entregar notificaciones, pero la dejamos lista para futuras
  // funciones como Crashlytics o push).
  //
  // Si el `google-services.json` no está embebido (checkout limpio
  // sin Firebase configurado), `initializeApp` falla. Lo atrapamos
  // y seguimos — la app funciona sin Firebase, solo perdemos la
  // capacidad de usar servicios Firebase.
  try {
    await Firebase.initializeApp();
    // Push (FCM · Capa 1): el handler de background DEBE registrarse antes
    // de runApp y apuntar a una función top-level. Los OEM matan las
    // notifs locales en segundo plano; el push las reemplaza.
    FirebaseMessaging.onBackgroundMessage(manejarPushEnBackground);
  } catch (e) {
    if (kDebugMode) {
      debugPrint('Firebase no inicializado (sin google-services.json): $e');
    }
  }

  // Supabase directo (Plan sin servidor): anon key, sin login. Si el build
  // no trae los defines, la app arranca igual y las secciones muestran error.
  await SupabaseBase.inicializar();
  await cargarModoTema();

  runApp(const ProviderScope(child: MatixApp()));
}

class MatixApp extends ConsumerStatefulWidget {
  const MatixApp({super.key});
  @override
  ConsumerState<MatixApp> createState() => _MatixAppState();
}

class _MatixAppState extends ConsumerState<MatixApp>
    with WidgetsBindingObserver {
  late final MatixClient _client = ref.read(matixClientProvider);

  /// Llave del Navigator para que callbacks que viven fuera del
  /// widget tree (handler de notificaciones, deep links, compartir)
  /// puedan empujar pantallas. Se la pasamos al MaterialApp.
  final GlobalKey<NavigatorState> _navigatorKey = GlobalKey<NavigatorState>();

  /// Llave del ScaffoldMessenger para mostrar snackbars desde fuera del
  /// widget tree (ej. el feedback de "Compartir-a-Matix").
  final GlobalKey<ScaffoldMessengerState> _messengerKey =
      GlobalKey<ScaffoldMessengerState>();

  /// ¿Ya hay una pantalla de manos libres en el stack? Evita APILAR varias al
  /// decir "oye matix" varias veces seguidas. Se pone en true (síncrono) al
  /// empujarla y vuelve a false cuando se cierra (`.then` del push).
  bool _manosLibresEnStack = false;

  /// ¿Hay una sesión de voz corriendo en el OVERLAY flotante (sin pantalla
  /// completa)? Evita duplicar y permite cerrar/relé de estado.
  bool _overlayActivo = false;
  ProviderSubscription<EstadoManosLibres>? _overlaySub;

  /// Último refresco de las notis proactivas — throttle para no machacar el
  /// endpoint en cada resume (la app entra y sale muchas veces seguidas).
  DateTime? _ultimoRefrescoNotisProactivas;

  @override
  void initState() {
    super.initState();
    // Registrar el handler de tap de notificaciones: si el payload
    // es 'briefing', abrimos la pantalla del briefing. Capa 8
    // reducida · Paso 1.
    final notis = ref.read(notificacionesServiceProvider);
    // Mismo enrutado para el tap de una notificación local y para el de un
    // push de FCM (que trae el deep link en `data['payload']`).
    notis.registrarOnTap(_enrutarPayload);
    // Botones de la notificación (Hecho / Posponer) con la app abierta:
    // refrescamos el hub para que se vea el cambio.
    notis.registrarOnAccion(() {
      if (!mounted) return;
      invalidarHub(ref);
      // "Ya pagué" con la app abierta: Por pagar y los avisos al día.
      ref.invalidate(programadosProvider);
      ref.read(sincronizadorAvisosProvider).pedirSincronizar();
    });
    // Botones que abren la app: "Posponer…" (hoja Posponer compartida),
    // "Ver y ordenar" y "Mover a hoy" (aviso de atrasadas).
    notis.registrarOnBotonApp((accion, id, payload) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        switch (accion) {
          case AccionNotif.elegir:
            unawaited(_posponerDesdeNotif(id, payload));
          case AccionNotif.verVencidas:
            _enrutarPayload('vencidas');
          case AccionNotif.moverHoy:
            unawaited(_moverVencidasHoy());
          case AccionNotif.dormir:
            // "Me voy a dormir": registra la hora real y abre Sueño.
            unawaited(ref.read(accionesSuenoProvider).meVoyADormir());
            _enrutarPayload(payload ?? 'sueno');
        }
      });
    });
    // Aseguramos la inicialización (carga timezones + plugin). Si
    // el usuario ya tiene la noti del briefing activa, el config
    // controller la reprograma al leer SharedPreferences.
    unawaited(notis.inicializar());
    // Si la app se abrió por TOCAR una notificación (estaba cerrada), vamos
    // directo a su pantalla (tarea, evento, resumen…).
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final p = await notis.payloadDeApertura();
      if (p != null && mounted) _enrutarPayload(p);
    });
    // Push (FCM · Capa 1): pide permiso, registra el token (Supabase) y
    // escucha mensajes. Best-effort.
    unawaited(ref.read(pushServiceProvider).inicializar());
    // Voz de Matix: calienta el motor TTS del dispositivo al arrancar (carga el
    // idioma es-* y la voz/tono/velocidad de la config centralizada) para que
    // la PRIMERA vez que Matix hable no pague la latencia de configuración ni
    // falle. Best-effort: si el motor no está, la primera `hablar` lo prepara.
    unawaited(VozDispositivoFlutterTts().preparar());
    // Deep link de push (Capa 2): tocar un push (app en background/cerrada)
    // enruta al evento/tarea. El payload viaja en `data['payload']`.
    try {
      FirebaseMessaging.onMessageOpenedApp.listen(
        (m) => _enrutarPayload(m.data['payload'] as String?),
      );
      FirebaseMessaging.instance.getInitialMessage().then((m) {
        if (m != null) _enrutarPayload(m.data['payload'] as String?);
      });
    } catch (_) {
      // Firebase no inicializado (checkout sin google-services.json): sin
      // deep link de push, la app sigue.
    }

    // Widgets de pantalla de inicio (Próximo/Hoy):
    //  - Empujamos el plan al widget cada vez que cambia (completar, saltar,
    //    replanificar, despertar, rollover invalidan `planDiaProvider` → al
    //    re-resolver, este listener empuja la versión fresca). Cubre también la
    //    primera carga. Fuente única: el plan determinista que ya calculamos.
    if (MatixConfig.cerebroActivo) {
      ref.listenManual<AsyncValue<dynamic>>(planDiaProvider, (_, next) {
        next.whenData(
          (plan) => unawaited(WidgetService.actualizar(plan, DateTime.now())),
        );
      }, fireImmediately: true);
    } else {
      // Sin cerebro el widget se arma en local con las tareas y los eventos
      // de hoy (la misma lógica de la pantalla Hoy). Se re-empuja cuando
      // cambian (crear, completar, mover: todo invalida esas listas), al
      // volver a la app y a la medianoche de Lima.
      ref.listenManual<AsyncValue<dynamic>>(
        tareasProvider,
        (_, _) => _empujarWidgetHoy(),
        fireImmediately: true,
      );
      ref.listenManual<AsyncValue<dynamic>>(
        eventosProvider,
        (_, _) => _empujarWidgetHoy(),
        fireImmediately: true,
      );
      _programarWidgetMedianoche();
    }
    //  - Tap en un ítem del widget → deep link (abre Matix en la pantalla
    //    correspondiente). Reusa el mismo enrutado que las notificaciones.
    //    Android, y el iPhone solo con la extensión prendida (kWidgetsIos);
    //    en web el canal no existe (el error llega por el stream).
    if (hayWidgetsNativos) {
      try {
        HomeWidget.widgetClicked.listen(_enrutarPayloadWidget);
        unawaited(
          HomeWidget.initiallyLaunchedFromHomeWidget().then(
            _enrutarPayloadWidget,
          ),
        );
      } catch (_) {
        // home_widget no disponible (p. ej. tests): la app sigue.
      }
    }
    //  - Refresco periódico en background (WorkManager, no agresivo).
    unawaited(WidgetService.registrarRefrescoPeriodico());
    //  - Widgets nuevos (Anotar, Plata, Sueño, Agua, Metas, Pregúntale):
    //    sus botones corren en segundo plano sin abrir la app, y la app
    //    vuelve a publicar su foto cuando cambian los datos de cada área.
    if (hayWidgetsNativos) {
      for (final p in <ProviderListenable<Object?>>[
        tareasProvider,
        eventosProvider,
        avisosHoyProvider,
        horarioSuenoProvider,
        nochesSuenoProvider,
        resumenDiaProvider(hoyLima()),
        metaMasAtrasadaProvider,
        disponibleHoyProvider,
      ]) {
        ref.listenManual<Object?>(p, (_, _) => _publicarWidgetsLuego());
      }
      // Primero el App Group (iPhone) o el callback (Android); luego la cola.
      unawaited(registrarWidgetsInteractivos().then((_) => _alVolverWidgets()));
    }

    // Los recordatorios de eventos (y de tareas) los mantiene el
    // sincronizador de avisos (`features/avisos/`), que arranca desde
    // HomeShell y se rehace al volver a la app.

    // Compartir-a-Matix (Capa 7): escuchamos lo que se comparte a la
    // app abierta, y revisamos si la app fue ABIERTA por un compartido.
    final share = ref.read(shareIntentServiceProvider);
    share.escuchar(_capturarCompartido);
    unawaited(_capturarCompartidoInicial(share));

    // Wake word "oye Matix" (Capa 2 · paso 1: tubería con modelo de prueba).
    // Solo escucha con la app en primer plano (v1), por eso lo colgamos del
    // ciclo de vida. Al detectar la palabra abrimos el modo manos libres
    // (mismo flujo que tocar para hablar).
    WidgetsBinding.instance.addObserver(this);
    // Blindaje del de-dup: cuando manos libres se cierra de verdad
    // (modoVozActivo→false), liberamos el flag SIEMPRE — así nunca queda en true
    // bloqueando un lanzamiento legítimo de "oye matix" (el guard solo debe
    // evitar APILAR, jamás frenar el primer/único launch).
    ref.listenManual<bool>(modoVozActivoProvider, (_, activo) {
      if (!activo) _manosLibresEnStack = false;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final wake = ref.read(wakeWordControllerProvider.notifier);
      wake.registrarAlDetectar(_abrirManosLibresPorWakeWord);
      // La app arranca en primer plano: si el usuario dejó la palabra activa,
      // empieza a escuchar (pide permiso solo si hace falta).
      unawaited(wake.alFrente());

      // Wake word en SEGUNDO PLANO (foreground service nativo). Si la app la
      // lanzó el service al detectar (full-screen intent), abrimos manos
      // libres; y registramos el callback para cuando detecte con la app ya
      // viva en background. El ARRANQUE/PARADA del service lo decide el
      // controller (motor in-app vs nativo según "segundo plano"); aquí solo
      // cableamos la apertura por detección.
      final bg = ref.read(wakeWordBgServiceProvider);
      // Wake en SEGUNDO PLANO (otra app adelante): decide overlay vs fullscreen.
      bg.registrarAlAbrir(_alWakeEnBackground);
      // Toques de la burbuja: "Abrir" → Matix completo; "Cerrar" → terminar.
      bg.registrarOverlay(alAbrir: _expandirOverlay, alCerrar: _cerrarOverlay);
      unawaited(() async {
        // La app la LANZÓ el wake (estaba cerrada) → fullscreen (no hay engine
        // vivo para overlay; degrada al comportamiento clásico).
        if (await bg.consumirApertura()) {
          _abrirManosLibresPorWakeWord();
        }
      }());
    });
  }

  @override
  void dispose() {
    _widgetMedianoche?.cancel();
    _publicarWidgets?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState estado) {
    final wake = ref.read(wakeWordControllerProvider.notifier);
    if (estado == AppLifecycleState.resumed) {
      // Volvimos al frente. El controller decide el motor:
      // - "segundo plano" ON  → asegura el FGS nativo vivo (lo (re)lanza DESDE
      //   primer plano, estado elegible en Android 14+). No lo paramos en un
      //   `resumed` espurio: eso era lo que lo mataba a los 0 s.
      // - "segundo plano" OFF → pipeline in-app.
      unawaited(wake.alFrente());
      // Widget al frente: re-empuja con el reloj ACTUAL (recalcula "próximo" sin
      // datos rancios) y, si el plan cacheado es de otro día, lo refetch (el
      // listener de `planDiaProvider` empuja al widget cuando llegue el nuevo).
      _refrescarWidgetEnResume();
      if (hayWidgetsNativos) unawaited(_alVolverWidgets());
      // Notis proactivas: el plan pudo cambiar mientras estábamos fuera (otros
      // dispositivos, tools de Matix, paso del tiempo). Re-armamos las del
      // resto del día — best-effort, no bloquea el resume.
      unawaited(_refrescarNotisProactivasEnResume());
      // Avisos locales: datos frescos y plan rehecho (throttle 2 min).
      _resincronizarAvisos();
      // Sueño: lo que se tocó en la alarma con la app cerrada y la alarma de
      // las próximas mañanas al día.
      unawaited(ref.read(accionesSuenoProvider).alVolver());
    } else if (estado == AppLifecycleState.paused ||
        estado == AppLifecycleState.detached) {
      // A segundo plano. Con "segundo plano" ON el FGS YA está corriendo y
      // sigue vivo (no se arranca desde aquí — un FGS de micrófono no puede
      // iniciarse en background). Con OFF, soltamos el micro del in-app.
      unawaited(wake.alFondo());
    }
  }

  /// Detectada la palabra: abre el modo manos libres. El escuchador ya soltó
  /// el micro; `ManosLibresScreen` lo mantiene en pausa mientras está abierto
  /// y lo retoma al cerrarse.
  void _abrirManosLibresPorWakeWord() {
    final nav = _navigatorKey.currentState;
    wlog('navegando a ManosLibresScreen (navigator disponible=${nav != null})');
    if (nav == null) {
      wlog('navigatorKey.currentState es null — no pude navegar');
      return;
    }
    // NO APILAR: si manos libres ya está abierto (por wake word o por el FAB),
    // reutilizamos esa instancia. Doble guarda: el flag síncrono `_manosLibres
    // EnStack` (evita la carrera de dos detecciones casi simultáneas) y
    // `modoVozActivo` (verdad del notifier: el modo voz ya tiene el micro). La
    // app ya viene al frente por el full-screen intent del service; basta no
    // empujar otra pantalla.
    if (_manosLibresEnStack || ref.read(modoVozActivoProvider)) {
      wlog('manos libres ya abierto — no apilo otra instancia');
      return;
    }
    _manosLibresEnStack = true;
    nav
        .push(
          MaterialPageRoute(
            builder: (_) => const ManosLibresScreen(porWakeWord: true),
          ),
        )
        .then((_) => _manosLibresEnStack = false);
  }

  /// Wake disparado con la app VIVA en background (otra app adelante). Decide:
  /// overlay flotante (si está habilitado + permitido) o fullscreen clásico.
  Future<void> _alWakeEnBackground() async {
    if (_overlayActivo || ref.read(modoVozActivoProvider)) return;
    final bg = ref.read(wakeWordBgServiceProvider);
    final prefs = WakeWordPrefs();
    final habilitado = await prefs.overlayVoz();
    final permitido = habilitado ? await bg.puedeOverlay() : false;
    final superficie = superficieParaWake(
      overlayHabilitado: habilitado,
      overlayPermitido: permitido,
      appEnPrimerPlano: false, // vino del path background
    );
    if (superficie == SuperficieWake.fullscreen) {
      _abrirManosLibresPorWakeWord(); // comportamiento clásico
      return;
    }
    await _iniciarOverlay();
  }

  /// Muestra la burbuja, manda Matix al fondo y corre el turno de voz HEADLESS
  /// (reusa la pipeline de manos libres, sin pantalla completa). Releva la fase
  /// a la burbuja y la cierra al terminar.
  Future<void> _iniciarOverlay() async {
    final bg = ref.read(wakeWordBgServiceProvider);
    final ok = await bg.overlayMostrar('escuchando');
    if (!ok) {
      // Sin permiso de overlay (degradación honesta): abrir fullscreen.
      _abrirManosLibresPorWakeWord();
      return;
    }
    _overlayActivo = true;
    await bg.enviarAlFondo(); // Matix atrás; el juego vuelve con la burbuja
    // Relé de fase y cierre automático al terminar (inactivo/error).
    _overlaySub = ref.listenManual<EstadoManosLibres>(manosLibresProvider, (
      prev,
      next,
    ) {
      if (!_overlayActivo) return;
      unawaited(bg.overlayActualizar(next.fase.name));
      if (next.fase == FaseManosLibres.inactivo ||
          next.fase == FaseManosLibres.error) {
        _cerrarOverlay();
      }
    });
    await ref.read(manosLibresProvider.notifier).entrarPorWakeWord();
  }

  /// "Cerrar" (toque en la burbuja o fin de turno): termina la sesión y baja la
  /// burbuja. No persistente.
  void _cerrarOverlay() {
    if (!_overlayActivo) return;
    _overlayActivo =
        false; // guarda la re-entrada del listener (salir→inactivo)
    // salir() ANTES de cerrar la suscripción: así actúa sobre el notifier vivo
    // (la sub lo mantiene). Tras cerrar, autoDispose lo limpia.
    unawaited(ref.read(manosLibresProvider.notifier).salir());
    _overlaySub?.close();
    _overlaySub = null;
    unawaited(ref.read(wakeWordBgServiceProvider).overlayOcultar());
  }

  /// "Abrir" (toque en la burbuja): expande a Matix completo. La sesión sigue
  /// viva en el notifier; traemos la app al frente y mostramos la pantalla.
  void _expandirOverlay() {
    if (!_overlayActivo) return;
    _overlayActivo = false;
    _overlaySub?.close();
    _overlaySub = null;
    final bg = ref.read(wakeWordBgServiceProvider);
    unawaited(bg.overlayOcultar());
    unawaited(bg.traerAlFrente());
    final nav = _navigatorKey.currentState;
    if (nav != null && !_manosLibresEnStack) {
      _manosLibresEnStack = true;
      nav
          .push(
            MaterialPageRoute(
              builder: (_) => const ManosLibresScreen(porWakeWord: true),
            ),
          )
          .then((_) => _manosLibresEnStack = false);
    }
  }

  /// Si la app arrancó porque el usuario compartió texto/URL a Matix
  /// con la app cerrada, captura ese contenido como apunte.
  Future<void> _capturarCompartidoInicial(ShareIntentService share) async {
    final texto = await share.obtenerTextoInicial();
    if (texto != null) await _capturarCompartido(texto);
  }

  /// Último compartido procesado, para deduplicar re-entregas.
  String? _ultimoCompartido;
  DateTime? _ultimoCompartidoEn;

  /// Guarda lo compartido (texto o URL) como apunte clasificado,
  /// reusando el flujo del Paso C (`/matix/capturar-apunte`). Da
  /// feedback de una línea; si algo falla, lo dice — nada en silencio.
  Future<void> _capturarCompartido(String texto) async {
    // Dedup: Android puede re-entregar el MISMO compartido (recreación
    // de la Activity, o las dos vías inicial + onNewIntent). Si llega el
    // mismo texto en una ventana corta, lo ignoramos: así no duplicamos
    // el apunte ni reabrimos el aviso (era lo que lo dejaba "pegado").
    final ahora = DateTime.now();
    if (_ultimoCompartido == texto &&
        _ultimoCompartidoEn != null &&
        ahora.difference(_ultimoCompartidoEn!) < const Duration(seconds: 30)) {
      return;
    }
    _ultimoCompartido = texto;
    _ultimoCompartidoEn = ahora;
    try {
      final apunte = await ref.read(capturaApunteRepoProvider).capturar(texto);
      // Refresca Apuntes (y el "Hoy" de Inicio) para que aparezca ya.
      ref.invalidate(apuntesListProvider);
      _mostrarGuardado(apunte);
    } on MatixApiException catch (e) {
      _mostrar('No pude guardar lo compartido: ${e.message}');
    } catch (e) {
      _mostrar('No pude guardar lo compartido. ${explicarError(e)}');
    }
  }

  void _mostrarGuardado(ApunteCapturado a) {
    final messenger = _messengerKey.currentState;
    if (messenger == null) return;
    // El aviso se cierra solo aunque no toques "Abrir" (persist: false).
    mostrarAvisoEn(
      messenger,
      a.destinoLabel,
      accion: 'Abrir',
      alTocar: () => _navigatorKey.currentState?.push(
        MaterialPageRoute(
          builder: (_) => EditorApunteScreen(apunteId: a.id),
        ),
      ),
    );
  }

  void _mostrar(String mensaje) {
    _messengerKey.currentState
      ?..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(mensaje)));
  }

  /// Trae el evento por id y abre su pantalla de edición (que hace de
  /// detalle). Si la red falla, no abrimos nada — mejor mudo que crash.
  Future<void> _abrirEvento(String id) async {
    try {
      final evento = await ref.read(eventosRepositoryProvider).obtener(id);
      _navigatorKey.currentState?.push(
        MaterialPageRoute(builder: (_) => NuevoEventoScreen(evento: evento)),
      );
    } catch (e) {
      if (kDebugMode) debugPrint('Deep link evento falló: $e');
    }
  }

  /// Al volver al frente: empuja el widget con el reloj ACTUAL (recalcula el
  /// "próximo", que es time-dependent y se vuelve rancio entre refrescos) y, si
  /// el plan cacheado es de OTRO día, lo invalida para refetch (cubre "día
  /// nuevo"); el listener de `planDiaProvider` empuja la versión fresca al llegar.
  Timer? _widgetMedianoche;

  /// Publica la foto de los widgets nuevos un rato después del último cambio
  /// (varias listas cambian juntas al guardar algo: una sola publicación).
  Timer? _publicarWidgets;
  int _ultimoToqueWidget = 0;

  void _publicarWidgetsLuego() {
    _publicarWidgets?.cancel();
    _publicarWidgets = Timer(const Duration(seconds: 3), () {
      if (mounted) unawaited(publicarWidgets(ref.read));
    });
  }

  /// Al abrir y al volver: sube lo que se tocó en los widgets con la app
  /// cerrada (si el segundo plano no alcanzó), refresca lo que esos toques
  /// cambiaron y vuelve a publicar.
  Future<void> _alVolverWidgets() async {
    final toque = await ultimoToqueWidgets();
    await subirColaWidgets(ref.read);
    if (!mounted) return;
    if (toque > _ultimoToqueWidget) {
      if (_ultimoToqueWidget != 0) {
        invalidarHub(ref);
        ref.invalidate(avisosHoyProvider);
        ref.invalidate(nochesSuenoProvider);
        ref.invalidate(resumenDiaProvider(hoyLima()));
        ref.invalidate(programadosProvider);
        ref.invalidate(movimientosListProvider);
      }
      _ultimoToqueWidget = toque;
    }
    _publicarWidgetsLuego();
  }

  /// Empuja el widget armado en local con lo que ya está cargado. Si aún no
  /// llegaron las tareas, espera (el listener vuelve a llamar al llegar).
  void _empujarWidgetHoy() {
    final tareas = ref.read(tareasProvider).valueOrNull;
    if (tareas == null) return;
    final ahora = DateTime.now();
    final l = pared(ahora);
    final eventos =
        ref
            .read(eventosDelDiaProvider(DateTime(l.year, l.month, l.day)))
            .valueOrNull ??
        const [];
    unawaited(
      WidgetService.actualizarHoy(
        tareas: tareas,
        eventosHoy: eventos,
        ahora: ahora,
      ),
    );
  }

  /// A la medianoche de Lima (más un minuto) el día cambia: se re-arma el
  /// widget y se programa la siguiente.
  void _programarWidgetMedianoche() {
    _widgetMedianoche?.cancel();
    _widgetMedianoche = Timer(hastaMedianocheLima(DateTime.now()), () {
      _empujarWidgetHoy();
      _programarWidgetMedianoche();
    });
  }

  void _refrescarWidgetEnResume() {
    if (!MatixConfig.cerebroActivo) {
      _empujarWidgetHoy();
      _programarWidgetMedianoche();
      return;
    }
    final plan = ref.read(planDiaProvider).valueOrNull;
    final ahora = DateTime.now();
    final hoyIso =
        '${ahora.year.toString().padLeft(4, '0')}-'
        '${ahora.month.toString().padLeft(2, '0')}-'
        '${ahora.day.toString().padLeft(2, '0')}';
    if (plan == null || plan.fecha != hoyIso) {
      ref.invalidate(planDiaProvider);
    }
    if (plan != null) {
      unawaited(WidgetService.actualizar(plan, ahora));
    }
  }

  /// Refresca las notis proactivas locales al volver al frente. Throttled por
  /// `_ultimoRefrescoNotisProactivas`: como mínimo 10 min entre refrescos para
  /// no machacar el endpoint cada vez que el usuario abre la app por 2 s. El
  /// plan suele cambiar al hacer cosas dentro de la app (despertar/agendar);
  /// el on-resume cubre el caso "vine de fuera y mientras tanto Matix re-armó
  /// el día".
  Future<void> _refrescarNotisProactivasEnResume() async {
    final ahora = DateTime.now();
    final ultimo = _ultimoRefrescoNotisProactivas;
    if (ultimo != null && ahora.difference(ultimo).inMinutes < 10) return;
    _ultimoRefrescoNotisProactivas = ahora;
    try {
      await ref.read(notisProactivasServiceProvider).refrescar();
    } catch (_) {
      // best-effort; silenciamos
    }
  }

  DateTime? _ultimaSyncAvisos;

  /// Al volver al frente rehace los avisos locales (las horas y los textos
  /// cambian con el tiempo, y pudo cambiar algo desde otro teléfono).
  void _resincronizarAvisos() {
    final ahora = DateTime.now();
    final u = _ultimaSyncAvisos;
    if (u != null && ahora.difference(u).inMinutes < 2) return;
    _ultimaSyncAvisos = ahora;
    ref.read(sincronizadorAvisosProvider).alVolver();
  }

  /// Tap en un ítem/encabezado del widget de pantalla de inicio. El payload
  /// viaja en la query del URI (`matixwidget://abrir?payload=...`). Reusa el
  /// mismo enrutado que las notificaciones (Inicio / tarea / evento).
  Future<void> _moverVencidasHoy() async {
    final ctx = _navigatorKey.currentState?.overlay?.context;
    final messenger = ctx == null ? null : ScaffoldMessenger.maybeOf(ctx);
    try {
      final (n, deshacer) = await moverVencidasAHoy(ref);
      if (mounted) invalidarHub(ref);
      if (messenger != null) {
        mostrarAvisoEn(
          messenger,
          n == 0
              ? 'No tienes nada atrasado. Bien ahí.'
              : n == 1
              ? 'Moví 1 tarea a hoy.'
              : 'Moví $n tareas a hoy.',
          accion: n == 0 ? null : 'Deshacer',
          alTocar: () async {
            await deshacer();
            if (mounted) invalidarHub(ref);
          },
        );
      }
    } catch (_) {
      messenger?.showSnackBar(
        const SnackBar(content: Text('No pude moverlas. Revisa tu conexión.')),
      );
    }
  }

  Future<void> _posponerDesdeNotif(int? id, String? payload) async {
    // El contexto del overlay queda debajo del Navigator (la hoja lo usa).
    final ctx = _navigatorKey.currentState?.overlay?.context;
    if (ctx == null) return;
    final titulo = await tituloDeAviso(id, payload);
    if (!ctx.mounted) return;
    final cuando = await elegirPosponer(ctx, titulo: titulo);
    if (cuando == null) return;
    await posponerAvisoA(
      notifId: id,
      payload: payload,
      cuando: cuando,
      servicio: ref.read(notificacionesServiceProvider),
    );
    if (ctx.mounted) {
      ScaffoldMessenger.maybeOf(ctx)?.showSnackBar(
        const SnackBar(content: Text('Listo, te lo vuelvo a avisar.')),
      );
    }
  }

  void _enrutarPayloadWidget(Uri? uri) {
    if (uri == null) return;
    final payload = uri.queryParameters['payload'];
    _enrutarPayload(payload == null || payload.isEmpty ? 'hoy' : payload);
  }

  /// Marca una tarea como hecha desde el botón "hecho" del widget de Inicio
  /// (payload `completar:<id>`). Va por el repositorio de Tareas (Supabase
  /// directo, el mismo «hecho» de la app, que además suelta sus avisos),
  /// refresca el hub y aterriza en Inicio para que el día y el widget
  /// reflejen el cambio. Antes iba al cerebro, que ya no existe.
  Future<void> _completarDesdeWidget(String tareaId) async {
    var ok = true;
    try {
      await ref
          .read(tareasRepositoryProvider)
          .marcarCompletada(tareaId, completada: true);
    } catch (e) {
      debugPrint('Widget: no pude completar la tarea ($e).');
      ok = false;
    }
    if (!mounted) return;
    if (!ok) {
      final ctx = _navigatorKey.currentContext;
      if (ctx != null) {
        ScaffoldMessenger.maybeOf(ctx)?.showSnackBar(
          const SnackBar(
            content: Text('No pude marcarla como hecha. Revisa tu conexión.'),
          ),
        );
      }
    }
    invalidarHub(ref);
    ref.read(objetivoNavegacionProvider.notifier).state = SeccionMatix.inicio;
  }

  void _abrirAnotar(String tipo) {
    final ctx = _navigatorKey.currentState?.overlay?.context;
    if (ctx == null) return;
    final t = switch (tipo) {
      'tarea' => TipoCaptura.tarea,
      'gasto' => TipoCaptura.gasto,
      'agua' => TipoCaptura.agua,
      'comida' => TipoCaptura.comida,
      'evento' => TipoCaptura.evento,
      'apunte' => TipoCaptura.apunte,
      _ => null,
    };
    unawaited(abrirCaptura(ctx, tipo: t, dictar: tipo == 'voz'));
  }

  /// Enruta un payload de notificación/push a su pantalla. Lo comparten el
  /// tap de una notificación local y el de un push de FCM.
  void _enrutarPayload(String? payload) {
    // `briefing` y `cierre` son avisos viejos del cerebro: sin él abren las
    // versiones locales (resumen de la mañana y cierre de noche), que arman
    // su contenido con tus datos, sin servidor.
    if (payload != null &&
        (payload == 'anotar' || payload.startsWith('anotar:'))) {
      // Widget Anotar: la hoja de anotar ya puesta en su área (o escuchando).
      _abrirAnotar(payload.contains(':') ? payload.split(':')[1] : '');
      return;
    }
    if (payload == 'asistente' || payload == 'asistente:voz') {
      // Widget Pregúntale a Matix: el asistente (sin IA, detrás de su flag).
      // Su micrófono abre la hoja ya escuchando, sin un toque más: si lo dicho
      // es una pregunta, la hoja la pasa al chat.
      if (payload == 'asistente' && ref.read(asistenteLocalProvider)) {
        ref.read(objetivoNavegacionProvider.notifier).state = SeccionMatix.matix;
      } else {
        _abrirAnotar(payload == 'asistente:voz' ? 'voz' : '');
      }
      return;
    }
    if (payload == 'briefing') {
      _navigatorKey.currentState?.push(
        MaterialPageRoute(
          builder: (_) => MatixConfig.cerebroActivo
              ? const BriefingScreen()
              : const ResumenMananaScreen(),
        ),
      );
    } else if (payload == 'cierre_dia') {
      _navigatorKey.currentState?.push(
        MaterialPageRoute(builder: (_) => const CierreDiaScreen()),
      );
    } else if (payload == 'semana') {
      _navigatorKey.currentState?.push(
        MaterialPageRoute(builder: (_) => const TuSemanaScreen()),
      );
    } else if (payload == 'manana') {
      _navigatorKey.currentState?.push(
        MaterialPageRoute(builder: (_) => const ResumenMananaScreen()),
      );
    } else if (payload == 'cierre') {
      _navigatorKey.currentState?.push(
        MaterialPageRoute(
          builder: (_) => MatixConfig.cerebroActivo
              ? const CierreScreen()
              : const CierreDiaScreen(),
        ),
      );
    } else if (payload == 'repaso') {
      _navigatorKey.currentState?.push(
        MaterialPageRoute(builder: (_) => const RepasoSemanalScreen()),
      );
    } else if (payload == 'vencidas') {
      // Aviso de atrasadas: revisarlas una por una.
      _navigatorKey.currentState?.push(
        MaterialPageRoute(
          builder: (_) => const RevisionVencidasScreen(dias: 0),
        ),
      );
    } else if (payload == 'sueno' || payload == 'sueno_despertar') {
      _navigatorKey.currentState?.push(
        MaterialPageRoute(builder: (_) => const SuenoScreen()),
      );
    } else if (payload == 'ejercicio' ||
        (payload != null && payload.startsWith('ejercicio:'))) {
      // Avisos de Entreno (hoy toca, fin del descanso, campanas del box).
      _navigatorKey.currentState?.push(
        MaterialPageRoute(builder: (_) => const EntrenoScreen()),
      );
    } else if (payload == 'nutricion:peso') {
      _navigatorKey.currentState?.push(
        MaterialPageRoute(builder: (_) => const PesoScreen()),
      );
    } else if (payload == 'nutricion' ||
        (payload != null && payload.startsWith('nutricion:'))) {
      // La pestaña Comida de Cuerpo (Nutrición ya no es pantalla aparte).
      _navigatorKey.currentState?.push(
        MaterialPageRoute(
          builder: (_) => const CuerpoScreen(pestana: PestanaCuerpo.comida),
        ),
      );
    } else if (payload == 'pagos' ||
        (payload != null && payload.startsWith('pago:'))) {
      // Aviso de un pago (o varios juntos): abre Por pagar.
      _navigatorKey.currentState?.push(
        MaterialPageRoute(builder: (_) => const ProgramadosScreen()),
      );
    } else if (payload == 'finanzas') {
      // Aviso de un pago programado: abre Finanzas, con «Por pagar» arriba.
      _navigatorKey.currentState?.push(
        MaterialPageRoute(builder: (_) => const FinanzasScreen()),
      );
    } else if (payload == 'hoy' ||
        payload == 'set_dia' ||
        payload == 'rollover' ||
        // Sueño con sufijo: hasta que tenga su pantalla, abre Hoy.
        (payload != null && payload.startsWith('sueno:'))) {
      // Proactividad (pre-libre / hueco), el set del día y el rollover abren
      // Inicio, donde el robot ofrece lo tocable (mover/soltar) sin abrir chat.
      ref.read(objetivoNavegacionProvider.notifier).state = SeccionMatix.inicio;
    } else if (payload != null && payload.startsWith('evento:')) {
      unawaited(_abrirEvento(payload.substring('evento:'.length)));
    } else if (payload != null && payload.startsWith('como_te_fue:')) {
      // La pregunta de Hoy sobre algo que ya pasó (nunca es notificación).
      final ctx = _navigatorKey.currentState?.overlay?.context;
      if (ctx != null) {
        unawaited(
          mostrarComoTeFue(ctx, payload.substring('como_te_fue:'.length)),
        );
      }
    } else if (payload != null && payload.startsWith('tarea:')) {
      _navigatorKey.currentState?.push(
        MaterialPageRoute(
          builder: (_) =>
              NuevaTareaScreen(tareaId: payload.substring('tarea:'.length)),
        ),
      );
    } else if (payload != null && payload.startsWith('completar:')) {
      // Botón "hecho" del widget de Inicio: completa la tarea sin abrir su
      // pantalla, reusando la cadena probada de rendición de cuentas.
      final idc = tareaIdDeCompletar(payload);
      if (idc != null) unawaited(_completarDesdeWidget(idc));
    } else if (payload == 'calendario') {
      // Widget Calendario: el encabezado del mes abre el calendario.
      _navigatorKey.currentState?.push(
        MaterialPageRoute(builder: (_) => const CalendarioScreen()),
      );
    } else if (payload == 'metas') {
      // Aviso de un proyecto en riesgo (Lo importante hoy): Mis metas.
      _navigatorKey.currentState?.push(
        MaterialPageRoute(builder: (_) => const MisMetasScreen()),
      );
    } else if (payload == 'ejercicio' ||
        (payload != null && payload.startsWith('ejercicio:'))) {
      // Entreno: la pestaña Entreno de Cuerpo.
      _navigatorKey.currentState?.push(
        MaterialPageRoute(
          builder: (_) => const CuerpoScreen(pestana: PestanaCuerpo.entreno),
        ),
      );
    } else if (payload != null && payload.startsWith('meta:')) {
      // Aviso del canal Metas: abre esa meta.
      _navigatorKey.currentState?.push(
        MaterialPageRoute(
          builder: (_) => DetalleMetaScreen(
            metaId: payload.substring('meta:'.length).split(':').first,
          ),
        ),
      );
    } else if (payload != null && payload.startsWith('proyecto:')) {
      // Proactividad (reposición): abre el proyecto, con su próxima acción y la
      // descomposición lista para arrancar.
      _navigatorKey.currentState?.push(
        MaterialPageRoute(
          builder: (_) => DetalleProyectoScreen(
            proyectoId: payload.substring('proyecto:'.length),
          ),
        ),
      );
    }
  }

  /// Brillo con el que se pintó el último frame. Si cambia (Ajustes o el
  /// modo del teléfono con "Sistema"), se reconstruye todo el árbol: los
  /// colores de Matix se leen de una paleta global, no del Theme.
  Brightness? _brilloPintado;

  @override
  void didChangePlatformBrightness() {
    super.didChangePlatformBrightness();
    if (ref.read(modoTemaProvider) == ModoTema.sistema) setState(() {});
  }

  void _reconstruirTodo() {
    void marcar(Element e) {
      e.markNeedsBuild();
      e.visitChildren(marcar);
    }

    (context as Element).visitChildren(marcar);
  }

  @override
  Widget build(BuildContext context) {
    final brillo = ref
        .watch(modoTemaProvider)
        .brillo(WidgetsBinding.instance.platformDispatcher.platformBrightness);
    MatixColors.usar(brillo);
    if (_brilloPintado != null && _brilloPintado != brillo) {
      // Pantallas abiertas (rutas, hojas) guardan su subárbol: hay que
      // marcarlas para que relean la paleta nueva.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _reconstruirTodo();
      });
    }
    _brilloPintado = brillo;
    return MaterialApp(
      navigatorKey: _navigatorKey,
      scaffoldMessengerKey: _messengerKey,
      title: 'Matix',
      debugShowCheckedModeBanner: false,
      locale: localeMatix,
      supportedLocales: localesMatix,
      localizationsDelegates: delegadosIdioma,
      theme: buildMatixTheme(brillo),
      themeAnimationDuration: Duration.zero,
      home: ConfigBanner(
        child: Arranque(child: HomeShell(client: _client)),
      ),
    );
  }
}
