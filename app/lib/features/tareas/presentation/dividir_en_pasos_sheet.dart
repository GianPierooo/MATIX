import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/errores_legibles.dart';
import '../../../core/movimiento.dart';
import '../../../theme/matix_colors.dart';
import '../domain/pasos_tarea.dart';
import '../providers/tareas_providers.dart';

/// Abre "Dividir en pasos" para una tarea que ya existe. Propone pasos si
/// hay plantilla para ese tipo de tarea; si no, deja escribirlos rápido.
/// Se guardan como subtareas.
Future<void> abrirDividirEnPasos(
  BuildContext context, {
  required String tareaId,
  required String titulo,
  String? nota,
}) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  showDragHandle: true,
  builder: (_) =>
      DividirEnPasosSheet(tareaId: tareaId, titulo: titulo, nota: nota),
);

class DividirEnPasosSheet extends ConsumerStatefulWidget {
  const DividirEnPasosSheet({
    super.key,
    required this.tareaId,
    required this.titulo,
    this.nota,
  });
  final String tareaId;
  final String titulo;
  final String? nota;

  @override
  ConsumerState<DividirEnPasosSheet> createState() =>
      _DividirEnPasosSheetState();
}

class _DividirEnPasosSheetState extends ConsumerState<DividirEnPasosSheet> {
  late final bool _conPlantilla;
  final _ctrls = <TextEditingController>[];
  final _nuevo = TextEditingController();
  bool _guardando = false;

  @override
  void initState() {
    super.initState();
    final p = plantillaDePasos(widget.titulo, nota: widget.nota);
    _conPlantilla = p != null;
    _ponerPasos(p ?? const []);
  }

  @override
  void dispose() {
    for (final c in _ctrls) {
      c.dispose();
    }
    _nuevo.dispose();
    super.dispose();
  }

  List<String> get _pasos => [
    for (final c in _ctrls)
      if (c.text.trim().isNotEmpty) c.text.trim(),
  ];

  void _ponerPasos(List<String> pasos) {
    for (final c in _ctrls) {
      c.dispose();
    }
    _ctrls
      ..clear()
      ..addAll(pasos.map((p) => TextEditingController(text: p)));
  }

  void _agregar() {
    final escrito = _nuevo.text;
    if (escrito.trim().isEmpty) return;
    Tacto.ligero();
    setState(() {
      _ponerPasos(agregarALosPasos(_pasos, escrito));
      _nuevo.clear();
    });
  }

  void _quitar(int i) {
    Tacto.ligero();
    setState(() => _ctrls.removeAt(i).dispose());
  }

  Future<void> _guardar() async {
    final pasos = _pasos;
    if (pasos.isEmpty || _guardando) return;
    setState(() => _guardando = true);
    final repo = ref.read(tareasRepositoryProvider);
    final messenger = ScaffoldMessenger.of(context);
    final nav = Navigator.of(context);
    try {
      final actuales = await ref.read(
        subtareasDeProvider(widget.tareaId).future,
      );
      for (var i = 0; i < pasos.length; i++) {
        await repo.crearSubtarea(
          tareaId: widget.tareaId,
          titulo: pasos[i],
          orden: actuales.length + i,
        );
      }
      ref.invalidate(subtareasDeProvider(widget.tareaId));
      Tacto.exito();
      nav.pop();
      messenger
        ..clearSnackBars()
        ..showSnackBar(
          SnackBar(
            content: Text(
              pasos.length == 1
                  ? 'Listo, quedó 1 paso como subtarea.'
                  : 'Listo, quedaron ${pasos.length} pasos como subtareas.',
            ),
          ),
        );
    } catch (e) {
      // Si se cortó a medias, lo que sí se guardó ya está en la lista.
      ref.invalidate(subtareasDeProvider(widget.tareaId));
      if (!mounted) return;
      setState(() => _guardando = false);
      messenger
        ..clearSnackBars()
        ..showSnackBar(SnackBar(content: Text(textoDeError(e))));
    }
  }

  @override
  Widget build(BuildContext context) {
    final n = _pasos.length;
    return Padding(
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        bottom: MediaQuery.viewInsetsOf(context).bottom + 20,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Dividir en pasos',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w700,
              color: MatixColors.text,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            _conPlantilla
                ? 'Te propongo estos para empezar. Cámbialos, quítalos o '
                      'agrega los tuyos.'
                : 'Escribe los pasos, uno por uno o varios separados con ";".',
            style: TextStyle(fontSize: 13, color: MatixColors.muted),
          ),
          const SizedBox(height: 12),
          Flexible(
            child: ListView(
              shrinkWrap: true,
              children: [
                for (var i = 0; i < _ctrls.length; i++)
                  Padding(
                    key: ObjectKey(_ctrls[i]),
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Row(
                      children: [
                        SizedBox(
                          width: 24,
                          child: Text(
                            '${i + 1}.',
                            style: TextStyle(color: MatixColors.muted),
                          ),
                        ),
                        Expanded(
                          child: TextField(
                            controller: _ctrls[i],
                            decoration: const InputDecoration(isDense: true),
                            onChanged: (_) => setState(() {}),
                          ),
                        ),
                        IconButton(
                          tooltip: 'Quitar paso ${i + 1}',
                          icon: const Icon(Icons.close, size: 18),
                          onPressed: () => _quitar(i),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          TextField(
            controller: _nuevo,
            autofocus: !_conPlantilla,
            textInputAction: TextInputAction.done,
            decoration: InputDecoration(
              hintText: _ctrls.isEmpty
                  ? 'Primer paso'
                  : 'Agrega un paso o escribe "quita el segundo"',
              suffixIcon: IconButton(
                tooltip: 'Agregar paso',
                icon: const Icon(Icons.add),
                onPressed: _agregar,
              ),
            ),
            onSubmitted: (_) => _agregar(),
          ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: n == 0 || _guardando ? null : _guardar,
            child: Text(
              _guardando
                  ? 'Guardando…'
                  : n == 0
                  ? 'Guardar pasos'
                  : n == 1
                  ? 'Guardar 1 paso'
                  : 'Guardar $n pasos',
            ),
          ),
        ],
      ),
    );
  }
}
