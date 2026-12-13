import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/comandos/fechas_es.dart';
import '../core/hub_refresh.dart';
import '../core/movimiento.dart';
import '../core/undo_snackbar.dart';
import '../features/tareas/domain/captura_tarea.dart';
import '../features/tareas/domain/ordenes_tareas.dart';
import '../features/tareas/providers/tareas_providers.dart';
import '../theme/matix_colors.dart';

/// "Anotar en una línea" (rediseño, fila 5): escribes como hablas y lo que
/// Matix reconoce (día, hora) aparece como etiqueta que se toca para
/// cambiarla. El parser es el de Tareas ([interpretarCaptura]), sin internet.
Future<void> abrirCapturaLinea(BuildContext context, {String? proyectoId}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    backgroundColor: MatixColors.bg,
    builder: (ctx) => Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(ctx).bottom),
      child: CapturaLinea(proyectoId: proyectoId),
    ),
  );
}

/// Minutos antes del plazo para el aviso por defecto.
const kAvisoMinutos = 15;

const _dias = ['lun', 'mar', 'mié', 'jue', 'vie', 'sáb', 'dom'];

/// "Hoy", "Mañana" o "vie 18" para la hora de pared [p] (Lima).
String etiquetaDia(DateTime p, DateTime ahoraPared) {
  final dia = DateTime.utc(p.year, p.month, p.day);
  final hoy = DateTime.utc(ahoraPared.year, ahoraPared.month, ahoraPared.day);
  final dif = dia.difference(hoy).inDays;
  if (dif == 0) return 'Hoy';
  if (dif == 1) return 'Mañana';
  return '${_dias[p.weekday - 1]} ${p.day}';
}

/// `true` si la hora de pared lleva una hora de verdad (no fin del día ni
/// medianoche, que es como se guarda "sin hora").
bool tieneHora(DateTime p) =>
    !(p.hour == 23 && p.minute == 59) && !(p.hour == 0 && p.minute == 0);

String etiquetaHora(DateTime p) =>
    '${p.hour}:${p.minute.toString().padLeft(2, '0')}';

const _ejemplos = [
  'Llamar al dentista el lunes 10am',
  'Pagar luz mañana 5pm',
  'Comprar pan hoy',
];

class CapturaLinea extends ConsumerStatefulWidget {
  const CapturaLinea({super.key, this.proyectoId});
  final String? proyectoId;

  @override
  ConsumerState<CapturaLinea> createState() => _CapturaLineaState();
}

class _CapturaLineaState extends ConsumerState<CapturaLinea> {
  final _ctrl = TextEditingController();
  CapturaTarea _lectura = const CapturaTarea(titulo: '');
  bool _usarAlternativa = false;

  /// Día/hora que el usuario cambió tocando la etiqueta (pared de Lima).
  DateTime? _manual;
  bool _aviso = true;
  bool _guardando = false;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  CapturaTarea get _elegida => _usarAlternativa && _lectura.alternativa != null
      ? _lectura.alternativa!
      : _lectura;

  /// Plazo final en hora de pared de Lima, o null si no hay fecha.
  DateTime? get _plazo {
    if (_manual != null) return _manual;
    final v = _elegida.venceEn;
    return v == null ? null : ahoraLima(v);
  }

  void _alCambiar(String texto) {
    final nueva = interpretarCaptura(texto, DateTime.now());
    setState(() {
      // Si el texto trae otra fecha, manda el texto.
      if (nueva.venceEn != _lectura.venceEn) {
        _manual = null;
        _usarAlternativa = false;
      }
      _lectura = nueva;
    });
  }

  void _usarEjemplo(String e) {
    _ctrl.text = e;
    _ctrl.selection = TextSelection.collapsed(offset: e.length);
    _alCambiar(e);
  }

  Future<void> _cambiarDia() async {
    final ahora = ahoraLima();
    final base =
        _plazo ?? DateTime.utc(ahora.year, ahora.month, ahora.day, 23, 59);
    final f = await showDatePicker(
      context: context,
      initialDate: DateTime(base.year, base.month, base.day),
      firstDate: DateTime(ahora.year, ahora.month, ahora.day),
      lastDate: DateTime(ahora.year + 2),
    );
    if (f == null) return;
    setState(
      () => _manual = DateTime.utc(
        f.year,
        f.month,
        f.day,
        base.hour,
        base.minute,
      ),
    );
  }

  Future<void> _cambiarHora() async {
    final ahora = ahoraLima();
    final base =
        _plazo ?? DateTime.utc(ahora.year, ahora.month, ahora.day, 23, 59);
    final h = await showTimePicker(
      context: context,
      initialTime: tieneHora(base)
          ? TimeOfDay(hour: base.hour, minute: base.minute)
          : const TimeOfDay(hour: 9, minute: 0),
    );
    if (h == null) return;
    setState(
      () => _manual = DateTime.utc(
        base.year,
        base.month,
        base.day,
        h.hour,
        h.minute,
      ),
    );
  }

  Future<void> _guardar() async {
    final titulo = _elegida.titulo;
    if (titulo.isEmpty || _guardando) return;
    final plazo = _plazo;
    final vence = plazo == null ? null : limaAInstante(plazo);
    final recordar = vence != null && _aviso && tieneHora(plazo!)
        ? vence.subtract(const Duration(minutes: kAvisoMinutos))
        : null;
    setState(() => _guardando = true);
    final repo = ref.read(tareasRepositoryProvider);
    final nav = Navigator.of(context);
    try {
      final t = await repo.crear(
        titulo: titulo,
        venceEn: vence,
        recordarEn: recordar,
        proyectoId: widget.proyectoId,
      );
      invalidarHub(ref);
      Tacto.exito();
      if (!mounted) return;
      final cuando = plazo == null
          ? ''
          : ' para ${fraseFecha(plazo, ahoraLima())}';
      mostrarSnackbarDeshacer(
        context,
        mensaje: 'Anotada «$titulo»$cuando',
        onUndo: () async {
          await repo.borrar(t.id);
          invalidarHub(ref);
        },
      );
      nav.pop();
    } catch (_) {
      if (!mounted) return;
      setState(() => _guardando = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No pude guardarla. Revisa tu conexión.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final plazo = _plazo;
    final ahora = ahoraLima();
    final alt = _lectura.alternativa;
    final conHora = plazo != null && tieneHora(plazo);
    final vacio = _ctrl.text.trim().isEmpty;

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Anotar',
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w700,
                color: MatixColors.text,
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _ctrl,
              autofocus: true,
              textCapitalization: TextCapitalization.sentences,
              textInputAction: TextInputAction.done,
              onChanged: _alCambiar,
              onSubmitted: (_) => _guardar(),
              style: TextStyle(fontSize: 17, color: MatixColors.text),
              decoration: InputDecoration(
                hintText: 'Escribe como hablas',
                hintStyle: TextStyle(color: MatixColors.muted),
                filled: true,
                fillColor: MatixColors.card,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
            const SizedBox(height: 10),
            AnimatedSize(
              duration: duracionMov(context, MovMatix.corta),
              alignment: Alignment.topLeft,
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _Etiqueta(
                    texto: 'Tarea',
                    fondo: MatixColors.purple.withValues(alpha: 0.12),
                    color: MatixColors.purple,
                  ),
                  if (plazo != null)
                    _Etiqueta(
                      texto: etiquetaDia(plazo, ahora),
                      fondo: MatixColors.green.withValues(alpha: 0.14),
                      color: MatixColors.green,
                      onTap: _cambiarDia,
                    ),
                  if (conHora)
                    _Etiqueta(
                      texto: etiquetaHora(plazo),
                      fondo: MatixColors.accent.withValues(alpha: 0.12),
                      color: MatixColors.accent,
                      onTap: _cambiarHora,
                    )
                  else if (!vacio)
                    _Etiqueta(
                      texto: plazo == null ? 'Ponle día' : 'Ponle hora',
                      fondo: MatixColors.card,
                      color: MatixColors.muted,
                      onTap: plazo == null ? _cambiarDia : _cambiarHora,
                    ),
                  if (conHora)
                    _Etiqueta(
                      texto: _aviso
                          ? 'Aviso $kAvisoMinutos min antes'
                          : 'Sin aviso',
                      fondo: _aviso
                          ? MatixColors.amber.withValues(alpha: 0.16)
                          : MatixColors.card,
                      color: _aviso ? MatixColors.amber : MatixColors.muted,
                      onTap: () => setState(() => _aviso = !_aviso),
                    ),
                  if (alt != null && _manual == null)
                    _Etiqueta(
                      texto: _usarAlternativa
                          ? 'Mejor como antes'
                          : (ahoraLima(alt.venceEn!).hour < 12
                                ? '¿De la mañana?'
                                : '¿De la tarde?'),
                      fondo: MatixColors.card,
                      color: MatixColors.muted,
                      onTap: () =>
                          setState(() => _usarAlternativa = !_usarAlternativa),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Text(
              'Matix entiende fechas y horas sin internet: "mañana 5pm", '
              '"el lunes", "hoy". Lo que reconoce se vuelve una etiqueta; '
              'tócala para cambiarla.',
              style: TextStyle(fontSize: 13, color: MatixColors.muted),
            ),
            if (vacio) ...[
              const SizedBox(height: 14),
              Text(
                'PRUEBA CON',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 0.6,
                  color: MatixColors.muted,
                ),
              ),
              const SizedBox(height: 6),
              for (final e in _ejemplos)
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton(
                    onPressed: () => _usarEjemplo(e),
                    child: Text(e),
                  ),
                ),
            ],
            const SizedBox(height: 14),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: MatixColors.purple,
                minimumSize: const Size.fromHeight(50),
              ),
              onPressed: _elegida.titulo.isEmpty || _guardando
                  ? null
                  : _guardar,
              child: Text(_guardando ? 'Guardando…' : 'Guardar'),
            ),
          ],
        ),
      ),
    );
  }
}

class _Etiqueta extends StatelessWidget {
  const _Etiqueta({
    required this.texto,
    required this.fondo,
    required this.color,
    this.onTap,
  });
  final String texto;
  final Color fondo;
  final Color color;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: fondo,
      borderRadius: BorderRadius.circular(999),
      child: InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
          child: Text(
            texto,
            style: TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w600,
              color: color,
            ),
          ),
        ),
      ),
    );
  }
}
