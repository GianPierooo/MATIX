import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/error_amable.dart';
import '../../../core/movimiento.dart';
import '../../../theme/matix_colors.dart';
import '../../../widgets/refresco_matix.dart';
import '../../../widgets/animados.dart';
import '../../../widgets/check_matix.dart';
import '../../../widgets/estados.dart';
import '../../../theme/area_colors.dart';
import '../../idiomas/presentation/ingles_screen.dart';
import '../domain/avisos_metas.dart' show comoHacerlo;
import '../domain/meta.dart';
import '../domain/resumen_meta.dart';
import '../domain/ritmo_metas.dart';
import '../providers/metas_providers.dart';
import 'acciones_metas.dart';
import 'editor_meta_screen.dart';
import 'porques_ligados.dart';
import 'widgets_metas.dart';

/// Una meta general: su porqué, cómo va, el siguiente paso (con "pasar a
/// Tareas"), los pasos y el registro de avances.
class DetalleMetaScreen extends ConsumerWidget {
  const DetalleMetaScreen({super.key, required this.metaId});
  final String metaId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lista = ref.watch(metasProvider);
    final mc = ref.watch(metaPorIdProvider(metaId));
    if (mc == null) {
      return Scaffold(
        appBar: AppBar(),
        body: lista.isLoading
            ? const Padding(
                padding: EdgeInsets.all(20),
                child: Esqueleto(filas: 4, alto: 96),
              )
            : Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text(
                    lista.hasError
                        ? 'No pude cargar la meta. ${explicarError(lista.error)}'
                        : 'Esta meta ya no existe.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: MatixColors.muted),
                  ),
                ),
              ),
      );
    }
    final m = mc.meta;
    final r = calcularRitmo(mc, hoyMetas());
    final sig = sugerirSiguientePaso(mc, r);

    final porque = (m.porque ?? '').trim();
    final boton = m.activa && m.tipo != TipoMeta.hito;
    final fechaTxt = m.fechaLimite == null
        ? null
        : 'hasta el ${DateFormat("d 'de' MMMM", 'es').format(m.fechaLimite!)}';
    return Scaffold(
      appBar: AppBar(
        actions: [
          IconButton(
            tooltip: 'Editar',
            icon: const Icon(Icons.edit_outlined),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => EditorMetaScreen(meta: m)),
            ),
          ),
          _Menu(mc: mc),
        ],
      ),
      bottomNavigationBar: !boton
          ? null
          : SafeArea(
              minimum: const EdgeInsets.fromLTRB(20, 8, 20, 16),
              child: Row(
                children: [
                  Expanded(
                    child: SizedBox(
                      height: 56,
                      child: FilledButton(
                        style: FilledButton.styleFrom(
                          backgroundColor: r.hechoHoy
                              ? MatixColors.green
                              : AreaMatix.matix.fg,
                          disabledBackgroundColor: MatixColors.green,
                          disabledForegroundColor: Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                          textStyle: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        onPressed: m.clave == 'ingles'
                            ? () => Navigator.of(context).push(
                                MaterialPageRoute<void>(
                                  builder: (_) => const InglesScreen(),
                                ),
                              )
                            : r.hechoHoy
                            ? null
                            : () => registrarAvanceMeta(context, ref, mc),
                        child: Text(
                          m.clave == 'ingles'
                              ? 'Practicar inglés'
                              : m.tipo == TipoMeta.habito
                              ? (r.hechoHoy ? 'Hecho hoy' : 'Hoy lo hice')
                              : 'Sumar 1',
                        ),
                      ),
                    ),
                  ),
                  if (m.clave != 'ingles' &&
                      !r.hechoHoy &&
                      (m.versionMinima ?? '').trim().isNotEmpty) ...[
                    const SizedBox(width: 10),
                    SizedBox(
                      height: 56,
                      child: OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                        ),
                        onPressed: () => registrarAvanceMeta(
                          context,
                          ref,
                          mc,
                          nota: 'Lo mínimo',
                        ),
                        child: const Text('Lo mínimo'),
                      ),
                    ),
                  ],
                  if (m.tipo == TipoMeta.numerica) ...[
                    const SizedBox(width: 10),
                    SizedBox(
                      height: 56,
                      child: OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                        ),
                        onPressed: () =>
                            registrarCantidadMeta(context, ref, mc),
                        child: const Text('Otra cantidad'),
                      ),
                    ),
                  ],
                ],
              ),
            ),
      body: RefrescoMatix(
        onRefresh: () async => ref.invalidate(metasProvider),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 32),
          children: [
            Text(
              m.titulo,
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.3,
                color: MatixColors.text,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              [
                'Meta de ${m.tipo.etiqueta.toLowerCase()}',
                ?fechaTxt,
              ].join(' · '),
              style: TextStyle(fontSize: 13, color: MatixColors.muted),
            ),
            const SizedBox(height: 14),
            Aparecer(
              orden: 0,
              child: _Heroe(mc: mc, r: r),
            ),
            if (m.tipo == TipoMeta.habito) ...[
              const SizedBox(height: 12),
              Aparecer(
                orden: 1,
                child: _Caja(child: _SemanaPuntos(mc: mc)),
              ),
            ],
            const SizedBox(height: 12),
            Aparecer(
              orden: 2,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (m.tipo == TipoMeta.habito) ...[
                    Expanded(
                      child: _Caja(
                        titulo: 'Racha',
                        child: Text(
                          r.racha == 1 ? '1 semana' : '${r.racha} semanas',
                          style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w700,
                            color: MatixColors.text,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                  ],
                  Expanded(
                    child: _Caja(
                      titulo: 'Por qué',
                      child: porque.isEmpty
                          ? InkWell(
                              onTap: () => Navigator.of(context).push(
                                MaterialPageRoute(
                                  builder: (_) => EditorMetaScreen(meta: m),
                                ),
                              ),
                              child: Text(
                                'Escríbelo: te lo recuerdo cuando cueste',
                                style: TextStyle(
                                  fontSize: 14,
                                  color: MatixColors.muted,
                                ),
                              ),
                            )
                          : Text(
                              porque,
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                                color: MatixColors.text,
                              ),
                            ),
                    ),
                  ),
                ],
              ),
            ),
            if (comoHacerlo(m) case final como?) ...[
              const SizedBox(height: 12),
              _Caja(
                titulo: 'Cómo lo haces',
                child: Text(
                  como,
                  style: TextStyle(fontSize: 14, color: MatixColors.text),
                ),
              ),
            ],
            if (sig != null) ...[
              const SizedBox(height: 12),
              Aparecer(
                orden: 3,
                child: _Caja(
                  titulo: 'Siguiente paso',
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          sig,
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: MatixColors.text,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      FilledButton.tonal(
                        onPressed: () {
                          final paso = mc.pasos
                              .where((p) => !p.hecho && p.titulo == sig)
                              .firstOrNull;
                          pasarATareas(
                            context,
                            ref,
                            meta: m,
                            titulo: sig,
                            paso: paso,
                          );
                        },
                        child: const Text('Pasar a tareas'),
                      ),
                    ],
                  ),
                ),
              ),
            ],
            const SizedBox(height: 16),
            PorquesLigados(metaId: m.id),
            if (m.tipo == TipoMeta.hito || mc.pasos.isNotEmpty) ...[
              const SizedBox(height: 12),
              _Pasos(mc: mc),
            ],
            if (m.tipo != TipoMeta.hito && mc.avances.isNotEmpty) ...[
              const SizedBox(height: 12),
              _Historial(mc: mc),
            ],
            if (m.activa &&
                r.estado != EstadoAvanceMeta.cumplida &&
                (m.tipo == TipoMeta.hito && r.progreso >= 1)) ...[
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: () => _cumplir(context, ref, m),
                icon: const Icon(Icons.emoji_events_outlined),
                label: const Text('Marcar como cumplida'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

Future<void> _cumplir(BuildContext context, WidgetRef ref, Meta m) async {
  final contenedor = ProviderScope.containerOf(context, listen: false);
  try {
    await ref
        .read(metasRepositoryProvider)
        .cambiarEstado(m.id, EstadoGuardado.cumplida);
    contenedor.invalidate(metasProvider);
    if (context.mounted) {
      await mostrarCelebracionMeta(
        context,
        'Lo lograste: ${m.titulo}. Bien ahí.',
      );
    }
  } catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('No pude guardarlo. ${explicarError(e)}')),
      );
    }
  }
}

/// Tarjeta morada de arriba (boceto "Meta de hábito"): el contador grande
/// (X/3 esta semana, 5/12 libros, 2/6 pasos) y el ritmo en texto. El número
/// cuenta y da un saltito al avanzar.
class _Heroe extends StatelessWidget {
  const _Heroe({required this.mc, required this.r});
  final MetaCompleta mc;
  final RitmoMetaGeneral r;

  @override
  Widget build(BuildContext context) {
    final m = mc.meta;
    final (num valor, String total, String pie) = switch (m.tipo) {
      TipoMeta.habito => (
        r.hechasSemana,
        '/${m.vecesSemana ?? 1}',
        'esta semana',
      ),
      TipoMeta.numerica => (
        r.real,
        '/${numMeta(m.objetivo ?? 0)}',
        (m.unidad ?? '').trim().isEmpty ? 'en total' : m.unidad!.trim(),
      ),
      TipoMeta.hito => (r.real, '/${mc.pasos.length}', 'pasos'),
    };
    const blanco = Colors.white;
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [MatixColors.moradoFuerte, Color(0xFF8E7CF0)],
        ),
        boxShadow: [
          BoxShadow(
            color: MatixColors.moradoFuerte.withValues(alpha: 0.28),
            blurRadius: 24,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Row(
        children: [
          Column(
            children: [
              Rebote(
                clave: valor,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
                    ContadorAnimado(
                      valor: valor,
                      formato: (v) => m.tipo == TipoMeta.numerica
                          ? numMeta((v * 10).round() / 10)
                          : v.round().toString(),
                      style: const TextStyle(
                        fontSize: 44,
                        height: 1,
                        fontWeight: FontWeight.w700,
                        color: blanco,
                      ),
                    ),
                    Text(
                      total,
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w600,
                        color: blanco.withValues(alpha: 0.75),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 2),
              Text(
                pie,
                style: TextStyle(
                  fontSize: 12,
                  color: blanco.withValues(alpha: 0.85),
                ),
              ),
            ],
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Text(
              r.linea,
              style: const TextStyle(fontSize: 14, height: 1.4, color: blanco),
            ),
          ),
        ],
      ),
    );
  }
}

class _Caja extends StatelessWidget {
  const _Caja({this.titulo, required this.child});
  final String? titulo;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: MatixColors.card,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: MatixColors.hairline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (titulo != null) ...[
            Text(
              titulo!,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: MatixColors.muted,
              ),
            ),
            const SizedBox(height: 8),
          ],
          child,
        ],
      ),
    );
  }
}

/// Los 7 días de esta semana (L a D), rellenos los que cumpliste.
class _SemanaPuntos extends StatelessWidget {
  const _SemanaPuntos({required this.mc});
  final MetaCompleta mc;

  @override
  Widget build(BuildContext context) {
    final hoy = hoyMetas();
    final lunes = lunesDe(hoy);
    final hechos = {for (final a in mc.avances) soloDiaMeta(a.fecha)};
    const letras = ['L', 'M', 'X', 'J', 'V', 'S', 'D'];
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        for (var i = 0; i < 7; i++)
          Builder(
            builder: (_) {
              final dia = DateTime.utc(lunes.year, lunes.month, lunes.day + i);
              final hecho = hechos.contains(dia);
              final toca = mc.meta.diasSemana.contains(i + 1);
              final esHoy = dia == hoy;
              return Column(
                children: [
                  AnimatedContainer(
                    duration: duracionMov(context, MovMatix.media),
                    width: 30,
                    height: 30,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: hecho ? MatixColors.green : Colors.transparent,
                      border: Border.all(
                        color: hecho
                            ? MatixColors.green
                            : (esHoy ? MatixColors.text : MatixColors.hairline),
                        width: esHoy ? 2 : 1,
                      ),
                    ),
                    child: hecho
                        ? const Icon(Icons.check, size: 16, color: Colors.white)
                        : null,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    letras[i],
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: toca ? FontWeight.w800 : FontWeight.w500,
                      color: toca ? MatixColors.text : MatixColors.muted,
                    ),
                  ),
                ],
              );
            },
          ),
      ],
    );
  }
}

class _Pasos extends ConsumerStatefulWidget {
  const _Pasos({required this.mc});
  final MetaCompleta mc;

  @override
  ConsumerState<_Pasos> createState() => _PasosState();
}

class _PasosState extends ConsumerState<_Pasos> {
  final _nuevo = TextEditingController();

  @override
  void dispose() {
    _nuevo.dispose();
    super.dispose();
  }

  Future<void> _agregar() async {
    final t = _nuevo.text.trim();
    if (t.isEmpty) return;
    final orden = widget.mc.pasos.isEmpty
        ? 0
        : widget.mc.pasos.map((p) => p.orden).reduce((a, b) => a > b ? a : b) +
              1;
    try {
      await ref
          .read(metasRepositoryProvider)
          .agregarPaso(widget.mc.meta.id, t, orden);
      _nuevo.clear();
      ref.invalidate(metasProvider);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('No pude agregar el paso. ${explicarError(e)}'),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final mc = widget.mc;
    return _Caja(
      titulo: 'Pasos',
      child: Column(
        children: [
          for (final p in mc.pasos)
            Dismissible(
              key: ValueKey(p.id),
              direction: DismissDirection.endToStart,
              background: Container(
                alignment: Alignment.centerRight,
                padding: const EdgeInsets.only(right: 12),
                color: MatixColors.red.withValues(alpha: 0.15),
                child: Icon(Icons.delete_outline, color: MatixColors.red),
              ),
              onDismissed: (_) async {
                final contenedor = ProviderScope.containerOf(
                  context,
                  listen: false,
                );
                try {
                  await ref.read(metasRepositoryProvider).borrarPaso(p.id);
                } finally {
                  contenedor.invalidate(metasProvider);
                }
              },
              child: Row(
                children: [
                  CheckMatix(
                    marcado: p.hecho,
                    tacto: false,
                    color: MatixColors.green,
                    onChanged: (v) => marcarPasoMeta(context, ref, mc, p, v),
                  ),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      p.titulo,
                      style: TextStyle(
                        fontSize: 15,
                        color: p.hecho ? MatixColors.muted : MatixColors.text,
                        decoration: p.hecho ? TextDecoration.lineThrough : null,
                      ),
                    ),
                  ),
                  if (!p.hecho)
                    p.tareaId != null
                        ? Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                            child: Text(
                              'En Tareas',
                              style: TextStyle(
                                fontSize: 12,
                                color: MatixColors.muted,
                              ),
                            ),
                          )
                        : IconButton(
                            tooltip: 'Pasar a Tareas',
                            icon: const Icon(Icons.add_task, size: 20),
                            onPressed: () => pasarATareas(
                              context,
                              ref,
                              meta: mc.meta,
                              titulo: p.titulo,
                              paso: p,
                            ),
                          ),
                ],
              ),
            ),
          TextField(
            controller: _nuevo,
            textCapitalization: TextCapitalization.sentences,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _agregar(),
            decoration: InputDecoration(
              hintText: 'Agregar un paso',
              border: InputBorder.none,
              prefixIcon: const Icon(Icons.add),
              suffixIcon: IconButton(
                tooltip: 'Agregar',
                icon: const Icon(Icons.check),
                onPressed: _agregar,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Historial extends ConsumerWidget {
  const _Historial({required this.mc});
  final MetaCompleta mc;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final recientes = mc.avances.reversed.take(10).toList();
    final fmt = DateFormat("EEE d 'de' MMM", 'es');
    return _Caja(
      titulo: 'Tus avances',
      child: Column(
        children: [
          for (final a in recientes)
            ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              title: Text(fmt.format(a.fecha)),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (mc.meta.tipo == TipoMeta.numerica)
                    Text(
                      '+${numMeta(a.cantidad)}',
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        color: MatixColors.text,
                      ),
                    ),
                  IconButton(
                    tooltip: 'Quitar este avance',
                    icon: const Icon(Icons.close, size: 18),
                    onPressed: () async {
                      final contenedor = ProviderScope.containerOf(
                        context,
                        listen: false,
                      );
                      try {
                        await ref
                            .read(metasRepositoryProvider)
                            .borrarAvance(a.id);
                      } catch (e) {
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                'No pude quitarlo. ${explicarError(e)}',
                              ),
                            ),
                          );
                        }
                      } finally {
                        contenedor.invalidate(metasProvider);
                      }
                    },
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _Menu extends ConsumerWidget {
  const _Menu({required this.mc});
  final MetaCompleta mc;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final m = mc.meta;
    return PopupMenuButton<String>(
      tooltip: 'Más',
      onSelected: (v) async {
        final repo = ref.read(metasRepositoryProvider);
        final contenedor = ProviderScope.containerOf(context, listen: false);
        final nav = Navigator.of(context);
        try {
          switch (v) {
            case 'pausar':
              await repo.cambiarEstado(m.id, EstadoGuardado.pausada);
            case 'reanudar':
              await repo.cambiarEstado(m.id, EstadoGuardado.activa);
            case 'cumplir':
              if (context.mounted) await _cumplir(context, ref, m);
            case 'archivar':
              await repo.cambiarEstado(m.id, EstadoGuardado.archivada);
              nav.pop();
            case 'borrar':
              final ok = await showDialog<bool>(
                context: context,
                builder: (ctx) => AlertDialog(
                  title: const Text('¿Borrar esta meta?'),
                  content: const Text(
                    'Se borran también sus avances y pasos. No se puede deshacer.',
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.of(ctx).pop(false),
                      child: const Text('Cancelar'),
                    ),
                    FilledButton(
                      onPressed: () => Navigator.of(ctx).pop(true),
                      child: const Text('Borrar'),
                    ),
                  ],
                ),
              );
              if (ok != true) return;
              Tacto.fuerte();
              await repo.borrar(m.id);
              nav.pop();
          }
          contenedor.invalidate(metasProvider);
        } catch (e) {
          if (context.mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text('No pude hacerlo. ${explicarError(e)}')),
            );
          }
        }
      },
      itemBuilder: (_) => [
        if (m.estado == EstadoGuardado.activa)
          const PopupMenuItem(value: 'pausar', child: Text('Poner en pausa')),
        if (m.estado != EstadoGuardado.activa)
          const PopupMenuItem(value: 'reanudar', child: Text('Reactivar')),
        if (m.estado != EstadoGuardado.cumplida)
          const PopupMenuItem(
            value: 'cumplir',
            child: Text('Marcar como cumplida'),
          ),
        const PopupMenuItem(value: 'archivar', child: Text('Archivar')),
        const PopupMenuItem(value: 'borrar', child: Text('Borrar')),
      ],
    );
  }
}
