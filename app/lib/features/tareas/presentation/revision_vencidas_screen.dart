import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/comandos/fechas_es.dart';
import '../../../theme/matix_colors.dart';
import '../domain/mover_tareas.dart';
import '../domain/ordenes_tareas.dart';
import '../domain/siguiente_hueco.dart';
import '../domain/tarea.dart';
import '../domain/vencidas_viejas.dart';
import '../providers/tareas_providers.dart';
import 'archivadas_screen.dart';
import 'widgets/mover_hueco.dart';
import '../../../widgets/estados.dart' show Esqueleto;

/// Limpiar atrasadas: las vencidas de hace más de [kDiasVieja] días, una
/// tarjeta a la vez. Por cada una: Siguiente hueco libre (el planificador
/// local) / Hoy / Otro día / Ya la hice / Ya no va (a la papelera, 30 días),
/// o saltarla. Todo se puede deshacer.
///
/// Desde el menú: "Archivar todas las de más de X días" (con deshacer) y
/// "Ver archivadas".
class RevisionVencidasScreen extends ConsumerStatefulWidget {
  const RevisionVencidasScreen({super.key, this.dias = kDiasVieja});

  /// Revisa las vencidas de hace más de [dias] días. Con 0, todo lo que
  /// quedó sin hacer (el rollover de Inicio).
  final int dias;

  @override
  ConsumerState<RevisionVencidasScreen> createState() =>
      _RevisionVencidasScreenState();
}

class _RevisionVencidasScreenState
    extends ConsumerState<RevisionVencidasScreen> {
  /// Ids ya revisados en esta pasada (cualquier acción, también Mantener).
  final Set<String> _vistas = {};
  bool _ocupado = false;

  List<Tarea> _pendientes(List<Tarea> todas, DateTime ahora) => vencidasViejas(
    todas,
    ahora,
    dias: widget.dias,
  ).where((t) => !_vistas.contains(t.id)).toList();

  // ─── Acciones ──────────────────────────────────────────────────────

  Future<void> _hacer(
    Tarea t, {
    required Future<void> Function() accion,
    required Future<void> Function()? deshacer,
    required String aviso,
    required String fallo,
  }) async {
    if (_ocupado) return;
    setState(() {
      _ocupado = true;
      _vistas.add(t.id);
    });
    try {
      await accion();
      ref.invalidate(tareasProvider);
      ref.invalidate(tareasArchivadasProvider);
      if (!mounted) return;
      // Se puede tocar "Deshacer" después de volver atrás: el contenedor de
      // la app y el messenger siguen vivos aunque esta pantalla ya no.
      final cont = ProviderScope.containerOf(context, listen: false);
      final messenger = ScaffoldMessenger.of(context);
      _avisar(
        aviso,
        deshacer == null
            ? null
            : () => _deshacer(t, deshacer, cont: cont, messenger: messenger),
      );
    } catch (_) {
      if (!mounted) return;
      setState(() => _vistas.remove(t.id));
      _avisar(fallo, null);
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  Future<void> _deshacer(
    Tarea t,
    Future<void> Function() deshacer, {
    required ProviderContainer cont,
    required ScaffoldMessengerState messenger,
  }) async {
    try {
      await deshacer();
      cont.invalidate(tareasProvider);
      cont.invalidate(tareasArchivadasProvider);
      if (mounted) setState(() => _vistas.remove(t.id));
    } catch (_) {
      messenger.showSnackBar(
        const SnackBar(
          content: Text('No pude deshacerlo. Revisa tu conexión.'),
        ),
      );
    }
  }

  void _avisar(String texto, VoidCallback? deshacer) {
    final m = ScaffoldMessenger.of(context);
    m.hideCurrentSnackBar();
    m.showSnackBar(
      SnackBar(
        content: Text(texto),
        duration: const Duration(seconds: 5),
        action: deshacer == null
            ? null
            : SnackBarAction(label: 'Deshacer', onPressed: deshacer),
      ),
    );
  }

  void _hecha(Tarea t) {
    final repo = ref.read(tareasRepositoryProvider);
    _hacer(
      t,
      accion: () => repo.marcarCompletada(t.id, completada: true),
      deshacer: () => repo.marcarCompletada(t.id, completada: false),
      aviso: 'Marcada como hecha.',
      fallo: 'No pude marcarla. Revisa tu conexión.',
    );
  }

  void _reprogramar(Tarea t, DateTime dia) {
    final repo = ref.read(tareasRepositoryProvider);
    final ahora = DateTime.now();
    final cambios = cambiosReprogramar(t, dia, ahora);
    final antes = <String, dynamic>{
      'vence_en': t.venceEn?.toUtc().toIso8601String(),
      'recordar_en': t.recordarEn?.toUtc().toIso8601String(),
      'bloque_inicio': t.bloqueInicio?.toUtc().toIso8601String(),
      'bloque_fin': t.bloqueFin?.toUtc().toIso8601String(),
    };
    final nueva = DateTime.parse(cambios['vence_en'] as String);
    _hacer(
      t,
      accion: () => repo.actualizar(t.id, cambios),
      deshacer: () => repo.actualizar(t.id, antes),
      aviso:
          'Reprogramada para ${fraseFecha(ahoraLima(nueva), ahoraLima(ahora))}.',
      fallo: 'No pude reprogramarla. Revisa tu conexión.',
    );
  }

  /// Planificador local: la pone en el siguiente hueco libre de tu agenda.
  Future<void> _alHueco(Tarea t) async {
    if (_ocupado) return;
    setState(() => _ocupado = true);
    final ahora = DateTime.now();
    final HuecoLibre? hueco;
    try {
      hueco = await buscarHuecoPara(ref, t, ahora: ahora);
    } catch (_) {
      if (mounted) {
        setState(() => _ocupado = false);
        _avisar(kSinAgenda, null);
      }
      return;
    }
    if (!mounted) return;
    setState(() => _ocupado = false);
    if (hueco == null) {
      _avisar(kSinHueco, null);
      return;
    }
    final h = hueco;
    final repo = ref.read(tareasRepositoryProvider);
    _hacer(
      t,
      accion: () => repo.actualizar(t.id, cambiosHueco(t, h)),
      deshacer: () => repo.actualizar(t.id, cambiosDeshacerMover(t)),
      aviso: 'Va ${fraseHueco(h, ahora)}.',
      fallo: 'No pude moverla. Revisa tu conexión.',
    );
  }

  void _papelera(Tarea t) {
    final repo = ref.read(tareasRepositoryProvider);
    _hacer(
      t,
      accion: () => repo.borrar(t.id),
      deshacer: () async {
        await repo.restaurar(t.id);
      },
      aviso: 'A la papelera. Ahí queda 30 días.',
      fallo: 'No pude mandarla a la papelera. Revisa tu conexión.',
    );
  }

  void _mantener(Tarea t) => setState(() => _vistas.add(t.id));

  Future<void> _elegirFecha(Tarea t) async {
    final hoy = ahoraLima();
    final elegida = await showDatePicker(
      context: context,
      initialDate: DateTime(hoy.year, hoy.month, hoy.day + 1),
      firstDate: DateTime(hoy.year, hoy.month, hoy.day),
      lastDate: DateTime(hoy.year + 2, 12, 31),
      helpText: 'Reprogramar para',
    );
    if (elegida == null || !mounted) return;
    _reprogramar(t, DateTime.utc(elegida.year, elegida.month, elegida.day));
  }

  // ─── Archivar todas ────────────────────────────────────────────────

  Future<void> _archivarTodas() async {
    final todas = ref.read(tareasProvider).valueOrNull ?? const <Tarea>[];
    final ahora = DateTime.now();
    final dias = await showModalBottomSheet<int>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const ListTile(
              title: Text('Archivar todas las vencidas de más de...'),
              subtitle: Text('No se borran. Las puedes sacar del archivo.'),
            ),
            for (final d in kOpcionesArchivar)
              Builder(
                builder: (_) {
                  final n = vencidasViejas(todas, ahora, dias: d).length;
                  return ListTile(
                    enabled: n > 0,
                    leading: const Icon(Icons.archive_outlined),
                    title: Text('$d días'),
                    trailing: Text(n == 1 ? '1 tarea' : '$n tareas'),
                    onTap: () => Navigator.of(ctx).pop(d),
                  );
                },
              ),
          ],
        ),
      ),
    );
    if (dias == null || !mounted) return;
    final ids = vencidasViejas(
      todas,
      ahora,
      dias: dias,
    ).map((t) => t.id).toList();
    if (ids.isEmpty) return;
    final archivo = ref.read(archivoTareasRepositoryProvider);
    try {
      final n = await archivo.archivar(ids);
      ref.invalidate(tareasProvider);
      ref.invalidate(tareasArchivadasProvider);
      if (!mounted) return;
      final cont = ProviderScope.containerOf(context, listen: false);
      _avisar(n == 1 ? 'Archivé 1 tarea.' : 'Archivé $n tareas.', () async {
        try {
          await archivo.desarchivar(ids);
          cont.invalidate(tareasProvider);
          cont.invalidate(tareasArchivadasProvider);
        } catch (_) {
          if (mounted) {
            _avisar('No pude deshacerlo. Revisa tu conexión.', null);
          }
        }
      });
    } catch (_) {
      if (mounted) _avisar('No pude archivarlas. Revisa tu conexión.', null);
    }
  }

  // ─── UI ────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(tareasProvider);
    final ahora = DateTime.now();
    final pendientes = _pendientes(async.valueOrNull ?? const [], ahora);

    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.dias == 0 ? 'Lo que quedó sin hacer' : 'Limpiar atrasadas',
        ),
        actions: [
          PopupMenuButton<String>(
            onSelected: (v) {
              if (v == 'todas') _archivarTodas();
              if (v == 'archivadas') {
                Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const ArchivadasScreen()),
                );
              }
            },
            itemBuilder: (_) => const [
              PopupMenuItem(
                value: 'todas',
                child: Text('Archivar todas las de más de...'),
              ),
              PopupMenuItem(value: 'archivadas', child: Text('Ver archivadas')),
            ],
          ),
        ],
      ),
      body: SafeArea(
        child: async.when(
          loading: () => const Esqueleto(filas: 5),
          error: (_, _) => _Mensaje(
            'No pude cargar tus tareas. Revisa tu conexión.',
            accion: 'Reintentar',
            onTap: () => ref.invalidate(tareasProvider),
          ),
          data: (_) => pendientes.isEmpty
              ? _Mensaje(
                  _vistas.isEmpty
                      ? (widget.dias == 0
                            ? 'No tienes tareas vencidas. Vas al día.'
                            : 'No tienes tareas vencidas de hace más de ${widget.dias} días.')
                      : 'Listo, revisaste todas. Buen trabajo.',
                  accion: 'Volver',
                  onTap: () => Navigator.of(context).maybePop(),
                )
              : _Revision(
                  tarea: pendientes.first,
                  quedan: pendientes.length,
                  total: pendientes.length + _vistas.length,
                  ahora: ahora,
                  ocupado: _ocupado,
                  onHecha: _hecha,
                  onHueco: _alHueco,
                  onPapelera: _papelera,
                  onReprogramar: _reprogramar,
                  onElegirFecha: _elegirFecha,
                  onMantener: _mantener,
                ),
        ),
      ),
    );
  }
}

class _Revision extends StatelessWidget {
  const _Revision({
    required this.tarea,
    required this.quedan,
    required this.total,
    required this.ahora,
    required this.ocupado,
    required this.onHecha,
    required this.onHueco,
    required this.onPapelera,
    required this.onReprogramar,
    required this.onElegirFecha,
    required this.onMantener,
  });

  final Tarea tarea;
  final int quedan;
  final int total;
  final DateTime ahora;
  final bool ocupado;
  final void Function(Tarea) onHecha;
  final void Function(Tarea) onHueco;
  final void Function(Tarea) onPapelera;
  final void Function(Tarea, DateTime) onReprogramar;
  final void Function(Tarea) onElegirFecha;
  final void Function(Tarea) onMantener;

  @override
  Widget build(BuildContext context) {
    final t = tarea;
    final hoy = ahoraLima(ahora);
    final dHoy = DateTime.utc(hoy.year, hoy.month, hoy.day);
    final vas = total - quedan + 1;
    final violeta = MatixColors.accent;

    Widget boton(
      String n,
      String s,
      VoidCallback onTap, {
      required Color bg,
      required Color fg,
      required Color borde,
    }) => SizedBox(
      height: 64,
      child: OutlinedButton(
        onPressed: ocupado ? null : onTap,
        style: OutlinedButton.styleFrom(
          backgroundColor: bg,
          foregroundColor: fg,
          side: BorderSide(color: borde),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          padding: EdgeInsets.zero,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              n,
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
            ),
            Text(s, style: const TextStyle(fontSize: 12)),
          ],
        ),
      ),
    );

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
      children: [
        Text(
          '$vas de $total · decide rápido, sin culpa',
          style: TextStyle(fontSize: 13, color: MatixColors.muted),
        ),
        const SizedBox(height: 10),
        ClipRRect(
          borderRadius: BorderRadius.circular(3),
          child: LinearProgressIndicator(
            value: total == 0 ? 0 : vas / total,
            minHeight: 6,
            color: violeta,
            backgroundColor: MatixColors.hairline,
          ),
        ),
        const SizedBox(height: 24),
        Container(
          padding: const EdgeInsets.all(22),
          decoration: BoxDecoration(
            color: MatixColors.card,
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: MatixColors.hairline),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                fraseVencida(diasVencida(t, ahora)).toUpperCase(),
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: MatixColors.muted,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                t.titulo,
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w700,
                  height: 1.3,
                  color: MatixColors.text,
                ),
              ),
              if (t.nota != null && t.nota!.trim().isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(
                  t.nota!.trim(),
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 14, color: MatixColors.muted),
                ),
              ],
              if (t.repeticion != null) ...[
                const SizedBox(height: 8),
                Text(
                  'Se repite: ${t.repeticion!.label.toLowerCase()}',
                  style: TextStyle(fontSize: 13, color: MatixColors.muted),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 16),
        boton(
          'Siguiente hueco libre',
          'según tu agenda y tus clases',
          () => onHueco(t),
          bg: MatixColors.card,
          fg: violeta,
          borde: violeta,
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: boton(
                'Hoy',
                'la hago',
                () => onReprogramar(t, dHoy),
                bg: violeta,
                fg: Colors.white,
                borde: violeta,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: boton(
                'Otro día',
                'elige fecha',
                () => onElegirFecha(t),
                bg: MatixColors.card,
                fg: MatixColors.text,
                borde: MatixColors.hairline,
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: boton(
                'Ya la hice',
                'marcar hecha',
                () => onHecha(t),
                bg: MatixColors.green.withValues(alpha: 0.16),
                fg: MatixColors.green,
                borde: MatixColors.green.withValues(alpha: 0.16),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: boton(
                'Ya no va',
                'a la papelera',
                () => onPapelera(t),
                bg: MatixColors.card,
                fg: MatixColors.red,
                borde: MatixColors.red.withValues(alpha: 0.3),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        TextButton(
          onPressed: ocupado ? null : () => onMantener(t),
          child: const Text('Saltar por ahora'),
        ),
        const SizedBox(height: 8),
        Text(
          'Lo que borres va a la papelera 30 días.',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 13, color: MatixColors.muted),
        ),
      ],
    );
  }
}

class _Mensaje extends StatelessWidget {
  const _Mensaje(this.texto, {required this.accion, required this.onTap});
  final String texto;
  final String accion;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              texto,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 15, color: MatixColors.text),
            ),
            const SizedBox(height: 16),
            FilledButton(onPressed: onTap, child: Text(accion)),
          ],
        ),
      ),
    );
  }
}
