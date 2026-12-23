import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/movimiento.dart';
import '../../../core/undo_snackbar.dart';
import '../../../theme/area_colors.dart';
import '../../../theme/matix_colors.dart';
import '../../../theme/matix_spacing.dart';
import '../../../widgets/estados.dart';
import '../../../widgets/matix_personaje.dart';
import '../../../widgets/refresco_matix.dart';
import '../../avisos/application/sincronizador_avisos.dart';
import '../../finanzas/providers/movimientos_providers.dart';
import '../domain/motivacion.dart';
import '../providers/metas_providers.dart';
import '../providers/porques_providers.dart';
import 'tarjeta_motivacion.dart';

/// "Mis porqués" (Metas): las razones de fondo de Gian, con sus palabras.
/// Hoy muestra una cada día. Texto libre, editable, con tipo y, si quiere,
/// ligado a una meta.
class MisPorquesScreen extends ConsumerWidget {
  const MisPorquesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(porquesProvider);
    final lista = async.valueOrNull ?? const <Porque>[];
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: RefrescoMatix(
          onRefresh: () async => ref.invalidate(porquesProvider),
          child: ListView(
            padding: EdgeInsets.fromLTRB(
              20,
              12,
              20,
              MatixLayout.scrollBottom(context),
            ),
            children: [
              Row(
                children: [
                  if (Navigator.of(context).canPop())
                    IconButton(
                      tooltip: 'Volver',
                      onPressed: () => Navigator.of(context).maybePop(),
                      icon: const Icon(Icons.chevron_left),
                    ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Mis porqués',
                          style: TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.w700,
                            color: MatixColors.text,
                          ),
                        ),
                        Text(
                          'Lo que te mueve, con tus palabras',
                          style: TextStyle(
                            fontSize: 13,
                            color: MatixColors.muted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  SizedBox(
                    width: 44,
                    height: 44,
                    child: IconButton.filled(
                      tooltip: 'Anotar un porqué',
                      style: IconButton.styleFrom(
                        backgroundColor: AreaMatix.matix.fg,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      onPressed: () => editarPorque(context),
                      icon: const Icon(Icons.add, color: Colors.white),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              const Aparecer(child: TarjetaMotivacion(abreLista: false)),
              const SizedBox(height: 8),
              const Aparecer(orden: 1, child: _InterruptorManana()),
              const SizedBox(height: 8),
              if (async.isLoading && lista.isEmpty)
                const Esqueleto(filas: 3, alto: 64, dentro: true)
              else if (async.hasError && lista.isEmpty)
                EstadoError(
                  texto: 'No pude cargar tus porqués. Revisa tu internet.',
                  onReintentar: () => ref.invalidate(porquesProvider),
                )
              else if (lista.isEmpty)
                _Vacio()
              else
                for (final (i, t) in TipoPorque.values.indexed)
                  if (lista.any((p) => p.tipo == t))
                    Aparecer(
                      orden: 2 + i,
                      child: _Grupo(
                        tipo: t,
                        porques: [
                          for (final p in lista)
                            if (p.tipo == t) p,
                        ],
                      ),
                    ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Vacio extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        EstadoVacio(
          gesto: GestoMatix.piensa,
          texto: 'Escribe por qué haces todo esto',
          ejemplo:
              'Por qué quieres el dinero, lo que no quieres volver a vivir, a '
              'quién quieres ayudar. Cada mañana te muestro uno.',
          accion: 'Anotar el primero',
          onAccion: () => editarPorque(context),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          alignment: WrapAlignment.center,
          children: [
            for (final (t, ini, plata) in const [
              ('Por qué quiero el dinero', TipoPorque.porque, true),
              ('Lo que no quiero volver a vivir', TipoPorque.noQuiero, false),
              ('A quién quiero ayudar', TipoPorque.porque, false),
            ])
              ActionChip(
                label: Text(t),
                onPressed: () => editarPorque(
                  context,
                  tipoInicial: ini,
                  sobrePlataInicial: plata,
                ),
              ),
          ],
        ),
      ],
    );
  }
}

class _Grupo extends ConsumerWidget {
  const _Grupo({required this.tipo, required this.porques});
  final TipoPorque tipo;
  final List<Porque> porques;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(
              tipo.seccion.toUpperCase(),
              style: TextStyle(
                fontSize: 12,
                letterSpacing: 0.6,
                fontWeight: FontWeight.w600,
                color: MatixColors.muted,
              ),
            ),
          ),
          for (final p in porques)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: FilaPorque(porque: p),
            ),
        ],
      ),
    );
  }
}

/// Un porqué: tocar edita; deslizar borra (con Deshacer).
class FilaPorque extends ConsumerWidget {
  const FilaPorque({super.key, required this.porque, this.borrable = true});
  final Porque porque;
  final bool borrable;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = porque;
    final meta = p.metaId == null
        ? null
        : ref.watch(metaPorIdProvider(p.metaId!))?.meta.titulo;
    String? metaPlata;
    if (p.finMetaId != null) {
      for (final m in ref.watch(metasCompraProvider).valueOrNull ?? const []) {
        if (m.id == p.finMetaId) metaPlata = m.nombre;
      }
    }
    final notas = [
      if (meta != null) 'Meta: $meta',
      if (metaPlata != null) 'Meta: $metaPlata',
      if (p.sobrePlata) 'Sobre la plata',
    ];
    final tarjeta = Material(
      color: MatixColors.card,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => editarPorque(context, actual: p),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                p.texto,
                style: TextStyle(
                  fontSize: 15,
                  height: 1.35,
                  color: MatixColors.text,
                ),
              ),
              if (notas.isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(
                  notas.join(' · '),
                  style: TextStyle(fontSize: 12, color: MatixColors.muted),
                ),
              ],
            ],
          ),
        ),
      ),
    );
    if (!borrable) return tarjeta;
    return Dismissible(
      key: ValueKey('porque-${p.id}'),
      direction: DismissDirection.endToStart,
      background: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 20),
        decoration: BoxDecoration(
          color: MatixColors.red.withValues(alpha: 0.15),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Icon(Icons.delete_outline, color: MatixColors.red),
      ),
      onDismissed: (_) => _borrar(context, ref, p),
      child: tarjeta,
    );
  }
}

Future<void> _borrar(BuildContext context, WidgetRef ref, Porque p) async {
  Tacto.fuerte();
  final repo = ref.read(porquesRepositoryProvider);
  final cont = ProviderScope.containerOf(context, listen: false);
  try {
    await repo.borrar(p.id);
  } catch (_) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No pude borrarlo. Revisa tu internet.')),
      );
    }
  }
  cont.invalidate(porquesProvider);
  if (!context.mounted) return;
  mostrarSnackbarDeshacer(
    context,
    mensaje: 'Lo borré',
    onUndo: (app) async {
      await repo.restaurar(p);
      app.invalidate(porquesProvider);
    },
  );
}

/// "Motivación en el resumen de la mañana": apagada de fábrica.
class _InterruptorManana extends ConsumerWidget {
  const _InterruptorManana();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final on = ref.watch(motivacionMananaProvider).valueOrNull ?? false;
    return SwitchListTile(
      contentPadding: EdgeInsets.zero,
      title: const Text('Mándamela en el resumen de la mañana'),
      subtitle: Text(
        'Se ve en la notificación, también con el teléfono bloqueado.',
        style: TextStyle(fontSize: 12, color: MatixColors.muted),
      ),
      value: on,
      onChanged: (v) async {
        Tacto.ligero();
        await PrefMotivacionManana.guardar(v);
        ref.invalidate(motivacionMananaProvider);
        unawaited(ref.read(sincronizadorAvisosProvider).sincronizar());
      },
    );
  }
}

/// Crea o edita un porqué en una hoja de abajo. [metaId] o [finMetaId]
/// dejan la meta ya elegida (al anotarlo desde una meta).
Future<void> editarPorque(
  BuildContext context, {
  Porque? actual,
  TipoPorque tipoInicial = TipoPorque.porque,
  bool sobrePlataInicial = false,
  String? metaId,
  String? finMetaId,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => _EditorPorque(
      actual: actual,
      tipoInicial: tipoInicial,
      sobrePlataInicial: sobrePlataInicial,
      metaId: metaId,
      finMetaId: finMetaId,
    ),
  );
}

class _EditorPorque extends ConsumerStatefulWidget {
  const _EditorPorque({
    this.actual,
    required this.tipoInicial,
    required this.sobrePlataInicial,
    this.metaId,
    this.finMetaId,
  });

  final Porque? actual;
  final TipoPorque tipoInicial;
  final bool sobrePlataInicial;
  final String? metaId;
  final String? finMetaId;

  @override
  ConsumerState<_EditorPorque> createState() => _EditorPorqueState();
}

class _EditorPorqueState extends ConsumerState<_EditorPorque> {
  late final TextEditingController _texto;
  late TipoPorque _tipo;
  late bool _plata;

  /// 'm:<id>' meta general, 'f:<id>' meta de plata, '' ninguna.
  late String _meta;
  bool _guardando = false;

  @override
  void initState() {
    super.initState();
    final a = widget.actual;
    _texto = TextEditingController(text: a?.texto ?? '');
    _tipo = a?.tipo ?? widget.tipoInicial;
    _plata = a?.sobrePlata ?? widget.sobrePlataInicial;
    final m = a?.metaId ?? widget.metaId;
    final f = a?.finMetaId ?? widget.finMetaId;
    _meta = m != null ? 'm:$m' : (f != null ? 'f:$f' : '');
  }

  @override
  void dispose() {
    _texto.dispose();
    super.dispose();
  }

  Future<void> _guardar() async {
    final texto = _texto.text.trim();
    if (texto.isEmpty || _guardando) return;
    setState(() => _guardando = true);
    final repo = ref.read(porquesRepositoryProvider);
    final metaId = _meta.startsWith('m:') ? _meta.substring(2) : null;
    final finMetaId = _meta.startsWith('f:') ? _meta.substring(2) : null;
    try {
      final a = widget.actual;
      if (a == null) {
        await repo.crear(
          texto: texto,
          tipo: _tipo,
          sobrePlata: _plata,
          metaId: metaId,
          finMetaId: finMetaId,
        );
      } else {
        await repo.actualizar(
          a.id,
          texto: texto,
          tipo: _tipo,
          sobrePlata: _plata,
          metaId: metaId,
          finMetaId: finMetaId,
        );
      }
      Tacto.exito();
      ref.invalidate(porquesProvider);
      if (mounted) Navigator.of(context).pop();
    } catch (_) {
      if (!mounted) return;
      setState(() => _guardando = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No pude guardarlo. Revisa tu internet.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final generales = ref.watch(metasProvider).valueOrNull ?? const [];
    final plata = ref.watch(metasCompraProvider).valueOrNull ?? const [];
    final opciones = <(String, String)>[
      ('', 'Ninguna'),
      for (final m in generales)
        if (m.meta.estado.name == 'activa' || 'm:${m.meta.id}' == _meta)
          ('m:${m.meta.id}', m.meta.titulo),
      for (final m in plata)
        if (m.estado.name == 'activa' || 'f:${m.id}' == _meta)
          ('f:${m.id}', 'Plata: ${m.nombre}'),
    ];
    if (!opciones.any((o) => o.$1 == _meta)) _meta = '';
    final pista = switch (_tipo) {
      TipoPorque.porque => 'Quiero el dinero para…',
      TipoPorque.noQuiero => 'No quiero volver a…',
      TipoPorque.frase => 'Una frase que te empuje',
    };
    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        8,
        20,
        16 + MediaQuery.of(context).viewInsets.bottom,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              widget.actual == null ? 'Anotar un porqué' : 'Editar',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: MatixColors.text,
              ),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final t in TipoPorque.values)
                  ChoiceChip(
                    label: Text(t.etiqueta),
                    selected: _tipo == t,
                    showCheckmark: false,
                    onSelected: (_) {
                      Tacto.ligero();
                      setState(() => _tipo = t);
                    },
                  ),
              ],
            ),
            const SizedBox(height: 12),
            TextField(
              key: const Key('porque-texto'),
              controller: _texto,
              autofocus: widget.actual == null,
              minLines: 3,
              maxLines: 8,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(hintText: pista),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 8),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Es sobre la plata'),
              subtitle: Text(
                'Lo ves en todas tus metas de plata.',
                style: TextStyle(fontSize: 12, color: MatixColors.muted),
              ),
              value: _plata,
              onChanged: (v) => setState(() => _plata = v),
            ),
            if (opciones.length > 1)
              DropdownButtonFormField<String>(
                initialValue: _meta,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Ligar a una meta',
                ),
                items: [
                  for (final (v, t) in opciones)
                    DropdownMenuItem(
                      value: v,
                      child: Text(t, overflow: TextOverflow.ellipsis),
                    ),
                ],
                onChanged: (v) => setState(() => _meta = v ?? ''),
              ),
            const SizedBox(height: 16),
            FilledButton(
              key: const Key('porque-guardar'),
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(52),
                backgroundColor: AreaMatix.matix.fg,
              ),
              onPressed: _texto.text.trim().isEmpty || _guardando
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
