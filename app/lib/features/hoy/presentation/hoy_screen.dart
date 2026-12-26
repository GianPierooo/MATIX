import 'package:matix/core/formatos.dart';
import '../../../widgets/estados.dart' show Esqueleto;
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/hub_refresh.dart';
import '../../../core/reloj.dart';
import '../../../core/movimiento.dart';
import '../../../core/undo_snackbar.dart';
import '../../../screens/pestana_provider.dart';
import '../../../theme/area_colors.dart';
import '../../../theme/matix_colors.dart';
import '../../../theme/matix_spacing.dart';
import '../../captura/presentation/captura_sheet.dart';
import '../../../widgets/hoja_posponer.dart';
import '../../avisos/presentation/bandeja_screen.dart';
import '../../busqueda/presentation/busqueda_screen.dart';
import '../../cierre/presentation/cierre_dia_screen.dart';
import '../../eventos/domain/evento.dart';
import '../../eventos/providers/eventos_providers.dart';
import '../../finanzas/providers/movimientos_providers.dart';
import '../../nutricion/providers/nutricion_providers.dart';
import '../../proyectos/providers/proyectos_providers.dart';
import '../../tareas/domain/mover_tareas.dart';
import '../../tareas/domain/tarea.dart';
import '../../tareas/presentation/nueva_tarea_screen.dart';
import '../../tareas/presentation/widgets/captura_tarea_rapida.dart';
import '../../tareas/presentation/widgets/deslizar_tarea.dart';
import '../../tareas/providers/tareas_providers.dart';
import '../../perfil/presentation/perfil_screen.dart' show nombrePerfilProvider;
import '../domain/hoy.dart';
import '../../../widgets/refresco_matix.dart';
import '../../../widgets/animados.dart';
import '../../../widgets/tarjeta_matix.dart';
import '../../metas/presentation/mis_porques_screen.dart';
import '../../metas/providers/porques_providers.dart';
import '../../sueno/presentation/tarjeta_recuperar_sueno.dart';
import '../../sueno/application/recuperar_sueno.dart'
    show recuperarSuenoProvider;
import '../../metas/presentation/tarjetas_metas.dart';
import '../providers/avisos_hoy_providers.dart';
import '../../agenda/providers/avisos_agenda_providers.dart';
import '../../tareas/providers/avisos_hoy_tareas.dart';
import '../domain/animo_matix.dart';
import 'hoy_bloques.dart';
import 'matix_hoy.dart';
import '../../../widgets/chat_pronto.dart';

/// Hoy simple: ¿qué hago ahora? Saludo, la tarjeta AHORA con Hecho y
/// Después, lo que queda para luego hoy, cuánto gastaste y comiste, lo
/// atrasado plegado, lo pendiente por área (solo si hay algo), de noche el
/// cierre del día, y abajo la barra "Anota algo" siempre a mano.
class HoyScreen extends ConsumerStatefulWidget {
  const HoyScreen({super.key});

  /// Máximo de tareas de hoy a la vista; el resto, en "Ver todas".
  static const maxTareas = 5;

  @override
  ConsumerState<HoyScreen> createState() => _HoyScreenState();
}

class _HoyScreenState extends ConsumerState<HoyScreen> {
  /// El tramo con el que se pinta el orden. Cambia solo con la pantalla
  /// quieta (ver [tramoSinSaltos]).
  TramoDia? _tramo;
  int _dedos = 0;

  /// Corre desde el último toque; mientras corre, "tocó hace poco".
  Timer? _quieto;

  @override
  void dispose() {
    _quieto?.cancel();
    super.dispose();
  }

  void _toque(int delta) {
    _dedos = (_dedos + delta).clamp(0, 10);
    _quieto?.cancel();
    // Al cumplirse, se repinta: si el tramo esperaba, cambia ahora.
    _quieto = Timer(kQuietoParaReordenar, () {
      if (mounted && _tramo != tramoDe(ref.read(relojMinutoProvider))) {
        setState(() {});
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    // La hora avanza sola (antes quedaba congelada en la de apertura).
    final ahora = ref.watch(relojMinutoProvider);
    // Los avisos que dicen "en 20 min" o "atrasada" se recalculan con la
    // hora (sus datos ya están en memoria: no vuelve a pedir nada).
    ref.listen(relojMinutoProvider, (_, _) {
      ref.invalidate(avisosHoyAgendaProvider);
      ref.invalidate(avisosHoyTareasProvider);
    });
    final nuevo = tramoDe(ahora);
    final tramo = _tramo == null
        ? nuevo
        : tramoSinSaltos(
            actual: _tramo!,
            nuevo: nuevo,
            tocando: _dedos > 0,
            tocoHacePoco: _quieto?.isActive ?? false,
          );
    _tramo = tramo;
    final abajo = MatixLayout.scrollBottom(context);
    // El evento de la tarjeta AHORA no se repite en "Lo importante hoy".
    final eventoAhora = _siguiente(ref, ahora)?.evento?.id;
    Widget bloque(BloqueHoy b) => switch (b) {
      BloqueHoy.importante => LoImportanteHoy(sinEvento: eventoAhora),
      BloqueHoy.ahora => const _TarjetaAhora(),
      BloqueHoy.sueno => const _RecuperarSueno(),
      BloqueHoy.tareas => const _TareasDeHoy(),
      BloqueHoy.numeros => const TuDiaEnNumeros(),
      BloqueHoy.metas => const Padding(
        padding: EdgeInsets.only(bottom: 16),
        child: TarjetaTusMetas(),
      ),
      BloqueHoy.cierre => const _CierreDelDia(),
    };
    return Scaffold(
      body: FondoMatix(
        color: MatixColors.purple,
        child: SafeArea(
          bottom: false,
          child: Stack(
            children: [
              RefrescoMatix(
                onRefresh: () async {
                  ref.invalidate(tareasProvider);
                  ref.invalidate(eventosProvider);
                  ref.invalidate(programadosProvider);
                  ref.invalidate(proyectosListProvider);
                  ref.invalidate(resumenDiaProvider(hoyLima()));
                  ref.invalidate(movimientosListProvider);
                  ref.invalidate(avisosHoyProvider);
                },
                // Cuenta los dedos en pantalla: con alguien tocando o
                // desplazando, el orden no cambia.
                child: Listener(
                  onPointerDown: (_) => _toque(1),
                  onPointerUp: (_) => _toque(-1),
                  onPointerCancel: (_) => _toque(-1),
                  onPointerSignal: (_) => _toque(0),
                  child: ListView(
                    padding: EdgeInsets.fromLTRB(20, 12, 20, abajo + 64),
                    children: [
                      _Cabecera(ahora: ahora),
                      const SizedBox(height: 16),
                      // El orden cambia con el momento del día
                      // ([ordenHoy]); cada bloque aparece solo si tiene
                      // algo. Con clave: al reordenarse conserva su estado.
                      for (final (i, b) in ordenHoy(tramo).indexed)
                        Aparecer(key: ValueKey(b), orden: i, child: bloque(b)),
                    ],
                  ),
                ),
              ),
              Positioned(
                left: 16,
                right: 16,
                // Justo encima de la barra (con el indicador del iPhone) y
                // del círculo de Matix que sobresale.
                bottom:
                    MatixLayout.altoBarra(context) +
                    MatixLayout.salienteMatix +
                    6,
                child: _BarraAnota(onTap: () => abrirCaptura(context)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// La tarjeta de SUEÑO para recuperar sueño, debajo de AHORA. Sin
/// sugerencia no ocupa lugar (ni el espacio de abajo).
class _RecuperarSueno extends ConsumerWidget {
  const _RecuperarSueno();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (ref.watch(recuperarSuenoProvider).valueOrNull == null) {
      return const SizedBox.shrink();
    }
    return const Padding(
      padding: EdgeInsets.only(bottom: 16),
      child: TarjetaRecuperarSueno(),
    );
  }
}

/// Lo que va en la tarjeta AHORA (evento o tarea con hora), o null.
Siguiente? _siguiente(WidgetRef ref, DateTime ahora) {
  final tareas = ref.watch(tareasProvider).valueOrNull ?? const <Tarea>[];
  return siguienteDeHoy(_eventosHoy(ref), tareasParaHoy(tareas, ahora), ahora);
}

/// Eventos de hoy (Lima) como lista; vacía mientras carga.
List<Evento> _eventosHoy(WidgetRef ref) {
  final l = pared(ref.watch(relojMinutoProvider));
  return ref
          .watch(eventosDelDiaProvider(DateTime(l.year, l.month, l.day)))
          .valueOrNull ??
      const <Evento>[];
}

class _Cabecera extends ConsumerWidget {
  const _Cabecera({required this.ahora});
  final DateTime ahora;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tareas = ref.watch(tareasProvider).valueOrNull;
    final nombre = ref.watch(nombrePerfilProvider).valueOrNull?.trim() ?? '';
    // Cerraste lo último de hoy: fiesta (una vez, al pasar de 1 a 0).
    ref.listen(tareasProvider, (antes, ahoraT) {
      final a = antes?.valueOrNull;
      final b = ahoraT.valueOrNull;
      if (a == null || b == null) return;
      final t = DateTime.now();
      if (tareasParaHoy(a, t).isNotEmpty &&
          tareasParaHoy(b, t).isEmpty &&
          completadasHoy(b, t) > completadasHoy(a, t)) {
        celebrar(context, texto: 'Todo lo de hoy, listo');
      }
    });
    final hayAvisos =
        (ref.watch(avisosHoyProvider).valueOrNull ?? const []).isNotEmpty;
    // Matix protagonista: su ánimo y sus frases salen de tu día; tu porqué
    // del día es una frase más (antes era la tarjeta "Para hoy").
    final motivacion = ref.watch(motivacionHoyProvider);
    final todas = tareas ?? const <Tarea>[];
    final estado = estadoMatixHoy(
      ahora: ahora,
      pendientesHoy: tareasParaHoy(todas, ahora),
      hechasHoy: completadasHoy(todas, ahora),
      atrasadas: atrasadas(todas, ahora),
      siguiente: _siguiente(ref, ahora),
    );
    // "Miércoles 23" y debajo "1:28 p. m." (hora de Lima). En una sola línea
    // junto a los botones se cortaba justo en la hora: "Miércoles 23 · 1:…".
    final dia = DateFormat("EEEE d", 'es').format(pared(ahora));
    final estiloFecha = TextStyle(
      fontSize: 13,
      fontWeight: FontWeight.w500,
      color: MatixColors.muted,
    );
    // Arriba la fecha y los botones; debajo, Matix grande con el saludo y
    // una frase útil (antes era un ícono chico junto al saludo).
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      dia[0].toUpperCase() + dia.substring(1),
                      key: const ValueKey('hoy-fecha'),
                      maxLines: 1,
                      softWrap: false,
                      style: estiloFecha.copyWith(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: MatixColors.text,
                      ),
                    ),
                  ),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      horaCorta(ahora),
                      key: const ValueKey('hoy-hora'),
                      maxLines: 1,
                      softWrap: false,
                      style: estiloFecha,
                    ),
                  ),
                ],
              ),
            ),
            ..._botones(context, hayAvisos),
          ],
        ),
        const SizedBox(height: 14),
        MatixHoy(
          saludo: nombre.isEmpty ? saludo(ahora) : '${saludo(ahora)}, $nombre',
          estado: estado,
          hechasHoy: completadasHoy(todas, ahora),
          // Se inclina hacia la tarjeta de AHORA si hay una.
          miraAbajo:
              tareaAhora(_siguiente(ref, ahora), tareasParaHoy(todas, ahora)) !=
              null,
          motivacion: FraseMotivacion(
            etiqueta: motivacion.etiqueta,
            texto: motivacion.texto,
            alAbrir: () => Navigator.of(
              context,
            ).push(rutaDesdeTarjeta(context, const MisPorquesScreen())),
          ),
        ),
      ],
    );
  }

  List<Widget> _botones(BuildContext context, bool hayAvisos) => [
    IconButton.outlined(
      tooltip: 'Buscar',
      style: estiloBotonCabecera(),
      icon: const Icon(Icons.search),
      onPressed: () => Navigator.of(
        context,
      ).push(MaterialPageRoute(builder: (_) => const BusquedaScreen())),
    ),
    const SizedBox(width: 6),
    Badge(
      // Punto si hay avisos de hoy pendientes.
      isLabelVisible: hayAvisos,
      smallSize: 9,
      backgroundColor: MatixColors.red,
      offset: const Offset(-4, 4),
      child: IconButton.outlined(
        tooltip: 'Avisos',
        style: estiloBotonCabecera(),
        icon: const Icon(Icons.notifications_none_rounded),
        onPressed: () => Navigator.of(
          context,
        ).push(MaterialPageRoute(builder: (_) => const BandejaAvisosScreen())),
      ),
    ),
    const SizedBox(width: 6),
    const BotonChatPronto(),
  ];
}

/// Tarjeta AHORA: lo que toca, con Hecho y Después de un toque. Si es un
/// evento, solo lo muestra (tocar abre la Agenda).
class _TarjetaAhora extends ConsumerWidget {
  const _TarjetaAhora();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ahora = ref.watch(relojMinutoProvider);
    final tareas = ref.watch(tareasProvider).valueOrNull ?? const <Tarea>[];
    final hoy = tareasParaHoy(tareas, ahora);
    final s = siguienteDeHoy(_eventosHoy(ref), hoy, ahora);
    final tarea = tareaAhora(s, hoy);
    if (s == null && tarea == null) return const SizedBox.shrink();
    final enCurso = s?.enCurso(ahora) ?? true;
    final titulo = s?.titulo ?? tarea!.titulo;
    final sub = s == null
        ? 'Cuando puedas hoy'
        : '${s.franja} · ${s.cuanto(ahora)}';
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: DecoratedBox(
        // Degradado morado con brillo arriba a la izquierda y sombra del
        // mismo tono: la tarjeta principal del día se siente viva.
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Color(0xFF8466F2),
              MatixColors.moradoFuerte,
              Color(0xFF4F38B8),
            ],
          ),
          boxShadow: [
            BoxShadow(
              // Suave y metida bajo la tarjeta: sin borde de "otra tarjeta".
              color: MatixColors.moradoFuerte.withValues(alpha: 0.26),
              blurRadius: 26,
              spreadRadius: -6,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(20),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () {
              if (tarea != null) {
                Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => NuevaTareaScreen(tareaId: tarea.id),
                  ),
                );
              } else {
                ref.read(pestanaProvider.notifier).state = Pestana.agenda;
              }
            },
            child: Padding(
              padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    enCurso ? 'AHORA' : 'SIGUIENTE',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 0.6,
                      color: Color(0xE6FFFFFF),
                    ),
                  ),
                  const SizedBox(height: 6),
                  AnimatedSwitcher(
                    duration: duracionMov(context, MovMatix.media),
                    child: Text(
                      titulo,
                      key: ValueKey(titulo),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 21,
                        fontWeight: FontWeight.w700,
                        height: 1.25,
                        color: Colors.white,
                      ),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    sub,
                    style: const TextStyle(fontSize: 14, color: Colors.white),
                  ),
                  if (tarea != null) ...[
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        Expanded(
                          child: FilledButton.icon(
                            style: FilledButton.styleFrom(
                              backgroundColor: Colors.white,
                              foregroundColor: MatixColors.moradoFuerte,
                              minimumSize: const Size(0, 44),
                            ),
                            icon: const Icon(Icons.check_rounded, size: 18),
                            label: const FittedBox(
                              // Con letra grande en 320 px: se achica en
                              // vez de partirse en dos renglones.
                              fit: BoxFit.scaleDown,
                              child: Text('Hecho', maxLines: 1),
                            ),
                            onPressed: () {
                              Tacto.exito();
                              completarConDeshacer(context, ref, tarea);
                            },
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: OutlinedButton(
                            style: OutlinedButton.styleFrom(
                              foregroundColor: Colors.white,
                              side: const BorderSide(color: Colors.white70),
                              minimumSize: const Size(0, 44),
                            ),
                            onPressed: () =>
                                posponerConHoja(context, ref, tarea),
                            child: const FittedBox(
                              // Con letra grande en 320 px: se achica en
                              // vez de partirse en dos renglones.
                              fit: BoxFit.scaleDown,
                              child: Text('Después', maxLines: 1),
                            ),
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
      ),
    );
  }
}

/// Abre la hoja Posponer y mueve la tarea a la hora elegida, con deshacer.
Future<void> posponerConHoja(
  BuildContext context,
  WidgetRef ref,
  Tarea t,
) async {
  final cuando = await elegirPosponer(context, titulo: t.titulo);
  if (cuando == null || !context.mounted) return;
  final messenger = ScaffoldMessenger.of(context);
  final repo = ref.read(tareasRepositoryProvider);
  try {
    await repo.actualizar(t.id, cambiosPosponerA(t, cuando));
  } catch (_) {
    messenger
      ..clearSnackBars()
      ..showSnackBar(
        const SnackBar(content: Text('No pude moverla. Revisa tu conexión.')),
      );
    return;
  }
  ref.invalidate(tareasProvider);
  if (!context.mounted) return;
  final l = pared(cuando);
  mostrarSnackbarDeshacer(
    context,
    mensaje: 'Pasó a ${fechaYHoraMatix(l, 'EEE d', union: ', ')}',
    onUndo: (app) async {
      await repo.actualizar(t.id, cambiosDeshacerMover(t));
      invalidarHubEn(app);
    },
  );
}

/// Barra fija de abajo: "Anota algo…" abre la captura en una línea.
class _BarraAnota extends StatelessWidget {
  const _BarraAnota({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: MatixColors.card,
      elevation: 3,
      shadowColor: Colors.black26,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: MatixColors.hairline),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () {
          Tacto.ligero();
          onTap();
        },
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 6, 6, 6),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  'Anota algo…',
                  style: TextStyle(fontSize: 15, color: MatixColors.muted),
                ),
              ),
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: MatixColors.purple,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(Icons.add, color: Colors.white),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Titulo extends StatelessWidget {
  const _Titulo(this.texto, {this.accion, this.onAccion});
  final String texto;
  final String? accion;
  final VoidCallback? onAccion;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          Expanded(
            child: Text(
              texto,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                letterSpacing: 0.6,
                color: MatixColors.muted,
              ),
            ),
          ),
          if (accion != null)
            InkWell(
              onTap: onAccion,
              borderRadius: BorderRadius.circular(8),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 8,
                  vertical: 14,
                ),
                child: Text(
                  accion!,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: MatixColors.purple,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

BoxDecoration _caja() => BoxDecoration(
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
);

void abrirNuevaTarea(BuildContext context) {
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

class _TareasDeHoy extends ConsumerWidget {
  const _TareasDeHoy();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Con el reloj: lo que ya pasó sale de "Luego hoy" sin recargar.
    final ahora = ref.watch(relojMinutoProvider);
    final async = ref.watch(tareasProvider);
    void verAgenda() =>
        ref.read(pestanaProvider.notifier).state = Pestana.agenda;

    Widget cuerpo;
    var titulo = 'LUEGO HOY';
    if (async.isLoading && !async.hasValue) {
      cuerpo = const Padding(
        padding: EdgeInsets.fromLTRB(12, 12, 12, 2),
        child: Esqueleto(filas: 3, alto: 44, dentro: true),
      );
    } else if (async.hasError && !async.hasValue) {
      cuerpo = _FilaMensaje(
        texto: 'No pude cargar tus tareas.',
        accion: 'Reintentar',
        onAccion: () => ref.invalidate(tareasProvider),
      );
    } else {
      final todas = async.value!;
      final paraHoy = tareasParaHoy(todas, ahora);
      // La de AHORA ya está arriba; aquí va el resto.
      final eventosHoy = _eventosHoy(ref);
      final sig = siguienteDeHoy(eventosHoy, paraHoy, ahora);
      final enAhora = tareaAhora(sig, paraHoy);
      final hoy = [
        for (final t in paraHoy)
          if (t.id != enAhora?.id) t,
      ];
      // Eventos que faltan hoy (el de AHORA ya está arriba), en la misma
      // línea de tiempo que las tareas.
      final eventos = [
        for (final e in eventosHoy)
          if (!e.todoElDia &&
              e.id != sig?.evento?.id &&
              (e.terminaEn ?? e.iniciaEn.add(const Duration(hours: 1))).isAfter(
                ahora,
              ))
            e,
      ]..sort((a, b) => a.iniciaEn.compareTo(b.iniciaEn));
      final hechas = completadasHoy(todas, ahora);
      // Nada más para luego: sin bloque.
      if (hoy.isEmpty && eventos.isEmpty && enAhora != null) {
        return const SizedBox.shrink();
      }
      // Ya cerraste todo (Matix lo celebra arriba): en vez del vacío, lo de
      // mañana y, si aún no es de noche, el acceso al cierre del día.
      if (hoy.isEmpty && eventos.isEmpty && hechas > 0) {
        return _DiaCerrado(
          manana: tareasParaManana(todas, ahora),
          conCierre: !esNoche(ahora),
          onAgenda: verAgenda,
        );
      }
      final total = hoy.length + eventos.length;
      if (total > 0) titulo = 'LUEGO HOY · $total';
      // Mezcla por hora: tareas con hora y eventos; sin hora al final.
      final visibles = hoy.take(HoyScreen.maxTareas).toList();
      final linea =
          <(DateTime?, Object)>[
            for (final t in visibles)
              (tareaTieneHora(t) ? t.plazoEfectivo : null, t),
            for (final e in eventos) (e.iniciaEn, e),
          ]..sort((a, b) {
            if (a.$1 == null && b.$1 == null) return 0;
            if (a.$1 == null) return 1;
            if (b.$1 == null) return -1;
            return a.$1!.compareTo(b.$1!);
          });
      cuerpo = Column(
        children: [
          if (hoy.isEmpty && eventos.isEmpty)
            const _FilaMensaje(texto: 'Nada para hoy. Anota algo abajo.'),
          for (final (i, (_, x)) in linea.indexed)
            if (x is Tarea)
              Aparecer(
                key: ValueKey(x.id),
                orden: i + 1,
                child: DeslizarTarea(
                  tarea: x,
                  child: FilaTareaCheck(t: x),
                ),
              )
            else if (x is Evento)
              Aparecer(
                key: ValueKey('ev:${x.id}'),
                orden: i + 1,
                child: _FilaEvento(e: x, onTap: verAgenda),
              ),
          if (hoy.length > HoyScreen.maxTareas)
            _FilaMensaje(
              texto: 'Y ${hoy.length - HoyScreen.maxTareas} más para hoy',
              accion: 'Ver todas',
              onAccion: verAgenda,
            ),
        ],
      );
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _Titulo(titulo, accion: 'Ver agenda', onAccion: verAgenda),
          if (titulo != 'LUEGO HOY')
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(
                'Desliza: derecha hecho, izquierda después',
                style: TextStyle(fontSize: 12.5, color: MatixColors.muted),
              ),
            ),
          Container(
            decoration: _caja(),
            clipBehavior: Clip.antiAlias,
            child: cuerpo,
          ),
        ],
      ),
    );
  }
}

class FilaTareaCheck extends ConsumerStatefulWidget {
  const FilaTareaCheck({super.key, required this.t});
  final Tarea t;

  @override
  ConsumerState<FilaTareaCheck> createState() => _FilaTareaCheckState();
}

class _FilaTareaCheckState extends ConsumerState<FilaTareaCheck> {
  /// Marcada en pantalla antes de que responda la base (se ve al instante).
  bool _hecha = false;

  Tarea get t => widget.t;

  Future<void> _completar() async {
    if (_hecha) return;
    Tacto.exito();
    setState(() => _hecha = true);
    // Deja ver el check y el tachado antes de que la fila se vaya.
    await Future<void>.delayed(
      duracionMov(context, MovMatix.media + MovMatix.corta),
    );
    if (!mounted) return;
    final repo = ref.read(tareasRepositoryProvider);
    try {
      await repo.marcarCompletada(t.id, completada: true);
      ref.invalidate(tareasProvider);
      if (!mounted) return;
      mostrarSnackbarDeshacer(
        context,
        mensaje: 'Hecha: ${t.titulo}',
        onUndo: (app) async {
          await repo.marcarCompletada(t.id, completada: false);
          invalidarHubEn(app);
        },
      );
    } catch (_) {
      if (!mounted) return;
      setState(() => _hecha = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No pude marcarla. Intenta de nuevo.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final conHora = tareaTieneHora(t);
    final color = AreaMatix.tareas.fg;
    final d = duracionMov(context, MovMatix.corta);
    final pasada =
        conHora && t.plazoEfectivo!.isBefore(ref.watch(relojMinutoProvider));
    return InkWell(
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => NuevaTareaScreen(tareaId: t.id)),
      ),
      child: Container(
        constraints: const BoxConstraints(minHeight: 48),
        padding: const EdgeInsets.fromLTRB(4, 2, 14, 2),
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: MatixColors.hairline)),
        ),
        child: Row(
          children: [
            Semantics(
              button: true,
              checked: _hecha,
              label: 'Marcar hecha',
              child: InkResponse(
                onTap: _completar,
                radius: 22,
                child: SizedBox(
                  width: 44,
                  height: 44,
                  child: Center(
                    child: AnimatedScale(
                      scale: _hecha ? 1.12 : 1,
                      duration: d,
                      curve: MovMatix.resorte,
                      child: AnimatedContainer(
                        duration: d,
                        width: 22,
                        height: 22,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: _hecha ? color : Colors.transparent,
                          border: Border.all(color: color, width: 2),
                        ),
                        child: AnimatedSwitcher(
                          duration: d,
                          transitionBuilder: (c, a) =>
                              ScaleTransition(scale: a, child: c),
                          child: _hecha
                              ? Icon(
                                  Icons.check_rounded,
                                  key: const ValueKey(true),
                                  size: 15,
                                  color: MatixColors.tintaSobre(color),
                                )
                              : const SizedBox.shrink(),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            Expanded(
              // Sobre el estilo del tema: AnimatedDefaultTextStyle REEMPLAZA
              // el estilo heredado, y sin esto el título salía sin la
              // familia de la app (Inter), con la letra del sistema.
              child: AnimatedDefaultTextStyle(
                duration: d,
                style: DefaultTextStyle.of(context).style.merge(
                  TextStyle(
                    fontSize: 15,
                    color: _hecha ? MatixColors.muted : MatixColors.text,
                    decoration: _hecha
                        ? TextDecoration.lineThrough
                        : TextDecoration.none,
                    decorationColor: MatixColors.muted,
                  ),
                ),
                child: Text(
                  t.titulo,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ),
            if (conHora)
              Text(
                horaCorta(t.plazoEfectivo!),
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                  color: pasada ? MatixColors.red : MatixColors.muted,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Un evento en "Luego hoy": hora, puntito y título; tocar abre la Agenda.
class _FilaEvento extends StatelessWidget {
  const _FilaEvento({required this.e, required this.onTap});
  final Evento e;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = AreaMatix.agenda.fg;
    return InkWell(
      onTap: onTap,
      child: Container(
        constraints: const BoxConstraints(minHeight: 48),
        padding: const EdgeInsets.fromLTRB(14, 8, 14, 8),
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: MatixColors.hairline)),
        ),
        child: Row(
          children: [
            SizedBox(
              width: 30,
              child: Center(
                child: Container(
                  width: 10,
                  height: 10,
                  decoration: BoxDecoration(
                    color: c,
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                e.titulo,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 15, color: MatixColors.text),
              ),
            ),
            Text(
              horaCorta(e.iniciaEn),
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: c,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FilaMensaje extends StatelessWidget {
  const _FilaMensaje({required this.texto, this.accion, this.onAccion});
  final String texto;
  final String? accion;
  final VoidCallback? onAccion;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: MatixColors.hairline)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              texto,
              style: TextStyle(fontSize: 14, color: MatixColors.muted),
            ),
          ),
          if (accion != null)
            TextButton(onPressed: onAccion, child: Text(accion!)),
        ],
      ),
    );
  }
}

/// Día terminado: lo que viene mañana (tus tareas, sin inventar) y el
/// acceso al cierre del día. Sereno: sin repetir lo que ya dice Matix.
class _DiaCerrado extends StatelessWidget {
  const _DiaCerrado({
    required this.manana,
    required this.conCierre,
    required this.onAgenda,
  });

  final List<Tarea> manana;
  final bool conCierre;
  final VoidCallback onAgenda;

  static const _max = 3;

  @override
  Widget build(BuildContext context) {
    final titulo = manana.isEmpty ? 'MAÑANA' : 'MAÑANA · ${manana.length}';
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _Titulo(titulo, accion: 'Ver agenda', onAccion: onAgenda),
          Container(
            decoration: _caja(),
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                if (manana.isEmpty)
                  const _FilaMensaje(texto: 'Mañana está libre por ahora.')
                else
                  for (final t in manana.take(_max)) _FilaManana(t: t),
                if (manana.length > _max)
                  _FilaMensaje(
                    texto: 'Y ${manana.length - _max} más',
                    accion: 'Ver agenda',
                    onAccion: onAgenda,
                  ),
              ],
            ),
          ),
          if (conCierre)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const CierreDiaScreen()),
                ),
                icon: const Icon(Icons.bedtime_rounded, size: 18),
                label: const Text('Cerrar el día ahora'),
              ),
            ),
        ],
      ),
    );
  }
}

/// Una tarea de mañana: solo se ve (se marca desde Agenda o al llegar).
class _FilaManana extends StatelessWidget {
  const _FilaManana({required this.t});
  final Tarea t;

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(minHeight: 48),
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: MatixColors.hairline)),
      ),
      child: Row(
        children: [
          Icon(Icons.wb_twilight_rounded, size: 18, color: MatixColors.muted),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              t.titulo,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 15, color: MatixColors.text),
            ),
          ),
          if (tareaTieneHora(t))
            Text(
              horaCorta(t.plazoEfectivo!),
              style: TextStyle(fontSize: 13, color: MatixColors.muted),
            ),
        ],
      ),
    );
  }
}

class _CierreDelDia extends StatelessWidget {
  const _CierreDelDia();

  @override
  Widget build(BuildContext context) {
    // De noche es la acción principal: va arriba y con borde morado.
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Material(
        color: MatixColors.card,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: MatixColors.purple, width: 1.5),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => Navigator.of(
            context,
          ).push(MaterialPageRoute(builder: (_) => const CierreDiaScreen())),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(10, 10, 14, 10),
            child: Row(
              children: [
                // Un solo Matix por pantalla: aquí, su ícono.
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: Color.alphaBlend(
                      MatixColors.purple.withValues(alpha: 0.14),
                      MatixColors.card,
                    ),
                  ),
                  child: Icon(
                    Icons.bedtime_rounded,
                    color: MatixColors.purple,
                    size: 22,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Cierre del día',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: MatixColors.text,
                        ),
                      ),
                      Text(
                        'Lo que sí hiciste hoy y lo que te da vueltas.',
                        style: TextStyle(
                          fontSize: 13,
                          color: MatixColors.muted,
                        ),
                      ),
                    ],
                  ),
                ),
                Icon(Icons.chevron_right, color: MatixColors.muted),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
