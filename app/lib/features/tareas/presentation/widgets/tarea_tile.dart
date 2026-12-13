import '../../../../core/comandos/fechas_es.dart';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../../core/errores_legibles.dart';
import '../../../../core/movimiento.dart';
import '../../../../core/urgencia.dart';
import '../../../../theme/matix_colors.dart';
import '../../domain/tarea.dart';

class TareaTile extends StatefulWidget {
  const TareaTile({
    super.key,
    required this.tarea,
    required this.onToggleCompletada,
    required this.onTap,
    this.metaSecundaria,
  });

  final Tarea tarea;

  /// Guarda el cambio. Si lanza (sin internet), la fila vuelve a como
  /// estaba y avisa.
  final FutureOr<void> Function(bool) onToggleCompletada;
  final VoidCallback onTap;

  /// Texto adicional bajo el título (ej. el curso, la categoría).
  /// Si es null, se omite.
  final String? metaSecundaria;

  @override
  State<TareaTile> createState() => _TareaTileState();
}

class _TareaTileState extends State<TareaTile> {
  /// Lo que el usuario acaba de marcar, mientras llega la lista nueva: así
  /// el check y el tachado se ven al instante.
  bool? _optimista;

  @override
  void didUpdateWidget(TareaTile old) {
    super.didUpdateWidget(old);
    if (old.tarea.completada != widget.tarea.completada ||
        old.tarea.id != widget.tarea.id) {
      _optimista = null;
    }
  }

  /// Mientras se guarda, otro toque no hace nada (un doble toque
  /// completaba y reabría en un instante).
  bool _guardando = false;

  Future<void> _toggle(bool v) async {
    if (_guardando) return;
    if (v) {
      Tacto.exito();
    } else {
      Tacto.ligero();
    }
    setState(() {
      _optimista = v;
      _guardando = true;
    });
    try {
      await widget.onToggleCompletada(v);
    } catch (e) {
      if (!mounted) return;
      setState(() => _optimista = null);
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(
          SnackBar(content: Text('No pude marcarla. ${textoDeError(e)}')),
        );
    } finally {
      if (mounted) setState(() => _guardando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tarea = widget.tarea;
    final completada = _optimista ?? tarea.completada;
    final color = _colorPrioridad(tarea.prioridad);
    final vencida = tarea.estaVencida && !completada;
    final dur = duracionMov(context, MovMatix.media);

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
      child: Material(
        color: vencida
            ? MatixColors.red.withValues(alpha: 0.10)
            : MatixColors.card,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: widget.onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _Checkbox(completada: completada, onChanged: _toggle),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 7,
                            height: 7,
                            decoration: BoxDecoration(
                              color: color,
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: AnimatedDefaultTextStyle(
                              duration: dur,
                              curve: MovMatix.curva,
                              style: TextStyle(
                                fontSize: 14.5,
                                fontWeight: FontWeight.w600,
                                color: completada
                                    ? MatixColors.muted
                                    : MatixColors.text,
                                decoration: completada
                                    ? TextDecoration.lineThrough
                                    : TextDecoration.none,
                                decorationColor: MatixColors.muted,
                                height: 1.25,
                                letterSpacing: -0.1,
                              ),
                              child: Text(tarea.titulo),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 5),
                      Row(
                        children: [
                          if (widget.metaSecundaria != null) ...[
                            _Chip(
                              text: widget.metaSecundaria!,
                              color: MatixColors.muted,
                            ),
                            const SizedBox(width: 8),
                          ],
                          _VenceLabel(tarea: tarea),
                        ],
                      ),
                    ],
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

class _Checkbox extends StatelessWidget {
  const _Checkbox({required this.completada, required this.onChanged});
  final bool completada;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final dur = duracionMov(context, MovMatix.corta);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => onChanged(!completada),
      child: Semantics(
        checked: completada,
        label: completada ? 'Hecha' : 'Marcar como hecha',
        child: AnimatedScale(
          // Pequeño "pop" al marcar.
          scale: completada ? 1.0 : 0.92,
          duration: dur,
          curve: Curves.easeOutBack,
          child: AnimatedContainer(
            duration: dur,
            curve: MovMatix.curva,
            width: 22,
            height: 22,
            margin: const EdgeInsets.only(top: 1),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: completada ? MatixColors.green : Colors.transparent,
              border: completada
                  ? null
                  : Border.all(
                      color: MatixColors.tinte.withValues(alpha: 0.18),
                      width: 1.8,
                    ),
            ),
            child: AnimatedSwitcher(
              duration: dur,
              transitionBuilder: (c, a) => ScaleTransition(scale: a, child: c),
              child: completada
                  ? Icon(
                      Icons.check,
                      key: const ValueKey('si'),
                      size: 14,
                      color: MatixColors.bg,
                    )
                  : const SizedBox.shrink(key: ValueKey('no')),
            ),
          ),
        ),
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({required this.text, required this.color});
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: MatixColors.tinte.withValues(alpha: 0.04),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 12,
          color: color,
          fontWeight: FontWeight.w500,
        ),
      ),
    );
  }
}

class _VenceLabel extends StatelessWidget {
  const _VenceLabel({required this.tarea});
  final Tarea tarea;

  @override
  Widget build(BuildContext context) {
    // Tarea AGENDADA (tiene bloque del plan del día): el chip muestra la hora
    // del bloque con icono distinto — el usuario ve que esta tarea está en su
    // "Tu día". Antes solo se mostraba `venceEn`, así que una tarea agendada
    // pero sin vencimiento aparecía como "—".
    if (tarea.estaAgendada) {
      final local = ahoraLima(tarea.bloqueInicio!);
      final texto = _etiquetaFecha(local, agendada: true);
      return Row(
        children: [
          Icon(Icons.event_available, size: 12, color: MatixColors.accent),
          const SizedBox(width: 4),
          Text(
            texto,
            style: TextStyle(
              fontSize: 12,
              color: MatixColors.accent,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      );
    }

    final v = tarea.venceEn;
    if (v == null) {
      // Backlog: la copy es HONESTA — la tarea existe, está sin fecha. El
      // planificador puede ofrecerla cuando haya hueco (no muere callada).
      return Row(
        children: [
          Icon(Icons.inbox_outlined, size: 12, color: MatixColors.muted),
          SizedBox(width: 4),
          Text(
            'Sin fecha',
            style: TextStyle(
              fontSize: 12,
              color: MatixColors.muted,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      );
    }

    final local = ahoraLima(v);
    final texto = _etiquetaFecha(local, agendada: false);
    // Escala de color por cercanía (tranquilo → ámbar → rojo). Sin cuenta
    // regresiva viva acá para no poner un timer por fila; el contador vivo
    // está en "Hoy" y en el detalle.
    final color = colorUrgencia(nivelUrgencia(v, DateTime.now()));
    return Row(
      children: [
        Icon(Icons.schedule, size: 12, color: color),
        const SizedBox(width: 4),
        Text(
          texto,
          style: TextStyle(
            fontSize: 12,
            color: color,
            fontWeight: FontWeight.w500,
          ),
        ),
      ],
    );
  }

  /// Formato consistente "Hoy · 14:30" / "Mañana · 09:00" / "MIÉ · 10:00" /
  /// "12 jun · 15:00", para venceEn y para el bloque agendado.
  /// [local] es hora de pared de Lima (`ahoraLima`), igual que `ahora`.
  String _etiquetaFecha(DateTime local, {required bool agendada}) {
    final ahora = ahoraLima();
    final hoy = DateTime.utc(ahora.year, ahora.month, ahora.day);
    final dia = DateTime.utc(local.year, local.month, local.day);
    final diff = dia.difference(hoy).inDays;
    if (diff == 0) return 'Hoy · ${DateFormat.Hm().format(local)}';
    if (diff == 1) return 'Mañana · ${DateFormat.Hm().format(local)}';
    if (diff > 1 && diff < 7) {
      return '${DateFormat.E('es').format(local).toUpperCase()} · ${DateFormat.Hm().format(local)}';
    }
    return DateFormat('d MMM · HH:mm', 'es').format(local);
  }
}

Color _colorPrioridad(Prioridad p) => switch (p) {
  Prioridad.alta => MatixColors.red,
  Prioridad.media => MatixColors.amber,
  Prioridad.baja => MatixColors.accent,
};
