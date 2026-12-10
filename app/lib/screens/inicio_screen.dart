// ignore_for_file: use_null_aware_elements

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../api/matix_client.dart';
import '../core/hub_refresh.dart';
import '../core/urgencia.dart';
import '../features/apuntes/domain/apunte.dart';
import '../features/apuntes/presentation/apuntes_list_screen.dart';
import '../features/apuntes/presentation/editor_apunte_screen.dart';
import '../features/apuntes/providers/apuntes_providers.dart';
import '../features/busqueda/presentation/busqueda_screen.dart';
import '../features/cursos/domain/curso.dart';
import '../features/cursos/domain/sesion_clase.dart';
import '../features/evaluaciones/domain/evaluacion.dart';
import '../features/eventos/providers/eventos_providers.dart';
import '../features/finanzas/domain/movimiento.dart';
import '../features/finanzas/presentation/captura_rapida_finanzas.dart';
import '../features/finanzas/presentation/programados_screen.dart';
import '../features/finanzas/presentation/finanzas_screen.dart';
import '../features/finanzas/presentation/formato_finanzas.dart';
import '../features/finanzas/providers/movimientos_providers.dart';
import '../features/horario/presentation/plan_dia_section.dart';
import '../features/horario/providers/horario_providers.dart';
import '../features/mascota/presentation/presencia_matix.dart';
import '../features/mascota/providers/mascota_providers.dart';
import '../features/matix/data/captura_apunte_repository.dart';
import '../features/matix/data/grabacion_voz_service.dart';
import '../features/matix/data/matix_transcribir_repository.dart';
import '../features/matix/presentation/manos_libres_screen.dart';
import '../features/matix/providers/captura_apunte_providers.dart';
import '../features/nutricion/presentation/nutricion_screen.dart';
import '../features/nutricion/presentation/tarjeta_nutricion_inicio.dart';
import '../features/proyectos/domain/proyecto.dart';
import '../features/proyectos/presentation/detalle_proyecto_screen.dart';
import '../features/proyectos/providers/proyectos_providers.dart';
import '../features/tareas/domain/tarea.dart';
import '../features/tareas/presentation/nueva_tarea_screen.dart';
import '../features/tareas/presentation/revision_vencidas_screen.dart';
import '../features/tareas/domain/vencidas_viejas.dart';
import '../features/tareas/domain/mover_tareas.dart';
import '../features/tareas/presentation/widgets/captura_tarea_rapida.dart';
import '../features/tareas/presentation/widgets/deslizar_tarea.dart';
import '../features/tareas/providers/tareas_providers.dart';
import '../features/universidad/providers/universidad_providers.dart';
import '../theme/matix_colors.dart';
import '../theme/matix_spacing.dart';
import 'ajustes_screen.dart';
import 'universidad_screen.dart';
import '../config.dart';

// ══════════════════════════════════════════════════════════════════
// Lógica pura del tablero (testeable sin red ni widgets).
// ══════════════════════════════════════════════════════════════════

/// Tareas que entran al bloque "Hoy": sin completar y que vencen hoy
/// o ya vencieron. Lo de HOY primero (por hora), después lo vencido (lo más
/// viejo primero), que Inicio muestra aparte como rollover.
///
/// Usa `ahora` para todo el cálculo (en vez de `Tarea.estaVencida`,
/// que lee `DateTime.now()` internamente) para que la función sea
/// determinística en tests.
List<Tarea> tareasDeHoy(List<Tarea> todas, DateTime ahora) {
  // Usa el plazo EFECTIVO (el bloque planificado si lo hay, si no el
  // vencimiento real), así una tarea con bloque para hoy aparece en Hoy.
  bool esHoy(DateTime? d) {
    if (d == null) return false;
    final l = d.toLocal();
    return l.year == ahora.year && l.month == ahora.month && l.day == ahora.day;
  }

  bool vencida(DateTime? d) => d != null && d.isBefore(ahora);

  final out =
      todas
          .where(
            (t) =>
                !t.completada &&
                (esHoy(t.plazoEfectivo) || vencida(t.plazoEfectivo)),
          )
          .toList()
        ..sort((a, b) {
          final av = vencida(a.plazoEfectivo) ? 1 : 0;
          final bv = vencida(b.plazoEfectivo) ? 1 : 0;
          if (av != bv) return av - bv;
          final ae = a.plazoEfectivo;
          final be = b.plazoEfectivo;
          if (ae == null && be == null) return 0;
          if (ae == null) return 1;
          if (be == null) return -1;
          return ae.compareTo(be);
        });
  return out;
}

/// Los `max` apuntes más recientes por fecha de actualización.
List<Apunte> apuntesRecientes(List<Apunte> todos, {int max = 5}) {
  final out = [...todos]
    ..sort((a, b) => b.actualizadoEn.compareTo(a.actualizadoEn));
  return out.take(max).toList();
}

/// Ideas dormidas candidatas a reflote (Capa 7): apuntes GENERALES (sin
/// proyecto, curso ni cuaderno — las ideas sueltas), no archivados, que
/// llevan [dias]+ días sin tocarse. Las más viejas primero; como mucho
/// [max] para no abrumar. `ahora` se pasa para que sea determinística.
///
/// "Sin tocarse" se mide con `actualizadoEn`, que el cerebro bumpea en
/// cada update: por eso "retomar" (que toca el apunte) lo saca de esta
/// lista, y "archivar" (que setea `archivadoEn`) lo saca para siempre.
List<Apunte> ideasParaReflotar(
  List<Apunte> todos,
  DateTime ahora, {
  int dias = 14,
  int max = 3,
}) {
  final umbral = ahora.subtract(Duration(days: dias));
  final out =
      todos
          .where(
            (a) =>
                a.archivadoEn == null &&
                a.proyectoId == null &&
                a.cursoId == null &&
                a.cuadernoId == null &&
                !a.actualizadoEn.isAfter(umbral),
          )
          .toList()
        ..sort((a, b) => a.actualizadoEn.compareTo(b.actualizadoEn));
  return out.take(max).toList();
}

/// Un ítem próximo de Universidad: o una clase recurrente, o una
/// entrega/examen. `cuando` es el instante en que ocurre.
@immutable
class ProximoUni {
  const ProximoUni({
    required this.titulo,
    required this.cuando,
    required this.esClase,
    this.cursoNombre,
    this.tipoLabel,
  });

  final String titulo;
  final DateTime cuando;
  final bool esClase;
  final String? cursoNombre;

  /// Para entregas: "Entrega" / "Examen" / … . Null para clases.
  final String? tipoLabel;
}

/// La próxima clase (barriendo los próximos 14 días) o la próxima
/// entrega futura sin nota — la que ocurra antes. `null` si no hay
/// ninguna de las dos.
ProximoUni? proximoUni(
  List<SesionClase> sesiones,
  List<Curso> cursos,
  List<Evaluacion> evaluaciones,
  DateTime ahora,
) {
  final cursosMap = {for (final c in cursos) c.id: c};

  // Próxima clase: el primer día (de hoy en adelante) que tenga una
  // sesión cuya hora de inicio aún no pasó da la clase más próxima.
  ProximoUni? clase;
  for (var i = 0; i < 14; i++) {
    final dia = DateTime(
      ahora.year,
      ahora.month,
      ahora.day,
    ).add(Duration(days: i));
    for (final s in sesiones) {
      if (!s.ocurreEn(dia)) continue;
      final inicio = s.inicioEn(dia);
      if (!inicio.isAfter(ahora)) continue;
      if (clase == null || inicio.isBefore(clase.cuando)) {
        final curso = cursosMap[s.cursoId];
        clase = ProximoUni(
          titulo: curso?.nombre ?? 'Clase',
          cuando: inicio,
          esClase: true,
          cursoNombre: curso?.nombre,
        );
      }
    }
    if (clase != null) break;
  }

  // Próxima entrega/examen futura y sin nota.
  ProximoUni? entrega;
  for (final e in evaluaciones) {
    if (e.tieneNota) continue;
    if (!e.fecha.isAfter(ahora)) continue;
    if (entrega == null || e.fecha.isBefore(entrega.cuando)) {
      final curso = cursosMap[e.cursoId];
      entrega = ProximoUni(
        titulo: e.titulo,
        cuando: e.fecha,
        esClase: false,
        cursoNombre: curso?.nombre,
        tipoLabel: e.tipo.label,
      );
    }
  }

  if (clase == null) return entrega;
  if (entrega == null) return clase;
  return clase.cuando.isBefore(entrega.cuando) ? clase : entrega;
}

// ══════════════════════════════════════════════════════════════════
// Pantalla
// ══════════════════════════════════════════════════════════════════

class InicioScreen extends ConsumerStatefulWidget {
  const InicioScreen({super.key});

  @override
  ConsumerState<InicioScreen> createState() => _InicioScreenState();
}

class _InicioScreenState extends ConsumerState<InicioScreen> {
  final ScrollController _scroll = ScrollController();
  final GlobalKey _planKey = GlobalKey();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  /// Lleva al bloque "TU DÍA" del Inicio (lo usa la presencia: "Ver mi día").
  void _verMiDia() {
    final c = _planKey.currentContext;
    if (c != null) {
      Scrollable.ensureVisible(
        c,
        duration: const Duration(milliseconds: 400),
        curve: Curves.easeOut,
        alignment: 0.05,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final ahora = DateTime.now();
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 20,
        toolbarHeight: 76,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              DateFormat("EEEE d 'de' MMMM", 'es').format(ahora),
              style: TextStyle(
                fontSize: 12,
                color: MatixColors.muted,
                fontWeight: FontWeight.w500,
              ),
            ),
            Text(
              '${_saludo(ahora)}, Gian Piero',
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w700,
                color: MatixColors.text,
                letterSpacing: -0.5,
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Buscar',
            icon: const Icon(Icons.search),
            onPressed: () => Navigator.of(
              context,
            ).push(MaterialPageRoute(builder: (_) => const BusquedaScreen())),
          ),
          IconButton(
            tooltip: 'Ajustes',
            icon: const Icon(Icons.settings_outlined),
            onPressed: () => Navigator.of(
              context,
            ).push(MaterialPageRoute(builder: (_) => const AjustesScreen())),
          ),
        ],
      ),
      body: Stack(
        children: [
          RefreshIndicator(
            color: MatixColors.accent,
            onRefresh: () async {
              ref.invalidate(proyectosListProvider);
              ref.invalidate(tareasProvider);
              ref.invalidate(eventosProvider);
              ref.invalidate(evaluacionesListProvider);
              ref.invalidate(apuntesListProvider);
              ref.invalidate(sesionesClaseProvider);
              ref.invalidate(cursosListProvider);
              ref.invalidate(movimientosListProvider);
              ref.read(replanActivoProvider.notifier).state = false;
              ref.invalidate(planDiaProvider);
            },
            child: ListView(
              controller: _scroll,
              // Convención única de scroll: nav + safe area + holgura, y el
              // espacio del robot flotante cuando la mascota está activa (para
              // que su tarjeta expandida no tape el último contenido).
              padding: EdgeInsets.fromLTRB(
                0,
                8,
                0,
                MatixLayout.scrollBottom(
                  context,
                  conRobot: ref.watch(mascotaConfigProvider).habilitada,
                ),
              ),
              children: [
                // Despertar, briefing/cierre y el plan del día vivían en el
                // cerebro con IA: sin él se esconden (Matix va sin IA).
                if (MatixConfig.cerebroActivo)
                  _BotonDespertar(onListo: _verMiDia),
                if (MatixConfig.cerebroActivo) const _BotonesRitual(),
                // Lo de hoy primero: pendientes, rollover y crear tarea.
                const _BloqueHoy(),
                const _AccesosSecciones(),
                const _CapturaApunte(),
                if (MatixConfig.cerebroActivo)
                  KeyedSubtree(key: _planKey, child: const PlanDiaSection()),
                const _BloqueFinanzas(),
                const _BloqueNutricion(),
                const _BloqueApuntesRecientes(),
                const _BloqueReflote(),
                const _BloqueProyectosActivos(),
                const _BloqueUniversidad(),
              ],
            ),
          ),
          // Presencia flotante: el robot vivo, siempre al día, abajo en Inicio.
          if (MatixConfig.cerebroActivo) PresenciaMatix(onVerMiDia: _verMiDia),
        ],
      ),
    );
  }

  String _saludo(DateTime h) {
    if (h.hour < 12) return 'Buenos días';
    if (h.hour < 19) return 'Buenas tardes';
    return 'Buenas noches';
  }
}

// ─── Botón "Me acabo de levantar" ───────────────────────────────
//
// 100% DETERMINISTA (sin LLM): registra tu ancla de despertar de HOY
// (sin tocar tu rutina estándar) y materializa las sugerencias del día
// desde esta hora. Las cosas de hoy aparecen AL INSTANTE — distinto de
// "Buenos días", que abre el chat narrado.
class _BotonDespertar extends ConsumerStatefulWidget {
  const _BotonDespertar({required this.onListo});
  final VoidCallback onListo;

  @override
  ConsumerState<_BotonDespertar> createState() => _BotonDespertarState();
}

class _BotonDespertarState extends ConsumerState<_BotonDespertar> {
  bool _cargando = false;

  Future<void> _despertar() async {
    if (_cargando) return;
    setState(() => _cargando = true);
    try {
      // Determinista en el cerebro (sin LLM): setea el ancla de hoy + construye
      // el set. La llamada va con timeout (MatixClient: 10s) y, si falla,
      // termina en el catch con un mensaje honesto — la UI nunca queda girando.
      await ref.read(horarioRepositoryProvider).despertar();
      // Registrado para HOY: el botón se oculta el resto del día (reaparece
      // mañana). Persistente y local, sin depender de la red.
      await ref.read(despertarPrefsProvider).marcar(DateTime.now());
      // El plan de hoy se ve desde AHORA (replan), e invalidamos para refrescar.
      ref.read(replanActivoProvider.notifier).state = true;
      ref.invalidate(planDiaProvider);
      ref.invalidate(despertarHoyProvider);
      // Notis proactivas del día: el cerebro ya conoce el ancla de despertar,
      // así que pedimos las notis (resumen matutino + pre-actividad + nudges)
      // y las metemos al scheduler local. Best-effort: si falla la red, no
      // bloquea el flujo del usuario — solo loggea.
      try {
        await ref.read(notisProactivasServiceProvider).refrescar();
      } catch (_) {}
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text('¡Arriba! Aquí está tu día desde ahora.'),
          ),
        );
      widget.onListo(); // baja a «Tu día»
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(content: Text('No pude armar tu día: $e')));
      }
    } finally {
      if (mounted) setState(() => _cargando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    // Si ya marcaste el despertar HOY, no se muestra el botón (reaparece mañana).
    final yaHoy = ref.watch(despertarHoyProvider).valueOrNull ?? false;
    if (yaHoy) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
      child: Material(
        color: MatixColors.accent.withValues(alpha: 0.16),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: MatixColors.accent.withValues(alpha: 0.5)),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: _cargando ? null : _despertar,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 13, horizontal: 12),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (_cargando)
                  SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: MatixColors.accent,
                    ),
                  )
                else
                  Icon(
                    Icons.bedtime_off_outlined,
                    color: MatixColors.accent,
                    size: 20,
                  ),
                const SizedBox(width: 10),
                Text(
                  _cargando ? 'Armando tu día…' : 'Me acabo de levantar',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: MatixColors.accent,
                    letterSpacing: 0.1,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ─── Botones de ritual: briefing matinal + cierre nocturno ──────
//
// Disparan el modo manos libres con un mensaje seed (el equivalente
// a que el usuario hubiera dicho "buenos días" / "vamos al cierre")
// para que Matix arranque narrando, no escuchando.
//
// Adaptan énfasis visual a la hora del día:
//   - 5:00 a 11:59 → "Buenos días" prominente (gradiente),
//                    "Cierre del día" secundario (outline).
//   - 20:00 a 4:59 → al revés.
//   - El resto del día, ambos secundarios.
class _BotonesRitual extends StatelessWidget {
  const _BotonesRitual();

  @override
  Widget build(BuildContext context) {
    final h = DateTime.now().hour;
    final esMatutino = h >= 5 && h < 12;
    final esNoche = h >= 20 || h < 5;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
      child: Row(
        children: [
          Expanded(
            child: _BotonRitual(
              icono: Icons.wb_sunny_outlined,
              etiqueta: 'Buenos días',
              prominente: esMatutino,
              seed: 'Buenos días, dame el briefing.',
              color: MatixColors.amber,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: _BotonRitual(
              icono: Icons.nightlight_round,
              etiqueta: 'Cierre del día',
              prominente: esNoche,
              seed: 'Hagamos el cierre del día.',
              color: MatixColors.purple,
            ),
          ),
        ],
      ),
    );
  }
}

class _BotonRitual extends StatelessWidget {
  const _BotonRitual({
    required this.icono,
    required this.etiqueta,
    required this.prominente,
    required this.seed,
    required this.color,
  });

  final IconData icono;
  final String etiqueta;
  final bool prominente;
  final String seed;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final fondo = prominente
        ? color.withValues(alpha: 0.18)
        : Colors.transparent;
    final borde = prominente
        ? color.withValues(alpha: 0.55)
        : MatixColors.hairline;
    final colorTexto = prominente ? color : MatixColors.text;
    return Material(
      color: fondo,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: borde),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => ManosLibresScreen(seedMensaje: seed),
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 12),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icono, color: colorTexto, size: 20),
              const SizedBox(width: 10),
              Text(
                etiqueta,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: colorTexto,
                  letterSpacing: 0.1,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─── Captura de apunte: "Anota algo…" ───────────────────────────
//
// Captura sin fricción (principio #1 del hub). Dos puertas de entrada:
//
// 1. Texto: lo que escribes se vuelve el título de un apunte general
//    (sin curso). El modelo admite apuntes sin curso, no migra nada.
//
// 2. Voz (Paso C2): tocas el micrófono, dictas, y el cerebro
//    transcribe (Whisper) y guarda el apunte YA CLASIFICADO contra
//    los proyectos/cursos existentes — sin abrir el chat de Matix.
//    El snackbar confirma dónde quedó y deja abrirlo para corregir.
//    Es captura rápida: nada de loop de voz ni TTS.
enum _EstadoCaptura { idle, grabando, procesando }

class _CapturaApunte extends ConsumerStatefulWidget {
  const _CapturaApunte();

  @override
  ConsumerState<_CapturaApunte> createState() => _CapturaApunteState();
}

class _CapturaApunteState extends ConsumerState<_CapturaApunte> {
  final _ctrl = TextEditingController();
  _EstadoCaptura _estado = _EstadoCaptura.idle;

  // Servicios propios (no compartimos el `vozNotifierProvider` del
  // chat: es autoDispose y ambas pantallas viven a la vez en el
  // IndexedStack, así que reusarlo cruzaría estados).
  late final GrabacionVozService _voz;
  late final MatixTranscribirRepository _transcribir;

  @override
  void initState() {
    super.initState();
    _voz = GrabacionVozService();
    _transcribir = MatixTranscribirRepository();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    _voz.dispose();
    _transcribir.close();
    super.dispose();
  }

  // ── Texto: captura clasificada (igual que la voz) ──
  //
  // Pasa el texto por el mismo flujo que la voz (`capturar`): Matix lo
  // clasifica a proyecto/curso/general y el snackbar dice DÓNDE quedó.
  // Si el modelo falla (sin red / sin API key), caemos a un guardado
  // general confiable para no perder la nota — "confiable sobre seamless".
  Future<void> _guardarTexto() async {
    final texto = _ctrl.text.trim();
    if (texto.isEmpty || _estado != _EstadoCaptura.idle) return;
    setState(() => _estado = _EstadoCaptura.procesando);
    try {
      final apunte = await ref.read(capturaApunteRepoProvider).capturar(texto);
      _ctrl.clear();
      // La captura puede crear tarea o apunte → invalidamos el hub completo
      // (tareas + plan + rollover) y, además, la lista de apuntes.
      invalidarHub(ref);
      ref.invalidate(apuntesListProvider);
      if (!mounted) return;
      FocusScope.of(context).unfocus();
      _mostrarGuardado(apunte);
    } catch (_) {
      // Fallback confiable: guardar como general aunque el modelo falle.
      await _guardarTextoGeneral(texto);
    } finally {
      _aIdle();
    }
  }

  /// Plan B cuando la clasificación falla: crea un apunte general directo
  /// (sin modelo) para que la nota nunca se pierda, y avisa dónde quedó.
  Future<void> _guardarTextoGeneral(String texto) async {
    try {
      await ref.read(apuntesRepoProvider).crear(titulo: texto);
      _ctrl.clear();
      ref.invalidate(apuntesListProvider);
      if (!mounted) return;
      FocusScope.of(context).unfocus();
      _mostrar('Guardado como apunte general');
    } on MatixApiException catch (e) {
      _mostrar('No pude guardar: ${e.message}');
    } catch (e) {
      _mostrar('No pude guardar: $e');
    }
  }

  // ── Voz: graba → transcribe → captura clasificada ──
  Future<void> _toggleMic() async {
    if (_estado == _EstadoCaptura.procesando) return;
    if (_estado == _EstadoCaptura.grabando) {
      await _detenerYCapturar();
    } else {
      await _empezarAGrabar();
    }
  }

  Future<void> _empezarAGrabar() async {
    try {
      await _voz.iniciar();
      if (!mounted) return;
      FocusScope.of(context).unfocus();
      setState(() => _estado = _EstadoCaptura.grabando);
    } on PermisoMicDenegado catch (e) {
      _mostrar(
        e.permanente
            ? 'Necesito el micrófono. Concédelo desde los ajustes del '
                  'sistema y vuelve a intentar.'
            : 'Necesito permiso del micrófono para grabar.',
      );
    } catch (e) {
      _mostrar('No pude empezar a grabar: $e');
    }
  }

  Future<void> _detenerYCapturar() async {
    setState(() => _estado = _EstadoCaptura.procesando);

    GrabacionResultado? grab;
    try {
      grab = await _voz.detener();
    } catch (_) {
      grab = null;
    }
    if (grab == null) {
      _aIdle();
      _mostrar('No quedó nada grabado. Intenta de nuevo.');
      return;
    }
    // Tap accidental: audio muy corto. No gastamos Whisper en silencio.
    if (grab.duracion < const Duration(milliseconds: 400)) {
      await _borrar(grab.archivo);
      _aIdle();
      _mostrar('Muy corto. Mantén el micrófono un instante más.');
      return;
    }
    // Diagnóstico: si la grabación salió vacía (el mic no capturó nada,
    // pasa en algunos Android que matan el micro en segundo plano), el
    // archivo pesa casi nada. Lo distinguimos de un fallo de transcripción
    // para que el aviso sea claro y accionable.
    int bytes = 0;
    try {
      bytes = await grab.archivo.length();
    } catch (_) {
      bytes = 0;
    }
    if (bytes < 1024) {
      await _borrar(grab.archivo);
      _aIdle();
      _mostrar(
        'La grabación salió vacía. Revisa el permiso del micrófono '
        'e intenta de nuevo.',
      );
      return;
    }

    // 1) Transcribir.
    final String texto;
    try {
      texto = await _transcribir.transcribir(grab.archivo);
    } on MatixApiException catch (e) {
      _aIdle();
      _mostrar('No pude transcribir: ${e.message}');
      return;
    } catch (e) {
      _aIdle();
      _mostrar('No pude transcribir: $e');
      return;
    } finally {
      await _borrar(grab.archivo);
    }

    // Whisper devuelve vacío si no escuchó voz real → NO creamos un
    // apunte huérfano; mostramos el problema.
    if (texto.trim().isEmpty) {
      _aIdle();
      _mostrar('No te escuché bien. Intenta de nuevo.');
      return;
    }

    // 2) Capturar clasificado (mismo flujo crear_apunte del Paso C).
    try {
      final apunte = await ref
          .read(capturaApunteRepoProvider)
          .capturar(texto.trim());
      // Voz: puede ser tarea o apunte → invalidamos el hub + apuntes.
      invalidarHub(ref);
      ref.invalidate(apuntesListProvider);
      _aIdle();
      _mostrarGuardado(apunte);
    } on MatixApiException catch (e) {
      _aIdle();
      _mostrar('No pude guardar el apunte: ${e.message}');
    } catch (e) {
      _aIdle();
      _mostrar('No pude guardar el apunte: $e');
    }
  }

  Future<void> _borrar(File archivo) async {
    try {
      await archivo.delete();
    } catch (_) {
      // No crítico: los temporales se limpian solos.
    }
  }

  void _aIdle() {
    if (mounted) setState(() => _estado = _EstadoCaptura.idle);
  }

  void _mostrar(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(msg)));
  }

  void _mostrarGuardado(ApunteCapturado a) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(a.destinoLabel),
          action: SnackBarAction(
            label: 'Abrir',
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => EditorApunteScreen(apunteId: a.id),
              ),
            ),
          ),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final grabando = _estado == _EstadoCaptura.grabando;
    final procesando = _estado == _EstadoCaptura.procesando;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 6),
      child: Container(
        decoration: BoxDecoration(
          color: MatixColors.card,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: grabando ? MatixColors.red : MatixColors.hairline,
          ),
        ),
        padding: const EdgeInsets.fromLTRB(14, 0, 4, 0),
        child: Row(
          children: [
            Icon(
              grabando ? Icons.fiber_manual_record : Icons.edit_note,
              color: grabando ? MatixColors.red : MatixColors.muted,
              size: grabando ? 14 : 22,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: TextField(
                controller: _ctrl,
                enabled: _estado == _EstadoCaptura.idle,
                textInputAction: TextInputAction.send,
                onSubmitted: (_) => _guardarTexto(),
                style: TextStyle(color: MatixColors.text, fontSize: 14),
                decoration: InputDecoration(
                  hintText: grabando
                      ? 'Escuchando… toca para terminar'
                      : 'Anota algo…',
                  hintStyle: TextStyle(
                    color: grabando ? MatixColors.red : MatixColors.muted,
                    fontSize: 14,
                  ),
                  border: InputBorder.none,
                  isCollapsed: true,
                  contentPadding: const EdgeInsets.symmetric(vertical: 15),
                ),
              ),
            ),
            if (procesando)
              Padding(
                padding: EdgeInsets.all(12),
                child: SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.2,
                    color: MatixColors.accent,
                  ),
                ),
              )
            else ...[
              // El dictado grababa y transcribía con Whisper. Sin IA se usa
              // el micrófono del teclado del teléfono.
              if (MatixConfig.cerebroActivo)
                IconButton(
                  tooltip: grabando ? 'Terminar y guardar' : 'Dictar apunte',
                  icon: Icon(grabando ? Icons.stop_rounded : Icons.mic_none),
                  color: grabando ? MatixColors.red : MatixColors.muted,
                  onPressed: _toggleMic,
                ),
              if (!grabando)
                IconButton(
                  tooltip: 'Guardar apunte',
                  icon: const Icon(Icons.arrow_upward_rounded),
                  color: MatixColors.accent,
                  onPressed: _guardarTexto,
                ),
            ],
          ],
        ),
      ),
    );
  }
}

// ─── Bloque: Pendientes (tareas de hoy/vencidas) ─────
// El PLAN del día (con eventos, clases, bloques de trabajo y skills colocados
// en el tiempo) vive en la vista «Hoy» de arriba (PlanDiaSection). Esta sección
// es solo la lista de tareas pendientes para hoy o vencidas, para no perderlas
// de vista. Ya no abre el viejo "planificar mi día": hay una sola vista del plan.
class _BloqueHoy extends ConsumerWidget {
  const _BloqueHoy();

  void _nuevaTarea(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: MatixColors.bg,
      builder: (ctx) => Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.of(ctx).viewInsets.bottom + 12,
          top: 12,
        ),
        child: CapturaTareaRapida(
          autofocus: true,
          onCreada: () => Navigator.of(ctx).pop(),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ahora = DateTime.now();
    final tareasAsync = ref.watch(tareasProvider);
    final deHoy = tareasDeHoy(
      tareasAsync.valueOrNull ?? const <Tarea>[],
      ahora,
    );
    bool vencida(Tarea t) => t.plazoEfectivo!.isBefore(ahora);
    // Lo de hoy, aparte de lo que quedó sin hacer (rollover) y de lo viejo
    // (más de un mes), que va en una sola fila para no llenar Inicio.
    final hoy = deHoy.where((t) => !vencida(t)).toList();
    final recientes = vencidasRecientes(deHoy, ahora);
    final viejas = deHoy.where((t) => esVencidaVieja(t, ahora)).length;
    final cargando = !tareasAsync.hasValue;
    final nada = hoy.isEmpty && recientes.isEmpty && viejas == 0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _SectionLabel(
          label: 'Hoy',
          count: hoy.isEmpty ? null : hoy.length,
          accionLabel: '+ Tarea',
          onAccion: () => _nuevaTarea(context),
        ),
        if (cargando && deHoy.isEmpty)
          const _LoaderLinea()
        else if (nada)
          const _EmptyCard(
            'Sin pendientes para hoy. Disfruta el día.',
            icono: Icons.check_circle_outline,
          )
        else ...[
          ...hoy.map(
            (t) => DeslizarTarea(
              tarea: t,
              child: _TareaMini(t: t),
            ),
          ),
          if (recientes.isNotEmpty) _Rollover(tareas: recientes),
          ...recientes.map(
            (t) => DeslizarTarea(
              tarea: t,
              child: _TareaMini(t: t),
            ),
          ),
          if (viejas > 0) _FilaTareasViejas(n: viejas),
        ],
      ],
    );
  }
}

/// Rollover sin cerebro: lo que quedó sin hacer, con "todas a hoy" (con
/// deshacer), "revisar una por una" y el aviso honesto si se arrastra mucho.
class _Rollover extends ConsumerWidget {
  const _Rollover({required this.tareas});
  final List<Tarea> tareas;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final n = tareas.length;
    final aviso = avisoArrastre(tareas);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 3),
      child: Container(
        padding: const EdgeInsets.fromLTRB(14, 12, 8, 6),
        decoration: BoxDecoration(
          color: MatixColors.red.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              n == 1 ? 'Quedó 1 cosa sin hacer' : 'Quedaron $n cosas sin hacer',
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: MatixColors.text,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              aviso ??
                  'Desliza a la derecha para pasarla a hoy, a la izquierda '
                      'para mañana.',
              style: TextStyle(fontSize: 12.5, color: MatixColors.muted),
            ),
            Row(
              children: [
                TextButton(
                  onPressed: () => moverVariasAHoy(context, ref, tareas),
                  child: Text(n == 1 ? 'Pasarla a hoy' : 'Todas a hoy'),
                ),
                TextButton(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => const RevisionVencidasScreen(dias: 0),
                    ),
                  ),
                  child: const Text('Revisar una por una'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Una sola fila para todas las vencidas de hace más de [kDiasVieja] días,
/// en vez de llenar Inicio. Abre la revisión una por una.
class _FilaTareasViejas extends StatelessWidget {
  const _FilaTareasViejas({required this.n});
  final int n;

  @override
  Widget build(BuildContext context) {
    final texto = n == 1
        ? 'Tienes 1 tarea vieja, vencida hace más de un mes. ¿La revisamos?'
        : 'Tienes $n tareas viejas, vencidas hace más de un mes. '
              '¿Las revisamos?';
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 3, 16, 3),
      child: Material(
        color: MatixColors.card,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute(builder: (_) => const RevisionVencidasScreen()),
          ),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                Icon(Icons.history, size: 20, color: MatixColors.red),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    texto,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: MatixColors.text,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  'Revisar',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: MatixColors.accent,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _TareaMini extends ConsumerWidget {
  const _TareaMini({required this.t});
  final Tarea t;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final repo = ref.read(tareasRepositoryProvider);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 3, 16, 3),
      child: Material(
        color: MatixColors.card,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute(builder: (_) => NuevaTareaScreen(tareaId: t.id)),
          ),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                GestureDetector(
                  onTap: () async {
                    await repo.marcarCompletada(t.id, completada: true);
                    ref.invalidate(tareasProvider);
                  },
                  child: Container(
                    width: 20,
                    height: 20,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: MatixColors.tinte.withValues(alpha: 0.18),
                        width: 1.6,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    t.titulo,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: MatixColors.text,
                    ),
                  ),
                ),
                // Cuenta regresiva viva + escala de color por cercanía.
                // Usa el plazo efectivo (bloque planificado o vencimiento).
                if (t.plazoEfectivo != null)
                  ContadorUrgencia(objetivo: t.plazoEfectivo!, fondo: true)
                else
                  Text(
                    '—',
                    style: TextStyle(fontSize: 12, color: MatixColors.muted),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ─── Bloque: Apuntes recientes ──────────────────────────────────
class _BloqueApuntesRecientes extends ConsumerWidget {
  const _BloqueApuntesRecientes();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final apuntesAsync = ref.watch(apuntesListProvider);
    final proyectos =
        ref.watch(proyectosListProvider).valueOrNull ?? const <Proyecto>[];
    final cursos = ref.watch(cursosListProvider).valueOrNull ?? const <Curso>[];
    final proyMap = {for (final p in proyectos) p.id: p.nombre};
    final cursoMap = {for (final c in cursos) c.id: c.nombre};

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _SectionLabel(
          label: 'Apuntes recientes',
          accionLabel: 'Ver todos',
          onAccion: () => Navigator.of(
            context,
          ).push(MaterialPageRoute(builder: (_) => const ApuntesListScreen())),
        ),
        apuntesAsync.when(
          loading: () => const _LoaderLinea(),
          error: (_, _) => const _EmptyCard('No pude cargar tus apuntes.'),
          data: (lista) {
            final recientes = apuntesRecientes(lista);
            if (recientes.isEmpty) {
              return const _EmptyCard(
                'Aún no tienes apuntes. Escribe algo arriba para empezar.',
                icono: Icons.notes_outlined,
              );
            }
            return Column(
              children: [
                for (final a in recientes)
                  _ApunteMini(
                    apunte: a,
                    chip: proyMap[a.proyectoId] ?? cursoMap[a.cursoId],
                  ),
              ],
            );
          },
        ),
      ],
    );
  }
}

class _ApunteMini extends StatelessWidget {
  const _ApunteMini({required this.apunte, this.chip});
  final Apunte apunte;
  final String? chip;
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 3, 16, 3),
      child: Material(
        color: MatixColors.card,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => EditorApunteScreen(apunteId: apunte.id),
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        apunte.titulo,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: MatixColors.text,
                        ),
                      ),
                      if (apunte.contenido.trim().isNotEmpty) ...[
                        const SizedBox(height: 3),
                        Text(
                          apunte.contenido,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12,
                            color: MatixColors.muted,
                            height: 1.3,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                if (chip != null) ...[
                  const SizedBox(width: 10),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 120),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: MatixColors.accent.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        chip!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w600,
                          color: MatixColors.accent,
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ─── Bloque: Reflote de ideas dormidas ──────────────────────────
//
// "Ideas que dejaste pausadas": apuntes generales que llevan rato sin
// tocarse. Sección silenciosa — solo aparece si hay candidatas. Cada
// idea se puede retomar (con opción de pasarla a tarea) o archivar (deja
// de reflotarse para siempre).
class _BloqueReflote extends ConsumerWidget {
  const _BloqueReflote();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ideas = ref
        .watch(apuntesListProvider)
        .maybeWhen(
          data: (lista) => ideasParaReflotar(lista, DateTime.now()),
          orElse: () => const <Apunte>[],
        );
    if (ideas.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const _SectionLabel(label: 'Ideas que dejaste pausadas'),
        for (final a in ideas) _IdeaReflote(idea: a),
      ],
    );
  }
}

class _IdeaReflote extends ConsumerWidget {
  const _IdeaReflote({required this.idea});
  final Apunte idea;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final dias = DateTime.now().difference(idea.actualizadoEn).inDays;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 3, 16, 3),
      child: Material(
        color: MatixColors.card,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 8, 4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              InkWell(
                borderRadius: BorderRadius.circular(8),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => EditorApunteScreen(apunteId: idea.id),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      idea.titulo,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: MatixColors.text,
                      ),
                    ),
                    if (idea.contenido.trim().isNotEmpty) ...[
                      const SizedBox(height: 3),
                      Text(
                        idea.contenido,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          color: MatixColors.muted,
                          height: 1.3,
                        ),
                      ),
                    ],
                    const SizedBox(height: 4),
                    Text(
                      dias <= 0
                          ? 'Pausada hace poco'
                          : 'Pausada hace $dias ${dias == 1 ? "día" : "días"}',
                      style: TextStyle(
                        fontSize: 10.5,
                        color: MatixColors.muted,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
              Row(
                children: [
                  TextButton.icon(
                    onPressed: () => _retomar(context, ref),
                    icon: const Icon(Icons.refresh, size: 16),
                    label: const Text('Retomar'),
                    style: TextButton.styleFrom(
                      foregroundColor: MatixColors.accent,
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      minimumSize: const Size(0, 36),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                  ),
                  const Spacer(),
                  TextButton.icon(
                    onPressed: () => _archivar(context, ref),
                    icon: const Icon(Icons.inventory_2_outlined, size: 16),
                    label: const Text('Archivar'),
                    style: TextButton.styleFrom(
                      foregroundColor: MatixColors.muted,
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      minimumSize: const Size(0, 36),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// "Retomar": abre una hoja con la opción de convertir en tarea o solo
  /// quitarla del reflote. Ambas marcan el apunte como tocado.
  Future<void> _retomar(BuildContext context, WidgetRef ref) async {
    final opcion = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: MatixColors.card,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 12),
            ListTile(
              leading: Icon(
                Icons.checklist_outlined,
                color: MatixColors.accent,
              ),
              title: const Text('Convertir en tarea'),
              subtitle: const Text('La paso a tu lista de tareas'),
              onTap: () => Navigator.pop(ctx, 'tarea'),
            ),
            ListTile(
              leading: Icon(
                Icons.check_circle_outline,
                color: MatixColors.accent,
              ),
              title: const Text('Solo quitarla del reflote'),
              subtitle: const Text(
                'La marco como vista; vuelve si la dejas '
                'dormir otra vez',
              ),
              onTap: () => Navigator.pop(ctx, 'tocar'),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (opcion == null || !context.mounted) return;
    if (opcion == 'tarea') {
      await _convertirEnTarea(context, ref);
    } else {
      await _soloRetomar(context, ref);
    }
  }

  Future<void> _soloRetomar(BuildContext context, WidgetRef ref) async {
    try {
      await ref.read(apuntesRepoProvider).retomar(idea.id);
      ref.invalidate(apuntesListProvider);
      if (context.mounted) {
        _mostrar(context, 'Listo, la quitamos del reflote por ahora.');
      }
    } catch (e) {
      if (context.mounted) _mostrar(context, 'No pude retomarla: $e');
    }
  }

  Future<void> _convertirEnTarea(BuildContext context, WidgetRef ref) async {
    try {
      final tarea = await ref
          .read(tareasRepositoryProvider)
          .crear(titulo: idea.titulo);
      // Convertir cuenta como retomar: la idea sale del reflote.
      await ref.read(apuntesRepoProvider).retomar(idea.id);
      ref.invalidate(tareasProvider);
      ref.invalidate(apuntesListProvider);
      if (!context.mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: const Text('Tarea creada.'),
            action: SnackBarAction(
              label: 'Editar',
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => NuevaTareaScreen(tareaId: tarea.id),
                ),
              ),
            ),
          ),
        );
    } catch (e) {
      if (context.mounted) _mostrar(context, 'No pude crear la tarea: $e');
    }
  }

  Future<void> _archivar(BuildContext context, WidgetRef ref) async {
    try {
      await ref.read(apuntesRepoProvider).archivar(idea.id);
      ref.invalidate(apuntesListProvider);
      if (context.mounted) {
        _mostrar(context, 'Archivada. No volverá a aparecer.');
      }
    } catch (e) {
      if (context.mounted) _mostrar(context, 'No pude archivar: $e');
    }
  }

  void _mostrar(BuildContext context, String mensaje) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(mensaje)));
  }
}

// ─── Bloque: Proyectos activos (máx 3) ──────────────────────────
class _BloqueProyectosActivos extends ConsumerWidget {
  const _BloqueProyectosActivos();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final proysAsync = ref.watch(proyectosListProvider);
    final tareas = ref.watch(tareasProvider).valueOrNull ?? const <Tarea>[];
    final tareaTitulo = {for (final t in tareas) t.id: t.titulo};

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const _SectionLabel(label: 'Proyectos activos'),
        proysAsync.when(
          loading: () => const _LoaderLinea(),
          error: (_, _) => const _EmptyCard('No pude cargar tus proyectos.'),
          data: (lista) {
            final activos =
                lista.where((p) => p.estado == EstadoProyecto.activo).toList()
                  ..sort(
                    (a, b) => (a.prioridad ?? 99).compareTo(b.prioridad ?? 99),
                  );
            final top = activos.take(3).toList();
            if (top.isEmpty) {
              return const _EmptyCard(
                'Sin proyectos activos. Crea uno desde la pestaña Proyectos.',
                icono: Icons.flag_outlined,
              );
            }
            return SizedBox(
              height: 132,
              child: ListView.builder(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                itemCount: top.length,
                itemBuilder: (_, i) {
                  final p = top[i];
                  final proxima = p.tareaSiguienteId == null
                      ? null
                      : tareaTitulo[p.tareaSiguienteId];
                  return _ProyectoMini(p: p, proximaAccion: proxima);
                },
              ),
            );
          },
        ),
      ],
    );
  }
}

class _ProyectoMini extends StatelessWidget {
  const _ProyectoMini({required this.p, this.proximaAccion});
  final Proyecto p;
  final String? proximaAccion;
  @override
  Widget build(BuildContext context) {
    final calorColor = p.enRiesgo ? MatixColors.red : MatixColors.green;
    return GestureDetector(
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => DetalleProyectoScreen(proyectoId: p.id),
        ),
      ),
      child: Container(
        width: 220,
        margin: const EdgeInsets.only(right: 10),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: MatixColors.card,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: MatixColors.accent.withValues(alpha: 0.35)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 22,
                  height: 22,
                  decoration: BoxDecoration(
                    color: MatixColors.accent.withValues(alpha: 0.18),
                    border: Border.all(
                      color: MatixColors.accent.withValues(alpha: 0.45),
                    ),
                    borderRadius: BorderRadius.circular(7),
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    '#${p.prioridad ?? "-"}',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                      color: MatixColors.accent,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    p.nombre,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: MatixColors.text,
                    ),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: calorColor.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    p.enRiesgo
                        ? '${p.etiquetaCalor.toUpperCase()}·RIESGO'
                        : p.etiquetaCalor.toUpperCase(),
                    style: TextStyle(
                      fontSize: 9,
                      fontWeight: FontWeight.w700,
                      color: calorColor,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Expanded(child: _detalle()),
          ],
        ),
      ),
    );
  }

  Widget _detalle() {
    if (proximaAccion != null) {
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: EdgeInsets.only(top: 1),
            child: Icon(
              Icons.arrow_right_alt,
              size: 15,
              color: MatixColors.accent,
            ),
          ),
          const SizedBox(width: 4),
          Expanded(
            child: Text(
              proximaAccion!,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12,
                color: MatixColors.text,
                height: 1.35,
              ),
            ),
          ),
        ],
      );
    }
    if (p.lineaMeta != null && p.lineaMeta!.isNotEmpty) {
      return Text(
        p.lineaMeta!,
        maxLines: 3,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(fontSize: 12, color: MatixColors.muted, height: 1.4),
      );
    }
    return Text(
      'Sin acción siguiente. Tócalo para definirla.',
      maxLines: 3,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        fontSize: 12,
        color: MatixColors.muted.withValues(alpha: 0.8),
        height: 1.4,
        fontStyle: FontStyle.italic,
      ),
    );
  }
}

// ─── Bloque: Universidad (próxima clase o entrega) ──────────────
class _BloqueUniversidad extends ConsumerWidget {
  const _BloqueUniversidad();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sesiones =
        ref.watch(sesionesClaseProvider).valueOrNull ?? const <SesionClase>[];
    final cursos = ref.watch(cursosListProvider).valueOrNull ?? const <Curso>[];
    final evals =
        ref.watch(evaluacionesListProvider).valueOrNull ?? const <Evaluacion>[];
    final prox = proximoUni(sesiones, cursos, evals, DateTime.now());

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _SectionLabel(
          label: 'Universidad',
          accionLabel: 'Abrir',
          onAccion: () => _abrir(context),
        ),
        if (prox == null)
          const _EmptyCard(
            'Sin clases ni entregas próximas.',
            icono: Icons.school_outlined,
          )
        else
          _UniMini(prox: prox, onTap: () => _abrir(context)),
      ],
    );
  }

  void _abrir(BuildContext context) => Navigator.of(
    context,
  ).push(MaterialPageRoute(builder: (_) => const UniversidadScreen()));
}

class _UniMini extends StatelessWidget {
  const _UniMini({required this.prox, required this.onTap});
  final ProximoUni prox;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final fecha = DateFormat(
      "EEE d MMM · HH:mm",
      'es',
    ).format(prox.cuando.toLocal());
    final color = prox.esClase ? MatixColors.teal : MatixColors.accent;
    final etiqueta = prox.esClase
        ? 'CLASE'
        : (prox.tipoLabel ?? 'Entrega').toUpperCase();
    final subtitulo = [
      if (!prox.esClase && prox.cursoNombre != null) prox.cursoNombre!,
      fecha,
    ].join(' · ');
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 3, 16, 3),
      child: Material(
        color: MatixColors.card,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    etiqueta,
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      color: color,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        prox.titulo,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                          color: MatixColors.text,
                        ),
                      ),
                      Text(
                        subtitulo,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11.5,
                          color: MatixColors.muted,
                        ),
                      ),
                    ],
                  ),
                ),
                Icon(Icons.chevron_right, color: MatixColors.muted, size: 18),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ─── Piezas compartidas ─────────────────────────────────────────

/// Tarjeta de Finanzas en Inicio: el balance del mes en curso (ingresos,
/// gastos y balance) que abre la sección completa. Finanzas vive fuera de
/// la barra inferior; este es su punto de entrada (Finanzas-1).
class _BloqueFinanzas extends ConsumerWidget {
  const _BloqueFinanzas();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ahora = DateTime.now();
    final movimientosAsync = ref.watch(movimientosListProvider);

    void abrir() => Navigator.of(
      context,
    ).push(MaterialPageRoute(builder: (_) => const FinanzasScreen()));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _SectionLabel(
          label: 'Finanzas',
          accionLabel: 'Ver todo',
          onAccion: abrir,
        ),
        movimientosAsync.when(
          loading: () => const _LoaderLinea(),
          error: (_, _) => const _EmptyCard('No pude cargar tus finanzas.'),
          data: (lista) {
            final resumen = resumenDeMes(lista, ahora.year, ahora.month);
            return _FinanzasResumenCard(resumen: resumen, onTap: abrir);
          },
        ),
        // Pagos que tocan (bloque C) y registrar un gasto en segundos sin
        // entrar a Finanzas (bloque B).
        const Padding(
          padding: EdgeInsets.fromLTRB(16, 8, 16, 0),
          child: PorPagarCard(),
        ),
        const Padding(
          padding: EdgeInsets.fromLTRB(16, 8, 16, 2),
          child: CapturaRapidaFinanzas(compacta: true),
        ),
      ],
    );
  }
}

/// Tarjeta de Nutrición en Inicio (docs/Nutricion.md, fase N1): kcal,
/// proteína y agua de hoy, con registro y vaso de un toque.
class _BloqueNutricion extends StatelessWidget {
  const _BloqueNutricion();

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _SectionLabel(
          label: 'Nutrición',
          accionLabel: 'Ver todo',
          onAccion: () => Navigator.of(
            context,
          ).push(MaterialPageRoute(builder: (_) => const NutricionScreen())),
        ),
        const TarjetaNutricionInicio(),
      ],
    );
  }
}

class _FinanzasResumenCard extends StatelessWidget {
  const _FinanzasResumenCard({required this.resumen, required this.onTap});
  final ResumenFinanzas resumen;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final balance = resumen.balance;
    final colorBalance = balance >= 0 ? MatixColors.green : MatixColors.red;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 2, 16, 2),
      child: Material(
        color: MatixColors.card,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
                    Text(
                      'Balance del mes',
                      style: TextStyle(fontSize: 12, color: MatixColors.muted),
                    ),
                    const Spacer(),
                    Text(
                      montoSoles(balance),
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                        color: colorBalance,
                        letterSpacing: -0.5,
                      ),
                    ),
                  ],
                ),
                if (resumen.vacio) ...[
                  const SizedBox(height: 6),
                  Text(
                    'Aún no registras movimientos este mes. Toca para empezar.',
                    style: TextStyle(
                      fontSize: 12,
                      color: MatixColors.muted,
                      height: 1.3,
                    ),
                  ),
                ] else ...[
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Icon(
                        Icons.north_east,
                        size: 13,
                        color: MatixColors.green,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        montoSoles(resumen.ingresos),
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: MatixColors.green,
                        ),
                      ),
                      const SizedBox(width: 16),
                      Icon(Icons.south_west, size: 13, color: MatixColors.red),
                      const SizedBox(width: 4),
                      Text(
                        montoSoles(resumen.gastos),
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: MatixColors.red,
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel({
    required this.label,
    this.count,
    this.accionLabel,
    this.onAccion,
  });
  final String label;
  final int? count;
  final String? accionLabel;
  final VoidCallback? onAccion;
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(22, 18, 14, 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.baseline,
        textBaseline: TextBaseline.alphabetic,
        children: [
          Text(
            label.toUpperCase(),
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              letterSpacing: 1.0,
              color: MatixColors.muted,
            ),
          ),
          if (count != null) ...[
            const SizedBox(width: 8),
            Text(
              '$count',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: MatixColors.muted,
              ),
            ),
          ],
          const Spacer(),
          if (accionLabel != null && onAccion != null)
            GestureDetector(
              onTap: onAccion,
              behavior: HitTestBehavior.opaque,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                child: Text(
                  accionLabel!,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: MatixColors.accent,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _LoaderLinea extends StatelessWidget {
  const _LoaderLinea();
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.symmetric(vertical: 18),
      child: Center(
        child: SizedBox(
          width: 22,
          height: 22,
          child: CircularProgressIndicator(
            strokeWidth: 2.4,
            color: MatixColors.accent,
          ),
        ),
      ),
    );
  }
}

class _EmptyCard extends StatelessWidget {
  const _EmptyCard(this.texto, {this.icono});
  final String texto;
  final IconData? icono;
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 2, 16, 2),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: MatixColors.card,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: MatixColors.hairline),
        ),
        child: Row(
          children: [
            if (icono != null) ...[
              Icon(icono, color: MatixColors.muted, size: 18),
              const SizedBox(width: 10),
            ],
            Expanded(
              child: Text(
                texto,
                style: TextStyle(
                  fontSize: 13,
                  color: MatixColors.muted,
                  height: 1.4,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─── Accesos directos a las secciones fuera de la barra ──────────
/// Fila de accesos a Universidad, Finanzas, Nutrición y Apuntes, arriba de
/// todo en Inicio: viven fuera de la barra inferior y, sin esto, solo se
/// llegaba a ellas bajando hasta su tarjeta.
class _AccesosSecciones extends StatelessWidget {
  const _AccesosSecciones();

  @override
  Widget build(BuildContext context) {
    void abrir(Widget pantalla) =>
        Navigator.of(context).push(MaterialPageRoute(builder: (_) => pantalla));
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
      child: Row(
        children: [
          _AccesoSeccion(
            icono: Icons.school_outlined,
            label: 'Universidad',
            onTap: () => abrir(const UniversidadScreen()),
          ),
          _AccesoSeccion(
            icono: Icons.account_balance_wallet_outlined,
            label: 'Finanzas',
            onTap: () => abrir(const FinanzasScreen()),
          ),
          _AccesoSeccion(
            icono: Icons.restaurant_outlined,
            label: 'Nutrición',
            onTap: () => abrir(const NutricionScreen()),
          ),
          _AccesoSeccion(
            icono: Icons.sticky_note_2_outlined,
            label: 'Apuntes',
            onTap: () => abrir(const ApuntesListScreen()),
          ),
        ],
      ),
    );
  }
}

class _AccesoSeccion extends StatelessWidget {
  const _AccesoSeccion({
    required this.icono,
    required this.label,
    required this.onTap,
  });
  final IconData icono;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: Material(
          color: MatixColors.card,
          borderRadius: BorderRadius.circular(14),
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(icono, color: MatixColors.accent, size: 24),
                  const SizedBox(height: 6),
                  Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: MatixColors.text,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
