import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/comandos/fechas_es.dart' show ahoraLima;
import '../../../core/movimiento.dart';
import '../../../theme/matix_colors.dart';
import '../../captura/presentation/tarjeta_cosa.dart';
import 'compartida.dart' show preguntaReparto;
import 'confirmar.dart';
import 'cosa.dart';
import 'entender_providers.dart';
import 'guardar_cosas.dart';
import 'por_confirmar.dart';

/// Una cosa por confirmar: quién le debe a quién, cuánto y para cuándo, a la
/// vista. Se toca para corregirla.
class FilaConfirmar extends StatelessWidget {
  const FilaConfirmar({
    super.key,
    required this.cosa,
    required this.linea,
    this.onTocar,
    this.acciones = const [],
    this.marcada,
    this.onMarcar,
  });

  /// En la lista de un relato: si Guardar la guarda. null = no se elige.
  final bool? marcada;
  final ValueChanged<bool>? onMarcar;

  final Cosa cosa;
  final LineaConfirmar linea;
  final VoidCallback? onTocar;
  final List<Widget> acciones;

  @override
  Widget build(BuildContext context) {
    final si = marcada;
    if (si == null) return _fila(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          label: 'Guardar ${linea.que}',
          child: SizedBox.square(
            dimension: 48,
            child: Checkbox(
              value: si,
              activeColor: MatixColors.purple,
              onChanged: onMarcar == null
                  ? null
                  : (v) {
                      Tacto.ligero();
                      onMarcar!(v ?? false);
                    },
            ),
          ),
        ),
        Expanded(child: _fila(context)),
      ],
    );
  }

  Widget _fila(BuildContext context) {
    final a = aspectoDe(cosa.tipo);
    final l = linea;
    Text chico(String s, Color c, {FontWeight? peso}) => Text(
      s,
      style: TextStyle(fontSize: 14, color: c, fontWeight: peso),
    );
    return Semantics(
      button: onTocar != null,
      hint: onTocar == null ? null : 'Toca para corregir',
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTocar == null
            ? null
            : () {
                Tacto.ligero();
                onTocar!();
              },
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Icon(a.icono, size: 20, color: a.color),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    chico(a.nombre, MatixColors.muted),
                    Text(
                      l.que,
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: MatixColors.text,
                      ),
                    ),
                    if (l.monto != null)
                      Text(
                        l.monto!,
                        style: TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w800,
                          color: MatixColors.text,
                        ),
                      ),
                    if (l.extra?.isNotEmpty ?? false)
                      chico(l.extra!, MatixColors.muted),
                    if (l.cuando?.isNotEmpty ?? false)
                      chico(
                        '${l.cuando![0].toUpperCase()}${l.cuando!.substring(1)}',
                        MatixColors.text,
                        peso: FontWeight.w600,
                      ),
                    if (l.falta?.isNotEmpty ?? false)
                      chico(l.falta!, MatixColors.amber, peso: FontWeight.w600),
                    ...acciones,
                  ],
                ),
              ),
              if (onTocar != null)
                Padding(
                  padding: const EdgeInsets.only(left: 6, top: 2),
                  child: Icon(
                    Icons.edit_outlined,
                    size: 18,
                    color: MatixColors.muted,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// "S/ 50.00 cada uno", "S/ 100.00 cada uno": cómo se reparte, de un toque.
class BotonesReparto extends StatelessWidget {
  const BotonesReparto({super.key, required this.reparto, this.onElegir});
  final Reparto reparto;
  final ValueChanged<List<double>>? onElegir;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 6),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          preguntaReparto(reparto, opciones: false),
          style: TextStyle(fontSize: 14, color: MatixColors.text),
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final o in reparto.opciones)
              OutlinedButton(
                onPressed: onElegir == null
                    ? null
                    : () {
                        Tacto.ligero();
                        onElegir!(o.partes);
                      },
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(48, 48),
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                ),
                child: Text(o.etiqueta),
              ),
          ],
        ),
      ],
    ),
  );
}

/// La caja con todo lo que espera, una sola aunque sean varias cosas.
class CajaConfirmar extends StatelessWidget {
  const CajaConfirmar({
    super.key,
    required this.filas,
    this.pie,
    this.dicho,
    this.sueltos = const [],
  });

  /// Lo que dijo, tal cual, cuando fue largo.
  final String? dicho;

  /// Las partes que no se entendieron.
  final List<String> sueltos;
  final List<Widget> filas;
  final Widget? pie;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
    decoration: BoxDecoration(
      color: MatixColors.card,
      borderRadius: BorderRadius.circular(18),
      border: Border.all(color: MatixColors.amber, width: 1.5),
    ),
    // La onda del toque se pinta sobre la caja, no debajo.
    child: Material(
      type: MaterialType.transparency,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Text(
              dicho == null
                  ? 'Sin guardar, revísalo'
                  : 'Sin guardar, marca lo que va',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: MatixColors.amber,
              ),
            ),
          ),
          for (final (i, f) in filas.indexed) ...[
            if (i > 0) Divider(height: 1, color: MatixColors.hairline),
            f,
          ],
          if (sueltos.isNotEmpty) ...[
            Divider(height: 1, color: MatixColors.hairline),
            _parrafo(
              'Esto no lo entendí. Al guardar queda en Apuntes, por revisar',
              sueltos.map((s) => '«$s»').join('\n'),
              MatixColors.amber,
            ),
          ],
          if (dicho != null) ...[
            Divider(height: 1, color: MatixColors.hairline),
            _parrafo('Lo que dijiste', dicho!, MatixColors.muted),
          ],
          if (pie != null) ...[const SizedBox(height: 8), pie!],
        ],
      ),
    ),
  );
}

Widget _parrafo(String titulo, String texto, Color color) => Padding(
  padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
  child: Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        titulo,
        style: TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w600,
          color: color,
        ),
      ),
      const SizedBox(height: 2),
      Text(texto, style: TextStyle(fontSize: 14, color: MatixColors.text)),
    ],
  ),
);

/// Corregir y Cancelar, uno al lado del otro; Guardar arriba y ancho.
class BotonesConfirmar extends StatelessWidget {
  const BotonesConfirmar({
    super.key,
    required this.onGuardar,
    required this.onCorregir,
    required this.onCancelar,
  });
  final VoidCallback? onGuardar;
  final VoidCallback? onCorregir;
  final VoidCallback? onCancelar;

  @override
  Widget build(BuildContext context) {
    final forma = OutlinedButton.styleFrom(
      minimumSize: const Size(0, 48),
      padding: const EdgeInsets.symmetric(horizontal: 6),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FilledButton(
          onPressed: onGuardar,
          style: FilledButton.styleFrom(
            minimumSize: const Size(0, 48),
            backgroundColor: MatixColors.purple,
            foregroundColor: Colors.white,
          ),
          child: const Text('Guardar'),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: OutlinedButton(
                onPressed: onCorregir,
                style: forma,
                child: const FittedBox(child: Text('Corregir')),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: OutlinedButton(
                onPressed: onCancelar,
                style: forma,
                child: const FittedBox(child: Text('Cancelar')),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// Con varias cosas, "Corregir" pregunta cuál. null = ninguna.
Future<int?> elegirCual(BuildContext context, List<LineaConfirmar> ls) async {
  if (ls.length < 2) return ls.isEmpty ? null : 0;
  return showModalBottomSheet<int>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: MatixColors.bg,
    builder: (c) => SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              '¿Cuál corregimos?',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: MatixColors.text,
              ),
            ),
            const SizedBox(height: 12),
            for (final (i, l) in ls.indexed)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: OutlinedButton(
                  onPressed: () => Navigator.of(c).pop(i),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 48),
                    alignment: Alignment.centerLeft,
                  ),
                  child: Text([l.que, ?l.monto].join(', ')),
                ),
              ),
          ],
        ),
      ),
    ),
  );
}

/// La tarjeta que espera en el chat. Sale de lo guardado en el teléfono, así
/// que sigue ahí al cambiar de pestaña o volver a abrir la app.
class TarjetaPendiente extends ConsumerWidget {
  const TarjetaPendiente({
    super.key,
    required this.onGuardar,
    required this.onCancelar,
    this.enabled = true,
  });
  final VoidCallback onGuardar;
  final VoidCallback onCancelar;
  final bool enabled;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(porConfirmarProvider);
    final p = s.actual;
    if (p == null) return const SizedBox.shrink();
    final d = ref.watch(datosAreasYaProvider);
    final lector = LectorCosas();
    final ls = [
      for (final c in p.cosas) lineaDe(c, lector.leer(c, d), ahoraLima()),
    ];
    Future<void> corregir(int i) async {
      final c = p.cosas[i];
      final r = await corregirCosa(context, c, releer: releerCosa(c));
      if (r != null) await s.cambiar(i, r.quitar ? null : r.cosa);
    }

    return Padding(
      padding: const EdgeInsets.only(top: 4, bottom: 8),
      child: CajaConfirmar(
        filas: [
          for (final (i, l) in ls.indexed)
            FilaConfirmar(
              cosa: p.cosas[i],
              linea: l,
              onTocar: enabled ? () => corregir(i) : null,
              marcada: p.relato ? !p.fuera.contains(i) : null,
              onMarcar: enabled ? (v) => s.marcar(i, v) : null,
              acciones: [
                if (p.cosas[i].reparto case final r?)
                  BotonesReparto(
                    reparto: r,
                    onElegir: enabled ? (x) => s.repartida(i, x) : null,
                  ),
              ],
            ),
        ],
        dicho: p.relato ? p.original : null,
        sueltos: p.sueltos,
        pie: BotonesConfirmar(
          onGuardar: enabled && p.marcadas.isNotEmpty ? onGuardar : null,
          onCancelar: enabled ? onCancelar : null,
          onCorregir: !enabled
              ? null
              : () async {
                  final i = await elegirCual(context, ls);
                  if (i != null && context.mounted) await corregir(i);
                },
        ),
      ),
    );
  }
}
