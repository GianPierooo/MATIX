import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/comandos/fechas_es.dart' show ahoraLima;
import '../../../core/movimiento.dart';
import '../../../theme/matix_colors.dart';
import '../../../widgets/estados.dart';
import '../domain/historial.dart';
import '../domain/plan_semanal.dart';
import '../domain/sesion.dart';
import '../providers/ejercicio_providers.dart';
import 'entreno_rapido_sheet.dart' show mostrarEntrenoRapido;
import '../../cuerpo/presentation/piezas_cuerpo.dart' show finDeLista;
import 'tarjeta_entrenador.dart';
import 'widgets_entreno.dart';
import '../../../core/formatos.dart';

const _meses = [
  'enero',
  'febrero',
  'marzo',
  'abril',
  'mayo',
  'junio',
  'julio',
  'agosto',
  'septiembre',
  'octubre',
  'noviembre',
  'diciembre',
];

String _fechaCorta(DateTime d) =>
    '${nombresDias[d.weekday - 1].substring(0, 3).toLowerCase()} ${d.day} de ${_meses[d.month - 1]}';

/// Historial y progreso: calendario de días entrenados, racha, volumen por
/// semana, récords y sesiones.
class HistorialScreen extends ConsumerStatefulWidget {
  const HistorialScreen({super.key, this.sesionInicial});

  /// Si viene (desde la búsqueda), se abre su detalle al entrar.
  final Sesion? sesionInicial;

  @override
  ConsumerState<HistorialScreen> createState() => _HistorialScreenState();
}

class _HistorialScreenState extends ConsumerState<HistorialScreen> {
  @override
  void initState() {
    super.initState();
    final s = widget.sesionInicial;
    if (s != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _detalle(context, s);
      });
    }
  }

  late DateTime _mes = () {
    final h = ahoraLima();
    return DateTime.utc(h.year, h.month);
  }();

  Future<void> _borrar(Sesion s) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('¿Borrar este entreno?'),
        content: Text(
          '${s.titulo}, ${_fechaCorta(s.dia)}. No se puede deshacer.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Borrar'),
          ),
        ],
      ),
    );
    if (ok != true || s.id == null) return;
    try {
      await ref.read(ejercicioRepoProvider).borrarSesion(s.id!);
      refrescarEntreno(ref);
    } catch (e) {
      if (mounted) avisarError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final sesiones = ref.watch(sesionesProvider);
    final plan =
        ref.watch(planSemanalProvider).valueOrNull ?? PlanSemanal.vacio;
    return Scaffold(
      appBar: AppBar(title: const Text('Historial')),
      body: sesiones.when(
        loading: () => const Esqueleto(filas: 6),
        error: (e, _) =>
            EstadoError(onReintentar: () => ref.invalidate(sesionesProvider)),
        data: (ss) {
          if (ss.isEmpty) {
            // Invita a la primera: empezar lo de hoy o anotar uno ya hecho.
            return EstadoVacio(
              texto: 'Aún no hay entrenos guardados.',
              ejemplo:
                  'Cuando termines uno, aquí verás tu racha, tu volumen y tus récords.',
              accion: 'Entrenar o anotar uno',
              onAccion: () => mostrarEntrenoRapido(context),
            );
          }
          final hoy = ahoraLima();
          final dias = {for (final s in ss) diaDe(s.dia)};
          final racha = rachaEntrenos(dias, plan, hoy);
          final semanas = semanasCumplidas(
            dias,
            plan.diasPorSemana == 0 ? 1 : plan.diasPorSemana,
            hoy,
          );
          final vol = volumenSemanal(ss, hoy);
          final recs = records(ss).values.toList()
            ..sort(
              (a, b) => (b.dia ?? DateTime(0)).compareTo(a.dia ?? DateTime(0)),
            );
          return ListView(
            padding: EdgeInsets.fromLTRB(16, 8, 16, finDeLista(context)),
            // Todo entra escalonado: datos, calendario, volumen, récords y
            // la lista de entrenos (el escalón se corta a partir del noveno).
            children: [
              for (final (i, w) in <Widget>[
                Row(
                  children: [
                    _Dato('$racha', 'entrenos de racha'),
                    const SizedBox(width: 8),
                    _Dato(
                      '$semanas',
                      semanas == 1 ? 'semana cumplida' : 'semanas cumplidas',
                    ),
                    const SizedBox(width: 8),
                    _Dato('${ss.length}', 'entrenos en 6 meses'),
                  ],
                ),
                const SizedBox(height: 12),
                _Calendario(
                  mes: _mes,
                  dias: dias,
                  plan: plan,
                  cambiar: (m) => setState(() => _mes = m),
                ),
                const TituloSeccion('Volumen por semana'),
                _Barras(vol),
                if (recs.isNotEmpty) ...[
                  const TituloSeccion('Récords'),
                  TarjetaEntreno(
                    child: Column(
                      children: [
                        for (final r in recs.take(15))
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 5),
                            child: Row(
                              children: [
                                Expanded(child: Text(r.ejercicio)),
                                Text(
                                  r.texto,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
                const SeriesPorMusculo(),
                const TituloSeccion('Entrenos'),
                for (final s in ss.take(40))
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: TarjetaEntreno(
                      onTap: () => _detalle(context, s),
                      padding: const EdgeInsets.fromLTRB(14, 10, 4, 10),
                      child: Row(
                        children: [
                          Icon(
                            s.tipo == TipoSesion.box
                                ? Icons.sports_mma_outlined
                                : s.carrera != null && s.series.isEmpty
                                ? Icons.directions_run_rounded
                                : Icons.fitness_center,
                            color: colorEntreno,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  s.titulo,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                Text(
                                  [
                                    _fechaCorta(s.dia),
                                    if (s.duracionMin != null &&
                                        s.duracionMin! > 0)
                                      '${s.duracionMin} min',
                                    if (s.box != null)
                                      '${s.box!.rounds} rounds',
                                    if (s.series.isNotEmpty)
                                      '${s.series.length} series',
                                    if (s.carrera != null)
                                      '${s.carrera!.minutos} de trote',
                                    if (s.sensacion != null)
                                      s.sensacion!.etiqueta.toLowerCase(),
                                  ].join(' · '),
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: MatixColors.muted,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            tooltip: 'Borrar',
                            onPressed: () => _borrar(s),
                            icon: const Icon(Icons.delete_outline, size: 20),
                          ),
                        ],
                      ),
                    ),
                  ),
              ].indexed)
                Aparecer(orden: i, child: w),
            ],
          );
        },
      ),
    );
  }

  void _detalle(BuildContext context, Sesion s) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (_) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          children: [
            Text(
              s.titulo,
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
            ),
            Text(
              _fechaCorta(s.dia),
              style: TextStyle(color: MatixColors.muted),
            ),
            const SizedBox(height: 12),
            if (s.box != null)
              Text(
                '${s.box!.modalidad.etiqueta}: ${s.box!.rounds} rounds de '
                '${s.box!.roundSeg ~/ 60} min',
              ),
            if (s.carrera case final c?)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Text(
                  [
                    'Trote: ${c.minutos} min',
                    if (c.km != null)
                      '${numeroMatix(c.km!, hastaDecimales: 1)} km',
                    ?c.ritmo,
                  ].join(' · '),
                ),
              ),
            if (s.sensacion != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Text('Se sintió: ${s.sensacion!.etiqueta}'),
              ),
            for (final g in _agrupar(s.series).entries)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Text(
                  '${g.key}: ${g.value.every((x) => !x.conValor) ? '${g.value.length} series' : g.value.map((x) => x.segundos != null ? '${x.segundos} s' : '${x.reps ?? 0}${x.lastreKg != null ? ' (+${numeroMatix(x.lastreKg!, hastaDecimales: 1)} kg)' : ''}').join(', ')}',
                ),
              ),
            if (s.series.isEmpty && s.box == null && s.carrera == null)
              Text(
                'Registrado sin series.',
                style: TextStyle(color: MatixColors.muted),
              ),
            if (s.notas != null) ...[
              const SizedBox(height: 8),
              Text(s.notas!, style: TextStyle(color: MatixColors.muted)),
            ],
          ],
        ),
      ),
    );
  }
}

Map<String, List<SerieRegistrada>> _agrupar(List<SerieRegistrada> xs) {
  final m = <String, List<SerieRegistrada>>{};
  for (final x in xs) {
    (m[x.ejercicio] ??= []).add(x);
  }
  return m;
}

class _Dato extends StatelessWidget {
  const _Dato(this.valor, this.texto);
  final String valor;
  final String texto;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: TarjetaEntreno(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 6),
        child: Column(
          children: [
            Text(
              valor,
              style: TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.w800,
                color: MatixColors.text,
              ),
            ),
            Text(
              texto,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12, color: MatixColors.muted),
            ),
          ],
        ),
      ),
    );
  }
}

class _Calendario extends StatelessWidget {
  const _Calendario({
    required this.mes,
    required this.dias,
    required this.plan,
    required this.cambiar,
  });
  final DateTime mes;
  final Set<DateTime> dias;
  final PlanSemanal plan;
  final ValueChanged<DateTime> cambiar;

  @override
  Widget build(BuildContext context) {
    final primero = DateTime.utc(mes.year, mes.month);
    final ultimo = DateTime.utc(mes.year, mes.month + 1, 0);
    final hoy = diaDe(ahoraLima());
    final vacios = primero.weekday - 1;
    final enMes = dias
        .where((d) => d.year == mes.year && d.month == mes.month)
        .length;
    return TarjetaEntreno(
      child: Column(
        children: [
          Row(
            children: [
              IconButton(
                tooltip: 'Mes anterior',
                onPressed: () => cambiar(DateTime.utc(mes.year, mes.month - 1)),
                icon: const Icon(Icons.chevron_left),
              ),
              Expanded(
                child: Text(
                  '${_meses[mes.month - 1][0].toUpperCase()}${_meses[mes.month - 1].substring(1)} ${mes.year} · $enMes ${enMes == 1 ? 'entreno' : 'entrenos'}',
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
              IconButton(
                tooltip: 'Mes siguiente',
                onPressed: () => cambiar(DateTime.utc(mes.year, mes.month + 1)),
                icon: const Icon(Icons.chevron_right),
              ),
            ],
          ),
          Row(
            children: [
              for (final i in inicialesDias)
                Expanded(
                  child: Text(
                    i,
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 12, color: MatixColors.muted),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 4),
          GridView.count(
            crossAxisCount: 7,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            children: [
              for (var i = 0; i < vacios; i++) const SizedBox(),
              for (var d = 1; d <= ultimo.day; d++)
                _CeldaDia(
                  dia: DateTime.utc(mes.year, mes.month, d),
                  hecho: dias.contains(DateTime.utc(mes.year, mes.month, d)),
                  planificado: plan.tocaEl(
                    DateTime.utc(mes.year, mes.month, d),
                  ),
                  hoy: hoy,
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _CeldaDia extends StatelessWidget {
  const _CeldaDia({
    required this.dia,
    required this.hecho,
    required this.planificado,
    required this.hoy,
  });
  final DateTime dia;
  final bool hecho;
  final bool planificado;
  final DateTime hoy;

  @override
  Widget build(BuildContext context) {
    final c = colorEntreno;
    final futuro = dia.isAfter(hoy);
    final falto = !futuro && dia != hoy && planificado && !hecho;
    return Padding(
      padding: const EdgeInsets.all(3),
      child: Container(
        alignment: Alignment.center,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: hecho ? c : Colors.transparent,
          border: dia == hoy
              ? Border.all(color: MatixColors.text, width: 1.5)
              : planificado && futuro
              ? Border.all(color: c.withValues(alpha: 0.5))
              : null,
        ),
        child: Text(
          '${dia.day}',
          style: TextStyle(
            fontSize: 13,
            fontWeight: hecho ? FontWeight.w700 : FontWeight.w400,
            color: hecho
                ? MatixColors.tintaSobre(c)
                : falto
                ? MatixColors.amber
                : MatixColors.text,
          ),
        ),
      ),
    );
  }
}

class _Barras extends StatelessWidget {
  const _Barras(this.vol);
  final List<({DateTime lunes, int reps, int sesiones})> vol;

  @override
  Widget build(BuildContext context) {
    final max = vol.fold(0, (a, v) => v.reps > a ? v.reps : a);
    return TarjetaEntreno(
      child: Column(
        children: [
          SizedBox(
            height: 120,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                for (final (i, v) in vol.indexed)
                  Expanded(
                    child: Semantics(
                      label:
                          'Semana del ${v.lunes.day}/${v.lunes.month}: ${v.reps} repeticiones, ${v.sesiones} entrenos',
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          if (v.reps > 0)
                            Text(
                              '${v.reps}',
                              style: TextStyle(
                                fontSize: 10,
                                color: MatixColors.muted,
                              ),
                            ),
                          TweenAnimationBuilder<double>(
                            // begin: 0 → la primera vez crecen desde el piso; luego animan
                            // del alto anterior al nuevo.
                            tween: Tween(
                              begin: 0,
                              end: max == 0 ? 0 : v.reps / max,
                            ),
                            duration: duracionMov(
                              context,
                              MovMatix.larga + MovMatix.escalon * i,
                            ),
                            curve: MovMatix.curva,
                            builder: (_, f, _) => Container(
                              height: 4 + 90 * f,
                              margin: const EdgeInsets.symmetric(horizontal: 5),
                              decoration: BoxDecoration(
                                color: i == vol.length - 1
                                    ? colorEntreno
                                    : colorEntreno.withValues(alpha: 0.45),
                                borderRadius: BorderRadius.circular(6),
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
          const SizedBox(height: 6),
          Row(
            children: [
              for (final v in vol)
                Expanded(
                  child: Text(
                    '${v.lunes.day}/${v.lunes.month}',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 10, color: MatixColors.muted),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            'Repeticiones por semana (lunes a domingo)',
            style: TextStyle(fontSize: 12, color: MatixColors.muted),
          ),
        ],
      ),
    );
  }
}
