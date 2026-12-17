import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/movimiento.dart' show Tacto;
import '../../../theme/matix_colors.dart';
import '../../../theme/matix_spacing.dart';
import '../application/tipo_cambio.dart';
import '../domain/captura_rapida.dart' show saldoDeCampo;
import '../domain/catalogo_finanzas.dart';
import '../domain/cuadre.dart';
import '../domain/movimiento.dart';
import '../providers/movimientos_providers.dart';
import 'captura_rapida_finanzas.dart' show hoyLima;
import 'formato_finanzas.dart';

enum _AccionCuadre { anotar, corregir }

/// Cuadrar el saldo: dices cuánto hay de verdad y eliges cómo cuadrarlo.
Future<void> cuadrarCuenta(
  BuildContext context,
  WidgetRef ref,
  Cuenta cuenta,
) async {
  final enApp = ref.read(saldosCuentasProvider)[cuenta.id] ?? 0;
  final r = await showDialog<(_AccionCuadre, Cuadre)>(
    context: context,
    builder: (_) => _DialogoCuadre(cuenta: cuenta, enApp: enApp),
  );
  if (r == null || !context.mounted) return;
  final (accion, q) = r;
  final messenger = ScaffoldMessenger.of(context);
  try {
    if (accion == _AccionCuadre.anotar) {
      final tipo = q.tipoAnotar!;
      // En una cuenta en dólares la diferencia va en dólares (bloque 4).
      final g = montoAGuardar(
        escrito: q.monto,
        escrita: cuenta.moneda,
        cuentaEnDolares: cuenta.moneda.esDolar,
        tc: ref.read(tipoCambioProvider).valor,
      );
      await ref
          .read(movimientosRepoProvider)
          .crear(
            tipo: tipo,
            monto: g.soles,
            categoria: tipo.esIngreso ? 'Otros ingresos' : 'Otros',
            fecha: hoyLima(),
            nota: notaCuadre,
            cuentaId: cuenta.id,
            etiquetas: const [etiquetaCuadre],
            divisa: g.divisa,
          );
    } else {
      await ref
          .read(catalogoFinanzasRepoProvider)
          .guardarCuenta(
            id: cuenta.id,
            nombre: cuenta.nombre,
            tipo: cuenta.tipo,
            saldoInicial:
                ((cuenta.saldoInicial + q.diferencia) * 100).roundToDouble() /
                100,
          );
    }
    Tacto.exito();
    messenger.showSnackBar(
      SnackBar(content: Text('Listo, ${cuenta.nombre} ya cuadra.')),
    );
  } catch (e) {
    messenger.showSnackBar(SnackBar(content: Text(errorLegible(e))));
  }
  ref.invalidate(cuentasFinProvider);
  ref.invalidate(movimientosListProvider);
}

class _DialogoCuadre extends StatefulWidget {
  const _DialogoCuadre({required this.cuenta, required this.enApp});
  final Cuenta cuenta;
  final double enApp;

  @override
  State<_DialogoCuadre> createState() => _DialogoCuadreState();
}

class _DialogoCuadreState extends State<_DialogoCuadre> {
  final _real = TextEditingController();
  Cuadre? _q;

  @override
  void dispose() {
    _real.dispose();
    super.dispose();
  }

  void _calcular(String t) {
    final v = saldoDeCampo(t);
    setState(
      () => _q = t.trim().isEmpty || v == null
          ? null
          : cuadreDe(widget.cuenta, enApp: widget.enApp, real: v),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.cuenta;
    final q = _q;
    final enApp = c.esTarjeta ? -widget.enApp : widget.enApp;
    final tipo = q?.tipoAnotar;
    String dinero(double v) => montoMoneda(v, c.moneda);
    return AlertDialog(
      title: Text('Cuadrar ${c.nombre}'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            c.esTarjeta
                ? 'Matix dice que debes ${dinero(enApp)}.'
                : 'Matix dice que tienes ${enApp < 0 ? '− ' : ''}'
                      '${dinero(enApp)}.',
            style: TextStyle(color: MatixColors.muted, fontSize: 13),
          ),
          const SizedBox(height: MatixSpacing.m),
          TextField(
            controller: _real,
            autofocus: true,
            onChanged: _calcular,
            keyboardType: const TextInputType.numberWithOptions(
              decimal: true,
              signed: true,
            ),
            inputFormatters: [
              FilteringTextInputFormatter.allow(RegExp(r'[-0-9.,]')),
            ],
            decoration: InputDecoration(
              labelText: c.esTarjeta
                  ? '¿Cuánto debes de verdad?'
                  : '¿Cuánto tienes de verdad?',
              prefixText: '${c.moneda.simbolo} ',
            ),
          ),
          if (q != null) ...[
            const SizedBox(height: MatixSpacing.m),
            Text(
              textoCuadre(q, dinero),
              style: TextStyle(fontSize: 13, color: MatixColors.text),
            ),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancelar'),
        ),
        if (q != null && !q.cuadra)
          TextButton(
            onPressed: () =>
                Navigator.pop(context, (_AccionCuadre.corregir, q)),
            child: const Text('Solo corregir el saldo'),
          ),
        if (tipo != null)
          FilledButton(
            onPressed: () => Navigator.pop(context, (_AccionCuadre.anotar, q!)),
            child: Text(
              tipo.esIngreso ? 'Anotar el ingreso' : 'Anotar como gasto',
            ),
          ),
      ],
    );
  }
}
