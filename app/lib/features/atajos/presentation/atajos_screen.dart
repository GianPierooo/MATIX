import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../theme/area_colors.dart';
import '../../../theme/matix_colors.dart';
import '../../../widgets/estados.dart';
import '../../asistente/aprendizaje/aprendizaje_providers.dart';
import '../../asistente/conversar/conversar_providers.dart';
import '../../asistente/conversar/lo_aprendido.dart';
import '../domain/atajo.dart';
import '../providers/atajos_providers.dart';
import '../../../widgets/refresco_matix.dart';

/// Más > Atajos (rediseño, fila 4): frases que Matix ya entiende, sin IA.
///
/// Cada atajo dice "cuando dices X, hago esto", cuántas veces se usó y se
/// puede Editar. "Enseñar un atajo nuevo" abre la misma hoja vacía. El
/// chat también enseña atajos cuando no entiende una frase.
class AtajosScreen extends ConsumerWidget {
  const AtajosScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final atajos = ref.watch(atajosListProvider);
    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Atajos'),
            Text(
              'Frases que Matix ya entiende',
              style: TextStyle(fontSize: 12, color: MatixColors.muted),
            ),
          ],
        ),
      ),
      body: atajos.when(
        loading: () => const Esqueleto(),
        error: (e, _) => EstadoError(
          texto: 'No pude cargar tus atajos.',
          onReintentar: () => ref.invalidate(atajosListProvider),
        ),
        data: (lista) => RefrescoMatix(
          onRefresh: () async {
            ref.invalidate(atajosListProvider);
            ref.invalidate(aliasAprendidosProvider);
            ref.invalidate(loAprendidoProvider);
          },
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
            children: [
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AreaMatix.matix.bg,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  'Cuando corriges algo que anoté mal, lo aprendo aquí. '
                  'Sin internet y sin IA.',
                  style: TextStyle(fontSize: 13, color: MatixColors.text),
                ),
              ),
              if (lista.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 32),
                  child: Text(
                    'Todavía no me enseñaste nada. Cuando en el chat no '
                    'entienda una frase, te pregunto qué quisiste decir y la '
                    'recuerdo aquí.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: MatixColors.muted),
                  ),
                )
              else ...[
                Padding(
                  padding: const EdgeInsets.fromLTRB(4, 20, 4, 8),
                  child: Text(
                    'CUANDO DICES · HAGO ESTO',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.8,
                      color: MatixColors.muted,
                    ),
                  ),
                ),
                for (final a in lista) _TarjetaAtajo(atajo: a),
              ],
              const _AliasAprendidos(),
              const LoAprendido(),
              const SizedBox(height: 16),
              OutlinedButton.icon(
                onPressed: () => editarAtajo(context, ref),
                icon: const Icon(Icons.add),
                label: const Text('Enseñar un atajo nuevo'),
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Lo que aprendió de las correcciones en el chat (nombres de tareas, horas
/// sin a. m./p. m., cuál de dos lecturas prefiere). Se puede olvidar.
class _AliasAprendidos extends ConsumerWidget {
  const _AliasAprendidos();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lista = ref.watch(aliasAprendidosProvider).value ?? const [];
    if (lista.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 20, 4, 8),
          child: Text(
            'TAMBIÉN APRENDÍ',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.8,
              color: MatixColors.muted,
            ),
          ),
        ),
        for (final a in lista)
          Container(
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.fromLTRB(14, 6, 6, 6),
            decoration: BoxDecoration(
              color: MatixColors.card,
              border: Border.all(color: MatixColors.hairline),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    a.describir(),
                    style: TextStyle(fontSize: 14, color: MatixColors.text),
                  ),
                ),
                IconButton(
                  tooltip: 'Olvidar',
                  icon: Icon(Icons.close, color: MatixColors.muted),
                  onPressed: () async {
                    await ref.read(aprendizajeRepoProvider).olvidar(a);
                    ref.invalidate(aliasAprendidosProvider);
                  },
                ),
              ],
            ),
          ),
      ],
    );
  }
}

String _fraseVisible(Atajo a) =>
    a.fraseOriginal.isEmpty ? a.frase : a.fraseOriginal;

class _TarjetaAtajo extends ConsumerWidget {
  const _TarjetaAtajo({required this.atajo});
  final Atajo atajo;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final usos = atajo.usos == 1 ? '1 vez' : '${atajo.usos} veces';
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.fromLTRB(14, 12, 6, 12),
      decoration: BoxDecoration(
        color: MatixColors.card,
        border: Border.all(color: MatixColors.hairline),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '"${_fraseVisible(atajo)}"',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: MatixColors.text,
                  ),
                ),
                const SizedBox(height: 4),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      Icons.arrow_forward,
                      size: 14,
                      color: AreaMatix.matix.fg,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        atajo.descripcion,
                        style: TextStyle(fontSize: 13, color: MatixColors.text),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  'Usado $usos',
                  style: TextStyle(fontSize: 12, color: MatixColors.muted),
                ),
              ],
            ),
          ),
          TextButton(
            onPressed: () => editarAtajo(context, ref, atajo: atajo),
            child: const Text('Editar'),
          ),
        ],
      ),
    );
  }
}

/// Abre la hoja para enseñar un atajo nuevo o editar [atajo].
Future<void> editarAtajo(BuildContext context, WidgetRef ref, {Atajo? atajo}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => _HojaAtajo(atajo: atajo),
  );
}

class _HojaAtajo extends ConsumerStatefulWidget {
  const _HojaAtajo({this.atajo});
  final Atajo? atajo;

  @override
  ConsumerState<_HojaAtajo> createState() => _HojaAtajoState();
}

class _HojaAtajoState extends ConsumerState<_HojaAtajo> {
  late final TextEditingController _frase;
  late final TextEditingController _valor;
  late String _comando;
  bool _guardando = false;

  static const _opciones = {
    Atajo.cmdFrase: 'Entenderlo como',
    Atajo.cmdCrearTarea: 'Crear tarea',
    Atajo.cmdCrearApunte: 'Guardar apunte',
  };

  @override
  void initState() {
    super.initState();
    final a = widget.atajo;
    _frase = TextEditingController(text: a == null ? '' : _fraseVisible(a));
    _comando = a != null && _opciones.containsKey(a.comando)
        ? a.comando
        : Atajo.cmdFrase;
    _valor = TextEditingController(
      text: a == null
          ? ''
          : (a.parametros['frase'] ?? a.parametros['titulo'] ?? '').toString(),
    );
  }

  @override
  void dispose() {
    _frase.dispose();
    _valor.dispose();
    super.dispose();
  }

  bool get _valido =>
      normalizarFrase(_frase.text).isNotEmpty && _valor.text.trim().isNotEmpty;

  Future<void> _guardar() async {
    if (!_valido || _guardando) return;
    setState(() => _guardando = true);
    final repo = ref.read(atajosRepoProvider);
    final previo = widget.atajo;
    final nuevo = Atajo(
      frase: normalizarFrase(_frase.text),
      fraseOriginal: _frase.text.trim(),
      comando: _comando,
      parametros: {
        _comando == Atajo.cmdFrase ? 'frase' : 'titulo': _valor.text.trim(),
      },
      usos: previo?.usos ?? 0,
    );
    try {
      if (previo != null && previo.frase != nuevo.frase) {
        await repo.borrar(previo.frase);
      }
      await repo.guardar(nuevo);
    } catch (_) {
      // El repo guarda local primero; si falló la subida, se reintenta sola.
    }
    ref.invalidate(atajosListProvider);
    if (mounted) Navigator.pop(context);
  }

  Future<void> _borrar() async {
    final a = widget.atajo;
    if (a == null) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('¿Borrar este atajo?'),
        content: Text(
          'Matix ya no reconocerá "${_fraseVisible(a)}" directo; si lo '
          'vuelves a decir, te preguntará otra vez.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text('Borrar', style: TextStyle(color: MatixColors.red)),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await ref.read(atajosRepoProvider).borrar(a.frase);
    ref.invalidate(atajosListProvider);
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final editando = widget.atajo != null;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        0,
        20,
        20 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            editando ? 'Editar atajo' : 'Enseñar un atajo nuevo',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w700,
              color: MatixColors.text,
            ),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _frase,
            autofocus: !editando,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(
              labelText: 'Cuando digo',
              hintText: 'gym',
            ),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 8,
            children: [
              for (final e in _opciones.entries)
                ChoiceChip(
                  label: Text(e.value),
                  selected: _comando == e.key,
                  onSelected: (_) => setState(() => _comando = e.key),
                ),
            ],
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _valor,
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(
              labelText: switch (_comando) {
                Atajo.cmdCrearTarea => 'Título de la tarea',
                Atajo.cmdCrearApunte => 'Título del apunte',
                _ => 'Una frase que ya entiendo',
              },
              hintText: _comando == Atajo.cmdFrase
                  ? 'gimnasio hoy a las 19:00'
                  : null,
            ),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 20),
          FilledButton(
            onPressed: _valido && !_guardando ? _guardar : null,
            child: Text(editando ? 'Guardar' : 'Enseñar'),
          ),
          if (editando)
            TextButton(
              onPressed: _borrar,
              child: Text(
                'Borrar atajo',
                style: TextStyle(color: MatixColors.red),
              ),
            ),
        ],
      ),
    );
  }
}
