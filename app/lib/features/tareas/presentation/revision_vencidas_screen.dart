import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/comandos/fechas_es.dart';
import '../../../theme/matix_colors.dart';
import '../domain/ordenes_tareas.dart';
import '../domain/tarea.dart';
import '../domain/vencidas_viejas.dart';
import '../providers/tareas_providers.dart';
import 'archivadas_screen.dart';

/// Revisión una por una de las tareas vencidas hace más de [kDiasVieja]
/// días. Por cada una: Ya la hice / Archivar / Reprogramar (hoy, mañana o
/// elegir fecha) / Mantener. Todo se puede deshacer y nada se borra: archivar
/// solo la saca de la vista (ver `0065_tareas_archivo.sql`).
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
      _avisar(aviso, deshacer == null ? null : () => _deshacer(t, deshacer));
    } catch (_) {
      if (!mounted) return;
      setState(() => _vistas.remove(t.id));
      _avisar(fallo, null);
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  Future<void> _deshacer(Tarea t, Future<void> Function() deshacer) async {
    try {
      await deshacer();
      ref.invalidate(tareasProvider);
      ref.invalidate(tareasArchivadasProvider);
      if (mounted) setState(() => _vistas.remove(t.id));
    } catch (_) {
      if (mounted) _avisar('No pude deshacerlo. Revisa tu conexión.', null);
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

  void _archivar(Tarea t) {
    final archivo = ref.read(archivoTareasRepositoryProvider);
    _hacer(
      t,
      accion: () => archivo.archivar([t.id]),
      deshacer: () => archivo.desarchivar([t.id]),
      aviso: 'Archivada. No se borró, la ves en Archivadas.',
      fallo: 'No pude archivarla. Revisa tu conexión.',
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
      _avisar(n == 1 ? 'Archivé 1 tarea.' : 'Archivé $n tareas.', () async {
        try {
          await archivo.desarchivar(ids);
          ref.invalidate(tareasProvider);
          ref.invalidate(tareasArchivadasProvider);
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
          widget.dias == 0 ? 'Lo que quedó sin hacer' : 'Tareas viejas',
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
          loading: () => const Center(child: CircularProgressIndicator()),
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
                  ahora: ahora,
                  ocupado: _ocupado,
                  onHecha: _hecha,
                  onArchivar: _archivar,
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
    required this.ahora,
    required this.ocupado,
    required this.onHecha,
    required this.onArchivar,
    required this.onReprogramar,
    required this.onElegirFecha,
    required this.onMantener,
  });

  final Tarea tarea;
  final int quedan;
  final DateTime ahora;
  final bool ocupado;
  final void Function(Tarea) onHecha;
  final void Function(Tarea) onArchivar;
  final void Function(Tarea, DateTime) onReprogramar;
  final void Function(Tarea) onElegirFecha;
  final void Function(Tarea) onMantener;

  @override
  Widget build(BuildContext context) {
    final t = tarea;
    final venc = ahoraLima(t.plazoEfectivo!);
    final fecha = DateFormat(
      "d 'de' MMMM 'de' y",
      'es',
    ).format(DateTime(venc.year, venc.month, venc.day));
    final hoy = ahoraLima(ahora);
    final dHoy = DateTime.utc(hoy.year, hoy.month, hoy.day);
    final dManana = dHoy.add(const Duration(days: 1));

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      children: [
        Text(
          quedan == 1 ? 'Queda 1 por revisar' : 'Quedan $quedan por revisar',
          style: TextStyle(fontSize: 13, color: MatixColors.muted),
        ),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: MatixColors.card,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                t.titulo,
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                  color: MatixColors.text,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                '${fraseVencida(diasVencida(t, ahora))} ($fecha)',
                style: TextStyle(fontSize: 14, color: MatixColors.red),
              ),
              if (t.nota != null && t.nota!.trim().isNotEmpty) ...[
                const SizedBox(height: 10),
                Text(
                  t.nota!.trim(),
                  maxLines: 4,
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
        const SizedBox(height: 20),
        FilledButton.icon(
          onPressed: ocupado ? null : () => onHecha(t),
          icon: const Icon(Icons.check),
          label: const Text('Ya la hice'),
        ),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: ocupado ? null : () => onArchivar(t),
          icon: const Icon(Icons.archive_outlined),
          label: const Text('Archivar (no se borra)'),
        ),
        const SizedBox(height: 16),
        Text(
          'Reprogramar para',
          style: TextStyle(fontSize: 13, color: MatixColors.muted),
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            Expanded(
              child: OutlinedButton(
                onPressed: ocupado ? null : () => onReprogramar(t, dHoy),
                child: const Text('Hoy'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: OutlinedButton(
                onPressed: ocupado ? null : () => onReprogramar(t, dManana),
                child: const Text('Mañana'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: OutlinedButton(
                onPressed: ocupado ? null : () => onElegirFecha(t),
                child: const Text('Elegir'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        TextButton(
          onPressed: ocupado ? null : () => onMantener(t),
          child: const Text('Mantener así y pasar a la siguiente'),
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
