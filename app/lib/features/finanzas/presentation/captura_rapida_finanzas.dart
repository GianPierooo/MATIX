import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/comandos/fechas_es.dart' show ahoraLima;
import '../../../core/undo_snackbar.dart';
import '../../../theme/matix_colors.dart';
import '../../matix/data/dictado_nativo_service.dart';
import '../application/registro_rapido.dart';
import '../domain/captura_rapida.dart';
import '../domain/catalogo_finanzas.dart';
import '../domain/movimiento.dart';
import '../domain/planificacion.dart';
import '../providers/movimientos_providers.dart';
import 'editor_movimiento_screen.dart';
import 'formato_finanzas.dart';
import 'iconos_finanzas.dart';
import '../data/movimientos_repository.dart';
import '../application/tipo_cambio.dart';

DateTime hoyLima() {
  final l = ahoraLima();
  return DateTime(l.year, l.month, l.day);
}

/// Guarda un borrador completo y avisa con «Deshacer». Devuelve false si no
/// se pudo (el aviso ya se mostró).
Future<bool> guardarRapido(
  BuildContext context,
  WidgetRef ref,
  BorradorMovimiento b,
) async {
  final messenger = ScaffoldMessenger.of(context);
  final app = ProviderScope.containerOf(context, listen: false);
  final arbol = ref.read(arbolCategoriasProvider);
  final cuentas = ref.read(cuentasFinProvider).valueOrNull ?? const <Cuenta>[];
  final historial =
      ref.read(movimientosListProvider).valueOrNull ?? const <Movimiento>[];
  final listo = completarBorrador(b, arbol: arbol, historial: historial);
  if (listo == null) return false;
  final repo = ref.read(movimientosRepoProvider);
  try {
    final m = await guardarListo(
      repo,
      listo,
      cuentas: cuentas,
      tipoCambio: ref.read(tipoCambioProvider).valor,
    );
    ref.invalidate(movimientosListProvider);
    final aviso = avisoTrasGasto(
      nuevo: m,
      antes: historial,
      presupuestos: ref.read(todosLosTopesProvider),
      arbol: arbol,
      hoy: hoyLima(),
      soles: montoSoles,
    );
    final texto = describirListo(
      listo,
      arbol: arbol,
      cuentas: cuentas,
      hoy: hoyLima(),
      soles: montoSoles,
    );
    // El Deshacer usa el contenedor de la app (tomado antes de cualquier
    // await): suele tocarse con esta hoja ya cerrada, y el `ref` de un widget
    // desmontado lanza y deja el total viejo en pantalla.
    mostrarDeshacerEn(
      messenger,
      app,
      mensaje: aviso == null ? 'Anotado: $texto.' : 'Anotado: $texto. $aviso',
      duracion: Duration(seconds: aviso == null ? 6 : 9),
      onUndo: (app) async {
        try {
          await repo.borrar(m.id);
        } on MovimientoNoEncontrado {
          // Ya no estaba: da igual, se refresca abajo.
        } catch (e) {
          // Si no se pudo, que no crea que se deshizo: sigue anotado.
          app.invalidate(movimientosListProvider);
          mostrarAvisoEn(
            messenger,
            '${errorLegible(e, accion: 'deshacerlo')} '
            'Sigue anotado; bórralo desde la lista.',
          );
          return;
        }
        app.invalidate(movimientosListProvider);
      },
    );
    return true;
  } catch (_) {
    messenger.showSnackBar(
      const SnackBar(
        content: Text('No pude guardarlo. Revisa tu internet e inténtalo otra vez.'),
      ),
    );
    return false;
  }
}

/// Registrar en segundos (Fase 3 · bloque B, sin IA): una frase escrita o
/// dictada («gasté 15 en almuerzo con yape», «ayer 20 taxi», «me pagaron 500
/// de sueldo») y los frecuentes de un toque. Vive en Finanzas y en Inicio.
class CapturaRapidaFinanzas extends ConsumerStatefulWidget {
  const CapturaRapidaFinanzas({super.key, this.compacta = false});

  /// En Inicio: menos frecuentes y sin margen extra.
  final bool compacta;

  @override
  ConsumerState<CapturaRapidaFinanzas> createState() =>
      _CapturaRapidaFinanzasState();
}

class _CapturaRapidaFinanzasState extends ConsumerState<CapturaRapidaFinanzas> {
  final _ctrl = TextEditingController();
  final _foco = FocusNode();
  DictadoNativoService? _dictado;
  bool _escuchando = false;
  bool _guardando = false;

  @override
  void dispose() {
    _ctrl.dispose();
    _foco.dispose();
    _dictado?.detener();
    super.dispose();
  }

  BorradorMovimiento? _entender(String texto) {
    if (texto.trim().isEmpty) return null;
    return parsearMovimiento(
      texto,
      arbol: ref.read(arbolCategoriasProvider),
      cuentas: ref.read(cuentasFinProvider).valueOrNull ?? const [],
      hoy: hoyLima(),
      historial: ref.read(movimientosListProvider).valueOrNull ?? const [],
    );
  }

  Future<void> _enviar() async {
    final b = _entender(_ctrl.text);
    if (b == null) {
      _abrirEditor(null);
      return;
    }
    if (!b.completo) {
      _abrirEditor(b);
      return;
    }
    setState(() => _guardando = true);
    final ok = await guardarRapido(context, ref, b);
    if (!mounted) return;
    setState(() => _guardando = false);
    if (ok) {
      _ctrl.clear();
      _foco.unfocus();
    }
  }

  Future<void> _abrirEditor(BorradorMovimiento? b) async {
    final guardado = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => EditorMovimientoScreen(inicial: b)),
    );
    if (guardado == true && mounted) _ctrl.clear();
  }

  Future<void> _dictar() async {
    if (_escuchando) return;
    final d = _dictado ??= DictadoNativoService();
    setState(() => _escuchando = true);
    final texto = await d.escuchar(limite: const Duration(seconds: 10));
    if (!mounted) return;
    setState(() => _escuchando = false);
    if (texto.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No te escuché. Prueba otra vez o escríbelo.')),
      );
      return;
    }
    _ctrl.text = texto;
    _ctrl.selection = TextSelection.collapsed(offset: texto.length);
    // Si se entendió todo, se guarda directo (como decirlo en voz alta).
    final b = _entender(texto);
    if (b != null && b.completo) await _enviar();
  }

  @override
  Widget build(BuildContext context) {
    // Para que la vista previa use el catálogo apenas cargue.
    ref.watch(arbolCategoriasProvider);
    ref.watch(cuentasFinProvider);
    final movs = ref.watch(movimientosListProvider).valueOrNull ?? const [];
    final frec = frecuentes(movs, hoy: hoyLima(), limite: widget.compacta ? 4 : 6);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          decoration: BoxDecoration(
            color: MatixColors.card,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: MatixColors.hairline),
          ),
          padding: const EdgeInsets.fromLTRB(12, 2, 4, 2),
          child: Row(
            children: [
              Icon(Icons.bolt, size: 18, color: MatixColors.accent),
              const SizedBox(width: 8),
              Expanded(
                child: TextField(
                  controller: _ctrl,
                  focusNode: _foco,
                  textInputAction: TextInputAction.done,
                  onSubmitted: (_) => _enviar(),
                  onChanged: (_) => setState(() {}),
                  decoration: const InputDecoration(
                    hintText: 'gasté 15 en almuerzo con yape',
                    border: InputBorder.none,
                    isDense: true,
                  ),
                ),
              ),
              if (!kIsWeb)
                IconButton(
                  tooltip: 'Dictar',
                  onPressed: _escuchando ? null : _dictar,
                  icon: Icon(
                    _escuchando ? Icons.graphic_eq : Icons.mic_none,
                    color: _escuchando ? MatixColors.red : MatixColors.muted,
                  ),
                ),
              IconButton(
                tooltip: 'Guardar',
                onPressed: _guardando || _ctrl.text.trim().isEmpty
                    ? null
                    : _enviar,
                icon: _guardando
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Icon(Icons.arrow_upward, color: MatixColors.accent),
              ),
            ],
          ),
        ),
        _VistaPrevia(
          borrador: _entender(_ctrl.text),
          hayTexto: _ctrl.text.trim().isNotEmpty,
          onAjustar: (b) => _abrirEditor(b),
        ),
        if (frec.isNotEmpty && _ctrl.text.trim().isEmpty) ...[
          const SizedBox(height: 8),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final f in frec)
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: _ChipFrecuente(frecuente: f),
                  ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

/// Lo que se va a guardar, mientras se escribe.
class _VistaPrevia extends ConsumerWidget {
  const _VistaPrevia({
    required this.borrador,
    required this.hayTexto,
    required this.onAjustar,
  });

  final BorradorMovimiento? borrador;
  final bool hayTexto;
  final void Function(BorradorMovimiento?) onAjustar;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!hayTexto) return const SizedBox.shrink();
    final b = borrador;
    final estilo = TextStyle(fontSize: 12, color: MatixColors.muted);
    if (b == null) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(12, 6, 12, 0),
        child: Text(
          'Dime el monto y en qué: «15 almuerzo», «ayer 20 taxi».',
          style: estilo,
        ),
      );
    }
    final arbol = ref.watch(arbolCategoriasProvider);
    final cuentas = ref.watch(cuentasFinProvider).valueOrNull ?? const <Cuenta>[];
    String cuenta(String? id) =>
        cuentas.where((c) => c.id == id).map((c) => c.nombre).firstOrNull ?? '';

    final partes = <String>[
      b.tipo.label,
      b.monto == null ? 'falta el monto' : montoSoles(b.monto!),
      if (b.tipo.esTransferencia)
        '${cuenta(b.cuentaId).isEmpty ? '¿de?' : cuenta(b.cuentaId)} → '
            '${cuenta(b.cuentaDestinoId).isEmpty ? '¿a?' : cuenta(b.cuentaDestinoId)}'
      else ...[
        arbol.nombreCompleto(b.categoriaId).isEmpty
            ? 'sin categoría'
            : arbol.nombreCompleto(b.categoriaId),
        if (b.cuentaId != null) cuenta(b.cuentaId),
      ],
      diaRelativo(b.fecha, hoyLima()),
      if (b.nota.isNotEmpty) '«${b.nota}»',
    ];
    final color = b.tipo.esIngreso
        ? MatixColors.green
        : b.tipo.esTransferencia
        ? MatixColors.muted
        : MatixColors.red;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 6, 4, 0),
      child: Row(
        children: [
          Icon(
            b.completo ? Icons.check_circle_outline : Icons.help_outline,
            size: 14,
            color: b.completo ? color : MatixColors.amber,
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              partes.join(' · '),
              style: estilo,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          TextButton(
            onPressed: () => onAjustar(b),
            style: TextButton.styleFrom(
              visualDensity: VisualDensity.compact,
              padding: const EdgeInsets.symmetric(horizontal: 8),
            ),
            child: const Text('Ajustar'),
          ),
        ],
      ),
    );
  }
}

class _ChipFrecuente extends ConsumerWidget {
  const _ChipFrecuente({required this.frecuente});
  final Frecuente frecuente;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final arbol = ref.watch(arbolCategoriasProvider);
    final cat = arbol.porId(frecuente.categoriaId);
    final nombre = frecuente.nota.isNotEmpty && frecuente.nota.length <= 18
        ? frecuente.nota
        : (cat?.nombre ?? 'Gasto');
    final icono = cat?.icono.isNotEmpty == true
        ? cat!.icono
        : arbol.principalDe(cat?.id)?.icono;
    return ActionChip(
      avatar: Icon(iconoCategoria(icono), size: 16),
      label: Text('$nombre ${montoSoles(frecuente.monto)}'),
      onPressed: () => guardarRapido(context, ref, frecuente.borrador(hoyLima())),
    );
  }
}
