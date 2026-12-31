import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/comandos/fechas_es.dart' show ahoraLima;
import '../../../core/errores_legibles.dart';
import '../../../core/movimiento.dart';
import '../../../theme/matix_colors.dart';
import '../../../widgets/animados.dart';
import '../application/acciones_entreno.dart';
import '../domain/carrera.dart';
import '../domain/propuesta_hoy.dart';
import '../domain/rutina.dart';
import 'widgets_entreno.dart';

class DatosCierre {
  const DatosCierre({required this.troteMin, this.km, this.sensacion});
  final int troteMin;
  final double? km;
  final Sensacion? sensacion;
}

/// "2,4" o "2.4" en km; null si no es un número razonable.
double? leerKm(String t) {
  final v = double.tryParse(t.trim().replaceAll(',', '.'));
  return v == null || v <= 0 || v > 100 ? null : v;
}

/// Cómo se sintió, cuánto trotaste y la distancia si la sabes. Lo usan la
/// salida en vivo y "Ya lo hice".
class CierreSalida extends StatefulWidget {
  const CierreSalida({
    super.key,
    required this.troteMin,
    required this.conTrote,
    required this.alGuardar,
    this.guardando = false,
    this.error,
    this.oscuro = false,
    this.puedeGuardar = true,
  });

  final int troteMin;
  final bool conTrote;
  final bool guardando;
  final Object? error;

  /// Sobre la pantalla del entreno en vivo, que siempre es oscura.
  final bool oscuro;
  final bool puedeGuardar;
  final ValueChanged<DatosCierre> alGuardar;

  @override
  State<CierreSalida> createState() => _CierreSalidaState();
}

class _CierreSalidaState extends State<CierreSalida> {
  Sensacion? _sensacion;
  late int _trote = widget.troteMin;
  final _km = TextEditingController();

  @override
  void dispose() {
    _km.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final texto = widget.oscuro ? Colors.white : MatixColors.text;
    final tenue = widget.oscuro ? tenueVivo : MatixColors.muted;
    final fondo = widget.oscuro ? botonVivo : MatixColors.cardHi;
    final activo = widget.oscuro ? naranjaVivo : colorEntreno;
    final tinta = widget.oscuro ? fondoVivo : MatixColors.tintaSobre(activo);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          '¿Cómo se sintió?',
          style: TextStyle(
            fontSize: 22,
            fontWeight: FontWeight.w700,
            color: texto,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          'Con esto ajusto lo que viene.',
          style: TextStyle(fontSize: 14, color: tenue),
        ),
        const SizedBox(height: 14),
        Row(
          children: [
            for (final (i, s) in Sensacion.values.indexed) ...[
              if (i > 0) const SizedBox(width: 8),
              Expanded(
                child: Semantics(
                  button: true,
                  selected: _sensacion == s,
                  child: Material(
                    color: _sensacion == s ? activo : fondo,
                    borderRadius: BorderRadius.circular(16),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(16),
                      onTap: () {
                        Tacto.ligero();
                        setState(() => _sensacion = s);
                      },
                      child: SizedBox(
                        height: 60,
                        child: Center(
                          child: Text(
                            s.etiqueta,
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                              color: _sensacion == s ? tinta : texto,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
        if (widget.conTrote) ...[
          const SizedBox(height: 20),
          Row(
            children: [
              Expanded(
                child: Text(
                  'Trote',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: texto,
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Menos trote',
                color: activo,
                onPressed: _trote <= 0 ? null : () => setState(() => _trote--),
                icon: const Icon(Icons.remove_circle_outline),
              ),
              Text(
                '$_trote min',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: texto,
                ),
              ),
              IconButton(
                tooltip: 'Más trote',
                color: activo,
                onPressed: _trote >= 240
                    ? null
                    : () => setState(() => _trote++),
                icon: const Icon(Icons.add_circle_outline),
              ),
            ],
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _km,
            style: TextStyle(color: texto),
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: [
              FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
            ],
            decoration: InputDecoration(
              filled: true,
              fillColor: fondo,
              labelText: 'Distancia en km, si la sabes',
              labelStyle: TextStyle(color: tenue),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide.none,
              ),
            ),
          ),
        ],
        const SizedBox(height: 16),
        Text(
          'Si algo dolió fuerte o te mareaste, para por hoy. Con dolor de '
          'pecho, desmayo o falta de aire, ve a emergencias.',
          style: TextStyle(fontSize: 13, color: tenue),
        ),
        if (widget.error != null) ...[
          const SizedBox(height: 12),
          Text(
            'No se pudo guardar: ${textoDeError(widget.error!)} Lo que hiciste '
            'sigue aquí.',
            style: TextStyle(color: texto),
          ),
        ],
        const SizedBox(height: 16),
        SizedBox(
          height: 56,
          child: FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: activo,
              foregroundColor: tinta,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
              textStyle: const TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w700,
              ),
            ),
            onPressed: widget.guardando || !widget.puedeGuardar
                ? null
                : () => widget.alGuardar(
                    DatosCierre(
                      troteMin: widget.conTrote ? _trote : 0,
                      km: _trote > 0 ? leerKm(_km.text) : null,
                      sensacion: _sensacion,
                    ),
                  ),
            child: Text(widget.guardando ? 'Guardando…' : 'Guardar'),
          ),
        ),
      ],
    );
  }
}

/// "Ya lo hice": marca qué hiciste de la propuesta y se guarda en una sola
/// sesión. Las repeticiones no se inventan: quedan sin contar.
Future<void> mostrarYaLoHice(BuildContext context, Propuesta p) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _YaLoHice(p),
    );

class _YaLoHice extends ConsumerStatefulWidget {
  const _YaLoHice(this.p);
  final Propuesta p;

  @override
  ConsumerState<_YaLoHice> createState() => _YaLoHiceState();
}

class _YaLoHiceState extends ConsumerState<_YaLoHice> {
  late final Set<int> _hechos = {
    for (var i = 0; i < widget.p.ejercicios.length; i++) i,
  };
  bool _guardando = false;
  Object? _error;

  Future<void> _guardar(DatosCierre d) async {
    final p = widget.p;
    final hechos = <EjercicioRutina>[
      for (final (i, e) in p.ejercicios.indexed)
        if (_hechos.contains(i)) e,
    ];
    if (hechos.isEmpty && d.troteMin == 0) {
      avisar(context, 'Marca al menos una cosa que hiciste.');
      return;
    }
    setState(() {
      _guardando = true;
      _error = null;
    });
    final esTrote = p.tipo == TipoPropuesta.trote;
    try {
      await guardarSesionHecha(
        ref,
        sesionDeSalida(
          titulo: esTrote && d.troteMin == 0 ? tituloMovilidad : p.titulo,
          dia: ahoraLima(),
          minutos: d.troteMin + (hechos.isEmpty ? 0 : p.minutosFuerza),
          rutinaId: p.rutinaId,
          troteMin: d.troteMin,
          km: d.km,
          sensacion: d.sensacion,
          series: esTrote && d.troteMin > 0
              ? const []
              : seriesSinContar(hechos),
        ),
      );
      if (!mounted) return;
      final nav = Navigator.of(context);
      celebrar(context, texto: 'Entreno registrado');
      nav.pop();
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e;
          _guardando = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.p;
    return SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          20,
          0,
          20,
          20 + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Qué hiciste',
              style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 4),
            Text(
              'Desmarca lo que no hiciste.',
              style: TextStyle(color: MatixColors.muted),
            ),
            for (final (i, e) in p.ejercicios.indexed)
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                activeColor: colorEntreno,
                checkColor: MatixColors.tintaSobre(colorEntreno),
                value: _hechos.contains(i),
                onChanged: (v) => setState(
                  () => v == true ? _hechos.add(i) : _hechos.remove(i),
                ),
                title: Text(e.nombre, style: const TextStyle(fontSize: 15)),
                secondary: Text(
                  '${e.series} ${e.series == 1 ? 'serie' : 'series'}',
                  style: TextStyle(color: MatixColors.muted),
                ),
              ),
            const SizedBox(height: 12),
            CierreSalida(
              troteMin: p.trote,
              conTrote:
                  p.lugar == Lugar.parque && p.tipo != TipoPropuesta.suave,
              guardando: _guardando,
              error: _error,
              alGuardar: _guardar,
            ),
          ],
        ),
      ),
    );
  }
}
