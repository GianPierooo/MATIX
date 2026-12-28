import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/error_amable.dart';
import '../../../core/movimiento.dart';
import '../../../theme/matix_colors.dart';
import '../../../widgets/estados.dart';
import '../../../widgets/tarjeta_matix.dart';
import '../../metas/providers/metas_providers.dart';
import '../application/ingles_providers.dart';
import '../data/idiomas_repository.dart';
import '../domain/repaso.dart';

/// Para arrancar sin buscar. Las dos de YouTube son búsquedas, no caducan.
const _ideas = [
  (
    'Conversaciones fáciles, despacio',
    'https://www.youtube.com/results?search_query=easy+english+conversation+slow+beginner',
  ),
  (
    'Podcast de inglés sencillo',
    'https://www.youtube.com/results?search_query=easy+english+podcast+beginner+with+subtitles',
  ),
  (
    '6 Minute English, de la BBC (intermedio)',
    'https://www.bbc.co.uk/learningenglish/english/features/6-minute-english',
  ),
];

/// null si no es una dirección web usable.
Uri? enlaceValido(String? s) {
  var t = (s ?? '').trim();
  if (t.isEmpty) return null;
  if (!t.contains('://')) t = 'https://$t';
  final u = Uri.tryParse(t);
  return u != null &&
          (u.isScheme('https') || u.isScheme('http')) &&
          u.host.contains('.')
      ? u
      : null;
}

class EscucharScreen extends ConsumerWidget {
  const EscucharScreen({super.key});

  Future<void> _intentar(
    BuildContext context,
    WidgetRef ref,
    Future<void> Function() f,
  ) async {
    try {
      await f();
      ref.invalidate(fuentesInglesProvider);
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('No pude guardarlo. ${explicarError(e)}')),
        );
      }
    }
  }

  Future<void> _abrir(BuildContext context, String? enlace) async {
    final u = enlaceValido(enlace);
    var ok = false;
    try {
      ok =
          u != null && await launchUrl(u, mode: LaunchMode.externalApplication);
    } catch (_) {}
    if (!ok && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No pude abrir ese enlace.')),
      );
    }
  }

  Future<void> _agregar(BuildContext context, WidgetRef ref) async {
    final titulo = TextEditingController(), enlace = TextEditingController();
    final si = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('¿Qué vas a escuchar?'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: titulo,
              autofocus: true,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(labelText: 'Nombre'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: enlace,
              keyboardType: TextInputType.url,
              decoration: const InputDecoration(labelText: 'Enlace (opcional)'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(c).pop(false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(c).pop(true),
            child: const Text('Agregar'),
          ),
        ],
      ),
    );
    final t = titulo.text.trim(), u = enlaceValido(enlace.text);
    if (si != true || t.isEmpty || !context.mounted) return;
    await _intentar(
      context,
      ref,
      () => ref.read(idiomasRepositoryProvider).agregarFuente(t, u?.toString()),
    );
  }

  Future<void> _marcar(BuildContext context, WidgetRef ref, Fuente f) async {
    final v = await showModalBottomSheet<int>(
      context: context,
      showDragHandle: true,
      builder: (c) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '¿Cuánto entendiste?',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: MatixColors.text,
                ),
              ),
              const SizedBox(height: 8),
              for (final (t, n) in const [
                ('Casi nada', 20),
                ('Menos de la mitad', 40),
                ('Más de la mitad', 65),
                ('Casi todo', 80),
                ('Todo', 100),
              ])
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(t),
                  onTap: () => Navigator.of(c).pop(n),
                ),
            ],
          ),
        ),
      ),
    );
    if (v == null || !context.mounted) return;
    final c = ProviderScope.containerOf(context, listen: false);
    Tacto.ligero();
    await _intentar(context, ref, () async {
      await ref
          .read(idiomasRepositoryProvider)
          .marcarEscuchada(f, v, hoyMetas());
      // Escuchar suma, pero el día se gana hablando.
      await anotarDiaIngles(
        c,
        TipoPractica.escuchar,
        cuenta: v,
        tema: f.titulo,
        cuentaElDia: false,
      );
    });
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final a = ref.watch(fuentesInglesProvider);
    final gris = TextStyle(fontSize: 13, color: MatixColors.muted);
    return Scaffold(
      appBar: AppBar(title: const Text('Qué escuchar')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _agregar(context, ref),
        icon: const Icon(Icons.add),
        label: const Text('Agregar'),
      ),
      body: a.when(
        loading: () => const Padding(
          padding: EdgeInsets.all(20),
          child: Esqueleto(filas: 4, alto: 90),
        ),
        error: (e, _) => EstadoError(
          texto: 'No pude cargar tu lista. ${explicarError(e)}',
          onReintentar: () => ref.invalidate(fuentesInglesProvider),
        ),
        data: (l) => ListView(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 96),
          children: [
            Text(
              'Escucha en ratos que ya tienes: el gimnasio, el camino, la '
              'cocina. Lo que sirve es lo que casi entiendes.',
              style: TextStyle(
                fontSize: 14,
                height: 1.4,
                color: MatixColors.muted,
              ),
            ),
            const SizedBox(height: 14),
            for (final f in l)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: TarjetaMatix(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        f.titulo,
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: MatixColors.text,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        [
                          if (f.veces > 0)
                            f.veces == 1 ? '1 vez.' : '${f.veces} veces.',
                          consejoEscucha(f.entendi),
                        ].join(' '),
                        style: gris,
                      ),
                      Row(
                        children: [
                          if (enlaceValido(f.enlace) != null)
                            TextButton(
                              onPressed: () => _abrir(context, f.enlace),
                              child: const Text('Abrir'),
                            ),
                          TextButton(
                            onPressed: () => _marcar(context, ref, f),
                            child: const Text('Ya lo escuché'),
                          ),
                          const Spacer(),
                          IconButton(
                            tooltip: 'Quitar',
                            icon: Icon(Icons.close, color: MatixColors.muted),
                            onPressed: () => _intentar(
                              context,
                              ref,
                              () => ref
                                  .read(idiomasRepositoryProvider)
                                  .borrarFuente(f.id),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            const SizedBox(height: 8),
            Text(
              'Para arrancar',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: MatixColors.text,
              ),
            ),
            for (final (t, u) in _ideas)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.play_circle_outline),
                title: Text(t),
                onTap: () => _abrir(context, u),
              ),
          ],
        ),
      ),
    );
  }
}
