import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/error_amable.dart';
import '../../../core/movimiento.dart';
import '../../../theme/matix_colors.dart';
import '../../../widgets/estados.dart';
import '../../metas/providers/metas_providers.dart';
import '../application/ingles_providers.dart';
import '../domain/frases_ingles.dart';
import '../domain/repaso.dart';
import 'boton_oir.dart';

/// Hoja para agregar una frase propia. `true` si la guardó.
Future<bool> agregarFrase(BuildContext context, {String? es}) async =>
    await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _HojaFrase(es: es),
    ) ??
    false;

class _HojaFrase extends ConsumerStatefulWidget {
  const _HojaFrase({this.es});
  final String? es;

  @override
  ConsumerState<_HojaFrase> createState() => _HojaFraseState();
}

class _HojaFraseState extends ConsumerState<_HojaFrase> {
  late final _es = TextEditingController(text: widget.es ?? '');
  final _en = TextEditingController();
  bool _guardando = false;
  String? _error;

  @override
  void dispose() {
    _es.dispose();
    _en.dispose();
    super.dispose();
  }

  Future<void> _guardar() async {
    if (_es.text.trim().isEmpty || _en.text.trim().isEmpty) {
      setState(() => _error = 'Escríbela en los dos idiomas.');
      return;
    }
    setState(() {
      _guardando = true;
      _error = null;
    });
    try {
      await ref
          .read(idiomasRepositoryProvider)
          .agregarFrase(_es.text, _en.text, hoyMetas());
      ref.invalidate(tarjetasInglesProvider);
      Tacto.exito();
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _guardando = false;
        _error = 'No pude guardarla. ${explicarError(e)}';
      });
    }
  }

  @override
  Widget build(BuildContext context) => Padding(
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
        TextField(
          controller: _es,
          autofocus: true,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(labelText: 'En español'),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _en,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(labelText: 'En inglés'),
        ),
        if (_error != null) ...[
          const SizedBox(height: 10),
          Text(_error!, style: TextStyle(color: MatixColors.red)),
        ],
        const SizedBox(height: 16),
        SizedBox(
          height: 52,
          child: FilledButton(
            onPressed: _guardando ? null : _guardar,
            child: Text(_guardando ? 'Guardando…' : 'Agregar a mi repaso'),
          ),
        ),
      ],
    ),
  );
}

/// Las suyas y cómo va en cada tema del curso.
class FrasesScreen extends ConsumerWidget {
  const FrasesScreen({super.key});

  Future<void> _borrar(BuildContext context, WidgetRef ref, Tarjeta t) async {
    final si = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('¿Borrar esta frase?'),
        content: Text(t.es),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(c).pop(false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(c).pop(true),
            child: const Text('Borrar'),
          ),
        ],
      ),
    );
    if (si != true) return;
    try {
      await ref.read(idiomasRepositoryProvider).borrarFrase(t.id!);
      ref.invalidate(tarjetasInglesProvider);
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('No pude borrarla. ${explicarError(e)}')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final a = ref.watch(tarjetasInglesProvider);
    final gris = TextStyle(fontSize: 14, color: MatixColors.muted);
    Widget titulo(String t) => Padding(
      padding: const EdgeInsets.only(top: 20, bottom: 6),
      child: Text(
        t,
        style: TextStyle(
          fontSize: 16,
          fontWeight: FontWeight.w700,
          color: MatixColors.text,
        ),
      ),
    );
    return Scaffold(
      appBar: AppBar(title: const Text('Tus frases')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => agregarFrase(context),
        icon: const Icon(Icons.add),
        label: const Text('Agregar'),
      ),
      body: a.when(
        loading: () => const Padding(
          padding: EdgeInsets.all(20),
          child: Esqueleto(filas: 6),
        ),
        error: (e, _) => EstadoError(
          texto: 'No pude cargar tus frases. ${explicarError(e)}',
          onReintentar: () => ref.invalidate(tarjetasInglesProvider),
        ),
        data: (l) {
          final suyas = l.where((t) => t.esSuya).toList().reversed;
          final vistas = {for (final t in l) ?t.clave};
          return ListView(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 96),
            children: [
              titulo('Escritas por ti'),
              if (suyas.isEmpty)
                Text(
                  'Lo que dices todos los días: tu trabajo, tu gente, lo que te '
                  'gusta. Esas se quedan más rápido.',
                  style: gris,
                ),
              for (final t in suyas)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(t.texto),
                  subtitle: Text(t.es),
                  onTap: () => oirEnIngles(context, ref, t.texto),
                  trailing: IconButton(
                    tooltip: 'Borrar',
                    icon: const Icon(Icons.delete_outline),
                    onPressed: () => _borrar(context, ref, t),
                  ),
                ),
              titulo('Las del plan'),
              for (final t in kTemasIngles)
                ExpansionTile(
                  tilePadding: EdgeInsets.zero,
                  title: Text(t.titulo),
                  subtitle: Text(
                    '${[for (var i = 1; i <= t.frases.length; i++)
                      if (vistas.contains('${t.id}-$i')) 1].length}'
                    ' de ${t.frases.length}',
                    style: gris,
                  ),
                  children: [
                    for (final f in t.frases)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(f.$2),
                        subtitle: Text(f.$1),
                        onTap: () => oirEnIngles(context, ref, f.$2),
                      ),
                  ],
                ),
            ],
          );
        },
      ),
    );
  }
}
