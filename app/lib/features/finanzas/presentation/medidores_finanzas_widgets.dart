import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../theme/matix_colors.dart';
import '../domain/catalogo_finanzas.dart';
import '../domain/deudas.dart';
import '../domain/medidores_finanzas.dart';
import '../domain/movimiento.dart';
import '../domain/planificacion.dart';
import '../providers/movimientos_providers.dart';
import 'captura_rapida_finanzas.dart' show hoyLima;
import 'formato_finanzas.dart';

/// Medidores del mes (bloque D): saldo total, cómo cierras el mes si sigues
/// así (con los pagos programados que faltan) y la comparación con el mes
/// pasado a la misma altura.
class MedidoresMesCard extends ConsumerWidget {
  const MedidoresMesCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final movs = ref.watch(movimientosListProvider).valueOrNull ?? const <Movimiento>[];
    final prog = ref.watch(programadosProvider).valueOrNull ?? const <Programado>[];
    final cuentas = ref.watch(cuentasFinProvider).valueOrNull ?? const <Cuenta>[];
    final hoy = hoyLima();
    final p = proyeccionMes(movs, prog, hoy);
    final saldos = ref.watch(saldosCuentasProvider);
    final activas = cuentas.where((c) => !c.archivada);
    final enSoles = ref.watch(saldosSolesProvider);
    final saldoTotal = activas.fold<double>(0, (s, c) => s + (enSoles[c.id] ?? 0));
    final sinSaldo = activas.where((c) => faltaSaldo(c, saldos[c.id] ?? 0)).toList();
    final vsAnt = diferenciaVsMesPasado(movs, hoy);
    final deudas = totalesDeudas(ref.watch(deudasProvider).valueOrNull ?? const []);

    Widget medidor(String titulo, String valor, Color color, String sub) => Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(titulo, style: TextStyle(fontSize: 11.5, color: MatixColors.muted)),
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              valor,
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: color),
            ),
          ),
          Text(sub, style: TextStyle(fontSize: 11, color: MatixColors.muted), maxLines: 2),
        ],
      ),
    );

    final comparacion = vsAnt == null
        ? null
        : vsAnt.abs() < 1
        ? 'Vas igual que el mes pasado a esta altura.'
        : vsAnt > 0
        ? 'Llevas ${montoSoles(vsAnt)} más de gasto que el mes pasado a esta altura.'
        : 'Llevas ${montoSoles(-vsAnt)} menos de gasto que el mes pasado a esta altura.';

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: MatixColors.card,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: MatixColors.hairline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (activas.isNotEmpty) ...[
                if (sinSaldo.isNotEmpty)
                  medidor(
                    'Tienes',
                    'Poner saldo',
                    MatixColors.accent,
                    sinSaldo.length == 1
                        ? 'a ${sinSaldo.first.nombre} le falta su saldo'
                        : 'a ${sinSaldo.length} cuentas les falta su saldo',
                  )
                else
                  medidor(
                    'Tienes',
                    '${saldoTotal < 0 ? '- ' : ''}${montoSoles(saldoTotal)}',
                    saldoTotal < 0 ? MatixColors.red : MatixColors.text,
                    'en ${activas.length} ${activas.length == 1 ? 'cuenta' : 'cuentas'}',
                  ),
                const SizedBox(width: 12),
              ],
              medidor(
                'Cierras el mes con',
                '${p.balanceFinal < 0 ? '- ' : ''}${montoSoles(p.balanceFinal)}',
                p.balanceFinal < 0 ? MatixColors.red : MatixColors.green,
                'si sigues gastando ${montoSoles(p.variablePorDia)} al día',
              ),
            ],
          ),
          if (p.programadosGasto > 0 || p.programadosIngreso > 0) ...[
            const SizedBox(height: 8),
            Text(
              [
                if (p.programadosGasto > 0)
                  'Faltan ${montoSoles(p.programadosGasto)} en pagos programados',
                if (p.programadosIngreso > 0)
                  '${p.programadosGasto > 0 ? 'por entrar' : 'Por entrar'} '
                      '${montoSoles(p.programadosIngreso)}',
              ].join(' y ') + '.',
              style: TextStyle(fontSize: 12, color: MatixColors.muted),
            ),
          ],
          if (deudas.meDeben > 0 || deudas.debo > 0) ...[
            const SizedBox(height: 4),
            Text(
              [
                if (deudas.meDeben > 0) 'Te deben ${montoSoles(deudas.meDeben)}',
                if (deudas.debo > 0)
                  '${deudas.meDeben > 0 ? 'debes' : 'Debes'} ${montoSoles(deudas.debo)}',
              ].join(' y ') + '.',
              style: TextStyle(fontSize: 12, color: MatixColors.muted),
            ),
          ],
          if (comparacion != null) ...[
            const SizedBox(height: 4),
            Text(
              comparacion,
              style: TextStyle(
                fontSize: 12,
                color: (vsAnt ?? 0) > 1 ? MatixColors.amber : MatixColors.muted,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
