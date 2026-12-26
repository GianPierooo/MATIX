import 'package:matix/core/formatos.dart';
import 'dart:async';
import 'dart:math' show min;
import '../../finanzas/presentation/formato_finanzas.dart' show errorLegible;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../widgets/hora_en_una_linea.dart';
import '../../../core/movimiento.dart';
import '../../../theme/matix_colors.dart';
import '../../../widgets/estados.dart';
import '../../../theme/matix_spacing.dart';
import '../../captura_camara/presentation/boton_camara.dart';
import '../../cursos/domain/curso.dart';
import '../../cursos/domain/sesion_clase.dart';
import '../../google/presentation/indicador_sync_google.dart';
import '../../universidad/providers/universidad_providers.dart';
import '../domain/titulo_visible.dart';
import '../domain/choque.dart';
import '../domain/evento.dart';
import '../domain/recurrencia.dart';
import '../domain/semana.dart';
import '../providers/eventos_providers.dart';
import '../../universidad/presentation/sesion_clase_dialog.dart';
import 'evento_rapido_sheet.dart';
import 'nuevo_evento_screen.dart';

/// Modo de visualización del calendario.
enum VistaCalendario { mes, semana, dia }

/// La hora actual en America/Lima (UTC-5 todo el año; Perú no usa horario
/// de verano). La calculamos explícita para que el "palito" y el reloj
/// marquen Lima aunque el teléfono esté en otra zona.
DateTime horaLima() =>
    DateTime.now().toUtc().subtract(const Duration(hours: 5));

/// `true` si [d] (en hora de Lima) es el día de hoy en Lima.
bool _esHoyLima(DateTime d) {
  final hoy = horaLima();
  final l = d;
  return l.year == hoy.year && l.month == hoy.month && l.day == hoy.day;
}

class CalendarioScreen extends ConsumerStatefulWidget {
  const CalendarioScreen({super.key});
  @override
  ConsumerState<CalendarioScreen> createState() => _CalendarioScreenState();
}

class _CalendarioScreenState extends ConsumerState<CalendarioScreen> {
  DateTime _mes = DateTime(DateTime.now().year, DateTime.now().month, 1);
  DateTime _dia = DateTime.now();
  VistaCalendario _vista = VistaCalendario.mes;

  // Hace avanzar el "palito" de la hora actual y el reloj sin depender de
  // un evento externo: cada 30 s repintamos.
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final eventos = ref.watch(eventosProvider);
    final cursos = ref.watch(cursosListProvider).valueOrNull ?? const <Curso>[];
    final cursosPorId = {for (final c in cursos) c.id: c};

    return Scaffold(
      appBar: AppBar(
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('Calendario'),
            const SizedBox(width: 12),
            _RelojLima(ahora: horaLima()),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Hoy',
            onPressed: () => setState(() {
              final hoy = DateTime.now();
              _mes = DateTime(hoy.year, hoy.month, 1);
              _dia = hoy;
            }),
            icon: const Icon(Icons.today),
          ),
          const BotonCamara(),
          IconButton(
            tooltip: 'Nuevo evento',
            onPressed: () => abrirEventoRapido(context, dia: _dia),
            icon: const Icon(Icons.add),
          ),
        ],
      ),
      body: eventos.when(
        loading: () => const Esqueleto(),
        error: (e, _) => Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  errorLegible(e, accion: 'cargar tu calendario'),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 12),
                TextButton(
                  onPressed: () => ref.invalidate(eventosProvider),
                  child: const Text('Reintentar'),
                ),
              ],
            ),
          ),
        ),
        data: (todos) => Column(
          children: [
            _ToggleVista(
              vista: _vista,
              onCambia: (v) => setState(() => _vista = v),
            ),
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 16),
              child: IndicadorSyncGoogle(),
            ),
            Expanded(
              child: switch (_vista) {
                VistaCalendario.mes => _vistaMes(todos, cursosPorId),
                VistaCalendario.semana => _vistaSemana(todos, cursosPorId),
                VistaCalendario.dia => _vistaDia(todos, cursosPorId),
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _vistaMes(List<Evento> todos, Map<String, Curso> cursosPorId) {
    return Column(
      children: [
        _CabeceraMes(
          mes: _mes,
          onPrev: () =>
              setState(() => _mes = DateTime(_mes.year, _mes.month - 1, 1)),
          onNext: () =>
              setState(() => _mes = DateTime(_mes.year, _mes.month + 1, 1)),
        ),
        _GridMes(
          mes: _mes,
          diaSeleccionado: _dia,
          eventos: todos,
          onTap: (d) {
            Tacto.ligero();
            setState(() => _dia = d);
          },
          onLongPress: (d) {
            // Abre un evento nuevo: vibra sin sonar (no se borra nada).
            Tacto.fuerte(null);
            setState(() => _dia = d);
            abrirEventoRapido(context, dia: d);
          },
        ),
        Divider(color: MatixColors.hairline, height: 1),
        Expanded(
          child: _ListaDelDia(
            dia: _dia,
            eventos: todos.where((e) => e.ocurreEn(_dia)).toList()
              ..sort((a, b) => a.iniciaEn.compareTo(b.iniciaEn)),
            clases: ref.watch(sesionesDelDiaProvider(_dia)),
            cursosPorId: cursosPorId,
          ),
        ),
      ],
    );
  }

  Widget _vistaDia(List<Evento> todos, Map<String, Curso> cursosPorId) {
    return Column(
      children: [
        _CabeceraDia(
          dia: _dia,
          onPrev: () =>
              setState(() => _dia = _dia.subtract(const Duration(days: 1))),
          onNext: () =>
              setState(() => _dia = _dia.add(const Duration(days: 1))),
        ),
        Divider(color: MatixColors.hairline, height: 1),
        Expanded(
          child: _ListaDelDia(
            dia: _dia,
            eventos: todos.where((e) => e.ocurreEn(_dia)).toList()
              ..sort((a, b) => a.iniciaEn.compareTo(b.iniciaEn)),
            clases: ref.watch(sesionesDelDiaProvider(_dia)),
            cursosPorId: cursosPorId,
          ),
        ),
      ],
    );
  }

  Widget _vistaSemana(List<Evento> todos, Map<String, Curso> cursosPorId) {
    final dias = diasDeSemana(_dia);
    return Column(
      children: [
        _CabeceraSemana(
          dias: dias,
          onPrev: () =>
              setState(() => _dia = _dia.subtract(const Duration(days: 7))),
          onNext: () =>
              setState(() => _dia = _dia.add(const Duration(days: 7))),
        ),
        Divider(color: MatixColors.hairline, height: 1),
        Expanded(
          child: _VistaSemana(
            dias: dias,
            eventos: todos,
            cursosPorId: cursosPorId,
            onTapDia: (d) => setState(() {
              Tacto.ligero();
              _dia = d;
              _vista = VistaCalendario.dia;
            }),
          ),
        ),
      ],
    );
  }
}

class _CabeceraMes extends StatelessWidget {
  const _CabeceraMes({
    required this.mes,
    required this.onPrev,
    required this.onNext,
  });
  final DateTime mes;
  final VoidCallback onPrev;
  final VoidCallback onNext;
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 8, 8),
      child: Row(
        children: [
          Expanded(
            child: Text(
              DateFormat.yMMMM('es').format(mes),
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: MatixColors.text,
              ),
            ),
          ),
          IconButton(onPressed: onPrev, icon: const Icon(Icons.chevron_left)),
          IconButton(onPressed: onNext, icon: const Icon(Icons.chevron_right)),
        ],
      ),
    );
  }
}

class _GridMes extends StatelessWidget {
  const _GridMes({
    required this.mes,
    required this.diaSeleccionado,
    required this.eventos,
    required this.onTap,
    this.onLongPress,
  });
  final DateTime mes;
  final DateTime diaSeleccionado;
  final List<Evento> eventos;
  final ValueChanged<DateTime> onTap;

  /// Mantener presionado un día = crear un evento ahí.
  final ValueChanged<DateTime>? onLongPress;

  @override
  Widget build(BuildContext context) {
    // Semana empieza en lunes.
    final firstDayOfMonth = DateTime(mes.year, mes.month, 1);
    final diaSemanaPrimero = (firstDayOfMonth.weekday + 6) % 7; // L=0..D=6
    final diasEnMes = DateTime(mes.year, mes.month + 1, 0).day;
    final celdas = <DateTime?>[];
    for (var i = 0; i < diaSemanaPrimero; i++) {
      celdas.add(null);
    }
    for (var d = 1; d <= diasEnMes; d++) {
      celdas.add(DateTime(mes.year, mes.month, d));
    }
    while (celdas.length % 7 != 0) {
      celdas.add(null);
    }

    final hoy = DateTime.now();

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Column(
        children: [
          Row(
            children: const ['L', 'M', 'X', 'J', 'V', 'S', 'D']
                .map(
                  (s) => Expanded(
                    child: Center(
                      child: Padding(
                        padding: EdgeInsets.symmetric(vertical: 6),
                        child: Text(
                          s,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.8,
                            color: MatixColors.muted,
                          ),
                        ),
                      ),
                    ),
                  ),
                )
                .toList(),
          ),
          for (var r = 0; r < celdas.length / 7; r++)
            Row(
              children: [
                for (var c = 0; c < 7; c++)
                  Expanded(
                    child: _CeldaDia(
                      dia: celdas[r * 7 + c],
                      esHoy:
                          celdas[r * 7 + c] != null &&
                          _mismoDia(celdas[r * 7 + c]!, hoy),
                      seleccionado:
                          celdas[r * 7 + c] != null &&
                          _mismoDia(celdas[r * 7 + c]!, diaSeleccionado),
                      tieneEventos:
                          celdas[r * 7 + c] != null &&
                          eventos.any((e) => e.ocurreEn(celdas[r * 7 + c]!)),
                      onTap: onTap,
                      onLongPress: onLongPress,
                    ),
                  ),
              ],
            ),
        ],
      ),
    );
  }

  bool _mismoDia(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;
}

class _CeldaDia extends StatelessWidget {
  const _CeldaDia({
    required this.dia,
    required this.esHoy,
    required this.seleccionado,
    required this.tieneEventos,
    required this.onTap,
    this.onLongPress,
  });
  final DateTime? dia;
  final bool esHoy;
  final bool seleccionado;
  final bool tieneEventos;
  final ValueChanged<DateTime> onTap;
  final ValueChanged<DateTime>? onLongPress;

  @override
  Widget build(BuildContext context) {
    if (dia == null) {
      return const SizedBox(height: 42);
    }
    final bg = seleccionado
        ? MatixColors.accent
        : (esHoy ? MatixColors.accent.withValues(alpha: 0.16) : null);
    final fg = seleccionado
        ? Colors.white
        : (esHoy ? MatixColors.accent : MatixColors.text);
    return InkResponse(
      onTap: () => onTap(dia!),
      onLongPress: onLongPress == null ? null : () => onLongPress!(dia!),
      radius: 24,
      child: Container(
        height: 42,
        margin: const EdgeInsets.all(2),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(10),
        ),
        alignment: Alignment.center,
        child: Stack(
          alignment: Alignment.center,
          children: [
            Text(
              '${dia!.day}',
              style: TextStyle(
                fontSize: 14,
                fontWeight: esHoy || seleccionado
                    ? FontWeight.w700
                    : FontWeight.w500,
                color: fg,
              ),
            ),
            if (tieneEventos)
              Positioned(
                bottom: 4,
                child: Container(
                  width: 5,
                  height: 5,
                  decoration: BoxDecoration(
                    color: seleccionado ? Colors.white : MatixColors.accent,
                    shape: BoxShape.circle,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _ListaDelDia extends StatelessWidget {
  const _ListaDelDia({
    required this.dia,
    required this.eventos,
    required this.clases,
    required this.cursosPorId,
  });
  final DateTime dia;
  final List<Evento> eventos;
  final List<(SesionClase, Curso?)> clases;
  final Map<String, Curso> cursosPorId;

  /// Una fila por cada vez que `e` ocurre en `dia`. Para un evento único es
  /// una sola fila con su hora real; para una serie recurrente, una fila por
  /// ocurrencia con la hora desplazada; `evento` es esa ocurrencia (que
  /// recuerda su serie en `Evento.serie`).
  List<_Fila> _filasDeEvento(Evento e) {
    final color = _colorEvento(e, cursosPorId);
    final regla = e.regla;
    if (regla == null) {
      return [
        _Fila(
          inicio: e.iniciaEn.toLocal(),
          fin: e.terminaEn?.toLocal(),
          titulo: tituloVisible(e.titulo),
          subtitulo: e.ubicacion,
          color: color,
          esClase: false,
          todoElDia: e.todoElDia,
          esRecurrente: false,
          evento: e,
        ),
      ];
    }
    final inicioSerie = e.iniciaEn.toLocal();
    final duracion = e.terminaEn?.toLocal().difference(inicioSerie);
    return [
      for (final occ in ocurrenciasEnDia(
        regla: regla,
        inicioSerie: inicioSerie,
        dia: dia,
      ))
        _Fila(
          inicio: occ,
          fin: duracion == null ? null : occ.add(duracion),
          titulo: tituloVisible(e.titulo),
          subtitulo: e.ubicacion,
          color: color,
          esClase: false,
          todoElDia: e.todoElDia,
          esRecurrente: true,
          // La ocurrencia (recuerda su serie): al tocarla se pregunta si
          // el cambio es solo para este día, para los siguientes o todos.
          evento: e.copyConInicio(occ.toUtc()),
        ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    // Mezclamos eventos y clases recurrentes en una sola lista
    // ordenada por hora de inicio. Para series recurrentes mostramos la
    // ocurrencia de este día (hora desplazada).
    final filas =
        <_Fila>[
          for (final e in eventos) ..._filasDeEvento(e),
          for (final entry in clases)
            _Fila(
              inicio: entry.$1.inicioEn(dia),
              fin: entry.$1.finEn(dia),
              titulo: '${entry.$2?.nombre ?? "Clase"} — Clase',
              subtitulo: entry.$1.ubicacion,
              color: _colorCurso(entry.$2?.color),
              esClase: true,
              todoElDia: false,
              sesion: entry.$1,
            ),
        ]..sort((a, b) {
          // "Todo el día" arriba; el resto por hora.
          if (a.todoElDia != b.todoElDia) return a.todoElDia ? -1 : 1;
          return a.inicio.compareTo(b.inicio);
        });

    // Detección de choques: para cada fila con hora fija, comprueba
    // si solapa con cualquier otra del mismo día.
    final choca = <bool>[for (var _ in filas) false];
    for (var i = 0; i < filas.length; i++) {
      final a = filas[i];
      if (a.todoElDia || a.fin == null) continue;
      for (var j = i + 1; j < filas.length; j++) {
        final b = filas[j];
        if (b.todoElDia || b.fin == null) continue;
        if (seSolapan(a.inicio, a.fin!, b.inicio, b.fin!)) {
          choca[i] = true;
          choca[j] = true;
        }
      }
    }

    if (filas.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Nada para ${DateFormat.yMMMMEEEEd('es').format(dia)}.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 13, color: MatixColors.muted),
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: () => abrirEventoRapido(context, dia: dia),
                icon: const Icon(Icons.add, size: 18),
                label: const Text('Agregar evento'),
              ),
            ],
          ),
        ),
      );
    }
    // "Palito" de la hora actual (solo si el día mostrado es hoy en Lima):
    // se inserta entre los eventos ya pasados y los que vienen.
    final mostrarAhora = _esHoyLima(dia);
    final idxAhora = mostrarAhora ? _indiceLineaAhora(filas) : -1;
    return ListView.builder(
      // Calendario vive en el HomeShell (extendBody): sin este guard
      // inferior los últimos eventos quedan tapados por la barra de nav.
      padding: EdgeInsets.fromLTRB(
        0,
        8,
        0,
        MatixLayout.bottomNavGuard(context),
      ),
      itemCount: filas.length + (mostrarAhora ? 1 : 0),
      // Las filas entran escalonadas (nada si el sistema pide menos movimiento).
      itemBuilder: (context, i) => Aparecer(
        orden: min(i, 8),
        child: Builder(
          builder: (context) {
            if (mostrarAhora && i == idxAhora) {
              return _LineaAhora(ahora: horaLima());
            }
            final fi = (mostrarAhora && i > idxAhora) ? i - 1 : i;
            final f = filas[fi];
            final tieneChoque = choca[fi];
            // Lo que ya terminó hoy se atenúa: la vista se lee de un vistazo.
            final yaPaso =
                mostrarAhora &&
                !f.todoElDia &&
                (f.fin ?? f.inicio).isBefore(horaLima());
            final tarjeta = Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: tieneChoque
                    ? MatixColors.red.withValues(alpha: 0.10)
                    : MatixColors.card,
                borderRadius: BorderRadius.circular(12),
                border: tieneChoque
                    ? Border.all(color: MatixColors.red.withValues(alpha: 0.40))
                    : null,
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: anchoColumnaHora,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        HoraEnUnaLinea(
                          alinear: AlignmentDirectional.centerEnd,
                          f.todoElDia
                              ? 'Todo el día'
                              : horaMatix(f.inicio),
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: MatixColors.text,
                          ),
                        ),
                        if (f.fin != null && !f.todoElDia)
                          HoraEnUnaLinea(
                            alinear: AlignmentDirectional.centerEnd,
                            horaMatix(f.fin!),
                            style: TextStyle(
                              fontSize: 11,
                              color: MatixColors.muted,
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  Container(
                    width: 4,
                    height: 38,
                    decoration: BoxDecoration(
                      color: f.color,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                tituloVisible(f.titulo),
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                  color: MatixColors.text,
                                ),
                              ),
                            ),
                            if (f.esRecurrente)
                              Padding(
                                padding: EdgeInsets.only(left: 6),
                                child: Icon(
                                  Icons.repeat,
                                  size: 14,
                                  color: MatixColors.muted,
                                ),
                              ),
                            if (f.esClase)
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: f.color.withValues(alpha: 0.14),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  'SEMANAL',
                                  style: TextStyle(
                                    fontSize: 9.5,
                                    fontWeight: FontWeight.w700,
                                    color: f.color,
                                  ),
                                ),
                              ),
                          ],
                        ),
                        if (f.subtitulo != null)
                          Text(
                            f.subtitulo!,
                            style: TextStyle(
                              fontSize: 12,
                              color: MatixColors.muted,
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            );
            final contenido = yaPaso
                ? Opacity(opacity: 0.5, child: tarjeta)
                : tarjeta;
            // Una clase abre su edición (día, horas, aula); un evento, el editor.
            final sesion = f.sesion;
            if (f.evento == null) {
              return Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
                child: sesion == null
                    ? contenido
                    : Material(
                        color: Colors.transparent,
                        child: InkWell(
                          borderRadius: BorderRadius.circular(12),
                          onTap: () => showDialog<void>(
                            context: context,
                            builder: (_) => SesionClaseDialog(
                              cursoId: sesion.cursoId,
                              sesion: sesion,
                            ),
                          ),
                          child: contenido,
                        ),
                      ),
              );
            }
            final ev = f.evento!;
            return Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
              child: Material(
                color: Colors.transparent,
                child: InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => NuevoEventoScreen(evento: ev),
                    ),
                  ),
                  child: contenido,
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

// ─── Toggle de vista (mes / semana / día) ───────────────────────────
class _ToggleVista extends StatelessWidget {
  const _ToggleVista({required this.vista, required this.onCambia});
  final VistaCalendario vista;
  final ValueChanged<VistaCalendario> onCambia;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
      child: SegmentedButton<VistaCalendario>(
        segments: const [
          ButtonSegment(value: VistaCalendario.mes, label: Text('Mes')),
          ButtonSegment(value: VistaCalendario.semana, label: Text('Semana')),
          ButtonSegment(value: VistaCalendario.dia, label: Text('Día')),
        ],
        selected: {vista},
        showSelectedIcon: false,
        onSelectionChanged: (s) => onCambia(s.first),
        style: const ButtonStyle(visualDensity: VisualDensity.compact),
      ),
    );
  }
}

// ─── Cabeceras de navegación (día / semana) ──────────────────────────
class _CabeceraNav extends StatelessWidget {
  const _CabeceraNav({
    required this.titulo,
    required this.onPrev,
    required this.onNext,
  });
  final String titulo;
  final VoidCallback onPrev;
  final VoidCallback onNext;
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 4, 8, 8),
      child: Row(
        children: [
          Expanded(
            child: Text(
              titulo,
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w700,
                color: MatixColors.text,
              ),
            ),
          ),
          IconButton(onPressed: onPrev, icon: const Icon(Icons.chevron_left)),
          IconButton(onPressed: onNext, icon: const Icon(Icons.chevron_right)),
        ],
      ),
    );
  }
}

class _CabeceraDia extends StatelessWidget {
  const _CabeceraDia({
    required this.dia,
    required this.onPrev,
    required this.onNext,
  });
  final DateTime dia;
  final VoidCallback onPrev;
  final VoidCallback onNext;
  @override
  Widget build(BuildContext context) {
    final txt = DateFormat('EEEE d MMM', 'es').format(dia);
    return _CabeceraNav(
      titulo: txt[0].toUpperCase() + txt.substring(1),
      onPrev: onPrev,
      onNext: onNext,
    );
  }
}

class _CabeceraSemana extends StatelessWidget {
  const _CabeceraSemana({
    required this.dias,
    required this.onPrev,
    required this.onNext,
  });
  final List<DateTime> dias;
  final VoidCallback onPrev;
  final VoidCallback onNext;
  @override
  Widget build(BuildContext context) {
    final ini = dias.first;
    final fin = dias.last;
    final rango =
        '${DateFormat.d('es').format(ini)} – ${DateFormat('d MMM', 'es').format(fin)}';
    return _CabeceraNav(titulo: rango, onPrev: onPrev, onNext: onNext);
  }
}

// ─── Vista de semana: 7 días con sus eventos ─────────────────────────
class _VistaSemana extends StatelessWidget {
  const _VistaSemana({
    required this.dias,
    required this.eventos,
    required this.cursosPorId,
    required this.onTapDia,
  });
  final List<DateTime> dias;
  final List<Evento> eventos;
  final Map<String, Curso> cursosPorId;
  final ValueChanged<DateTime> onTapDia;

  @override
  Widget build(BuildContext context) {
    return ListView(
      key: const Key('cal-semana-lista'),
      // Vista semana en el HomeShell (extendBody): el guard inferior deja
      // bajar hasta el domingo sin que lo tape la barra de navegación.
      padding: EdgeInsets.fromLTRB(
        0,
        8,
        0,
        MatixLayout.bottomNavGuard(context),
      ),
      children: [
        for (var i = 0; i < dias.length; i++)
          Aparecer(
            orden: i,
            child: _DiaSemanaSeccion(
              dia: dias[i],
              eventos: eventos.where((e) => e.ocurreEn(dias[i])).toList(),
              cursosPorId: cursosPorId,
              onTapDia: () => onTapDia(dias[i]),
            ),
          ),
      ],
    );
  }
}

class _ItemSemana {
  _ItemSemana({
    required this.inicio,
    required this.titulo,
    required this.color,
    required this.todoElDia,
    this.esClase = false,
    this.recurrente = false,
    this.evento,
  });
  final DateTime inicio;
  final String titulo;
  final Color color;
  final bool todoElDia;
  final bool esClase;
  final bool recurrente;
  final Evento? evento;
}

class _DiaSemanaSeccion extends ConsumerWidget {
  const _DiaSemanaSeccion({
    required this.dia,
    required this.eventos,
    required this.cursosPorId,
    required this.onTapDia,
  });
  final DateTime dia;
  final List<Evento> eventos; // ya filtrados a los que ocurren en `dia`
  final Map<String, Curso> cursosPorId;
  final VoidCallback onTapDia;

  bool _esHoy(DateTime d) {
    final h = DateTime.now();
    return d.year == h.year && d.month == h.month && d.day == h.day;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final clases = ref.watch(sesionesDelDiaProvider(dia));

    final items = <_ItemSemana>[];
    for (final e in eventos) {
      final color = _colorEvento(e, cursosPorId);
      final regla = e.regla;
      if (regla == null) {
        items.add(
          _ItemSemana(
            inicio: e.iniciaEn.toLocal(),
            titulo: tituloVisible(e.titulo),
            color: color,
            todoElDia: e.todoElDia,
            evento: e,
          ),
        );
      } else {
        final inicioSerie = e.iniciaEn.toLocal();
        for (final occ in ocurrenciasEnDia(
          regla: regla,
          inicioSerie: inicioSerie,
          dia: dia,
        )) {
          items.add(
            _ItemSemana(
              inicio: occ,
              titulo: tituloVisible(e.titulo),
              color: color,
              todoElDia: e.todoElDia,
              evento: e,
              recurrente: true,
            ),
          );
        }
      }
    }
    for (final entry in clases) {
      items.add(
        _ItemSemana(
          inicio: entry.$1.inicioEn(dia),
          titulo: '${entry.$2?.nombre ?? "Clase"} — Clase',
          color: _colorCurso(entry.$2?.color),
          todoElDia: false,
          esClase: true,
        ),
      );
    }
    items.sort((a, b) => a.inicio.compareTo(b.inicio));

    final esHoy = _esHoy(dia);
    final nombreDia = DateFormat('EEEE', 'es').format(dia);
    // "Palito" de la hora actual en la sección de HOY (Lima).
    final mostrarAhora = _esHoyLima(dia);
    final idxAhora = mostrarAhora ? _indiceLineaAhoraSemana(items) : -1;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        InkWell(
          onTap: onTapDia,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
            child: Row(
              children: [
                Container(
                  width: 30,
                  height: 30,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: esHoy ? MatixColors.accent : Colors.transparent,
                  ),
                  child: Text(
                    '${dia.day}',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: esHoy ? Colors.white : MatixColors.text,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Text(
                  nombreDia[0].toUpperCase() + nombreDia.substring(1),
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: MatixColors.muted,
                  ),
                ),
              ],
            ),
          ),
        ),
        if (items.isEmpty && !mostrarAhora)
          Padding(
            padding: EdgeInsets.fromLTRB(56, 0, 16, 8),
            child: Text(
              'Sin eventos',
              style: TextStyle(fontSize: 12.5, color: MatixColors.muted),
            ),
          )
        else ...[
          for (var k = 0; k < items.length; k++) ...[
            if (mostrarAhora && k == idxAhora) _LineaAhora(ahora: horaLima()),
            _ItemSemanaTile(item: items[k]),
          ],
          if (mostrarAhora && idxAhora >= items.length)
            _LineaAhora(ahora: horaLima()),
        ],
        Divider(color: MatixColors.hairline, height: 1),
      ],
    );
  }
}

class _ItemSemanaTile extends StatelessWidget {
  const _ItemSemanaTile({required this.item});
  final _ItemSemana item;

  @override
  Widget build(BuildContext context) {
    final fila = Padding(
      padding: const EdgeInsets.fromLTRB(16, 3, 16, 3),
      child: Row(
        children: [
          const SizedBox(width: 40),
          SizedBox(
            width: anchoColumnaHora,
            child: HoraEnUnaLinea(
              item.todoElDia ? 'Todo' : horaMatix(item.inicio),
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: MatixColors.text,
              ),
            ),
          ),
          Container(
            width: 4,
            height: 22,
            decoration: BoxDecoration(
              color: item.color,
              borderRadius: BorderRadius.circular(4),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              tituloVisible(item.titulo),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 13.5, color: MatixColors.text),
            ),
          ),
          if (item.recurrente)
            Icon(Icons.repeat, size: 13, color: MatixColors.muted),
        ],
      ),
    );
    final ev = item.evento;
    if (ev == null) return fila;
    return InkWell(
      onTap: () => Navigator.of(
        context,
      ).push(MaterialPageRoute(builder: (_) => NuevoEventoScreen(evento: ev))),
      child: fila,
    );
  }
}

class _Fila {
  _Fila({
    required this.inicio,
    required this.fin,
    required this.titulo,
    required this.subtitulo,
    required this.color,
    required this.esClase,
    required this.todoElDia,
    this.esRecurrente = false,
    this.evento,
    this.sesion,
  });
  final DateTime inicio;
  final DateTime? fin;
  final String titulo;
  final String? subtitulo;
  final Color color;
  final bool esClase;
  final bool todoElDia;

  /// `true` si la fila es una ocurrencia de un evento recurrente (no clase).
  final bool esRecurrente;

  /// El evento de origen, o `null` si la fila es una clase recurrente.
  final Evento? evento;

  /// La clase del horario, si la fila es una clase (se edita al tocarla).
  final SesionClase? sesion;
}

Color _colorCurso(String? hex) {
  if (hex == null || hex.length != 7) return MatixColors.accent;
  final v = int.tryParse(hex.substring(1), radix: 16);
  return v == null
      ? MatixColors.accent
      : MatixColors.legible(Color(0xFF000000 | v));
}

/// Color de la barra de un evento: su color propio si lo trae (p.ej.
/// el heredado de Google), si no el del curso asociado, si no acento.
Color _colorEvento(Evento e, Map<String, Curso> cursos) {
  if (e.color != null && e.color!.length == 7) return _colorCurso(e.color);
  final curso = e.cursoId == null ? null : cursos[e.cursoId];
  if (curso?.color != null) return _colorCurso(curso!.color);
  return MatixColors.accent;
}

// ─── Indicador de hora actual ("palito") + reloj ─────────────────────

int _minutosAhoraLima() {
  final a = horaLima();
  return a.hour * 60 + a.minute;
}

/// Índice donde cae "ahora" entre las filas del día (las ya pasadas
/// quedan arriba). Salta los eventos de todo el día (no tienen hora).
int _indiceLineaAhora(List<_Fila> filas) {
  final ahoraMin = _minutosAhoraLima();
  for (var i = 0; i < filas.length; i++) {
    if (filas[i].todoElDia) continue;
    if (filas[i].inicio.hour * 60 + filas[i].inicio.minute > ahoraMin) {
      return i;
    }
  }
  return filas.length;
}

/// Igual que `_indiceLineaAhora` pero para la vista semana (`_ItemSemana`).
int _indiceLineaAhoraSemana(List<_ItemSemana> items) {
  final ahoraMin = _minutosAhoraLima();
  for (var i = 0; i < items.length; i++) {
    if (items[i].todoElDia) continue;
    if (items[i].inicio.hour * 60 + items[i].inicio.minute > ahoraMin) {
      return i;
    }
  }
  return items.length;
}

/// Reloj en vivo (hora de Lima) para el AppBar. Recibe `ahora` como
/// parámetro para que cada tick produzca un widget distinto y se
/// repinte (un widget `const` sin args no se reconstruiría).
class _RelojLima extends StatelessWidget {
  const _RelojLima({required this.ahora});
  final DateTime ahora;
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: MatixColors.accent.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.schedule, size: 13, color: MatixColors.accent),
          const SizedBox(width: 4),
          Text(
            horaMatix(ahora),
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: MatixColors.accent,
            ),
          ),
        ],
      ),
    );
  }
}

/// El "palito" de la hora actual: un punto + la hora + una línea, en
/// rojo, que se intercala entre los eventos pasados y los que vienen.
/// `ahora` se pasa para forzar el repintado en cada tick.
class _LineaAhora extends StatelessWidget {
  const _LineaAhora({required this.ahora});
  final DateTime ahora;
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 5, 16, 5),
      child: Row(
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(
              color: MatixColors.red,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 6),
          HoraEnUnaLinea(
            horaMatix(ahora),
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: MatixColors.red,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Container(
              height: 2,
              color: MatixColors.red.withValues(alpha: 0.55),
            ),
          ),
        ],
      ),
    );
  }
}
