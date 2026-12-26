import 'package:matix/core/formatos.dart';
import 'dart:math' show min;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../core/movimiento.dart';
import '../core/reloj.dart';
import '../features/agenda/domain/agenda_viva.dart';
import '../features/agenda/domain/linea_tiempo.dart';
import '../features/agenda/presentation/estilo_bloque.dart';
import '../features/eventos/domain/titulo_visible.dart';
import '../features/ejercicio/presentation/entreno_screen.dart';
import '../features/ejercicio/providers/ejercicio_providers.dart';
import '../features/eventos/domain/evento.dart';
import '../features/eventos/presentation/evento_rapido_sheet.dart';
import '../features/eventos/presentation/nuevo_evento_screen.dart';
import '../features/eventos/providers/eventos_providers.dart';
import '../features/google/presentation/indicador_sync_google.dart';
import '../features/hoy/domain/hoy.dart';
import '../features/sueno/domain/horario_sueno.dart';
import '../features/sueno/presentation/sueno_screen.dart';
import '../features/sueno/providers/sueno_providers.dart';
import '../features/hoy/presentation/hoy_screen.dart';
import '../features/tareas/domain/tarea.dart';
import '../features/tareas/presentation/nueva_tarea_screen.dart';
import '../features/tareas/presentation/tareas_list_screen.dart';
import '../features/tareas/presentation/widgets/deslizar_tarea.dart';
import '../features/tareas/providers/tareas_providers.dart';
import '../theme/area_colors.dart';
import '../theme/matix_colors.dart';
import '../theme/matix_spacing.dart';
import '../widgets/estados.dart';
import '../widgets/hora_en_una_linea.dart';
import '../widgets/refresco_matix.dart';
import '../widgets/tarjeta_matix.dart';

/// Qué rango muestra la Agenda. La cáscara lo cambia cuando el chat pide
/// "llévame a tareas" (Hoy) o "al calendario" (Mes).
enum VistaAgenda {
  hoy('Hoy'),
  semana('Semana'),
  mes('Mes');

  const VistaAgenda(this.etiqueta);
  final String etiqueta;
}

final vistaAgendaProvider = StateProvider<VistaAgenda>((_) => VistaAgenda.hoy);
final filtroAgendaProvider = StateProvider<FiltroAgenda>(
  (_) => FiltroAgenda.todo,
);

/// Día de hoy en Lima, sin hora (como lo esperan los providers de eventos).
DateTime _hoy() {
  final l = pared(DateTime.now());
  return DateTime(l.year, l.month, l.day);
}

/// La noche que empieza el día [d] según SUEÑO, o null si aún no carga.
NocheProgramada? _noche(WidgetRef ref, DateTime d) => ref
    .watch(horarioSuenoProvider)
    .valueOrNull
    ?.nocheDe(DateTime.utc(d.year, d.month, d.day));

/// La noche de SUEÑO, o null si ese día ya hay un evento para dormir (no
/// se muestran dos "dormir").
NocheProgramada? _sinDormirRepetido(NocheProgramada? n, DiaAgenda d) =>
    n == null || hayEventoDeDormir(d.conHora, n.inicio) ? null : n;

/// Entreno que el plan de EJERCICIO pone el día [d], o null.
({String texto, DateTime? inicio, int minutos})? _entreno(
  WidgetRef ref,
  DateTime d,
) {
  final plan = ref.watch(planSemanalProvider).valueOrNull;
  final dp = plan?.queToca(d);
  if (dp == null) return null;
  final rutinas = ref.watch(rutinasProvider).valueOrNull ?? const [];
  final min = minutosDiaPlan(dp, rutinas);
  final hecho =
      d == _hoy() &&
      (ref.watch(entrenoDeHoyProvider).valueOrNull?.hecho ?? false);
  final partes = [
    'Entreno · ${nombreDiaPlan(dp, rutinas)}',
    if (dp.horaTexto != null) dp.horaTexto!,
    hecho ? 'hecho' : '$min min',
  ];
  return (
    texto: partes.join(' · '),
    // Pared de Lima (UTC sin zona), como los huecos.
    inicio: dp.hora == null
        ? null
        : DateTime.utc(d.year, d.month, d.day, dp.hora!, dp.minuto),
    minutos: min,
  );
}

DiaAgenda _dia(WidgetRef ref, DateTime d) {
  final eventos = ref.watch(eventosDelDiaProvider(d)).valueOrNull ?? const [];
  final tareas = ref.watch(tareasProvider).valueOrNull ?? const <Tarea>[];
  return armarDia(d, eventos, tareas, filtro: ref.watch(filtroAgendaProvider));
}

/// Agenda: ¿cuándo? Tareas y eventos en una sola línea de tiempo.
class AgendaScreen extends ConsumerWidget {
  const AgendaScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final vista = ref.watch(vistaAgendaProvider);
    final filtro = ref.watch(filtroAgendaProvider);
    final cargando =
        !ref.watch(tareasProvider).hasValue ||
        !ref.watch(eventosProvider).hasValue;
    final error =
        ref.watch(tareasProvider).hasError ||
        ref.watch(eventosProvider).hasError;
    return Scaffold(
      body: FondoMatix(
        color: MatixColors.accent,
        child: SafeArea(
          bottom: false,
          child: RefrescoMatix(
            onRefresh: () async {
              ref.invalidate(tareasProvider);
              ref.invalidate(eventosProvider);
            },
            child: ListView(
              padding: EdgeInsets.fromLTRB(
                20,
                16,
                20,
                MatixLayout.scrollBottom(context),
              ),
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Agenda',
                        style: TextStyle(
                          fontSize: 26,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -0.5,
                          color: MatixColors.text,
                        ),
                      ),
                    ),
                    OutlinedButton(
                      onPressed: () => Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => const TareasListScreen(),
                        ),
                      ),
                      child: const Text('Todas las tareas'),
                    ),
                  ],
                ),
                const IndicadorSyncGoogle(),
                const SizedBox(height: 12),
                SegmentedButton<VistaAgenda>(
                  showSelectedIcon: false,
                  segments: [
                    for (final v in VistaAgenda.values)
                      ButtonSegment(value: v, label: Text(v.etiqueta)),
                  ],
                  selected: {vista},
                  onSelectionChanged: (s) {
                    Tacto.ligero();
                    ref.read(vistaAgendaProvider.notifier).state = s.first;
                  },
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  children: [
                    for (final f in FiltroAgenda.values)
                      ChoiceChip(
                        label: Text(f.etiqueta),
                        selected: filtro == f,
                        showCheckmark: false,
                        onSelected: (_) {
                          Tacto.ligero();
                          ref.read(filtroAgendaProvider.notifier).state = f;
                        },
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                if (error && cargando)
                  _Aviso(
                    texto: 'No pude cargar tu agenda.',
                    accion: 'Reintentar',
                    onAccion: () {
                      ref.invalidate(tareasProvider);
                      ref.invalidate(eventosProvider);
                    },
                  )
                else if (cargando)
                  // Esqueleto es un ListView: necesita alto fijo aquí.
                  const SizedBox(
                    height: 4 * 66 + 16,
                    child: Esqueleto(filas: 4),
                  )
                else
                  AnimatedSwitcher(
                    duration: duracionMov(context, MovMatix.media),
                    switchInCurve: MovMatix.curva,
                    switchOutCurve: MovMatix.salida,
                    // Arriba: la vista nueva no salta al medio mientras crece.
                    layoutBuilder: (actual, previos) => Stack(
                      alignment: Alignment.topCenter,
                      children: [...previos, ?actual],
                    ),
                    child: KeyedSubtree(
                      key: ValueKey(vista),
                      child: switch (vista) {
                        VistaAgenda.hoy => const _VistaHoy(),
                        VistaAgenda.semana => const _VistaSemana(),
                        VistaAgenda.mes => const _VistaMes(),
                      },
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

String _fechaLarga(DateTime d) {
  final s = DateFormat("EEEE d 'de' MMMM", 'es').format(d);
  return s[0].toUpperCase() + s.substring(1);
}

class _Etiqueta extends StatelessWidget {
  const _Etiqueta(this.texto);
  final String texto;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 4, bottom: 8),
    child: Text(
      texto,
      style: TextStyle(
        fontSize: 13,
        fontWeight: FontWeight.w600,
        letterSpacing: 0.6,
        color: MatixColors.muted,
      ),
    ),
  );
}

BoxDecoration _caja() => BoxDecoration(
  color: MatixColors.card,
  borderRadius: BorderRadius.circular(16),
  border: Border.all(color: MatixColors.hairline),
);

class _Aviso extends StatelessWidget {
  const _Aviso({required this.texto, this.accion, this.onAccion});
  final String texto;
  final String? accion;
  final VoidCallback? onAccion;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.fromLTRB(14, 6, 6, 6),
    decoration: _caja(),
    child: Row(
      children: [
        Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Text(
              texto,
              style: TextStyle(fontSize: 14, color: MatixColors.muted),
            ),
          ),
        ),
        if (accion != null)
          TextButton(onPressed: onAccion, child: Text(accion!)),
      ],
    ),
  );
}

// ── Hoy ──────────────────────────────────────────────────────────────────

class _VistaHoy extends ConsumerWidget {
  const _VistaHoy();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hoy = _hoy();
    final d = _dia(ref, hoy);
    // Avanza solo cada minuto: la línea de Ahora baja y los huecos libres
    // se acortan sin recargar.
    final ahora = ref.watch(relojMinutoProvider);
    final iAhora = indiceAhora(d.conHora, ahora);
    final noche = _noche(ref, hoy);
    final entreno = _entreno(ref, hoy);
    final huecos = ref.watch(filtroAgendaProvider) == FiltroAgenda.tareas
        ? const <HuecoLibre>[]
        : sinChoque(
            huecosLibres(
              hoy,
              d.conHora,
              ahora,
              hastaHora: topeHuecos(hoy, noche?.inicio),
            ),
            entreno?.inicio,
            entreno?.minutos ?? 0,
          );
    var h = 0;
    final vivo = enVivo(d.conHora, ahora);
    // Un rato libre sugiere algo pendiente que quepa ahí.
    final paraHuecos = tareasParaHuecos(
      huecos,
      ref.watch(tareasProvider).valueOrNull ?? const <Tarea>[],
      hoy,
      ahora,
    );
    final siguientes = [
      for (final dia in diasDesde(hoy.add(const Duration(days: 1)), 6))
        _dia(ref, dia),
    ];
    // Despertar, A dormir…: se repiten todos los días y no llenan la lista.
    final rutinas = titulosRutina(siguientes);
    final proximos = siguientes
        .where((x) => !_soloRutinas(x, rutinas))
        .take(3)
        .toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          _fechaLarga(hoy),
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w600,
            color: MatixColors.text,
          ),
        ),
        const SizedBox(height: 8),
        for (final e in d.todoElDia) _FilaTodoElDia(e),
        if (entreno != null) _BloqueEntreno(entreno.texto),
        Container(
          decoration: _caja(),
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Column(
            children: [
              if (d.conHora.isEmpty && huecos.isEmpty)
                EstadoVacio(
                  texto: 'Nada con hora hoy.',
                  ejemplo: 'Ponle hora a algo y aparece aquí, en su sitio.',
                  accion: 'Agregar algo con hora',
                  onAccion: () => abrirEventoRapido(context, dia: hoy),
                ),
              for (var i = 0; i < d.conHora.length; i++) ...[
                if (i == iAhora) const _LineaAhora(),
                // Los huecos libres que caen antes de este ítem.
                for (
                  ;
                  h < huecos.length &&
                      huecos[h].inicio.isBefore(pared(d.conHora[i].cuando));
                  h++
                )
                  _FilaHueco(
                    huecos[h],
                    texto: textoHueco(huecos[h], noche?.inicio),
                    tarea: paraHuecos[h],
                  ),
                Aparecer(
                  orden: min(i, 8),
                  child: _FilaHora(
                    d.conHora[i],
                    pasado: d.conHora[i].pasado(ahora),
                    enVivo: i == vivo.actual || i == vivo.siguiente
                        ? textoEnVivo(
                            d.conHora[i],
                            ahora,
                            esActual: i == vivo.actual,
                          )
                        : null,
                    destacado: i == vivo.actual,
                  ),
                ),
              ],
              if (iAhora == d.conHora.length) const _LineaAhora(),
              for (; h < huecos.length; h++)
                _FilaHueco(
                  huecos[h],
                  texto: textoHueco(huecos[h], noche?.inicio),
                  tarea: paraHuecos[h],
                ),
              // Si ya hay un evento para dormir, no se repite.
              if (noche != null && !hayEventoDeDormir(d.conHora, noche.inicio))
                _FilaDormir(noche),
            ],
          ),
        ),
        const SizedBox(height: 16),
        _SinHora(d.sinHora),
        if (proximos.isNotEmpty) ...[
          const SizedBox(height: 8),
          const _Etiqueta('PRÓXIMOS DÍAS'),
          for (final p in proximos) _ResumenDia(p, rutinas: rutinas),
        ],
      ],
    );
  }
}

class _LineaAhora extends ConsumerWidget {
  const _LineaAhora();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ahora = ref.watch(relojMinutoProvider);
    final rojo = MatixColors.red;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
      child: Row(
        children: [
          SizedBox(
            width: anchoColumnaHora,
            child: HoraEnUnaLinea(
              horaCorta(ahora),
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: rojo,
              ),
            ),
          ),
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(color: rojo, shape: BoxShape.circle),
          ),
          Expanded(child: Container(height: 2, color: rojo)),
          const SizedBox(width: 6),
          Text(
            'Ahora',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: rojo,
            ),
          ),
        ],
      ),
    );
  }
}

Color? _hex(String? h) {
  if (h == null) return null;
  final v = int.tryParse(h.replaceFirst('#', ''), radix: 16);
  if (v == null) return null;
  return Color(h.replaceFirst('#', '').length == 6 ? 0xFF000000 | v : v);
}

void _abrirItem(BuildContext context, ItemAgenda it) {
  final e = it.evento;
  Navigator.of(context).push(
    MaterialPageRoute(
      builder: (_) => e != null
          ? NuevoEventoScreen(evento: e)
          : NuevaTareaScreen(tareaId: it.tarea!.id),
    ),
  );
}

/// Un día sin nada más que rutinas que se repiten.
bool _soloRutinas(DiaAgenda d, Set<String> rutinas) =>
    d.vacio ||
    (d.todoElDia.isEmpty &&
        d.sinHora.isEmpty &&
        d.conHora.every((it) => esRutina(it, rutinas)));

/// Color de un ítem: el que el evento trae puesto, o el de su tipo.
Color _tonoDe(ItemAgenda it, TipoBloque tipo) =>
    (it.esEvento ? _hex(it.evento!.color) : null) ?? tipo.color;

class _FilaHora extends StatelessWidget {
  const _FilaHora(
    this.it, {
    required this.pasado,
    this.enVivo,
    this.destacado = false,
  });
  final ItemAgenda it;
  final bool pasado;

  /// "Ahora · termina en 25 min" o "Empieza en 40 min"; null si no aplica.
  final String? enVivo;

  /// Es lo que está pasando ahora: se resalta.
  final bool destacado;

  @override
  Widget build(BuildContext context) {
    final tipo = tipoDeItem(it);
    final tono = _tonoDe(it, tipo);
    final sub = it.esEvento
        ? [
            if (it.fin != null) 'hasta ${horaCorta(it.fin!)}',
            if (it.evento!.ubicacion?.isNotEmpty ?? false)
              it.evento!.ubicacion!,
            if (it.evento!.regla != null) 'se repite',
          ].join(' · ')
        : 'Tarea';
    final fila = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: anchoColumnaHora,
            child: Padding(
              padding: const EdgeInsets.only(top: 10),
              child: HoraEnUnaLinea(
                horaCorta(it.cuando),
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: MatixColors.muted,
                ),
              ),
            ),
          ),
          Expanded(
            child: Material(
              color: tono.withValues(alpha: destacado ? 0.20 : 0.10),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
                side: destacado
                    ? BorderSide(color: tono, width: 1.5)
                    : BorderSide.none,
              ),
              child: InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: () => _abrirItem(context, it),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(8, 10, 12, 10),
                  child: Row(
                    children: [
                      Container(
                        width: 4,
                        height: 34,
                        decoration: BoxDecoration(
                          color: tono,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Icon(
                        tipo.icono,
                        size: 18,
                        color: tono,
                        semanticLabel: tipo.etiqueta,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (enVivo != null)
                              Text(
                                enVivo!,
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: destacado
                                      ? MatixColors.text
                                      : MatixColors.accent,
                                ),
                              ),
                            Text(
                              tituloVisible(it.titulo),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                                color: MatixColors.text,
                              ),
                            ),
                            if (sub.isNotEmpty)
                              Text(
                                sub,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 13,
                                  color: MatixColors.muted,
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
    final cuerpo = pasado ? Opacity(opacity: 0.5, child: fila) : fila;
    final t = it.tarea;
    return t == null ? cuerpo : DeslizarTarea(tarea: t, child: cuerpo);
  }
}

/// Un rato libre del día: se toca y abre la hoja rápida a esa hora.
/// Bloque suave de solo lectura con la hora de dormir (lo manda SUEÑO).
/// Al tocarlo abre Cuerpo > Sueño.
class _FilaDormir extends StatelessWidget {
  const _FilaDormir(this.noche, {this.compacta = false});
  final NocheProgramada noche;
  final bool compacta;

  @override
  Widget build(BuildContext context) => _BloqueSuave(
    icono: Icons.bedtime_outlined,
    texto: 'Dormir · ${rangoDormir(noche.inicio, noche.fin)}',
    compacta: compacta,
    abre: const SuenoScreen(),
  );
}

/// Entreno planificado (lo manda EJERCICIO). Al tocarlo abre Cuerpo > Entreno.
class _BloqueEntreno extends StatelessWidget {
  const _BloqueEntreno(this.texto, {this.compacta = false});
  final String texto;
  final bool compacta;

  @override
  Widget build(BuildContext context) => _BloqueSuave(
    icono: Icons.fitness_center,
    texto: texto,
    compacta: compacta,
    abre: const EntrenoScreen(),
  );
}

/// Bloque suave de solo lectura de otra área de Vida.
class _BloqueSuave extends StatelessWidget {
  const _BloqueSuave({
    required this.icono,
    required this.texto,
    this.abre,
    this.compacta = false,
  });
  final IconData icono;
  final String texto;

  /// Pantalla que abre al tocarlo; null = solo informa.
  final Widget? abre;
  final bool compacta;

  @override
  Widget build(BuildContext context) {
    final tono = MatixColors.muted;
    return InkWell(
      onTap: abre == null
          ? null
          : () => Navigator.of(
              context,
            ).push(MaterialPageRoute(builder: (_) => abre!)),
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: 14,
          vertical: compacta ? 4 : 6,
        ),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: tono.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Row(
            children: [
              Icon(icono, size: 16, color: tono),
              const SizedBox(width: 8),
              Expanded(
                child: Text(texto, style: TextStyle(fontSize: 13, color: tono)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FilaHueco extends ConsumerWidget {
  const _FilaHueco(this.h, {required this.texto, this.tarea});
  final HuecoLibre h;

  /// "Libre hasta las 4:00 pm" o "…hasta tu hora de dormir, 10:00 pm".
  final String texto;

  /// Algo pendiente que cabe aquí (se separa con un toque), o null.
  final Tarea? tarea;

  String _hm(DateTime t) => horaMatix(t);

  Future<void> _separar(BuildContext context, WidgetRef ref, Tarea t) async {
    final ini = h.inicioInstante.toUtc();
    final fin = ini.add(Duration(minutes: minutosParaTarea(h)));
    final messenger = ScaffoldMessenger.maybeOf(context);
    try {
      await ref.read(tareasRepositoryProvider).actualizar(t.id, {
        'bloque_inicio': ini.toIso8601String(),
        'bloque_fin': fin.toIso8601String(),
      });
      ref.invalidate(tareasProvider);
      messenger?.showSnackBar(
        SnackBar(
          content: Text(
            'Listo: «${tituloVisible(t.titulo)}» a las ${_hm(h.inicio)}.',
          ),
        ),
      );
    } catch (_) {
      messenger?.showSnackBar(
        const SnackBar(content: Text('No pude separarlo. Inténtalo otra vez.')),
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final dur = h.minutos >= 60 ? 60 : h.minutos;
    final t = tarea;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
      child: Row(
        children: [
          SizedBox(
            width: anchoColumnaHora,
            child: HoraEnUnaLinea(
              _hm(h.inicio),
              style: TextStyle(fontSize: 13, color: MatixColors.muted),
            ),
          ),
          Expanded(
            child: InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: () => abrirEventoRapido(
                context,
                inicio: h.inicioInstante,
                duracionMin: dur,
              ),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: MatixColors.muted.withValues(alpha: 0.35),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            texto,
                            style: TextStyle(
                              fontSize: 14,
                              color: MatixColors.muted,
                            ),
                          ),
                        ),
                        Icon(Icons.add, size: 18, color: MatixColors.muted),
                        const SizedBox(width: 4),
                        Text(
                          'Agregar',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: MatixColors.muted,
                          ),
                        ),
                      ],
                    ),
                    if (t != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(8),
                          onTap: () => _separar(context, ref, t),
                          child: Row(
                            children: [
                              Icon(
                                Icons.check_circle_outline,
                                size: 16,
                                color: AreaMatix.tareas.fg,
                              ),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  'Avanza «${tituloVisible(t.titulo)}» aquí',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                    color: AreaMatix.tareas.fg,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _FilaTodoElDia extends StatelessWidget {
  const _FilaTodoElDia(this.e);
  final Evento e;
  @override
  Widget build(BuildContext context) {
    final tipo = tipoDeEvento(e);
    final tono = _hex(e.color) ?? tipo.color;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: tono.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () => _abrirItem(context, ItemAgenda.evento(e)),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            child: Row(
              children: [
                Icon(tipo.icono, size: 16, color: tono, semanticLabel: tipo.etiqueta),
                const SizedBox(width: 6),
                Text(
                  'Todo el día',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: tono,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    tituloVisible(e.titulo),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: MatixColors.text,
                    ),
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

class _SinHora extends StatelessWidget {
  const _SinHora(this.tareas);
  final List<Tarea> tareas;
  @override
  Widget build(BuildContext context) {
    if (tareas.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _Etiqueta('SIN HORA · ${tareas.length}'),
        Container(
          decoration: _caja(),
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              for (final t in tareas)
                DeslizarTarea(
                  tarea: t,
                  child: FilaTareaCheck(t: t),
                ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(top: 6, bottom: 8),
          child: Text(
            'Desliza una tarea a la derecha para hoy, a la izquierda para '
            'mañana.',
            style: TextStyle(fontSize: 12, color: MatixColors.muted),
          ),
        ),
      ],
    );
  }
}

/// Un día compacto: encabezado y sus ítems en una línea cada uno.
class _ResumenDia extends StatelessWidget {
  const _ResumenDia(
    this.d, {
    this.titulo,
    this.conAgregar = false,
    this.noche,
    this.entreno,
    this.rutinas = const {},
  });
  final DiaAgenda d;

  /// Títulos que se repiten casi todos los días: van juntos en una línea
  /// discreta al final en vez de uno por fila.
  final Set<String> rutinas;

  /// Entreno planificado ese día (texto del bloque); null = no hay.
  final String? entreno;

  /// Hora de dormir de ese día (vista Semana); null = no se muestra.
  final NocheProgramada? noche;
  final String? titulo;

  /// Muestra el "+" para crear en ese día y, si es hoy, la marca de Ahora.
  final bool conAgregar;

  @override
  Widget build(BuildContext context) {
    final cab = titulo ?? _fechaLarga(d.dia);
    final ahora = DateTime.now();
    final esHoy = conAgregar && d.dia == _hoy();
    final iAhora = esHoy ? indiceAhora(d.conHora, ahora) : -1;
    final deRutina = [
      for (final it in d.conHora)
        if (!esHoy && esRutina(it, rutinas)) it,
    ];
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Container(
        decoration: _caja(),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(14, conAgregar ? 2 : 10, 4, 6),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      cab,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: MatixColors.text,
                      ),
                    ),
                  ),
                  if (conAgregar)
                    IconButton(
                      tooltip: 'Agregar evento este día',
                      icon: const Icon(Icons.add),
                      onPressed: () => abrirEventoRapido(context, dia: d.dia),
                    ),
                ],
              ),
            ),
            if (d.vacio && entreno == null)
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
                child: Text(
                  'Libre',
                  style: TextStyle(fontSize: 13, color: MatixColors.muted),
                ),
              ),
            if (entreno != null) _BloqueEntreno(entreno!, compacta: true),
            for (final e in d.todoElDia)
              _LineaCompacta(
                hora: 'Día',
                item: ItemAgenda.evento(e),
                onTap: () => _abrirItem(context, ItemAgenda.evento(e)),
              ),
            for (var i = 0; i < d.conHora.length; i++) ...[
              if (i == iAhora) const _LineaAhora(),
              if (!deRutina.contains(d.conHora[i]))
                Opacity(
                  opacity: esHoy && d.conHora[i].pasado(ahora) ? 0.5 : 1,
                  child: _LineaCompacta(
                    hora: horaCorta(d.conHora[i].cuando),
                    item: d.conHora[i],
                    onTap: () => _abrirItem(context, d.conHora[i]),
                  ),
                ),
            ],
            if (esHoy && d.conHora.isNotEmpty && iAhora == d.conHora.length)
              const _LineaAhora(),
            for (final t in d.sinHora)
              _LineaCompacta(
                hora: '',
                item: ItemAgenda.tarea(t),
                onTap: () => _abrirItem(context, ItemAgenda.tarea(t)),
              ),
            if (deRutina.isNotEmpty)
              _BloqueSuave(
                icono: Icons.repeat,
                texto: 'Rutina · ${lineaRutinas(deRutina)}',
                compacta: true,
              ),
            if (noche != null) _FilaDormir(noche!, compacta: true),
            if (!d.vacio || noche != null) const SizedBox(height: 6),
          ],
        ),
      ),
    );
  }
}

class _LineaCompacta extends StatelessWidget {
  const _LineaCompacta({
    required this.hora,
    required this.item,
    required this.onTap,
  });
  final String hora;
  final ItemAgenda item;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tipo = tipoDeItem(item);
    final tono = _tonoDe(item, tipo);
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          children: [
            SizedBox(
              width: anchoColumnaHora,
              child: HoraEnUnaLinea(
                hora,
                style: TextStyle(fontSize: 12, color: MatixColors.muted),
              ),
            ),
            Icon(tipo.icono, size: 16, color: tono, semanticLabel: tipo.etiqueta),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                tituloVisible(item.titulo),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 14, color: MatixColors.text),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Semana ───────────────────────────────────────────────────────────────

class _VistaSemana extends ConsumerWidget {
  const _VistaSemana();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Cada minuto: la marca de Ahora de hoy se corre sola.
    ref.watch(relojMinutoProvider);
    final hoy = _hoy();
    final dias = diasDesde(hoy, 7);
    final rutinas = titulosRutina([for (final d in dias) _dia(ref, d)]);
    return Column(
      children: [
        for (var i = 0; i < dias.length; i++)
          _ResumenDia(
            _dia(ref, dias[i]),
            conAgregar: true,
            rutinas: rutinas,
            noche: _sinDormirRepetido(_noche(ref, dias[i]), _dia(ref, dias[i])),
            entreno: _entreno(ref, dias[i])?.texto,
            titulo: i == 0
                ? 'Hoy · ${_fechaLarga(dias[i])}'
                : i == 1
                ? 'Mañana · ${_fechaLarga(dias[i])}'
                : null,
          ),
      ],
    );
  }
}

// ── Mes ──────────────────────────────────────────────────────────────────

class _VistaMes extends ConsumerStatefulWidget {
  const _VistaMes();
  @override
  ConsumerState<_VistaMes> createState() => _VistaMesState();
}

class _VistaMesState extends ConsumerState<_VistaMes> {
  late DateTime _mes;
  late DateTime _sel;

  @override
  void initState() {
    super.initState();
    _sel = _hoy();
    _mes = DateTime(_sel.year, _sel.month);
  }

  @override
  Widget build(BuildContext context) {
    final hoy = _hoy();
    final titulo = DateFormat("MMMM 'de' y", 'es').format(_mes);
    final celdas = celdasMes(_mes);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          decoration: _caja(),
          padding: const EdgeInsets.fromLTRB(8, 4, 8, 10),
          child: Column(
            children: [
              Row(
                children: [
                  IconButton(
                    tooltip: 'Mes anterior',
                    icon: const Icon(Icons.chevron_left),
                    onPressed: () => setState(
                      () => _mes = DateTime(_mes.year, _mes.month - 1),
                    ),
                  ),
                  Expanded(
                    child: Text(
                      titulo[0].toUpperCase() + titulo.substring(1),
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: MatixColors.text,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Mes siguiente',
                    icon: const Icon(Icons.chevron_right),
                    onPressed: () => setState(
                      () => _mes = DateTime(_mes.year, _mes.month + 1),
                    ),
                  ),
                ],
              ),
              Row(
                children: [
                  for (final l in ['L', 'M', 'M', 'J', 'V', 'S', 'D'])
                    Expanded(
                      child: Center(
                        child: Text(
                          l,
                          style: TextStyle(
                            fontSize: 12,
                            color: MatixColors.muted,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 4),
              for (var f = 0; f < celdas.length; f += 7)
                Row(
                  children: [
                    for (final c in celdas.sublist(f, f + 7))
                      Expanded(
                        child: c == null
                            ? const SizedBox(height: 44)
                            : _CeldaDia(
                                dia: c,
                                hay: _dia(ref, c).total,
                                esHoy: c == hoy,
                                elegido: c == _sel,
                                onTap: () => setState(() => _sel = c),
                              ),
                      ),
                  ],
                ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        _ResumenDia(_dia(ref, _sel)),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: () => abrirEventoRapido(context, dia: _sel),
            icon: const Icon(Icons.add),
            label: const Text('Evento este día'),
          ),
        ),
      ],
    );
  }
}

class _CeldaDia extends StatelessWidget {
  const _CeldaDia({
    required this.dia,
    required this.hay,
    required this.esHoy,
    required this.elegido,
    required this.onTap,
  });
  final DateTime dia;
  final int hay;
  final bool esHoy;
  final bool elegido;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final acento = AreaMatix.matix.fg;
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: SizedBox(
        height: 44,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 30,
              height: 30,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: elegido ? acento : null,
                border: esHoy && !elegido ? Border.all(color: acento) : null,
              ),
              child: Text(
                '${dia.day}',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: esHoy ? FontWeight.w700 : FontWeight.w500,
                  color: elegido
                      ? MatixColors.tintaSobre(acento)
                      : MatixColors.text,
                ),
              ),
            ),
            const SizedBox(height: 2),
            Container(
              width: 5,
              height: 5,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: hay > 0 ? acento : Colors.transparent,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
