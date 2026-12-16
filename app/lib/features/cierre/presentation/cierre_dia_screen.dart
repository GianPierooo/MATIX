import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../api/matix_client.dart';
import '../../../config.dart';
import '../../../core/comandos/fechas_es.dart';
import '../../../core/movimiento.dart';
import '../../../theme/matix_colors.dart';
import '../../../widgets/animados.dart';
import '../../../widgets/estados.dart';
import '../../../widgets/matix_personaje.dart';
import '../../eventos/providers/eventos_providers.dart';
import '../../finanzas/domain/movimiento.dart';
import '../../finanzas/presentation/captura_rapida_finanzas.dart' as fin;
import '../../finanzas/presentation/formato_finanzas.dart';
import '../../finanzas/presentation/plata_cierre.dart';
import '../../finanzas/providers/movimientos_providers.dart';
import '../../hoy/domain/hoy.dart';
import '../../nutricion/providers/nutricion_providers.dart';
import '../../push/presentation/confirmar_pendientes_card.dart';
import '../../tareas/domain/tarea.dart';
import '../../tareas/providers/tareas_providers.dart';
import '../domain/cierre_dia.dart';
import '../providers/cierres_providers.dart';
import '../../../core/error_amable.dart';

/// Ritual nocturno: las cosas que SÍ hice hoy. Documento Maestro
/// sección 7. Si ya hay un cierre del día, lo edita; si no, lo crea.
class CierreDiaScreen extends ConsumerStatefulWidget {
  const CierreDiaScreen({super.key});
  @override
  ConsumerState<CierreDiaScreen> createState() => _CierreDiaScreenState();
}

class _CierreDiaScreenState extends ConsumerState<CierreDiaScreen> {
  final _items = <TextEditingController>[
    TextEditingController(),
    TextEditingController(),
    TextEditingController(),
  ];
  final _nota = TextEditingController();
  bool _cargandoInicial = false;
  bool _guardando = false;
  String? _error;
  String? _ok;
  DateTime get _hoy {
    final n = ahoraLima();
    return DateTime(n.year, n.month, n.day);
  }

  @override
  void initState() {
    super.initState();
    _cargarSiExiste();
  }

  @override
  void dispose() {
    for (final c in _items) {
      c.dispose();
    }
    _nota.dispose();
    super.dispose();
  }

  Future<void> _cargarSiExiste() async {
    setState(() => _cargandoInicial = true);
    try {
      final c = await ref.read(cierresRepoProvider).obtenerDe(_hoy);
      if (c != null) {
        // Llenar campos con lo ya guardado
        for (var i = 0; i < _items.length; i++) {
          _items[i].text = i < c.items.length ? c.items[i] : '';
        }
        // Si hay más de 3 items, los añadimos como campos extra
        while (_items.length < c.items.length) {
          _items.add(TextEditingController(text: c.items[_items.length]));
        }
        _nota.text = c.notaExtra ?? '';
      }
    } catch (e) {
      _error = explicarError(e);
    } finally {
      if (mounted) setState(() => _cargandoInicial = false);
    }
  }

  void _agregarItem() {
    setState(() => _items.add(TextEditingController()));
  }

  void _quitarItem(int i) {
    if (_items.length <= 1) return;
    setState(() {
      _items[i].dispose();
      _items.removeAt(i);
    });
  }

  /// Sube con cada guardado: hace saltar a la mascota.
  int _guardados = 0;

  Future<void> _guardar() async {
    final items = _items
        .map((c) => c.text.trim())
        .where((s) => s.isNotEmpty)
        .toList();
    if (items.isEmpty) {
      setState(
        () => _error =
            'Pon al menos una cosa que sí hiciste hoy. No es trampa: cuenta cualquier paso real.',
      );
      return;
    }
    setState(() {
      _guardando = true;
      _error = null;
      _ok = null;
    });
    try {
      await ref
          .read(cierresRepoProvider)
          .guardar(
            fecha: _hoy,
            items: items,
            notaExtra: _nota.text.trim().isEmpty ? null : _nota.text.trim(),
          );
      ref.invalidate(cierresListProvider);
      ref.invalidate(cierreDeFechaProvider(_hoy));
      setState(() {
        _ok = 'Guardado. Buen cierre.';
        _guardados++;
      });
      Tacto.exito();
      if (mounted) {
        // El contexto del navegador raíz sigue vivo aunque esta pantalla se
        // cierre enseguida (la fiesta corre encima de todo).
        celebrar(
          Navigator.of(context, rootNavigator: true).context,
          texto: 'Buen cierre',
        );
      }
    } on MatixApiException catch (e) {
      setState(() => _error = e.message);
    } catch (e) {
      setState(() => _error = explicarError(e));
    } finally {
      if (mounted) setState(() => _guardando = false);
    }
  }

  static const _fondo = Color(0xFF1B1640);
  static const _suave = Color(0xFFB9B4E8);

  InputDecoration _deco(String hint) => InputDecoration(
    hintText: hint,
    hintStyle: const TextStyle(color: _suave),
    filled: true,
    fillColor: Colors.white.withValues(alpha: 0.06),
    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.15)),
    ),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.15)),
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: const BorderSide(color: _suave),
    ),
  );

  Widget _etiqueta(String t) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Text(
      t,
      style: const TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w600,
        letterSpacing: 0.6,
        color: _suave,
      ),
    ),
  );

  Future<void> _listo() async {
    await _guardar();
    if (!mounted || _error != null) return;
    // Un respiro para ver el saltito de la mascota antes de cerrar.
    await Future<void>.delayed(duracionMov(context, MovMatix.larga));
    if (mounted) Navigator.of(context).maybePop();
  }

  @override
  Widget build(BuildContext context) {
    final f = DateFormat("EEEE d 'de' MMMM", 'es').format(_hoy);
    final fecha = f[0].toUpperCase() + f.substring(1);
    return Theme(
      data: Theme.of(context).copyWith(
        textSelectionTheme: const TextSelectionThemeData(cursorColor: _suave),
      ),
      child: Scaffold(
        backgroundColor: _fondo,
        appBar: AppBar(
          backgroundColor: _fondo,
          foregroundColor: Colors.white,
          elevation: 0,
        ),
        body: _cargandoInicial
            ? const Padding(
                padding: EdgeInsets.fromLTRB(20, 16, 20, 0),
                child: Esqueleto(filas: 4),
              )
            : SafeArea(
                top: false,
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
                  children: [
                    Center(
                      child: Rebote(
                        clave: _guardados,
                        child: MatixPersonaje(
                          gesto: _guardados > 0
                              ? GestoMatix.celebra
                              : GestoMatix.duerme,
                          size: 110,
                          semanticLabel: 'Matix con sueño',
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    const Text(
                      'Cerremos el día',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                      ),
                    ),
                    Text(
                      fecha,
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 14, color: _suave),
                    ),
                    const SizedBox(height: 16),
                    if (MatixConfig.cerebroActivo)
                      const ConfirmarPendientesCard(),
                    _Logros(dia: _hoy),
                    const PlataDelCierre(),
                    const SizedBox(height: 16),
                    _etiqueta('3 COSAS QUE SÍ HICE'),
                    for (var i = 0; i < _items.length; i++)
                      Aparecer(
                        key: ObjectKey(_items[i]),
                        orden: i + 1,
                        child: Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: TextField(
                            controller: _items[i],
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 15,
                            ),
                            decoration: _deco('Algo que hiciste hoy').copyWith(
                              suffixIcon: _items.length > 3
                                  ? IconButton(
                                      tooltip: 'Quitar',
                                      onPressed: () => _quitarItem(i),
                                      icon: const Icon(
                                        Icons.close,
                                        color: _suave,
                                        size: 18,
                                      ),
                                    )
                                  : null,
                            ),
                          ),
                        ),
                      ),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton.icon(
                        onPressed: _agregarItem,
                        style: TextButton.styleFrom(foregroundColor: _suave),
                        icon: const Icon(Icons.add, size: 18),
                        label: const Text('Añadir otra'),
                      ),
                    ),
                    const SizedBox(height: 8),
                    _etiqueta('SÁCALO DE TU CABEZA'),
                    Aparecer(
                      orden: _items.length + 1,
                      child: TextField(
                        controller: _nota,
                        minLines: 3,
                        maxLines: 6,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 15,
                        ),
                        decoration: _deco(
                          'Lo que te preocupa o no quieres olvidar mañana',
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    const _PrimeroManana(),
                    if (_error != null) ...[
                      const SizedBox(height: 12),
                      Text(
                        _error!,
                        style: const TextStyle(
                          color: Color(0xFFFFB4B4),
                          fontSize: 13,
                        ),
                      ),
                    ],
                    if (_ok != null) ...[
                      const SizedBox(height: 12),
                      Text(
                        _ok!,
                        style: const TextStyle(color: _suave, fontSize: 13),
                      ),
                    ],
                    const SizedBox(height: 20),
                    SizedBox(
                      height: 52,
                      child: FilledButton(
                        onPressed: _guardando ? null : _listo,
                        style: FilledButton.styleFrom(
                          backgroundColor: Colors.white,
                          foregroundColor: const Color(0xFF2A1F7A),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                          textStyle: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        child: _guardando
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2.2,
                                ),
                              )
                            : const Text('Listo, a dormir'),
                      ),
                    ),
                    const SizedBox(height: 24),
                    const _CierresAnteriores(),
                  ],
                ),
              ),
      ),
    );
  }
}

/// Lo que lograste hoy: tareas cerradas, vasos de agua y lo gastado.
class _Logros extends ConsumerWidget {
  const _Logros({required this.dia});
  final DateTime dia;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    const suave = Color(0xFFB9B4E8);
    final tareas = ref.watch(tareasProvider).valueOrNull ?? const <Tarea>[];
    final hechas = completadasHoy(tareas, DateTime.now());
    final r = ref.watch(resumenDiaProvider(fin.hoyLima())).valueOrNull;
    final vasoMl =
        ref.watch(perfilNutricionProvider).valueOrNull?.vasoMl ?? 250;
    final vasos = r == null || vasoMl <= 0 ? 0 : r.aguaMl ~/ vasoMl;
    final movs =
        ref.watch(movimientosListProvider).valueOrNull ?? const <Movimiento>[];
    final hoy = fin.hoyLima();
    final gastado = movs
        .where(
          (m) =>
              m.tipo.esGasto &&
              m.fecha.year == hoy.year &&
              m.fecha.month == hoy.month &&
              m.fecha.day == hoy.day,
        )
        .fold<double>(0, (t, m) => t + m.monto);
    Widget dato(String v, String l) => Expanded(
      child: Column(
        children: [
          Text(
            v,
            style: const TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w700,
              color: Colors.white,
            ),
          ),
          Text(l, style: const TextStyle(fontSize: 12, color: suave)),
        ],
      ),
    );
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'HOY LOGRASTE',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              letterSpacing: 0.6,
              color: suave,
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              dato('$hechas', hechas == 1 ? 'tarea' : 'tareas'),
              dato('$vasos', vasos == 1 ? 'vaso' : 'vasos'),
              dato(montoSoles(gastado), 'gastado'),
            ],
          ),
        ],
      ),
    );
  }
}

/// Lo primero de mañana: el primer evento con hora o, si no hay, la primera
/// tarea que vence mañana.
class _PrimeroManana extends ConsumerWidget {
  const _PrimeroManana();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final h = fin.hoyLima();
    final manana = DateTime(h.year, h.month, h.day + 1);
    final eventos =
        ref.watch(eventosDelDiaProvider(manana)).valueOrNull ?? const [];
    final conHora = eventos.where((e) => !e.todoElDia).toList()
      ..sort((a, b) => a.iniciaEn.compareTo(b.iniciaEn));
    String? texto;
    if (conHora.isNotEmpty) {
      final e = conHora.first;
      texto = '${e.titulo}, ${horaCorta(e.iniciaEn)}';
    } else {
      final tareas = ref.watch(tareasProvider).valueOrNull ?? const <Tarea>[];
      final deManana = tareas.where((t) {
        final p = t.plazoEfectivo;
        if (t.completada || p == null) return false;
        final l = pared(p);
        return l.year == manana.year &&
            l.month == manana.month &&
            l.day == manana.day;
      }).toList()..sort((a, b) => a.plazoEfectivo!.compareTo(b.plazoEfectivo!));
      if (deManana.isNotEmpty) texto = deManana.first.titulo;
    }
    return Text(
      texto == null
          ? 'Mañana tienes la agenda libre por ahora.'
          : 'Mañana a primera hora: $texto.',
      style: const TextStyle(fontSize: 13, color: Color(0xFFB9B4E8)),
    );
  }
}

/// Sección colapsable con cierres anteriores. Permite mirar atrás
/// sin abrumar al usuario que abrió la pantalla solo para cerrar hoy.
class _CierresAnteriores extends ConsumerStatefulWidget {
  const _CierresAnteriores();
  @override
  ConsumerState<_CierresAnteriores> createState() => _CierresAnterioresState();
}

class _CierresAnterioresState extends ConsumerState<_CierresAnteriores> {
  bool _expandido = false;

  @override
  Widget build(BuildContext context) {
    final lista = ref.watch(cierresListProvider);
    return lista.when(
      loading: () => const SizedBox.shrink(),
      error: (_, _) => const SizedBox.shrink(),
      data: (todos) {
        final hoy = DateTime.now();
        final anteriores = todos.where((c) {
          final f = c.fecha;
          return !(f.year == hoy.year &&
              f.month == hoy.month &&
              f.day == hoy.day);
        }).toList()..sort((a, b) => b.fecha.compareTo(a.fecha));
        if (anteriores.isEmpty) return const SizedBox.shrink();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            InkWell(
              onTap: () => setState(() => _expandido = !_expandido),
              borderRadius: BorderRadius.circular(12),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Row(
                  children: [
                    Icon(
                      _expandido
                          ? Icons.keyboard_arrow_down
                          : Icons.keyboard_arrow_right,
                      color: MatixColors.muted,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      'Cierres anteriores · ${anteriores.length}',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 1.0,
                        color: MatixColors.muted,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (_expandido)
              for (final c in anteriores.take(30)) _CierrePasadoCard(c: c),
          ],
        );
      },
    );
  }
}

class _CierrePasadoCard extends StatelessWidget {
  const _CierrePasadoCard({required this.c});
  final CierreDia c;

  @override
  Widget build(BuildContext context) {
    final fecha = DateFormat("EEEE d 'de' MMMM", 'es').format(c.fecha);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: MatixColors.card,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              fecha,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: MatixColors.muted,
                letterSpacing: 0.3,
              ),
            ),
            const SizedBox(height: 6),
            for (final item in c.items)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: EdgeInsets.only(top: 6),
                      child: Icon(
                        Icons.check,
                        size: 12,
                        color: MatixColors.green,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        item,
                        style: TextStyle(
                          fontSize: 13,
                          color: MatixColors.text,
                          height: 1.4,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            if (c.notaExtra != null && c.notaExtra!.isNotEmpty) ...[
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: MatixColors.tinte.withValues(alpha: 0.03),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  c.notaExtra!,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontStyle: FontStyle.italic,
                    color: MatixColors.muted,
                    height: 1.4,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
