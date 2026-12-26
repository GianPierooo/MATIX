import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../theme/matix_button_styles.dart';
import '../../../theme/matix_colors.dart';
import '../../../theme/matix_spacing.dart';
import '../../../theme/matix_typography.dart';
import '../../finanzas/domain/moneda.dart';
import '../application/movimientos_leidos_controller.dart';

/// Tabla revisable de un estado de cuenta o lista de movimientos.
///
/// Cada fila: fecha, descripción y monto con su signo. Se marca o desmarca,
/// se quita, y tocando el monto se cambia gasto por ingreso. Lo que ya está
/// registrado (mismo monto, tipo y fecha con dos días de margen) aparece
/// desmarcado y con «Ya registrado» para no duplicar. Nada se guarda hasta
/// que él toca Guardar.
class RevisionMovimientosScreen extends ConsumerWidget {
  const RevisionMovimientosScreen({super.key, required this.texto});

  /// El texto leído del PDF o de la foto (ya corregido en la pantalla
  /// anterior).
  final String texto;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final proveedor = movimientosLeidosProvider(texto);
    final estado = ref.watch(proveedor);
    final ctl = ref.read(proveedor.notifier);

    ref.listen<EstadoMovimientos>(proveedor, (antes, ahora) {
      if (antes?.fase != FaseMovimientos.guardado &&
          ahora.fase == FaseMovimientos.guardado) {
        final n = ahora.guardados;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              n == 1
                  ? 'Guardé 1 movimiento en Plata'
                  : 'Guardé $n movimientos en Plata',
            ),
          ),
        );
        Navigator.of(context).popUntil((r) => r.isFirst);
      }
      if (ahora.error != null && ahora.error != antes?.error) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(ahora.error!)));
      }
    });

    final guardando = estado.fase != FaseMovimientos.revision;
    final filas = estado.filas;

    return Scaffold(
      appBar: AppBar(title: const Text('Movimientos leídos')),
      body: SafeArea(
        child: filas.isEmpty
            ? _Vacio(onVolver: () => Navigator.of(context).pop())
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      MatixSpacing.xl,
                      MatixSpacing.l,
                      MatixSpacing.xl,
                      MatixSpacing.s,
                    ),
                    child: Text(
                      _resumen(estado),
                      style: MatixText.small,
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: MatixSpacing.l,
                    ),
                    child: Row(
                      children: [
                        TextButton(
                          onPressed: guardando
                              ? null
                              : () => ctl.marcarTodas(
                                  estado.marcadas < filas.length,
                                ),
                          child: Text(
                            estado.marcadas < filas.length
                                ? 'Marcar todos'
                                : 'Desmarcar todos',
                          ),
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: ListView.separated(
                      padding: const EdgeInsets.only(bottom: MatixSpacing.l),
                      itemCount: filas.length,
                      separatorBuilder: (_, _) =>
                          Divider(height: 1, color: MatixColors.hairline),
                      itemBuilder: (_, i) => _Fila(
                        fila: filas[i],
                        habilitada: !guardando,
                        onMarcar: () => ctl.alternar(i),
                        onQuitar: () => ctl.quitar(i),
                        onSigno: () => ctl.cambiarSigno(i),
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.all(MatixSpacing.xl),
                    child: FilledButton.icon(
                      onPressed: guardando || estado.marcadas == 0
                          ? null
                          : ctl.guardar,
                      icon: guardando
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2.2,
                                color: Colors.white,
                              ),
                            )
                          : const Icon(Icons.check, size: 18),
                      label: Text(
                        guardando
                            ? 'Guardando ${estado.guardados + 1}…'
                            : estado.marcadas == 1
                            ? 'Guardar 1 movimiento'
                            : 'Guardar ${estado.marcadas} movimientos',
                      ),
                      style: MatixButtonStyles.primarioMedio,
                    ),
                  ),
                ],
              ),
      ),
    );
  }

  String _resumen(EstadoMovimientos e) {
    final total = e.filas.length;
    final base = total == 1 ? 'Leí 1 movimiento.' : 'Leí $total movimientos.';
    final rep = e.repetidas;
    final extra = rep == 0
        ? ''
        : rep == 1
        ? ' 1 ya estaba registrado y lo dejé sin marcar.'
        : ' $rep ya estaban registrados y los dejé sin marcar.';
    return '$base$extra Revisa montos y fechas; toca el monto para cambiar '
        'gasto por ingreso.';
  }
}

class _Fila extends StatelessWidget {
  const _Fila({
    required this.fila,
    required this.habilitada,
    required this.onMarcar,
    required this.onQuitar,
    required this.onSigno,
  });

  final FilaMovimiento fila;
  final bool habilitada;
  final VoidCallback onMarcar;
  final VoidCallback onQuitar;
  final VoidCallback onSigno;

  @override
  Widget build(BuildContext context) {
    final l = fila.leido;
    final dd = l.fecha.day.toString().padLeft(2, '0');
    final mm = l.fecha.month.toString().padLeft(2, '0');
    final signo = l.esIngreso ? '+' : '-';
    final color = l.esIngreso ? MatixColors.green : MatixColors.text;
    return InkWell(
      onTap: habilitada ? onMarcar : null,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: MatixSpacing.m,
          vertical: MatixSpacing.s,
        ),
        child: Row(
          children: [
            Checkbox(
              value: fila.marcada,
              onChanged: habilitada ? (_) => onMarcar() : null,
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    l.descripcion.isEmpty ? 'Sin descripción' : l.descripcion,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: MatixText.body,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    l.yaRegistrado
                        ? '$dd/$mm/${l.fecha.year} · Ya registrado'
                        : '$dd/$mm/${l.fecha.year}',
                    style: MatixText.small.copyWith(
                      color: l.yaRegistrado ? MatixColors.amber : null,
                    ),
                  ),
                ],
              ),
            ),
            TextButton(
              onPressed: habilitada ? onSigno : null,
              style: TextButton.styleFrom(
                foregroundColor: color,
                padding: const EdgeInsets.symmetric(horizontal: 6),
                minimumSize: const Size(48, 40),
              ),
              child: Text(
                '$signo ${l.moneda.simbolo} ${l.monto.toStringAsFixed(2)}',
                style: MatixText.body.copyWith(
                  color: color,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            IconButton(
              tooltip: 'Quitar',
              onPressed: habilitada ? onQuitar : null,
              icon: Icon(Icons.close, size: 18, color: MatixColors.muted),
            ),
          ],
        ),
      ),
    );
  }
}

class _Vacio extends StatelessWidget {
  const _Vacio({required this.onVolver});
  final VoidCallback onVolver;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(MatixSpacing.xl),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'No encontré movimientos con fecha y monto en este texto.',
            textAlign: TextAlign.center,
            style: MatixText.bodyLg,
          ),
          const SizedBox(height: MatixSpacing.m),
          Text(
            'Vuelve y elige otro tipo (Apunte o Recibo), o corrige el texto '
            'para que cada movimiento empiece con su fecha.',
            textAlign: TextAlign.center,
            style: MatixText.small,
          ),
          const SizedBox(height: MatixSpacing.xl),
          OutlinedButton(onPressed: onVolver, child: const Text('Volver')),
        ],
      ),
    );
  }
}
