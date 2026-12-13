import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../theme/area_colors.dart';
import '../../../theme/matix_colors.dart';
import '../../../widgets/estados.dart';
import '../../../widgets/matix_personaje.dart';
import '../../apuntes/providers/apuntes_providers.dart';
import '../../eventos/providers/eventos_providers.dart';
import '../../tareas/providers/tareas_providers.dart';
import '../domain/plazo_papelera.dart';
import '../../../widgets/refresco_matix.dart';

/// Papelera (rediseño, fila 4).
///
/// Todo lo que se borra en Matix pasa por aquí: tareas, eventos y apuntes.
/// Cada cosa muestra cuántos días le quedan ("Se borra en N días") y se
/// puede Recuperar. A los [kDiasPapelera] días se borra sola (se purga al
/// abrir esta pantalla). "Vaciar papelera ahora" es la única acción
/// destructiva del hub: vive solo aquí y pide confirmación.
class PapeleraScreen extends ConsumerStatefulWidget {
  const PapeleraScreen({super.key});

  @override
  ConsumerState<PapeleraScreen> createState() => _PapeleraScreenState();
}

/// Un elemento de la papelera, sea del tipo que sea.
class _Item {
  const _Item({
    required this.area,
    required this.titulo,
    required this.eliminadoEn,
    required this.restaurar,
    required this.borrar,
  });

  final AreaMatix area;
  final String titulo;
  final DateTime? eliminadoEn;
  final Future<void> Function() restaurar;
  final Future<void> Function() borrar;
}

class _PapeleraScreenState extends ConsumerState<PapeleraScreen> {
  late Future<List<_Item>> _carga;

  /// Filtro por tipo; null = todo.
  AreaMatix? _filtro;

  @override
  void initState() {
    super.initState();
    _carga = _cargar();
  }

  Future<List<_Item>> _cargar() async {
    final tareasRepo = ref.read(tareasRepositoryProvider);
    final eventosRepo = ref.read(eventosRepositoryProvider);
    final apuntesRepo = ref.read(apuntesRepoProvider);
    final (tareas, eventos, apuntes) = await (
      tareasRepo.listarPapelera(),
      eventosRepo.listarPapelera(),
      apuntesRepo.listarPapelera(),
    ).wait;
    final items = <_Item>[
      for (final t in tareas)
        _Item(
          area: AreaMatix.tareas,
          titulo: t.titulo,
          eliminadoEn: t.eliminadoEn,
          restaurar: () async {
            await tareasRepo.restaurar(t.id);
            ref.invalidate(tareasProvider);
          },
          borrar: () => tareasRepo.borrarPermanente(t.id),
        ),
      for (final e in eventos)
        _Item(
          area: AreaMatix.agenda,
          titulo: e.titulo,
          eliminadoEn: e.eliminadoEn,
          restaurar: () async {
            await eventosRepo.restaurar(e.id);
            ref.invalidate(eventosProvider);
          },
          borrar: () => eventosRepo.borrarPermanente(e.id),
        ),
      for (final a in apuntes)
        _Item(
          area: AreaMatix.apuntes,
          titulo: a.titulo.trim().isEmpty ? 'Apunte sin título' : a.titulo,
          eliminadoEn: a.eliminadoEn,
          restaurar: () async {
            await apuntesRepo.restaurar(a.id);
            ref.invalidate(apuntesListProvider);
          },
          borrar: () => apuntesRepo.borrarPermanente(a.id),
        ),
    ];

    // Lo que ya cumplió sus 30 días se va solo. Best-effort: si uno falla,
    // se queda en la lista y se reintenta la próxima vez.
    final ahora = DateTime.now();
    final vencidos = items
        .where((i) => vencioEnPapelera(i.eliminadoEn, ahora))
        .toList();
    final purgados = <_Item>{};
    await Future.wait([
      for (final i in vencidos)
        i.borrar().then((_) => purgados.add(i)).catchError((_) => false),
    ]);

    final quedan = items.where((i) => !purgados.contains(i)).toList()
      ..sort((a, b) {
        // Lo más reciente arriba; lo sin fecha al final.
        final ea = a.eliminadoEn, eb = b.eliminadoEn;
        if (ea == null && eb == null) return 0;
        if (ea == null) return 1;
        if (eb == null) return -1;
        return eb.compareTo(ea);
      });
    return quedan;
  }

  Future<void> _refrescar() async {
    setState(() => _carga = _cargar());
    await _carga;
  }

  Future<void> _recuperar(_Item item) async {
    try {
      await item.restaurar();
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No pude recuperarlo. Prueba otra vez.')),
      );
      return;
    }
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text('Recuperado: ${item.titulo}')));
    await _refrescar();
  }

  /// Vacía [items]: con un filtro elegido son solo los de ese tipo (lo
  /// demás se queda en la papelera); sin filtro, todo.
  Future<void> _vaciar(List<_Item> items, AreaMatix? filtro) async {
    final n = items.length;
    if (n == 0) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: MatixColors.card,
        title: Text(
          filtro == null
              ? '¿Vaciar la papelera?'
              : '¿Vaciar ${_Lista._plural(filtro).toLowerCase()} de la papelera?',
        ),
        content: Text(
          textoVaciar(
            n,
            tipo: filtro == null ? null : _Lista._plural(filtro).toLowerCase(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: MatixColors.red),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Vaciar'),
          ),
        ],
      ),
    );
    if (ok != true) return;

    // Cada borrado por su lado: si uno falla, el resto sigue.
    var fallaron = 0;
    await Future.wait([
      for (final i in items)
        i.borrar().catchError((_) {
          fallaron++;
        }),
    ]);
    if (!mounted) return;
    ref.invalidate(tareasProvider);
    ref.invalidate(eventosProvider);
    ref.invalidate(apuntesListProvider);
    if (filtro != null) setState(() => _filtro = null);
    await _refrescar();

    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          fallaron == 0
              ? (filtro == null
                    ? 'Papelera vacía.'
                    : 'Listo, borré ${n == 1 ? '1' : '$n'} para siempre.')
              : 'Vacié casi todo; $fallaron no se pudieron borrar.',
        ),
        backgroundColor: fallaron == 0 ? null : MatixColors.amber,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Papelera'),
            Text(
              'Se borra sola a los $kDiasPapelera días',
              style: TextStyle(fontSize: 12, color: MatixColors.muted),
            ),
          ],
        ),
      ),
      body: FutureBuilder<List<_Item>>(
        future: _carga,
        builder: (ctx, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const Esqueleto();
          }
          if (snap.hasError) {
            return EstadoError(
              texto: 'No pude abrir la papelera.',
              onReintentar: _refrescar,
            );
          }
          final todos = snap.data ?? const <_Item>[];
          if (todos.isEmpty) {
            return const EstadoVacio(
              gesto: GestoMatix.feliz,
              texto: 'La papelera está vacía.',
              ejemplo:
                  'Lo que borres pasa por aquí $kDiasPapelera días antes '
                  'de irse.',
            );
          }
          return _Lista(
            todos: todos,
            filtro: _filtro,
            onFiltro: (f) => setState(() => _filtro = f),
            onRecuperar: _recuperar,
            onVaciar: (items) => _vaciar(items, _filtro),
            onRefrescar: _refrescar,
          );
        },
      ),
    );
  }
}

class _Lista extends StatelessWidget {
  const _Lista({
    required this.todos,
    required this.filtro,
    required this.onFiltro,
    required this.onRecuperar,
    required this.onVaciar,
    required this.onRefrescar,
  });

  final List<_Item> todos;
  final AreaMatix? filtro;
  final ValueChanged<AreaMatix?> onFiltro;
  final Future<void> Function(_Item) onRecuperar;
  final ValueChanged<List<_Item>> onVaciar;
  final Future<void> Function() onRefrescar;

  @override
  Widget build(BuildContext context) {
    final ahora = DateTime.now();
    final tipos = [
      for (final a in const [
        AreaMatix.tareas,
        AreaMatix.apuntes,
        AreaMatix.agenda,
      ])
        if (todos.any((i) => i.area == a)) a,
    ];
    final visibles = filtro == null
        ? todos
        : todos.where((i) => i.area == filtro).toList();
    bool estaSemana(_Item i) =>
        i.eliminadoEn != null && diasEnPapelera(i.eliminadoEn!, ahora) < 7;
    final semana = visibles.where(estaSemana).toList();
    final antes = visibles.where((i) => !estaSemana(i)).toList();

    return RefrescoMatix(
            onRefresh: onRefrescar,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          if (tipos.length > 1)
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                ChoiceChip(
                  label: Text('Todo (${todos.length})'),
                  selected: filtro == null,
                  onSelected: (_) => onFiltro(null),
                ),
                for (final a in tipos)
                  ChoiceChip(
                    label: Text(
                      '${_plural(a)} (${todos.where((i) => i.area == a).length})',
                    ),
                    selected: filtro == a,
                    selectedColor: a.bg,
                    onSelected: (_) => onFiltro(filtro == a ? null : a),
                  ),
              ],
            ),
          if (semana.isNotEmpty) ...[
            const _Titulo('BORRADO ESTA SEMANA'),
            for (final i in semana)
              _Fila(item: i, ahora: ahora, onRecuperar: onRecuperar),
          ],
          if (antes.isNotEmpty) ...[
            const _Titulo('ANTES'),
            for (final i in antes)
              _Fila(item: i, ahora: ahora, onRecuperar: onRecuperar),
          ],
          const SizedBox(height: 20),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: MatixColors.cardHi,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              'Nada se pierde de golpe: todo lo que borras en Matix pasa '
              'por aquí primero.',
              style: TextStyle(fontSize: 13, color: MatixColors.muted),
            ),
          ),
          const SizedBox(height: 16),
          OutlinedButton(
            onPressed: () => onVaciar(visibles),
            style: OutlinedButton.styleFrom(
              foregroundColor: MatixColors.red,
              side: BorderSide(color: MatixColors.red),
              padding: const EdgeInsets.symmetric(vertical: 14),
            ),
            child: Text(
              filtro == null
                  ? 'Vaciar papelera ahora'
                  : 'Vaciar ${_plural(filtro!).toLowerCase()} '
                        '(${visibles.length})',
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Vaciar no se puede deshacer. Te lo pregunto antes.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12, color: MatixColors.muted),
          ),
        ],
      ),
    );
  }

  static String _plural(AreaMatix a) => switch (a) {
    AreaMatix.tareas => 'Tareas',
    AreaMatix.apuntes => 'Apuntes',
    AreaMatix.agenda => 'Eventos',
    _ => a.etiqueta,
  };
}

class _Titulo extends StatelessWidget {
  const _Titulo(this.texto);
  final String texto;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 20, 4, 8),
      child: Text(
        texto,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.8,
          color: MatixColors.muted,
        ),
      ),
    );
  }
}

class _Fila extends StatelessWidget {
  const _Fila({
    required this.item,
    required this.ahora,
    required this.onRecuperar,
  });

  final _Item item;
  final DateTime ahora;
  final Future<void> Function(_Item) onRecuperar;

  @override
  Widget build(BuildContext context) {
    final dias = diasParaBorrar(item.eliminadoEn, ahora);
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
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: item.area.bg,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        item.area.etiqueta,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: item.area.fg,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      textoPlazo(dias),
                      style: TextStyle(
                        fontSize: 12,
                        color: dias != null && dias <= 3
                            ? MatixColors.amber
                            : MatixColors.muted,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  item.titulo,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 15, color: MatixColors.text),
                ),
              ],
            ),
          ),
          TextButton(
            onPressed: () => onRecuperar(item),
            child: const Text('Recuperar'),
          ),
        ],
      ),
    );
  }
}
