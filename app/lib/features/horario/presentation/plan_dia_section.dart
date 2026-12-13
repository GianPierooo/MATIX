import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/hub_refresh.dart';
import '../../../theme/matix_colors.dart';
import '../../push/presentation/confirmar_pendientes_card.dart';
import '../../universidad/providers/universidad_providers.dart';
import '../domain/plan_dia.dart';
import '../providers/horario_providers.dart';
import '../../../core/error_amable.dart';

/// Vista «Hoy»: el plan del día como línea de tiempo. Distingue lo FIJO
/// (clases, gym, anclas — inmovible) de lo PLANIFICADO (trabajo/skill/tarea —
/// tentativo y ajustable). Muestra el tiempo libre como libre, sin culpa.
class PlanDiaSection extends ConsumerStatefulWidget {
  const PlanDiaSection({super.key});

  @override
  ConsumerState<PlanDiaSection> createState() => _PlanDiaSectionState();
}

class _PlanDiaSectionState extends ConsumerState<PlanDiaSection> {
  // Ediciones de hora locales (clave del bloque → inicio/fin nuevos).
  final Map<String, ({String inicio, String fin})> _overrides = {};
  // Bloques saltados localmente (skills/tareas sin id de set).
  final Set<String> _ocultos = {};
  // Sugerencias que el usuario aceptó en un hueco → bloques tentativos locales.
  final List<BloquePlan> _aceptadas = [];
  // Huecos ya resueltos en la vista (aceptados o descartados): no se re-ofrecen.
  final Set<String> _huecosOcultos = {};
  bool _trabajando = false;

  List<BloquePlan> _visibles(PlanDia plan) {
    final lista = [...plan.bloques, ..._aceptadas]
        .where((b) => !_ocultos.contains(b.clave))
        .map((b) {
      final o = _overrides[b.clave];
      return o == null ? b : b.conHoras(o.inicio, o.fin);
    }).toList()
      ..sort((a, b) => a.inicioMin.compareTo(b.inicioMin));
    return lista;
  }

  /// Acepta una sugerencia de un hueco: la AGENDA como TAREA enganchada a su
  /// bloque (camino canónico, NUNCA un evento) y refresca el hub para que
  /// aparezca al instante en Tareas y en Tu día. Oculta la oferta optimista; si
  /// la red falla, la revierte.
  Future<void> _aceptarHueco(Hueco h) async {
    final s = h.sugerencia;
    if (s == null) return;
    setState(() {
      _huecosOcultos.add(h.clave);
      _trabajando = true;
    });
    try {
      await ref
          .read(horarioRepositoryProvider)
          .agendar([s.aBloque(h.inicioMin, h.durMin)]);
      invalidarHub(ref); // el plan recargado muestra la tarea agendada
      _aviso('Listo, lo agendé en tu día.');
    } on Object catch (e) {
      if (mounted) setState(() => _huecosOcultos.remove(h.clave));
      _aviso('No pude agendarlo. ${explicarError(e)}');
    } finally {
      if (mounted) setState(() => _trabajando = false);
    }
  }

  Future<void> _hecho(BloquePlan b) async {
    setState(() => _trabajando = true);
    try {
      if (b.tareaId != null || b.nodoId != null) {
        await ref
            .read(horarioRepositoryProvider)
            .completar(tareaId: b.tareaId, nodoId: b.nodoId);
        // Es la MISMA tarea que vive en /tareas y en el rollover: refrescamos
        // las tres vistas (antes solo el plan, así que la pestaña Tareas seguía
        // mostrando la tarea como pendiente).
        invalidarHub(ref);
      } else {
        // Skill u otro sin estado en el cerebro: lo cerramos en la vista.
        setState(() => _ocultos.add(b.clave));
      }
      _aviso('Listo, marqué «${b.titulo}». Bien ahí.');
    } on Object catch (e) {
      _aviso('No pude marcarlo. ${explicarError(e)}');
    } finally {
      if (mounted) setState(() => _trabajando = false);
    }
  }

  Future<void> _saltar(BloquePlan b) async {
    setState(() => _trabajando = true);
    try {
      if (b.setItemId != null) {
        await ref.read(horarioRepositoryProvider).saltar(b.setItemId!);
        // Saltar también cambia el rollover (este item ya no se va a arrastrar
        // como "no cumplido"); refrescamos todo el hub.
        invalidarHub(ref);
      } else {
        setState(() => _ocultos.add(b.clave));
      }
      _aviso('Lo salté por hoy, sin culpa.');
    } on Object catch (e) {
      _aviso('No pude saltarlo. ${explicarError(e)}');
    } finally {
      if (mounted) setState(() => _trabajando = false);
    }
  }

  Future<void> _editarHora(BloquePlan b) async {
    final actual = b.inicio.split(':');
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(
        hour: int.tryParse(actual[0]) ?? 8,
        minute: int.tryParse(actual.length > 1 ? actual[1] : '0') ?? 0,
      ),
      helpText: 'Mover «${b.titulo}»',
    );
    if (picked == null) return;
    final dur = b.finMin - b.inicioMin; // conserva la duración del bloque
    final nuevoIni = picked.hour * 60 + picked.minute;
    setState(() {
      _overrides[b.clave] = (
        inicio: hhmmDesdeMin(nuevoIni),
        fin: hhmmDesdeMin(nuevoIni + (dur > 0 ? dur : 30)),
      );
    });
  }

  Future<void> _replanificar() async {
    setState(() {
      _overrides.clear();
      _ocultos.clear();
      _aceptadas.clear();
      _huecosOcultos.clear();
    });
    ref.read(replanActivoProvider.notifier).state = true;
    ref.invalidate(planDiaProvider);
  }

  void _verDiaCompleto() {
    ref.read(replanActivoProvider.notifier).state = false;
    ref.invalidate(planDiaProvider);
  }

  /// Agenda TODO el plan tentativo como TAREAS del hub (camino canónico, nunca
  /// eventos): cada bloque engancha su tarea (existente o nueva) a su horario.
  /// Refresca el hub para que aparezca al instante en Tareas y Tu día.
  Future<void> _agendar(PlanDia plan) async {
    final tentativos = _visibles(plan).where((b) => b.tentativo).toList();
    if (tentativos.isEmpty) {
      _aviso('No hay nada tentativo para agendar.');
      return;
    }
    setState(() => _trabajando = true);
    try {
      final r = await ref.read(horarioRepositoryProvider).agendar(tentativos);
      final n = (r['agendadas'] as num?)?.toInt() ?? 0;
      invalidarHub(ref);
      _aviso(n == 0 ? 'Ya estaba todo agendado.' : 'Agendé $n en tu día.');
      // Cambió el plan → re-armar las notis proactivas (pre-actividad, resumen,
      // nudges) que reflejan el plan nuevo. Best-effort: silencia errores.
      try {
        await ref.read(notisProactivasServiceProvider).refrescar();
      } catch (_) {}
    } on Object catch (e) {
      _aviso('No pude agendar. ${explicarError(e)}');
    } finally {
      if (mounted) setState(() => _trabajando = false);
    }
  }

  void _aviso(String texto) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(texto)));
  }

  @override
  Widget build(BuildContext context) {
    final planAsync = ref.watch(planDiaProvider);
    final cursos = ref.watch(cursosListProvider).valueOrNull ?? const [];
    final colorPorCurso = <String, int>{
      for (final c in cursos)
        if (c.color != null && argbDeHex(c.color) != null)
          c.nombre: argbDeHex(c.color)!,
    };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _Header(
          esReplan: planAsync.valueOrNull?.esReplan ?? false,
          onReplan: _trabajando ? null : _replanificar,
          onDiaCompleto: _verDiaCompleto,
          onAgendar: (_trabajando || planAsync.valueOrNull == null)
              ? null
              : () => _agendar(planAsync.value!),
        ),
        planAsync.when(
          loading: () => const _Loader(),
          error: (e, _) => _ErrorLinea(
            onReintentar: () => ref.invalidate(planDiaProvider),
          ),
          data: (plan) {
            final bloques = _visibles(plan);
            if (bloques.isEmpty) {
              return _Vacio(onGenerar: () => ref.invalidate(planDiaProvider));
            }
            // Apartado de huecos libres: ventanas reales que quedan libres, con
            // una sugerencia dosificada que cabe (la casa el cerebro). Se
            // ocultan los micro-huecos y los ya resueltos en la vista.
            final huecos = plan.huecos
                .where((h) =>
                    h.durMin >= 20 && !_huecosOcultos.contains(h.clave))
                .toList();
            return Column(
              children: [
                for (final b in bloques)
                  _BloqueFila(
                    bloque: b,
                    colorCurso: colorPorCurso[b.titulo],
                    habilitado: !_trabajando,
                    onHecho: () => _hecho(b),
                    onSaltar: () => _saltar(b),
                    onEditarHora: () => _editarHora(b),
                  ),
                // Pendientes de confirmar (in-app, no depende de la noti). Es
                // el respaldo para Honor/MagicOS, donde las notis pueden no
                // entregar: el seguimiento que alimenta la evolución vive aquí.
                const ConfirmarPendientesCard(compact: true),
                if (huecos.isNotEmpty)
                  _HuecosApartado(
                    huecos: huecos,
                    habilitado: !_trabajando,
                    onHacer: _aceptarHueco,
                    onSaltar: (h) =>
                        setState(() => _huecosOcultos.add(h.clave)),
                  ),
                if (plan.fuera.isNotEmpty) _FueraFila(fuera: plan.fuera),
              ],
            );
          },
        ),
      ],
    );
  }
}

// ── Sub-widgets ──────────────────────────────────────────────────────────────

class _Header extends StatelessWidget {
  const _Header({
    required this.esReplan,
    required this.onReplan,
    required this.onDiaCompleto,
    required this.onAgendar,
  });
  final bool esReplan;
  final VoidCallback? onReplan;
  final VoidCallback onDiaCompleto;
  final VoidCallback? onAgendar;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(22, 18, 14, 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Text(
            esReplan ? 'TU DÍA · RESTO' : 'TU DÍA',
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              letterSpacing: 1.0,
              color: MatixColors.muted,
            ),
          ),
          const Spacer(),
          if (esReplan)
            _AccionTexto(label: 'Día completo', onTap: onDiaCompleto)
          else
            _AccionTexto(label: 'Replanifica', onTap: onReplan),
          _AccionTexto(label: 'Agendar', onTap: onAgendar),
        ],
      ),
    );
  }
}

class _AccionTexto extends StatelessWidget {
  const _AccionTexto({required this.label, required this.onTap});
  final String label;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: onTap == null ? MatixColors.muted : MatixColors.accent,
          ),
        ),
      ),
    );
  }
}

Color _colorTipo(String tipo, int? colorCurso) {
  if (colorCurso != null) return MatixColors.legible(Color(colorCurso));
  switch (tipo) {
    case 'clase':
      return MatixColors.teal;
    case 'evento':
      return MatixColors.purple;
    case 'ancla':
      return MatixColors.muted;
    case 'skill':
      return MatixColors.pink;
    case 'tarea':
      return MatixColors.amber;
    case 'trabajo':
    default:
      return MatixColors.accent;
  }
}

class _BloqueFila extends StatelessWidget {
  const _BloqueFila({
    required this.bloque,
    required this.colorCurso,
    required this.habilitado,
    required this.onHecho,
    required this.onSaltar,
    required this.onEditarHora,
  });
  final BloquePlan bloque;
  final int? colorCurso;
  final bool habilitado;
  final VoidCallback onHecho;
  final VoidCallback onSaltar;
  final VoidCallback onEditarHora;

  @override
  Widget build(BuildContext context) {
    final color = _colorTipo(bloque.tipo, colorCurso);
    final fijo = bloque.esFijo;
    final contexto = bloque.proyecto ?? bloque.skill;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 3, 16, 3),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: MatixColors.card,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: fijo ? MatixColors.hairline : color.withValues(alpha: 0.35),
          ),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            // Barra de color + horas.
            Container(width: 3, height: 38, color: color),
            const SizedBox(width: 10),
            SizedBox(
              width: 44,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    bloque.inicio,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: MatixColors.text,
                    ),
                  ),
                  Text(
                    bloque.fin,
                    style: TextStyle(fontSize: 11, color: MatixColors.muted),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    bloque.titulo,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: MatixColors.text,
                      height: 1.3,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Row(
                    children: [
                      Icon(
                        fijo ? Icons.lock_outline : Icons.drag_indicator,
                        size: 12,
                        color: MatixColors.muted,
                      ),
                      const SizedBox(width: 4),
                      Flexible(
                        child: Text(
                          fijo
                              ? 'fijo'
                              : (contexto != null
                                  ? '$contexto · tentativo'
                                  : 'tentativo'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11,
                            color: MatixColors.muted,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            // Acciones solo para lo planificado (lo fijo no se toca aquí).
            if (!fijo) ...[
              _AccionIcono(
                icon: Icons.check_circle_outline,
                color: MatixColors.green,
                tooltip: 'Hecho',
                onTap: habilitado ? onHecho : null,
              ),
              _AccionIcono(
                icon: Icons.schedule,
                color: MatixColors.muted,
                tooltip: 'Cambiar hora',
                onTap: habilitado ? onEditarHora : null,
              ),
              _AccionIcono(
                icon: Icons.skip_next_outlined,
                color: MatixColors.muted,
                tooltip: 'Saltar',
                onTap: habilitado ? onSaltar : null,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _AccionIcono extends StatelessWidget {
  const _AccionIcono({
    required this.icon,
    required this.color,
    required this.tooltip,
    required this.onTap,
  });
  final IconData icon;
  final Color color;
  final String tooltip;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) {
    return IconButton(
      onPressed: onTap,
      icon: Icon(icon, size: 20),
      color: color,
      tooltip: tooltip,
      visualDensity: VisualDensity.compact,
      constraints: const BoxConstraints(minWidth: 34, minHeight: 34),
      padding: EdgeInsets.zero,
    );
  }
}

/// Apartado «Huecos libres»: su propia sección legible con las ventanas libres
/// del día. Para cada hueco, UNA sugerencia dosificada tocable que de verdad
/// cabe (la casa el cerebro), o el hueco como tiempo libre, sin culpa.
class _HuecosApartado extends StatelessWidget {
  const _HuecosApartado({
    required this.huecos,
    required this.habilitado,
    required this.onHacer,
    required this.onSaltar,
  });
  final List<Hueco> huecos;
  final bool habilitado;
  final void Function(Hueco) onHacer;
  final void Function(Hueco) onSaltar;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(22, 16, 14, 6),
          child: Row(
            children: [
              Icon(Icons.bubble_chart_outlined,
                  size: 14, color: MatixColors.muted),
              SizedBox(width: 6),
              Text(
                'HUECOS LIBRES',
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1.0,
                  color: MatixColors.muted,
                ),
              ),
            ],
          ),
        ),
        for (final h in huecos)
          _HuecoFila(
            hueco: h,
            habilitado: habilitado,
            onHacer: () => onHacer(h),
            onSaltar: () => onSaltar(h),
          ),
      ],
    );
  }
}

/// Una fila del apartado: la ventana libre legible ("09:00–10:00 · Libre 1 h")
/// y, si hay, UNA sugerencia dosificada tocable (skill o tarea de proyecto).
class _HuecoFila extends StatelessWidget {
  const _HuecoFila({
    required this.hueco,
    required this.habilitado,
    required this.onHacer,
    required this.onSaltar,
  });
  final Hueco hueco;
  final bool habilitado;
  final VoidCallback onHacer;
  final VoidCallback onSaltar;

  @override
  Widget build(BuildContext context) {
    final sug = hueco.sugerencia;
    final color = _colorTipo(sug?.tipo ?? 'tarea', null);

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 3, 16, 3),
      child: Container(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
        decoration: BoxDecoration(
          color: MatixColors.card,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: sug == null
                ? MatixColors.hairline
                : color.withValues(alpha: 0.30),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.schedule, size: 13, color: MatixColors.muted),
                const SizedBox(width: 6),
                Text(
                  '${hueco.inicio}–${hueco.fin}',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: MatixColors.text,
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  'Libre · ${hueco.etiqueta}',
                  style: TextStyle(
                    fontSize: 11.5,
                    color: MatixColors.muted,
                    fontStyle: FontStyle.italic,
                  ),
                ),
              ],
            ),
            if (sug != null) ...[
              const SizedBox(height: 8),
              Row(
                children: [
                  Container(width: 3, height: 30, color: color),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          sug.titulo,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                            color: MatixColors.text,
                            height: 1.3,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          () {
                            final ctx = sug.proyecto ?? sug.skill;
                            return ctx != null
                                ? '$ctx · ~${sug.durMin} min'
                                : '~${sug.durMin} min';
                          }(),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11,
                            color: MatixColors.muted,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _SugChip(
                    texto: 'Hacer',
                    primario: true,
                    enabled: habilitado,
                    onTap: onHacer,
                  ),
                  _SugChip(
                    texto: 'Ahora no',
                    primario: false,
                    enabled: habilitado,
                    onTap: onSaltar,
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Chip tocable de la sugerencia (mismo lenguaje visual que las opciones de
/// Matix: pastilla redonda acento).
class _SugChip extends StatelessWidget {
  const _SugChip({
    required this.texto,
    required this.primario,
    required this.enabled,
    required this.onTap,
  });
  final String texto;
  final bool primario;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: primario
          ? MatixColors.accent
          : MatixColors.accent.withValues(alpha: 0.12),
      borderRadius: BorderRadius.circular(99),
      child: InkWell(
        borderRadius: BorderRadius.circular(99),
        onTap: enabled ? onTap : null,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
          child: Text(
            texto,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: primario ? Colors.white : MatixColors.accent,
            ),
          ),
        ),
      ),
    );
  }
}

class _FueraFila extends StatelessWidget {
  const _FueraFila({required this.fuera});
  final List<FueraPlan> fuera;
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 2),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: MatixColors.card,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: MatixColors.amber.withValues(alpha: 0.35)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.inbox_outlined,
                    size: 16, color: MatixColors.amber),
                const SizedBox(width: 8),
                Text(
                  'No entró hoy (${fuera.length})',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: MatixColors.text,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            for (final f in fuera)
              Padding(
                padding: const EdgeInsets.only(bottom: 2),
                child: Text(
                  '· ${f.titulo}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 12.5, color: MatixColors.muted),
                ),
              ),
            const SizedBox(height: 2),
            Text(
              'Lo movemos a mañana, sin amontonar.',
              style: TextStyle(fontSize: 11.5, color: MatixColors.muted),
            ),
          ],
        ),
      ),
    );
  }
}

class _Vacio extends StatelessWidget {
  const _Vacio({required this.onGenerar});
  final VoidCallback onGenerar;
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
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Aún no hay plan para hoy.',
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
                color: MatixColors.text,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Te lo armo con tus compromisos y lo que toca avanzar.',
              style: TextStyle(fontSize: 12.5, color: MatixColors.muted, height: 1.35),
            ),
            const SizedBox(height: 10),
            GestureDetector(
              onTap: onGenerar,
              behavior: HitTestBehavior.opaque,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                decoration: BoxDecoration(
                  color: MatixColors.accent,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Text(
                  'Generar plan de hoy',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Loader extends StatelessWidget {
  const _Loader();
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.symmetric(vertical: 18),
      child: Center(
        child: SizedBox(
          width: 22,
          height: 22,
          child: CircularProgressIndicator(strokeWidth: 2.4, color: MatixColors.accent),
        ),
      ),
    );
  }
}

class _ErrorLinea extends StatelessWidget {
  const _ErrorLinea({required this.onReintentar});
  final VoidCallback onReintentar;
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
            Expanded(
              child: Text(
                'No pude traer el plan de hoy.',
                style: TextStyle(fontSize: 13, color: MatixColors.muted),
              ),
            ),
            _AccionTexto(label: 'Reintentar', onTap: onReintentar),
          ],
        ),
      ),
    );
  }
}
