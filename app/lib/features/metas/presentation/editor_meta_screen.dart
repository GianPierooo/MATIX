import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/error_amable.dart';
import '../../../core/movimiento.dart';
import '../../../theme/matix_colors.dart';
import '../../finanzas/presentation/finanzas_screen.dart';
import '../../proyectos/presentation/nuevo_proyecto_screen.dart';
import '../domain/meta.dart';
import '../providers/metas_providers.dart';

const _diasCortos = ['L', 'M', 'X', 'J', 'V', 'S', 'D'];

/// Crear o editar una meta general.
class EditorMetaScreen extends ConsumerStatefulWidget {
  const EditorMetaScreen({super.key, this.meta});

  /// `null`: meta nueva.
  final Meta? meta;

  @override
  ConsumerState<EditorMetaScreen> createState() => _EditorMetaScreenState();
}

class _EditorMetaScreenState extends ConsumerState<EditorMetaScreen> {
  late TipoMeta _tipo;
  late final TextEditingController _titulo;
  late final TextEditingController _porque;
  late final TextEditingController _siguiente;
  late final TextEditingController _objetivo;
  late final TextEditingController _unidad;
  late int _veces;
  late Set<int> _dias;
  late final TextEditingController _despues;
  late final TextEditingController _minima;
  int? _aviso;
  DateTime? _limite;
  bool _guardando = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final m = widget.meta;
    _tipo = m?.tipo ?? TipoMeta.habito;
    _titulo = TextEditingController(text: m?.titulo ?? '');
    _porque = TextEditingController(text: m?.porque ?? '');
    _siguiente = TextEditingController(text: m?.siguientePaso ?? '');
    _objetivo = TextEditingController(
      text: m?.objetivo == null
          ? ''
          : (m!.objetivo! % 1 == 0
                ? m.objetivo!.toInt().toString()
                : m.objetivo.toString()),
    );
    _unidad = TextEditingController(text: m?.unidad ?? '');
    _veces = m?.vecesSemana ?? 3;
    _dias = {...?m?.diasSemana};
    _limite = m?.fechaLimite;
    _despues = TextEditingController(text: m?.despuesDe ?? '');
    _minima = TextEditingController(text: m?.versionMinima ?? '');
    _aviso = m?.avisoMinuto;
  }

  @override
  void dispose() {
    for (final c in [
      _titulo,
      _porque,
      _siguiente,
      _objetivo,
      _unidad,
      _despues,
      _minima,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _guardar() async {
    final titulo = _titulo.text.trim();
    final objetivo = double.tryParse(_objetivo.text.replaceAll(',', '.'));
    String? error;
    if (titulo.isEmpty) error = 'Ponle un nombre a tu meta.';
    if (_tipo == TipoMeta.numerica && (objetivo == null || objetivo <= 0)) {
      error = 'Dime a cuánto quieres llegar (por ejemplo, 12).';
    }
    if (error != null) {
      setState(() => _error = error);
      return;
    }
    setState(() {
      _guardando = true;
      _error = null;
    });
    final fila = Meta.fila(
      titulo: titulo,
      tipo: _tipo,
      porque: _porque.text,
      siguientePaso: _siguiente.text,
      inicio: widget.meta == null ? hoyMetas() : null,
      fechaLimite: _limite,
      objetivo: objetivo,
      unidad: _unidad.text,
      vecesSemana: _veces,
      diasSemana: _dias.toList(),
      despuesDe: _despues.text,
      versionMinima: _minima.text,
      avisoMinuto: _aviso,
    );
    final repo = ref.read(metasRepositoryProvider);
    try {
      if (widget.meta == null) {
        await repo.crear(fila);
      } else {
        await repo.actualizar(widget.meta!.id, fila);
      }
      Tacto.exito();
      ref.invalidate(metasProvider);
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      if (mounted) {
        setState(() {
          _guardando = false;
          _error = 'No pude guardarla. ${explicarError(e)}';
        });
      }
    }
  }

  Future<void> _elegirHora() async {
    final h = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(
        hour: (_aviso ?? 18 * 60) ~/ 60,
        minute: (_aviso ?? 0) % 60,
      ),
      helpText: 'Avísame a las',
    );
    if (h != null) setState(() => _aviso = h.hour * 60 + h.minute);
  }

  Future<void> _elegirFecha() async {
    final hoy = hoyMetas();
    final f = await showDatePicker(
      context: context,
      initialDate: _limite ?? DateTime(hoy.year, 12, 31),
      firstDate: DateTime(hoy.year, hoy.month, hoy.day),
      lastDate: DateTime(hoy.year + 10),
      helpText: 'Fecha límite',
    );
    if (f != null) {
      setState(() => _limite = DateTime.utc(f.year, f.month, f.day));
    }
  }

  @override
  Widget build(BuildContext context) {
    final nueva = widget.meta == null;
    InputDecoration deco(String label, {String? hint}) =>
        InputDecoration(labelText: label, hintText: hint);
    return Scaffold(
      appBar: AppBar(title: Text(nueva ? 'Nueva meta' : 'Editar meta')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
        children: [
          SegmentedButton<TipoMeta>(
            segments: [
              for (final t in TipoMeta.values)
                ButtonSegment(value: t, label: Text(t.etiqueta)),
            ],
            selected: {_tipo},
            onSelectionChanged: (s) => setState(() => _tipo = s.first),
          ),
          const SizedBox(height: 6),
          Text(switch (_tipo) {
            TipoMeta.habito => 'Algo que repites cada semana. Llevo tu racha.',
            TipoMeta.numerica =>
              'Llegar a un número: libros, kilómetros, horas.',
            TipoMeta.hito => 'Algo por terminar, dividido en pasos.',
          }, style: TextStyle(fontSize: 13, color: MatixColors.muted)),
          if (nueva) ...[
            const SizedBox(height: 4),
            Wrap(
              spacing: 4,
              children: [
                TextButton.icon(
                  onPressed: () => Navigator.of(context).pushReplacement(
                    MaterialPageRoute(
                      builder: (_) => const NuevoProyectoScreen(),
                    ),
                  ),
                  icon: const Icon(Icons.flag_outlined, size: 18),
                  label: const Text('Es un proyecto (hasta 3 activos)'),
                ),
                TextButton.icon(
                  onPressed: () => Navigator.of(context).pushReplacement(
                    MaterialPageRoute(builder: (_) => const FinanzasScreen()),
                  ),
                  icon: const Icon(Icons.savings_outlined, size: 18),
                  label: const Text('Es para ahorrar: va en Plata'),
                ),
              ],
            ),
          ],
          const SizedBox(height: 8),
          TextField(
            controller: _titulo,
            textCapitalization: TextCapitalization.sentences,
            decoration: deco('Tu meta', hint: _tipo.ejemplo),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _porque,
            textCapitalization: TextCapitalization.sentences,
            maxLines: 2,
            decoration: deco(
              '¿Por qué la quieres?',
              hint: 'Te lo recuerdo cuando cueste',
            ),
          ),
          const SizedBox(height: 16),
          ..._camposTipo(),
          const SizedBox(height: 16),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.event_outlined),
            title: Text(
              _limite == null
                  ? 'Sin fecha límite'
                  : 'Hasta el ${DateFormat("d 'de' MMMM 'de' y", 'es').format(_limite!)}',
            ),
            subtitle: const Text('Con fecha te digo si vas a tiempo'),
            trailing: _limite == null
                ? null
                : IconButton(
                    tooltip: 'Quitar fecha',
                    icon: const Icon(Icons.close),
                    onPressed: () => setState(() => _limite = null),
                  ),
            onTap: _elegirFecha,
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _siguiente,
            textCapitalization: TextCapitalization.sentences,
            decoration: deco(
              'Siguiente paso concreto',
              hint: 'Lo más pequeño que puedes hacer ya',
            ),
          ),
          if (_error != null) ...[
            const SizedBox(height: 12),
            Text(_error!, style: TextStyle(color: MatixColors.red)),
          ],
          const SizedBox(height: 20),
          FilledButton(
            onPressed: _guardando ? null : _guardar,
            child: Text(_guardando ? 'Guardando…' : 'Guardar'),
          ),
        ],
      ),
    );
  }

  List<Widget> _camposTipo() => switch (_tipo) {
    TipoMeta.numerica => [
      Row(
        children: [
          Expanded(
            child: TextField(
              controller: _objetivo,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: const InputDecoration(
                labelText: 'Llegar a',
                hintText: '12',
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: TextField(
              controller: _unidad,
              decoration: const InputDecoration(
                labelText: 'De qué',
                hintText: 'libros',
              ),
            ),
          ),
        ],
      ),
    ],
    TipoMeta.habito => [
      Text(
        'Veces por semana',
        style: TextStyle(fontWeight: FontWeight.w600, color: MatixColors.text),
      ),
      const SizedBox(height: 8),
      Wrap(
        spacing: 8,
        children: [
          for (var n = 1; n <= 7; n++)
            ChoiceChip(
              label: Text('$n'),
              selected: _veces == n,
              onSelected: (_) => setState(() => _veces = n),
            ),
        ],
      ),
      const SizedBox(height: 14),
      Text(
        '¿Qué días te toca? (opcional, para avisarte)',
        style: TextStyle(fontWeight: FontWeight.w600, color: MatixColors.text),
      ),
      const SizedBox(height: 8),
      Wrap(
        spacing: 6,
        children: [
          for (var d = 1; d <= 7; d++)
            FilterChip(
              label: Text(_diasCortos[d - 1]),
              selected: _dias.contains(d),
              showCheckmark: false,
              onSelected: (v) => setState(() {
                v ? _dias.add(d) : _dias.remove(d);
              }),
            ),
        ],
      ),
      if (_dias.isNotEmpty)
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.notifications_outlined),
          title: Text(
            'Te aviso a las '
            '${TimeOfDay(hour: (_aviso ?? 18 * 60) ~/ 60, minute: (_aviso ?? 0) % 60).format(context)}',
          ),
          subtitle: const Text('Solo si ese día no lo has marcado'),
          onTap: _elegirHora,
        ),
      const SizedBox(height: 12),
      TextField(
        controller: _despues,
        decoration: const InputDecoration(
          labelText: 'Después de',
          hintText: 'desayunar',
          helperText: 'Pégalo a algo que ya haces: así cuesta menos',
        ),
      ),
      const SizedBox(height: 12),
      TextField(
        controller: _minima,
        decoration: const InputDecoration(
          labelText: 'En un día pesado, lo mínimo',
          hintText: '10 minutos',
          helperText: 'También cuenta. Lo importante es no cortar',
        ),
      ),
    ],
    TipoMeta.hito => [
      Text(
        'Los pasos los agregas en la meta, una vez guardada.',
        style: TextStyle(fontSize: 13, color: MatixColors.muted),
      ),
    ],
  };
}
