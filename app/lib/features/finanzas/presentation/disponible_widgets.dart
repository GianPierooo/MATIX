import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/comandos/fechas_es.dart' show ahoraLima;
import '../../../core/movimiento.dart' show Aparecer, Tacto;
import '../../../theme/matix_colors.dart';
import '../../../theme/matix_spacing.dart';
import '../../../widgets/animados.dart';
import '../../../widgets/estados.dart';
import '../application/plata_prefs.dart';
import '../application/tipo_cambio.dart';
import '../domain/disponible_hoy.dart';
import '../domain/tarjetas.dart';
import '../providers/movimientos_providers.dart' show usaDolaresProvider;
import '../providers/plata_providers.dart';
import 'cuentas_screen.dart';
import 'formato_finanzas.dart';

final _dia = DateFormat("EEE d 'de' MMM", 'es');
final _diaCorto = DateFormat("d 'de' MMM", 'es');

String _fecha(DateTime f) => _diaCorto.format(f).replaceAll('.', '');

/// "Hoy puedes gastar S/ X": lo libre hasta tu próximo cobro, repartido por
/// día. Toca para ver el calendario de los próximos 30 días.
class DisponibleHoyCard extends ConsumerWidget {
  const DisponibleHoyCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final d = ref.watch(disponibleHoyProvider);
    if (d == null) {
      // Cuentas sin saldo: se invita a ponerlo en vez de un S/ 0.00 falso.
      if (!ref.watch(faltanSaldosProvider)) return const SizedBox.shrink();
      return Card(
        child: ListTile(
          leading: Icon(Icons.account_balance_wallet_outlined,
              color: MatixColors.accent),
          title: const Text('¿Cuánto tienes hoy?'),
          subtitle: const Text(
            'Pon el saldo de tus cuentas y te digo cuánto puedes gastar hoy.',
          ),
          trailing: const Icon(Icons.chevron_right),
          onTap: () {
            Tacto.ligero();
            Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const CuentasScreen()),
            );
          },
        ),
      );
    }
    final pasado = d.porDia < 0;
    final falta = d.faltaAntesDelCobro;
    // Con cuentas en dólares: avisa si el tipo de cambio no es el de hoy.
    final avisoTc = ref.watch(usaDolaresProvider)
        ? ref.watch(tipoCambioProvider).aviso
        : null;
    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () {
          Tacto.ligero();
          Navigator.of(context).push(
            MaterialPageRoute(builder: (_) => const CalendarioPlataScreen()),
          );
        },
        child: Padding(
          padding: const EdgeInsets.all(MatixSpacing.xl),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                pasado ? 'Hoy ya te pasaste' : 'Hoy puedes gastar',
                style: TextStyle(color: MatixColors.muted, fontSize: 13),
              ),
              const SizedBox(height: 2),
              ContadorAnimado(
                valor: d.porDia.abs(),
                formato: (v) => montoSoles(v.toDouble()),
                style: TextStyle(
                  fontSize: 30,
                  fontWeight: FontWeight.w800,
                  color: pasado ? MatixColors.red : MatixColors.text,
                ),
              ),
              const SizedBox(height: MatixSpacing.s),
              Text(
                falta > 0
                    ? 'Te faltan ${montoSoles(falta)} antes de '
                          '${d.nombreDelCobro}.'
                    : '${montoSoles(d.libre)} libres hasta '
                          '${d.nombreDelCobro}${d.tieneCobro ? ' del ${_fecha(d.cobro)}' : ''}'
                          ' (${d.dias} ${d.dias == 1 ? 'día' : 'días'}).',
                style: TextStyle(
                  fontSize: 13,
                  height: 1.35,
                  color: falta > 0 ? MatixColors.red : MatixColors.muted,
                ),
              ),
              if (d.comprometido > 0)
                Text(
                  'Ya separé ${montoSoles(d.comprometido)} para pagos y '
                  'tarjetas antes de esa fecha.',
                  style: TextStyle(fontSize: 12, color: MatixColors.muted),
                ),
              if (!d.tieneCobro && !ref.watch(prefsPlataProvider).pagoIrregular)
                Text(
                  'Dime tu día de pago (Pagos por hacer → Sueldo) para '
                  'calcularlo hasta tu cobro.',
                  style: TextStyle(fontSize: 12, color: MatixColors.accent),
                ),
              if (avisoTc != null)
                Text(
                  avisoTc,
                  style: TextStyle(fontSize: 12, color: MatixColors.amber),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Tus tarjetas de crédito: lo que debes, cuánto pagar y hasta cuándo, y el
/// mejor día para comprar.
class TarjetasCreditoCard extends ConsumerWidget {
  const TarjetasCreditoCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tarjetas = ref.watch(estadosTarjetasProvider);
    if (tarjetas.isEmpty) return const SizedBox.shrink();
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(MatixSpacing.l),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Tarjetas de crédito',
              style: TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 16,
                color: MatixColors.text,
              ),
            ),
            for (final t in tarjetas) _FilaTarjeta(estado: t),
          ],
        ),
      ),
    );
  }
}

class _FilaTarjeta extends StatelessWidget {
  const _FilaTarjeta({required this.estado});
  final EstadoTarjeta estado;

  @override
  Widget build(BuildContext context) {
    final t = estado;
    final linea = t.cuenta.lineaCredito;
    final String pago;
    final Color colorPago;
    if (!t.configurada) {
      pago = 'Pon su día de cierre y de pago en Cuentas.';
      colorPago = MatixColors.accent;
    } else if (t.aPagar > 0) {
      pago = t.atrasada
          ? 'Venció el ${_fecha(t.vence!)}: paga ${montoMoneda(t.aPagar, t.cuenta.moneda)}'
          : 'Paga ${montoMoneda(t.aPagar, t.cuenta.moneda)} hasta el ${_fecha(t.vence!)}';
      colorPago = t.atrasada ? MatixColors.red : MatixColors.amber;
    } else {
      pago = 'Estás al día. Próximo pago el ${_fecha(t.vence!)}.';
      colorPago = MatixColors.green;
    }
    return InkWell(
      onTap: () {
        Tacto.ligero();
        Navigator.of(
          context,
        ).push(MaterialPageRoute(builder: (_) => const CuentasScreen()));
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: MatixSpacing.m),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    t.cuenta.nombre,
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      color: MatixColors.text,
                    ),
                  ),
                ),
                Text(
                  'Debes ${montoMoneda(t.deuda, t.cuenta.moneda)}',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: MatixColors.text,
                  ),
                ),
              ],
            ),
            if (linea != null) ...[
              const SizedBox(height: MatixSpacing.s),
              BarraAnimada(
                valor: linea <= 0 ? 0 : t.deuda / linea,
                color: MatixColors.accent,
                fondo: MatixColors.hairline,
                alto: 6,
                alerta: t.deuda >= linea * 0.9,
              ),
              const SizedBox(height: 2),
              Text(
                'Te quedan ${montoMoneda(t.disponibleLinea ?? 0, t.cuenta.moneda)} de línea',
                style: TextStyle(fontSize: 12, color: MatixColors.muted),
              ),
            ],
            const SizedBox(height: 2),
            Text(pago, style: TextStyle(fontSize: 13, color: colorPago)),
            if (t.configurada)
              Text(
                'Si compras hoy, lo pagas el ${_fecha(t.siCompraHoyPagas!)}. '
                'Mejor día para comprar: el ${t.mejorDiaParaComprar}.',
                style: TextStyle(fontSize: 12, color: MatixColors.muted),
              ),
          ],
        ),
      ),
    );
  }
}

/// Los próximos 30 días: lo que pagas y lo que cobras, con cómo queda tu
/// plata después de cada cosa.
class CalendarioPlataScreen extends ConsumerWidget {
  const CalendarioPlataScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final eventos = ref.watch(calendarioPlataProvider);
    final d = ref.watch(disponibleHoyProvider);
    final hoy = ahoraLima();
    return Scaffold(
      appBar: AppBar(title: const Text('Tus próximos 30 días')),
      body: eventos.isEmpty
          ? const EstadoVacio(
              texto: 'No tienes pagos ni cobros en los próximos 30 días.',
              ejemplo: 'Agrega tu sueldo y tus pagos fijos en Pagos por hacer.',
            )
          : ListView(
              padding: const EdgeInsets.all(MatixSpacing.xl),
              children: [
                if (d != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: MatixSpacing.l),
                    child: Text(
                      'Hoy tienes ${montoSoles(d.liquido)} en tus cuentas '
                      '(sin tarjetas ni lo apartado para metas).',
                      style: TextStyle(color: MatixColors.muted, height: 1.4),
                    ),
                  ),
                for (final (i, e) in eventos.indexed)
                  Aparecer(orden: i < 8 ? i : 8, child: _FilaEvento(e, hoy)),
              ],
            ),
    );
  }
}

class _FilaEvento extends StatelessWidget {
  const _FilaEvento(this.e, this.hoy);
  final EventoPlata e;
  final DateTime hoy;

  @override
  Widget build(BuildContext context) {
    final icono = switch (e.tipo) {
      TipoEventoPlata.ingreso => Icons.south_west,
      TipoEventoPlata.tarjeta => Icons.credit_card,
      TipoEventoPlata.pago => Icons.north_east,
    };
    final color = e.esIngreso
        ? MatixColors.green
        : (e.atrasado ? MatixColors.red : MatixColors.text);
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: Icon(icono, color: color),
      title: Text(e.nombre),
      subtitle: Text(
        e.atrasado ? 'Atrasado' : _dia.format(e.fecha).replaceAll('.', ''),
      ),
      trailing: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Text(
            '${e.esIngreso ? '+' : '-'} ${montoSoles(e.monto)}',
            style: TextStyle(fontWeight: FontWeight.w700, color: color),
          ),
          Text(
            'Quedas con ${e.saldoDespues < 0 ? '-' : ''}${montoSoles(e.saldoDespues)}',
            style: TextStyle(
              fontSize: 12,
              color: e.saldoDespues < 0 ? MatixColors.red : MatixColors.muted,
            ),
          ),
        ],
      ),
    );
  }
}
