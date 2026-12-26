import 'dart:async';

import '../widgets/estados.dart' show Esqueleto;
import '../core/movimiento.dart' show Aparecer;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../api/matix_client.dart';
import '../config.dart';
import '../core/notificaciones_service.dart';
import '../core/plataforma.dart';
import '../features/widgets_inicio/presentation/widgets_inicio_screen.dart';
import '../features/avisos/presentation/notificaciones_screen.dart';
import '../features/atajos/presentation/atajos_screen.dart';
import '../features/autoupdate/data/update_service.dart';
import '../features/autoupdate/presentation/update_dialog.dart';
import '../features/autoupdate/providers/update_providers.dart';
import '../features/google/presentation/conexion_google_tile.dart';
import '../features/matix/presentation/voz_matix_screen.dart';
import '../features/push/presentation/diagnostico_notis_screen.dart';
import '../features/papelera/presentation/papelera_screen.dart';
import '../features/perfil/presentation/perfil_screen.dart';
import '../features/planificador/application/plan_dia_controller.dart';
import '../features/planificador/domain/disponibilidad.dart';
import '../features/push/application/entrega_background_service.dart';
import '../features/push/data/push_repository.dart';
import '../features/repaso/presentation/repaso_semanal_screen.dart';
import '../features/repaso/providers/repaso_providers.dart';
import '../features/wakeword/data/wakeword_modelo.dart';
import '../features/wakeword/presentation/entrenar_voz_screen.dart';
import '../features/wakeword/providers/wakeword_providers.dart';
import '../theme/matix_colors.dart';
import '../theme/matix_button_styles.dart';
import '../theme/matix_spacing.dart';
import '../theme/modo_tema.dart';
import '../features/universidad/application/universidad_interruptor.dart';
import '../core/areas_visibles.dart';
import '../core/universidad_activa.dart';
import '../features/atajos/providers/atajos_providers.dart';
import '../features/avisos/avisos_locales.dart';
import '../features/exportar/exportar_datos.dart';
import '../features/nutricion/application/recordatorios_nutricion.dart';
import '../features/nutricion/domain/perfil.dart';
import '../features/nutricion/providers/nutricion_providers.dart';
import '../theme/area_colors.dart';
import '../widgets/matix_personaje.dart';
import '../core/error_amable.dart';
import '../features/bienvenida/presentation/bienvenida_screen.dart';
import '../widgets/tarjeta_matix.dart';
import '../widgets/animados.dart';

/// Pantalla de Ajustes — informativa en Capa 1.
///
/// Los valores de conexión (URL del cerebro, API key, entorno) se
/// inyectan vía `--dart-define` en compile-time, así que aquí solo se
/// muestran como referencia, no se editan. Las acciones disponibles
/// son operativas: probar el ping al cerebro, pedir permiso de
/// notificaciones, ver/cancelar las programadas.
class AjustesScreen extends ConsumerStatefulWidget {
  const AjustesScreen({super.key, this.avanzado = false});

  /// Pantalla "Avanzado" (lo técnico) en vez de Más.
  final bool avanzado;

  @override
  ConsumerState<AjustesScreen> createState() => _AjustesScreenState();
}

class _AjustesScreenState extends ConsumerState<AjustesScreen> {

// null = aún sin datos, o no se pudo contactar al cerebro

  int? _notifsPendientes;
  bool _consultandoNotifs = false;

  bool? _permisoNotifs;
  String? _zonaNotifs;
  bool _probando = false;

  @override
  void initState() {
    super.initState();
    _cargarZonaNotifs();
}

  Future<void> _cargarZonaNotifs() async {
    final svc = ref.read(notificacionesServiceProvider);
    // `pendientes()` fuerza la inicialización del servicio → la zona queda
    // resuelta y la mostramos en el diagnóstico.
    await svc.pendientes();
    if (mounted) setState(() => _zonaNotifs = svc.zonaHoraria);
  }

  Future<void> _contarNotifs() async {
    setState(() => _consultandoNotifs = true);
    try {
      final lista = await ref.read(notificacionesServiceProvider).pendientes();
      _notifsPendientes = lista.length;
    } catch (e) {
      _notifsPendientes = -1;
    } finally {
      if (mounted) setState(() => _consultandoNotifs = false);
    }
  }

  Future<void> _cancelarTodas() async {
    await ref.read(notificacionesServiceProvider).cancelarTodo();
    await _contarNotifs();
  }

  Future<void> _pedirPermiso() async {
    final ok = await ref.read(notificacionesServiceProvider).pedirPermisos();
    if (!mounted) return;
    setState(() => _permisoNotifs = ok);
  }

  Future<void> _pedirExactas() async {
    await ref.read(notificacionesServiceProvider).pedirPermisoAlarmasExactas();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          'Si se abrió la pantalla del sistema, activa "Alarmas y '
          'recordatorios" para Matix.',
        ),
      ),
    );
  }

  /// Aviso INMEDIATO. Si aparece → canal + permiso OK; el problema (si lo
  /// hay) está en el agendado, no en mostrar.
  Future<void> _probarAhora() async {
    final svc = ref.read(notificacionesServiceProvider);
    await svc.pedirPermisos();
    await svc.mostrarAhora(
      id: 990001,
      titulo: 'Prueba inmediata',
      cuerpo: 'Si ves esto, el canal y el permiso están bien.',
    );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Mandé una notificación AHORA. ¿La ves en la barra?'),
      ),
    );
  }

  /// Aviso PROGRAMADO a 1 minuto, con alarma exacta. Si la inmediata sí
  /// llega pero esta no → es alarma exacta / batería del OEM (Huawei).
  Future<void> _probarEn1Min() async {
    setState(() => _probando = true);
    final svc = ref.read(notificacionesServiceProvider);
    try {
      await svc.pedirPermisos();
      await svc.pedirPermisoAlarmasExactas();
      final cuando = DateTime.now().add(const Duration(minutes: 1));
      final ok = await svc.programar(
        id: 990002,
        titulo: 'Prueba programada (1 min)',
        cuerpo: 'Si ves esto, las alarmas programadas funcionan.',
        cuando: cuando,
        exacto: true,
      );
      final n = await svc.contarPendientes();
      if (!mounted) return;
      setState(() => _notifsPendientes = n);
      final hhmm =
          '${cuando.hour.toString().padLeft(2, '0')}:${cuando.minute.toString().padLeft(2, '0')}';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            ok
                ? 'Programada para las $hhmm (1 min). Pendientes: $n. Bloquea '
                      'la pantalla y espera; no cierres la app desde recientes.'
                : 'No se pudo programar (revisa el permiso de alarmas '
                      'exactas).',
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _probando = false);
    }
  }

  /// Pide un push REAL vía FCM (Edge Function de Supabase). A diferencia de las locales,
  /// este debería llegar aunque el OEM (Honor/Huawei) mate la app.
  Future<void> _enviarPushPrueba() async {
    setState(() => _probando = true);
    String msg;
    try {
      final res = await ref.read(pushRepositoryProvider).probar();
      final enviados = (res['enviados'] as num?)?.toInt() ?? 0;
      final fallidos = (res['fallidos'] as num?)?.toInt() ?? 0;
      msg = enviados > 0
          ? 'Push enviado ($enviados ok). Bloquea la pantalla y espera unos '
                'segundos.'
          : 'No se envió ($fallidos fallidos). Revisa los secretos FCM en '
                'Supabase.';
    } on MatixApiException catch (e) {
      msg = 'Error ${e.statusCode}: ${e.message}';
    } catch (e) {
      msg = 'No se pudo enviar. ${explicarError(e)}';
    }
    if (!mounted) return;
    setState(() => _probando = false);
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  @override
  Widget build(BuildContext context) => widget.avanzado
      ? _avanzada(context)
      : MasPrincipal(onProbar: _probarAhora);

  Widget _avanzada(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Avanzado')),
      body: ListView(
        padding: EdgeInsets.fromLTRB(
          0,
          8,
          0,
          MatixLayout.scrollBottom(context),
        ),
        children: _escalonar([
          const _Seccion('Notificaciones'),
          _Accion(
            label: 'Pedir permiso de avisos',
            icon: Icons.notifications_active_outlined,
            onTap: _pedirPermiso,
            subtitle: _permisoNotifs == null
                ? null
                : (_permisoNotifs! ? 'Concedido' : 'Denegado'),
            subtitleColor: _permisoNotifs == null
                ? null
                : (_permisoNotifs! ? MatixColors.green : MatixColors.red),
          ),
          _Accion(
            label: 'Probar notificación AHORA',
            icon: Icons.notifications_paused_outlined,
            onTap: _probarAhora,
            subtitle:
                'Aviso inmediato. Si aparece, el canal y el permiso '
                'están bien.',
          ),


          const _Seccion('Repaso semanal'),
          const _RepasoSemanalTile(),
          _Accion(
            label: 'Ver repaso de la semana',
            icon: Icons.calendar_view_week_outlined,
            subtitle:
                'Balance de la semana con Matix: qué se hizo, qué '
                'quedó, qué priorizar.',
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const RepasoSemanalScreen()),
            ),
          ),


          // Disponibilidad: la usa el planificador local (mover lo atrasado
          // al siguiente hueco libre), con o sin cerebro.
          const _Seccion('Disponibilidad'),
          const _DisponibilidadTile(),



          if (autoupdateDisponible) ...[
            const _Seccion('Versión'),
            _BuscarActualizacionTile(),
          ],

          const _Seccion('Universidad'),
          const UniversidadSwitchTile(),
          const _Seccion('Widgets de inicio'),
          _Accion(
            label: 'Poner widgets en tu inicio',
            icon: Icons.widgets_outlined,
            subtitle:
                'Siguiente, Calendario, Sueño, Hoy y los demás, con un toque.',
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const WidgetsInicioScreen()),
            ),
          ),
          const _Seccion('Diagnóstico de avisos'),
          _Accion(
            label: 'Diagnóstico de notificaciones',
            icon: Icons.health_and_safety_outlined,
            subtitle:
                'Estado de cada permiso del SO + prueba real con botones. '
                'Útil en Honor/MagicOS: ves qué eslabón falla.',
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const DiagnosticoNotisScreen()),
            ),
          ),
          if (esAndroid)
            _Accion(
              label: 'Permitir alarmas exactas',
              icon: Icons.alarm_on_outlined,
              onTap: _pedirExactas,
              subtitle:
                  'Necesario para que las programadas disparen al minuto.',
            ),
          _Accion(
            label: _consultandoNotifs
                ? 'Consultando…'
                : 'Ver pendientes programadas',
            icon: Icons.list_alt,
            onTap: _consultandoNotifs ? null : _contarNotifs,
            subtitle: _notifsPendientes == null
                ? (_zonaNotifs == null ? null : 'Zona horaria: $_zonaNotifs')
                : '$_notifsPendientes programada(s) · zona: '
                      '${_zonaNotifs ?? "?"}',
          ),
          _Accion(
            label: 'Cancelar todas las programadas',
            icon: Icons.notifications_off_outlined,
            onTap: _cancelarTodas,
            destructive: true,
          ),

          // Entrega en background — crítico en MagicOS/Honor, donde el SO
          // mata apps de fondo agresivamente y los pushes / botones de
          // acción se vuelven poco confiables sin esta exención.
          if (esAndroid)
            Consumer(
              builder: (context, ref, _) {
                final estado = ref.watch(exencionBateriaProvider);
                return estado.when(
                  data: (exenta) => _Accion(
                    label: exenta
                        ? 'Entrega en segundo plano: OK'
                        : 'Entrega en segundo plano: optimizada',
                    icon: exenta
                        ? Icons.battery_charging_full
                        : Icons.battery_alert_outlined,
                    subtitle: exenta
                        ? 'Matix puede entregar avisos y los botones de acción '
                              'funcionan aunque la app esté cerrada.'
                        : 'En Honor/MagicOS y otros OEM, el SO puede atrasar o '
                              'cancelar avisos y los botones de acción si Matix '
                              'está optimizada. Toca para conceder la exención.',
                    subtitleColor: exenta
                        ? MatixColors.green
                        : MatixColors.amber,
                    onTap: exenta
                        ? null
                        : () async {
                            await ref
                                .read(entregaBackgroundServiceProvider)
                                .pedirExencion();
                            ref.invalidate(exencionBateriaProvider);
                          },
                  ),
                  loading: () => const _Accion(
                    label: 'Entrega en segundo plano',
                    icon: Icons.battery_unknown,
                    subtitle: 'Comprobando…',
                    onTap: null,
                  ),
                  error: (_, _) => const _Accion(
                    label: 'Entrega en segundo plano',
                    icon: Icons.battery_unknown,
                    subtitle: 'No pude comprobar el estado.',
                    onTap: null,
                  ),
                );
              },
            ),

          _Accion(
            label: _probando ? 'Programando…' : 'Probar EN 1 MINUTO',
            icon: Icons.timer_outlined,
            onTap: _probando ? null : _probarEn1Min,
            subtitle:
                'Programada con alarma exacta. Si la inmediata llega '
                'pero esta no, es la batería del OEM (Huawei/Honor).',
          ),
          _Accion(
            label: _probando ? 'Enviando…' : 'Enviar push de prueba (FCM)',
            icon: Icons.cloud_outlined,
            onTap: _probando ? null : _enviarPushPrueba,
            subtitle:
                'Aviso real desde Supabase. Este SÍ debería llegar '
                'aunque el teléfono cierre la app.',
          ),



          const _Seccion('Información'),
          // Build del instalable base (los patches por aire de Shorebird
          // conservan el número del release sobre el que se aplican).
          Consumer(
            builder: (context, ref, _) => _Fila(
              label: 'Versión',
              value: textoVersion(
                MatixConfig.buildNumber,
                ref.watch(versionNativaProvider).valueOrNull,
              ),
            ),
          ),
          _Fila(label: 'Plataforma', value: esAndroid ? 'Android' : 'iPhone'),
        ]),
      ),
    );
  }
}

/// Entrada escalonada de las secciones de Más (las de abajo, sin más espera:
/// a partir de la octava entran juntas).
List<Widget> _escalonar(List<Widget> hijos) => [
  for (final (i, h) in hijos.indexed) Aparecer(orden: i < 8 ? i : 8, child: h),
];

class _Seccion extends StatelessWidget {
  const _Seccion(this.text);
  final String text;
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 8),
      child: Text(
        text.toUpperCase(),
        style: TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.w700,
          letterSpacing: 1.0,
          color: MatixColors.muted,
        ),
      ),
    );
  }
}

class _Fila extends StatelessWidget {
  const _Fila({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 4, 16, 4),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: MatixColors.card,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                fontSize: 13,
                color: MatixColors.muted,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          Text(
            value,
            style: TextStyle(
              fontSize: 13,
              color: MatixColors.text,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _Accion extends StatelessWidget {
  const _Accion({
    required this.label,
    required this.icon,
    required this.onTap,
    this.subtitle,
    this.subtitleColor,
    this.destructive = false,
  });
  final String label;
  final IconData icon;
  final VoidCallback? onTap;
  final String? subtitle;
  final Color? subtitleColor;
  final bool destructive;

  @override
  Widget build(BuildContext context) {
    final color = destructive ? MatixColors.red : MatixColors.accent;
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 4, 16, 4),
      decoration: BoxDecoration(
        color: MatixColors.card,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(12),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
            child: Row(
              children: [
                Icon(icon, color: color, size: 22),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        label,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: onTap == null ? MatixColors.muted : color,
                        ),
                      ),
                      if (subtitle != null) ...[
                        const SizedBox(height: 4),
                        Text(
                          subtitle!,
                          style: TextStyle(
                            fontSize: 12,
                            color: subtitleColor ?? MatixColors.muted,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                Icon(Icons.chevron_right, color: MatixColors.muted, size: 20),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ─── Briefing matutino (Capa 8 reducida · Paso 1) ───────────────────

/// Ajuste del repaso semanal (4º ritual, por push). Como briefing/cierre
/// pero SEMANAL: además de on/off y hora, deja elegir el DÍA. Default ON,
/// domingo 20:00 (hora de Lima). El push lo dispara el scheduler del
/// cerebro y abre la pantalla de repaso.
class _RepasoSemanalTile extends ConsumerWidget {
  const _RepasoSemanalTile();

  Future<void> _elegirHora(
    BuildContext context,
    WidgetRef ref,
    RepasoConfig actual,
  ) async {
    final t = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: actual.hora, minute: actual.minuto),
      helpText: 'Hora del repaso',
    );
    if (t == null) return;
    await ref.read(repasoConfigProvider.notifier).cambiarHora(t.hour, t.minute);
  }

  Future<void> _elegirDia(
    BuildContext context,
    WidgetRef ref,
    RepasoConfig actual,
  ) async {
    const dias = [
      (1, 'Lunes'),
      (2, 'Martes'),
      (3, 'Miércoles'),
      (4, 'Jueves'),
      (5, 'Viernes'),
      (6, 'Sábado'),
      (7, 'Domingo'),
    ];
    final elegido = await showModalBottomSheet<int>(
      context: context,
      backgroundColor: MatixColors.card,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 8),
            for (final (iso, nombre) in dias)
              ListTile(
                title: Text(nombre),
                trailing: actual.diaSemana == iso
                    ? Icon(Icons.check, color: MatixColors.accent)
                    : null,
                onTap: () => Navigator.pop(ctx, iso),
              ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (elegido == null) return;
    await ref.read(repasoConfigProvider.notifier).cambiarDia(elegido);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cfg = ref.watch(repasoConfigProvider);
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 4, 16, 4),
      padding: const EdgeInsets.fromLTRB(14, 4, 8, 4),
      decoration: BoxDecoration(
        color: MatixColors.card,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Icon(
                Icons.calendar_view_week,
                color: MatixColors.accent,
                size: 22,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Activar repaso semanal',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: MatixColors.text,
                      ),
                    ),
                    SizedBox(height: 2),
                    Text(
                      'Te aviso una vez por semana para mirar atrás y '
                      'planear la próxima.',
                      style: TextStyle(fontSize: 12, color: MatixColors.muted),
                    ),
                  ],
                ),
              ),
              Switch(
                value: cfg.activo,
                onChanged: (v) =>
                    ref.read(repasoConfigProvider.notifier).activar(v),
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(36, 4, 8, 8),
            child: Row(
              children: [
                Icon(Icons.event_outlined, color: MatixColors.muted, size: 16),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '${cfg.diaNombre} · ${cfg.horaFormateada}',
                    style: TextStyle(fontSize: 13, color: MatixColors.text),
                  ),
                ),
                TextButton(
                  onPressed: () => _elegirDia(context, ref, cfg),
                  style: TextButton.styleFrom(
                    foregroundColor: MatixColors.accent,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    minimumSize: const Size(0, 32),
                  ),
                  child: const Text('Día'),
                ),
                TextButton(
                  onPressed: () => _elegirHora(context, ref, cfg),
                  style: TextButton.styleFrom(
                    foregroundColor: MatixColors.accent,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    minimumSize: const Size(0, 32),
                  ),
                  child: const Text('Hora'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Toggle de la palabra de activación ("oye Matix").
///
/// Estado del dispositivo (SharedPreferences), no del hub: encenderla aquí
/// hace que el teléfono escuche la palabra mientras la app está abierta y, al
/// oírla, abra el modo manos libres. Responde a la palabra "oye matix"
/// (modelo en español entrenado con openWakeWord).
class _WakeWordTile extends ConsumerStatefulWidget {
  const _WakeWordTile();

  @override
  ConsumerState<_WakeWordTile> createState() => _WakeWordTileState();
}

class _WakeWordTileState extends ConsumerState<_WakeWordTile> {
  bool _activo = false;
  bool _bgActivo = false;
  bool _overlayVoz = false;
  bool _cargando = true;
  double _umbral = 0.30;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _cargar() async {
    final notifier = ref.read(wakeWordControllerProvider.notifier);
    final prefs = ref.read(wakeWordPrefsProvider);
    final v = await notifier.estaActivo();
    final u = await notifier.umbral();
    final bg = await prefs.bgActivo();
    final ov = await prefs.overlayVoz();
    if (mounted) {
      setState(() {
        _activo = v;
        _umbral = u;
        _bgActivo = bg;
        _overlayVoz = ov;
        _cargando = false;
      });
    }
  }

  Future<void> _cambiarOverlay(bool v) async {
    setState(() => _overlayVoz = v);
    final bg = ref.read(wakeWordBgServiceProvider);
    if (v && !await bg.puedeOverlay()) {
      // Explica y pide el permiso "mostrar sobre otras apps". Si no lo concede,
      // el wake degrada a pantalla completa (lo decide la lógica al disparar).
      await bg.pedirOverlay();
      if (mounted) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            const SnackBar(
              duration: Duration(seconds: 7),
              content: Text(
                'Concede "mostrar sobre otras apps" para que Matix te responda '
                'en una ventanita encima del juego. Sin el permiso, abro Matix '
                'completo (como hasta ahora).',
              ),
            ),
          );
      }
    }
    await ref.read(wakeWordPrefsProvider).fijarOverlayVoz(v);
  }

  Future<void> _cambiar(bool v) async {
    setState(() => _activo = v);
    await ref.read(wakeWordControllerProvider.notifier).activar(v);
  }

  void _cambiarUmbral(double v) {
    setState(() => _umbral = v);
    // Persiste y aplica en vivo (sin re-armar la escucha).
    unawaited(ref.read(wakeWordControllerProvider.notifier).cambiarUmbral(v));
  }

  Future<void> _cambiarBg(bool v) async {
    setState(() => _bgActivo = v);
    if (v) {
      final bg = ref.read(wakeWordBgServiceProvider);
      // Permisos para que el service pueda ABRIR la app desde background al oír
      // la palabra con la pantalla apagada. Sin estos, detecta y notifica pero
      // NO auto-lanza (lo que pasaba en el Honor). Pedimos solo los que falten.
      // 1) Batería (clave en MagicOS).
      await bg.pedirIgnorarBateria();
      // 2) Full-screen intent: Android 14+ lo exige para auto-lanzar UI desde bg.
      if (!await bg.puedeFullScreenIntent()) {
        await bg.pedirFullScreenIntent();
      }
      // 3) "Mostrar sobre otras apps": exime del bloqueo de lanzamiento desde
      //    background y, en Honor, habilita las ventanas emergentes en 2.º plano.
      if (!await bg.puedeOverlay()) {
        await bg.pedirOverlay();
      }
    }
    // El controller orquesta el cambio de motor: al activar levanta el FGS
    // nativo DESDE PRIMER PLANO (estado elegible en Android 14+) y apaga el
    // in-app; al desactivar para el FGS y vuelve al in-app.
    await ref.read(wakeWordControllerProvider.notifier).fijarBgActivo(v);
    if (v && mounted) _mostrarNotaMagicOS();
  }

  void _mostrarNotaMagicOS() {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(
          duration: Duration(seconds: 8),
          content: Text(
            'Para que "oye matix" ABRA la app con la pantalla apagada, concede '
            'los permisos que te pedí (pantalla completa + mostrar sobre otras '
            'apps). En este Honor (MagicOS), además: Ajustes > Batería > '
            'Lanzamiento de apps → Matix en manual (Autoarranque + Ejecución en '
            'segundo plano + Ventanas emergentes en segundo plano), y bloquéala '
            'en Recientes. Si no, el sistema bloquea el lanzamiento.',
          ),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final estado = ref.watch(wakeWordControllerProvider);
    final fase = estado.fase;

    String subtitulo;
    Color subColor = MatixColors.muted;
    if (fase == FaseWakeWord.error) {
      // El mensaje de error trae el detalle (incluye en qué paso murió, si la
      // app se cerró en el intento anterior). Lo mostramos tal cual.
      subtitulo =
          estado.error ??
          'No pude iniciar la escucha. Apágala y enciéndela otra vez.';
      subColor = MatixColors.red;
    } else if (!_activo) {
      subtitulo = 'Di "${WakeWordModelo.frase}" y Matix abre el modo de voz.';
    } else if (fase == FaseWakeWord.sinPermiso) {
      subtitulo =
          'Necesito permiso del micrófono. Concédelo y vuelve a '
          'activarla.';
      subColor = MatixColors.red;
    } else if (fase == FaseWakeWord.pausadoPorVoz) {
      subtitulo =
          'En pausa mientras usas el modo de voz. Vuelve sola al '
          'terminar.';
    } else if (_bgActivo) {
      // Con "segundo plano" ON el motor es el servicio NATIVO (fg + bg). El
      // readout de score vive en su notificación persistente, no aquí.
      subtitulo =
          'Escuchando en segundo plano (servicio nativo). El score y el '
          'umbral aparecen en la notificación "Matix está escuchando".';
      subColor = MatixColors.green;
    } else {
      // Mostramos el score en vivo y el umbral activo: así se ve qué tan cerca
      // está de disparar (diagnóstico sin depender de logcat, que el Honor
      // filtra).
      final maxS = estado.maxScore.toStringAsFixed(2);
      final ultS = estado.ultimoScore.toStringAsFixed(2);
      subtitulo =
          'Escuchando · score máx $maxS (ahora $ultS) · '
          'umbral ${_umbral.toStringAsFixed(2)}.';
      subColor = MatixColors.green;
    }

    return Container(
      margin: const EdgeInsets.fromLTRB(16, 4, 16, 4),
      padding: const EdgeInsets.fromLTRB(14, 4, 8, 8),
      decoration: BoxDecoration(
        color: MatixColors.card,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Icon(Icons.graphic_eq, color: MatixColors.accent, size: 22),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: EdgeInsets.only(top: 6),
                      child: Text(
                        'Palabra de activación',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: MatixColors.text,
                        ),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Text(
                        subtitulo,
                        style: TextStyle(fontSize: 12, color: subColor),
                      ),
                    ),
                  ],
                ),
              ),
              Switch(value: _activo, onChanged: _cargando ? null : _cambiar),
            ],
          ),
          // Sensibilidad: slider para afinar el umbral en vivo. Visible cuando
          // está encendida. Menos umbral = dispara más fácil (más sensible).
          if (_activo && !_cargando)
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 0, 8, 4),
              child: Row(
                children: [
                  Icon(Icons.tune, color: MatixColors.muted, size: 16),
                  const SizedBox(width: 8),
                  Text(
                    'Umbral ${_umbral.toStringAsFixed(2)}',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: MatixColors.text,
                    ),
                  ),
                  Expanded(
                    child: Slider(
                      value: _umbral.clamp(0.10, 0.70),
                      min: 0.10,
                      max: 0.70,
                      divisions: 12,
                      label: _umbral.toStringAsFixed(2),
                      onChanged: _cambiarUmbral,
                    ),
                  ),
                ],
              ),
            ),
          // Toggle SEPARADO: escuchar también en segundo plano / pantalla
          // apagada (foreground service nativo). Opt-in por batería.
          if (!_cargando)
            Padding(
              padding: const EdgeInsets.fromLTRB(2, 0, 0, 2),
              child: Row(
                children: [
                  Icon(
                    Icons.nights_stay_outlined,
                    color: MatixColors.muted,
                    size: 18,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'Escuchar en segundo plano\n(app cerrada / pantalla '
                      'apagada · mismo umbral · más batería)',
                      style: TextStyle(fontSize: 12, color: MatixColors.muted),
                    ),
                  ),
                  Switch(
                    value: _bgActivo,
                    onChanged: _cargando ? null : _cambiarBg,
                  ),
                ],
              ),
            ),
          // Toggle: responder con OVERLAY flotante encima de otra app (en vez
          // de abrir Matix completo). Solo con "segundo plano" activo (es ahí
          // donde el wake puede dispararse con otra app adelante).
          if (!_cargando && _bgActivo)
            Padding(
              padding: const EdgeInsets.fromLTRB(2, 0, 0, 2),
              child: Row(
                children: [
                  Icon(
                    Icons.picture_in_picture_alt_outlined,
                    color: MatixColors.muted,
                    size: 18,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'Responder en ventanita flotante\n(sobre el juego, sin '
                      'abrir Matix completo · necesita "mostrar sobre otras '
                      'apps")',
                      style: TextStyle(fontSize: 12, color: MatixColors.muted),
                    ),
                  ),
                  Switch(
                    value: _overlayVoz,
                    onChanged: _cargando ? null : _cambiarOverlay,
                  ),
                ],
              ),
            ),
          // Entrenar el wake word con la voz real del usuario. Mejora la
          // detección muchísimo (el modelo base es de voces sintéticas).
          Divider(color: MatixColors.hairline, height: 16),
          InkWell(
            borderRadius: BorderRadius.circular(8),
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<bool>(
                builder: (_) => const EntrenarVozScreen(),
              ),
            ),
            child: Padding(
              padding: EdgeInsets.symmetric(vertical: 8, horizontal: 2),
              child: Row(
                children: [
                  Icon(
                    Icons.record_voice_over_outlined,
                    color: MatixColors.purple,
                    size: 18,
                  ),
                  SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'Entrenar mi voz\n(graba "oye matix" para que te reconozca '
                      'mejor)',
                      style: TextStyle(fontSize: 12, color: MatixColors.muted),
                    ),
                  ),
                  Icon(Icons.chevron_right, color: MatixColors.muted, size: 20),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Auto-actualización (Capa Infra · post-Firebase) ────────────────

/// Card diagnóstica de versión: muestra build instalado, build
/// disponible (cuando se pudo consultar), y estado claro con el
/// detalle del error si lo hubo.
///
/// Diseñado para no ser caja negra: si algo va mal, quieres saber
/// si fue red, auth, parseo, o build local sin inyectar. Muestra
/// las tres líneas — instalado · disponible · estado — siempre
/// que sea posible, en vez de un mensaje único ambiguo.
class _BuscarActualizacionTile extends ConsumerWidget {
  const _BuscarActualizacionTile();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final estado = ref.watch(updateCheckProvider);
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 4, 16, 4),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: MatixColors.card,
        borderRadius: BorderRadius.circular(12),
      ),
      child: estado.when(
        loading: () => const _DiagnosticoLoading(),
        error: (e, _) => _DiagnosticoFila(
          buildLocal: MatixConfig.buildNumber,
          buildRemoto: null,
          estadoLabel: 'No pude revisar',
          estadoColor: MatixColors.red,
          detalle: explicarError(e),
          onReintentar: () => ref.invalidate(updateCheckProvider),
        ),
        data: (result) {
          if (result is HayActualizacion) {
            return _DiagnosticoFila(
              buildLocal: result.buildLocal,
              buildRemoto: result.info.buildNumber,
              estadoLabel:
                  'Hay actualización · versión ${result.info.buildNumber} (${result.info.version})',
              estadoColor: MatixColors.accent,
              detalle: result.info.notas,
              ctaLabel: 'Descargar e instalar',
              ctaIcon: Icons.system_update_alt,
              onCta: () => mostrarUpdateDialog(
                context,
                info: result.info,
                buildLocal: result.buildLocal,
              ),
              onReintentar: () => ref.invalidate(updateCheckProvider),
            );
          }
          if (result is Actualizado) {
            return _DiagnosticoFila(
              buildLocal: result.buildLocal,
              buildRemoto: result.buildRemoto,
              estadoLabel: 'Al día',
              estadoColor: MatixColors.green,
              detalle: result.buildRemoto == null
                  ? 'El servidor todavía no publicó ninguna versión.'
                  : null,
              onReintentar: () => ref.invalidate(updateCheckProvider),
            );
          }
          if (result is ChequeoFallido) {
            return _DiagnosticoFila(
              buildLocal: result.buildLocal,
              buildRemoto: null,
              estadoLabel: _labelDeRazon(result.razon),
              estadoColor: _colorDeRazon(result.razon),
              detalle: result.detalle,
              onReintentar: () => ref.invalidate(updateCheckProvider),
            );
          }
          return const SizedBox.shrink();
        },
      ),
    );
  }

  String _labelDeRazon(RazonFallo r) => switch (r) {
    RazonFallo.sinRed => 'Sin conexión con el servidor',
    RazonFallo.authInvalida => 'Error de autenticación',
    RazonFallo.errorServidor => 'El servidor devolvió error',
    RazonFallo.parseo => 'Respuesta inesperada del servidor',
    RazonFallo.buildLocalAusente => 'Build local no inyectado',
    RazonFallo.sinConfig => 'App compilada sin configuración',
    RazonFallo.otro => 'Falló el chequeo',
  };

  Color _colorDeRazon(RazonFallo r) => switch (r) {
    RazonFallo.sinRed => MatixColors.amber,
    RazonFallo.authInvalida => MatixColors.red,
    RazonFallo.errorServidor => MatixColors.red,
    RazonFallo.parseo => MatixColors.red,
    RazonFallo.buildLocalAusente => MatixColors.amber,
    RazonFallo.sinConfig => MatixColors.amber,
    RazonFallo.otro => MatixColors.amber,
  };
}

class _DiagnosticoLoading extends StatelessWidget {
  const _DiagnosticoLoading();
  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        const SizedBox(
          width: 120,
          child: Esqueleto(filas: 1, alto: 16, dentro: true),
        ),
        const SizedBox(width: 12),
        Text(
          'Chequeando versión…',
          style: TextStyle(fontSize: 14, color: MatixColors.text),
        ),
      ],
    );
  }
}

class _DiagnosticoFila extends StatelessWidget {
  const _DiagnosticoFila({
    required this.buildLocal,
    required this.buildRemoto,
    required this.estadoLabel,
    required this.estadoColor,
    required this.onReintentar,
    this.detalle,
    this.ctaLabel,
    this.ctaIcon,
    this.onCta,
  });

  final int buildLocal;
  final int? buildRemoto;
  final String estadoLabel;
  final Color estadoColor;
  final String? detalle;
  final String? ctaLabel;
  final IconData? ctaIcon;
  final VoidCallback? onCta;
  final VoidCallback onReintentar;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(Icons.system_update_alt, color: MatixColors.accent, size: 20),
            const SizedBox(width: 10),
            Text(
              'Versión',
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: MatixColors.text,
              ),
            ),
            const Spacer(),
            IconButton(
              tooltip: 'Reintentar',
              icon: const Icon(Icons.refresh, size: 18),
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
              onPressed: onReintentar,
            ),
          ],
        ),
        const SizedBox(height: 6),
        _linea(
          'Instalado',
          buildLocal == 0
              ? 'versión 0 (compilada en local)'
              : 'versión $buildLocal',
          color: buildLocal == 0 ? MatixColors.muted : MatixColors.text,
        ),
        const SizedBox(height: 2),
        _linea(
          'Disponible',
          buildRemoto == null ? '—' : 'versión $buildRemoto',
          color: buildRemoto == null ? MatixColors.muted : MatixColors.text,
        ),
        const SizedBox(height: 6),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          decoration: BoxDecoration(
            color: estadoColor.withValues(alpha: 0.12),
            border: Border.all(color: estadoColor.withValues(alpha: 0.4)),
            borderRadius: BorderRadius.circular(6),
          ),
          child: Text(
            estadoLabel,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: estadoColor,
            ),
          ),
        ),
        if (detalle != null && detalle!.isNotEmpty) ...[
          const SizedBox(height: 6),
          Text(
            detalle!,
            style: TextStyle(
              fontSize: 11.5,
              color: MatixColors.muted,
              height: 1.35,
            ),
          ),
        ],
        if (ctaLabel != null && onCta != null) ...[
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: onCta,
              icon: Icon(ctaIcon ?? Icons.download_rounded, size: 18),
              label: Text(ctaLabel!),
              style: MatixButtonStyles.primarioCompacto,
            ),
          ),
        ],
      ],
    );
  }

  Widget _linea(String etiqueta, String valor, {required Color color}) {
    return Row(
      children: [
        SizedBox(
          width: 80,
          child: Text(
            etiqueta,
            style: TextStyle(fontSize: 12, color: MatixColors.muted),
          ),
        ),
        Text(
          valor,
          style: TextStyle(
            fontSize: 12.5,
            color: color,
            fontFamily: 'monospace',
          ),
        ),
      ],
    );
  }
}

/// Disponibilidad POR DÍA (Fase 3): cuándo estás libre cada día de la
/// semana. Matix solo planifica en estos huecos, respetando tus eventos
/// y las horas de silencio. Lo consume el planificador del día hoy y el
/// de sesiones (Fase 4) mañana.
class _DisponibilidadTile extends ConsumerWidget {
  const _DisponibilidadTile();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final disp = ref.watch(disponibilidadProvider);
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 4, 16, 4),
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
      decoration: BoxDecoration(
        color: MatixColors.card,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Disponibilidad por día',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: MatixColors.text,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            'Cuándo estás libre. Lo atrasado se mueve solo dentro de estas '
            'horas, sin pisar tus eventos ni tus clases.',
            style: TextStyle(fontSize: 12, color: MatixColors.muted),
          ),
          const SizedBox(height: 6),
          for (var d = 1; d <= 7; d++)
            _FilaDisponibilidad(weekday: d, dia: disp.diaDe(d)),
        ],
      ),
    );
  }
}

class _FilaDisponibilidad extends ConsumerWidget {
  const _FilaDisponibilidad({required this.weekday, required this.dia});
  final int weekday;
  final DisponibilidadDia dia;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ctrl = ref.read(disponibilidadProvider.notifier);
    String hh(int h) => '${h.toString().padLeft(2, '0')}:00';

    Future<void> elegir(bool inicio) async {
      final picked = await showTimePicker(
        context: context,
        initialTime: TimeOfDay(hour: inicio ? dia.inicio : dia.fin, minute: 0),
        helpText: inicio ? 'Libre desde' : 'Libre hasta',
      );
      if (picked == null) return;
      await ctrl.cambiarDia(
        weekday,
        inicio
            ? dia.copyWith(inicio: picked.hour)
            : dia.copyWith(fin: picked.hour),
      );
    }

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          SizedBox(
            width: 34,
            child: Text(
              nombresDiaCorto[weekday - 1],
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: MatixColors.text,
              ),
            ),
          ),
          Switch(
            value: dia.activo,
            onChanged: (v) => ctrl.cambiarDia(weekday, dia.copyWith(activo: v)),
          ),
          const SizedBox(width: 4),
          if (dia.activo)
            Expanded(
              child: Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => elegir(true),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        visualDensity: VisualDensity.compact,
                      ),
                      child: Text(hh(dia.inicio)),
                    ),
                  ),
                  Padding(
                    padding: EdgeInsets.symmetric(horizontal: 4),
                    child: Text(
                      '–',
                      style: TextStyle(color: MatixColors.muted),
                    ),
                  ),
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => elegir(false),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        visualDensity: VisualDensity.compact,
                      ),
                      child: Text(hh(dia.fin)),
                    ),
                  ),
                ],
              ),
            )
          else
            Expanded(
              child: Text(
                'No disponible',
                style: TextStyle(fontSize: 12.5, color: MatixColors.muted),
              ),
            ),
        ],
      ),
    );
  }
}

/// Selector Claro / Oscuro / Sistema. Claro por defecto.
class _AparienciaTile extends ConsumerWidget {
  const _AparienciaTile();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final actual = ref.watch(modoTemaProvider);
    final ctrl = ref.read(modoTemaProvider.notifier);
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 4, 16, 4),
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(
        color: MatixColors.card,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Cómo se ve Matix',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: MatixColors.text,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            'Sistema sigue el modo de tu teléfono.',
            style: TextStyle(fontSize: 12, color: MatixColors.muted),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final m in ModoTema.values)
                _PildoraIntensidad(
                  texto: m.etiqueta,
                  activo: m == actual,
                  onTap: () => ctrl.cambiar(m),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Píldora seleccionable del dial de intensidad (mismo lenguaje visual que los
/// chips de Matix).
class _PildoraIntensidad extends StatelessWidget {
  const _PildoraIntensidad({
    required this.texto,
    required this.activo,
    required this.onTap,
  });
  final String texto;
  final bool activo;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: activo
          ? MatixColors.accent
          : MatixColors.accent.withValues(alpha: 0.12),
      borderRadius: BorderRadius.circular(99),
      child: InkWell(
        borderRadius: BorderRadius.circular(99),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
          child: Text(
            texto,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: activo ? Colors.white : MatixColors.accent,
            ),
          ),
        ),
      ),
    );
  }
}

// ── Más (rediseño) ───────────────────────────────────────────────────────

/// Más: Tú, Matix, Avisos, Áreas que ves, Cuentas y datos y, aparte,
/// Avanzado (lo técnico, en su propia pantalla).
class MasPrincipal extends ConsumerWidget {
  const MasPrincipal({super.key, required this.onProbar});

  final Future<void> Function() onProbar;

  void _ir(BuildContext context, Widget w) =>
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => w));

  Future<void> _agua(WidgetRef ref, PerfilNutricion p, bool v) async {
    final nuevo = PerfilNutricion.fromJson({
      ...p.toFila(),
      'recordatorio_agua': v,
    });
    await ref.read(nutricionRepoProvider).guardarPerfil(nuevo);
    ref.invalidate(perfilNutricionProvider);
    final n = ref.read(notificacionesServiceProvider);
    if (v) await n.pedirPermisos();
    await aplicarRecordatoriosNutricion(n, nuevo);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final avisos = ref.watch(avisosLocalesProvider);
    final resumenAvisos = [
      if (avisos.manana) 'Mañana ${avisos.horaManana}',
      if (avisos.cierre) 'cierre ${avisos.horaCierre}',
      if (avisos.silencio)
        'silencio ${avisos.silencioDesde} a ${avisos.silencioHasta}',
    ].join(' · ');
    final perfil = ref.watch(perfilNutricionProvider).valueOrNull;
    final ocultas = ref.watch(areasOcultasProvider);
    final uni = ref.watch(universidadActivaProvider);
    final atajos = ref.watch(_numAtajosProvider).valueOrNull;
    final nombre = ref.watch(nombrePerfilProvider).valueOrNull?.trim() ?? '';

    return Scaffold(
      body: FondoMatix(
        color: MatixColors.pink,
        child: SafeArea(
          bottom: false,
          child: ListView(
            padding: EdgeInsets.fromLTRB(
              20,
              24,
              20,
              MatixLayout.scrollBottom(context),
            ),
            children: _escalonar([
              Row(
                children: [
                  const Pulso(child: MatixPersonaje(size: 48)),
                  const SizedBox(width: 12),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Más',
                        style: TextStyle(
                          fontSize: 26,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -0.5,
                          color: MatixColors.text,
                        ),
                      ),
                      Text(
                        nombre.isEmpty
                            ? 'Configura Matix a tu manera'
                            : 'Hola, $nombre. Configura Matix a tu manera',
                        style: TextStyle(
                          fontSize: 13,
                          color: MatixColors.muted,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              const _TituloMas('TÚ'),
              _GrupoMas([
                _FilaMas(
                  titulo: 'Perfil',
                  sub: 'Tu día, tu cuerpo y tu plata',
                  onTap: () => _ir(context, const PerfilScreen()),
                ),
                const _AparienciaTile(),
              ]),
              const _TituloMas('MATIX'),
              _GrupoMas([
                _FilaMas(
                  titulo: 'Atajos',
                  sub: atajos == null || atajos == 0
                      ? 'Frases que le enseñaste'
                      : atajos == 1
                      ? '1 atajo que le enseñaste'
                      : '$atajos atajos que le enseñaste',
                  onTap: () => _ir(context, const AtajosScreen()),
                ),
                _FilaMas(
                  titulo: 'Voz de Matix',
                  sub: 'Voz del teléfono, tono y velocidad',
                  onTap: () => _ir(context, const VozMatixScreen()),
                ),
              ]),
              const _TituloMas('AVISOS'),
              _GrupoMas([
                _FilaMas(
                  titulo: 'Notificaciones',
                  sub: resumenAvisos.isEmpty
                      ? 'Qué te aviso y cuándo'
                      : resumenAvisos,
                  onTap: () => _ir(context, const NotificacionesScreen()),
                ),
                if (perfil != null)
                  _InterruptorMas(
                    titulo: 'Agua cada 2 horas',
                    sub: 'De 10:00 a 19:00',
                    valor: perfil.recordatorioAgua,
                    onCambio: (v) => _agua(ref, perfil, v),
                  ),
                _FilaMas(
                  titulo: 'Probar una notificación',
                  acento: true,
                  onTap: onProbar,
                ),
              ]),
              const _TituloMas('ÁREAS QUE VES'),
              _GrupoMas([
                for (final a in areasConInterruptor)
                  _InterruptorMas(
                    punto: a.fg,
                    titulo: a.etiqueta,
                    sub: _subArea(a),
                    valor: !ocultas.contains(a),
                    onCambio: (v) =>
                        ref.read(areasOcultasProvider.notifier).mostrar(a, v),
                  ),
                _InterruptorMas(
                  punto: MatixColors.muted,
                  titulo: 'Universidad',
                  sub: uni
                      ? 'Cursos, horario y evaluaciones'
                      : 'Terminada. Tus datos quedan guardados',
                  valor: uni,
                  onCambio: (v) => cambiarUniversidad(ref, v),
                ),
              ]),
              const _TituloMas('CUENTAS Y DATOS'),
              _GrupoMas([
                if (MatixConfig.googleVisible) const ConexionGoogleTile(),
                _FilaMas(
                  titulo: 'Papelera',
                  sub: 'Restaura lo que borraste',
                  onTap: () => _ir(context, const PapeleraScreen()),
                ),
                _FilaMas(
                  titulo: 'Exportar mis datos',
                  sub: 'Un archivo con todo lo tuyo',
                  onTap: () => exportarDatos(context, ref),
                ),
                _FilaMas(
                  titulo: 'Ver la bienvenida',
                  sub: 'Qué es Matix, cómo anotar y conversar',
                  onTap: () => _ir(context, const BienvenidaScreen()),
                ),
              ]),
              const SizedBox(height: 14),
              Material(
                color: Colors.transparent,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                  side: BorderSide(color: MatixColors.hairline),
                ),
                child: _FilaMas(
                  titulo: 'Avanzado',
                  sub: 'Diagnóstico de avisos, alarmas exactas, Universidad',
                  onTap: () =>
                      _ir(context, const AjustesScreen(avanzado: true)),
                ),
              ),
              const SizedBox(height: 14),
              Consumer(
                builder: (context, ref, _) => Text(
                  'Matix ${textoVersion(MatixConfig.buildNumber, ref.watch(versionNativaProvider).valueOrNull)} · '
                  '${esAndroid ? 'Android' : 'iPhone'} · hora de Lima',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 12, color: MatixColors.muted),
                ),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

String _subArea(AreaMatix a) => switch (a) {
  AreaMatix.finanzas => 'Cuentas, gastos y pagos',
  AreaMatix.nutricion => 'Comidas, agua y peso',
  AreaMatix.proyectos => 'Tus 3 activos y habilidades',
  AreaMatix.apuntes => 'Notas con etiquetas',
  _ => '',
};

final _numAtajosProvider = FutureProvider.autoDispose<int>(
  (ref) async => (await ref.read(atajosRepoProvider).listar()).length,
);

class _TituloMas extends StatelessWidget {
  const _TituloMas(this.t);
  final String t;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 20, bottom: 8),
    child: Text(
      t,
      style: TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w600,
        letterSpacing: 0.6,
        color: MatixColors.muted,
      ),
    ),
  );
}

class _GrupoMas extends StatelessWidget {
  const _GrupoMas(this.hijos);
  final List<Widget> hijos;
  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(
      color: MatixColors.card,
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: MatixColors.hairline),
      boxShadow: MatixColors.esOscuro
          ? null
          : [
              BoxShadow(
                color: MatixColors.shadowSoft,
                blurRadius: 14,
                offset: const Offset(0, 4),
              ),
            ],
    ),
    clipBehavior: Clip.antiAlias,
    child: Column(
      children: [
        for (var i = 0; i < hijos.length; i++) ...[
          if (i > 0) Divider(height: 1, color: MatixColors.hairline),
          hijos[i],
        ],
      ],
    ),
  );
}

class _FilaMas extends StatelessWidget {
  const _FilaMas({
    required this.titulo,
    this.sub,
    this.onTap,
    this.acento = false,
  });
  final String titulo;
  final String? sub;
  final VoidCallback? onTap;
  final bool acento;
  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  titulo,
                  style: TextStyle(
                    fontSize: acento ? 14 : 15,
                    fontWeight: FontWeight.w600,
                    color: acento ? MatixColors.accent : MatixColors.text,
                  ),
                ),
                if (sub != null)
                  Text(
                    sub!,
                    style: TextStyle(fontSize: 13, color: MatixColors.muted),
                  ),
              ],
            ),
          ),
          if (onTap != null && !acento)
            Icon(Icons.chevron_right, color: MatixColors.muted),
        ],
      ),
    ),
  );
}

class _InterruptorMas extends StatelessWidget {
  const _InterruptorMas({
    required this.titulo,
    required this.sub,
    required this.valor,
    required this.onCambio,
    this.punto,
  });
  final String titulo;
  final String sub;
  final bool valor;
  final ValueChanged<bool> onCambio;
  final Color? punto;
  @override
  Widget build(BuildContext context) => InkWell(
    onTap: () => onCambio(!valor),
    child: Padding(
      padding: const EdgeInsets.fromLTRB(14, 6, 8, 6),
      child: Row(
        children: [
          if (punto != null) ...[
            Container(
              width: 10,
              height: 10,
              decoration: BoxDecoration(color: punto, shape: BoxShape.circle),
            ),
            const SizedBox(width: 12),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  titulo,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: MatixColors.text,
                  ),
                ),
                Text(
                  sub,
                  style: TextStyle(fontSize: 13, color: MatixColors.muted),
                ),
              ],
            ),
          ),
          Switch(value: valor, onChanged: onCambio),
        ],
      ),
    ),
  );
}
