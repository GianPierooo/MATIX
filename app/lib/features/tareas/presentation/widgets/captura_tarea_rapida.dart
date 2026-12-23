import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/comandos/fechas_es.dart';
import '../../../../core/hub_refresh.dart';
import '../../../../core/movimiento.dart';
import '../../../../core/undo_snackbar.dart';
import '../../../../theme/matix_colors.dart';
import '../../../../widgets/animados.dart';
import '../../domain/captura_tarea.dart';
import '../../domain/ordenes_tareas.dart';
import '../../providers/tareas_providers.dart';

/// Crear una tarea en segundos: escribes (o dictas con el teclado)
/// "pagar luz mañana a las 5" y Enter. Debajo se ve cómo se entendió la
/// fecha antes de guardar; si la hora se supuso, un toque la cambia a la
/// otra (a. m. ↔ p. m.). Guarda directo, con deshacer.
class CapturaTareaRapida extends ConsumerStatefulWidget {
  const CapturaTareaRapida({
    super.key,
    this.autofocus = false,
    this.onCreada,
    this.margen = const EdgeInsets.fromLTRB(16, 6, 16, 6),
    this.proyectoId,
    this.pista = 'Nueva tarea: pagar luz mañana a las 5pm',
  });

  final bool autofocus;
  final VoidCallback? onCreada;
  final EdgeInsets margen;

  /// Si viene, la tarea nace dentro de ese proyecto.
  final String? proyectoId;

  /// El texto de ejemplo del campo.
  final String pista;

  @override
  ConsumerState<CapturaTareaRapida> createState() => _CapturaTareaRapidaState();
}

class _CapturaTareaRapidaState extends ConsumerState<CapturaTareaRapida> {
  final _ctrl = TextEditingController();
  final _foco = FocusNode();
  CapturaTarea _lectura = const CapturaTarea(titulo: '');
  bool _usarAlternativa = false;
  bool _guardando = false;

  @override
  void dispose() {
    _ctrl.dispose();
    _foco.dispose();
    super.dispose();
  }

  CapturaTarea get _elegida => _usarAlternativa && _lectura.alternativa != null
      ? _lectura.alternativa!
      : _lectura;

  void _alCambiar(String texto) {
    setState(() {
      _lectura = interpretarCaptura(texto, DateTime.now());
      _usarAlternativa = false;
    });
  }

  Future<void> _guardar() async {
    final c = _elegida;
    if (c.titulo.isEmpty || _guardando) return;
    setState(() => _guardando = true);
    final repo = ref.read(tareasRepositoryProvider);
    try {
      final t = await repo.crear(
        titulo: c.titulo,
        venceEn: c.venceEn,
        proyectoId: widget.proyectoId,
      );
      invalidarHub(ref);
      Tacto.exito();
      _ctrl.clear();
      setState(() {
        _lectura = const CapturaTarea(titulo: '');
        _usarAlternativa = false;
      });
      widget.onCreada?.call();
      if (!mounted) return;
      final cuando = c.venceEn == null
          ? ''
          : ' para ${fraseFecha(ahoraLima(c.venceEn!), ahoraLima())}';
      mostrarSnackbarDeshacer(
        context,
        mensaje: 'Anotada «${c.titulo}»$cuando',
        onUndo: (app) async {
          await repo.borrar(t.id);
          invalidarHubEn(app);
        },
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No pude guardarla. Revisa tu conexión.')),
      );
    } finally {
      if (mounted) setState(() => _guardando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = _elegida;
    final alt = _lectura.alternativa;
    return Padding(
      padding: widget.margen,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            decoration: BoxDecoration(
              color: MatixColors.card,
              borderRadius: BorderRadius.circular(14),
            ),
            padding: const EdgeInsets.only(left: 14),
            child: Row(
              children: [
                Icon(Icons.add_task, size: 20, color: MatixColors.muted),
                const SizedBox(width: 10),
                Expanded(
                  child: TextField(
                    controller: _ctrl,
                    focusNode: _foco,
                    autofocus: widget.autofocus,
                    textInputAction: TextInputAction.done,
                    textCapitalization: TextCapitalization.sentences,
                    onChanged: _alCambiar,
                    onSubmitted: (_) => _guardar(),
                    style: TextStyle(fontSize: 15, color: MatixColors.text),
                    decoration: InputDecoration(
                      hintText: widget.pista,
                      hintStyle: TextStyle(color: MatixColors.muted),
                      border: InputBorder.none,
                      isCollapsed: true,
                      contentPadding: const EdgeInsets.symmetric(vertical: 15),
                    ),
                  ),
                ),
                if (_guardando)
                  // Mientras guarda: la flecha se apaga en su sitio.
                  const Padding(
                    padding: EdgeInsets.all(12),
                    child: Pulso(
                      amplitud: 0.14,
                      periodo: Duration(milliseconds: 800),
                      child: Icon(Icons.arrow_upward_rounded, size: 22),
                    ),
                  )
                else
                  IconButton(
                    tooltip: 'Guardar tarea',
                    icon: const Icon(Icons.arrow_upward_rounded),
                    color: MatixColors.accent,
                    onPressed: c.titulo.isEmpty ? null : _guardar,
                  ),
              ],
            ),
          ),
          if (c.venceEn != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(6, 6, 6, 0),
              child: Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                children: [
                  Text(
                    '«${c.titulo}» para '
                    '${fraseFecha(ahoraLima(c.venceEn!), ahoraLima())}',
                    style: TextStyle(fontSize: 12.5, color: MatixColors.muted),
                  ),
                  if (alt != null)
                    ActionChip(
                      visualDensity: VisualDensity.compact,
                      label: Text(
                        _usarAlternativa
                            ? 'Mejor como antes'
                            : (ahoraLima(alt.venceEn!).hour < 12
                                  ? '¿De la mañana?'
                                  : '¿De la tarde?'),
                      ),
                      onPressed: () =>
                          setState(() => _usarAlternativa = !_usarAlternativa),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
