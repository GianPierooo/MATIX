import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../theme/matix_colors.dart';
import '../domain/pagos.dart';
import '../providers/movimientos_providers.dart';
import 'animados_finanzas.dart';
import 'captura_rapida_finanzas.dart' show hoyLima;
import 'formato_finanzas.dart';
import 'programados_screen.dart';

/// Marca pagado en un toque: un programado registra su movimiento; una
/// deuda recibe un abono por lo que falta (desde su cuenta).
Future<void> pagarPrevisto(BuildContext context, WidgetRef ref, PagoPrevisto p) async {
  if (p.programado != null) {
    return resolverProgramado(context, ref, p.programado!, pagar: true);
  }
  final d = p.deuda!;
  final messenger = ScaffoldMessenger.of(context);
  try {
    await ref.read(deudasRepoProvider).abonar(d.id,
        monto: d.pendiente, fecha: hoyLima(), cuentaId: d.cuentaId);
    HapticFeedback.lightImpact();
    messenger.showSnackBar(SnackBar(
        content: Text('Listo, ya no le debes nada a ${d.persona}.')));
  } catch (e) {
    messenger.showSnackBar(SnackBar(content: Text(errorLegible(e))));
  }
  ref.invalidate(deudasProvider);
}

/// «Esta semana pagas S/ X» y lo atrasado en rojo. Toca para ver todo.
class PagosSemanaCard extends ConsumerWidget {
  const PagosSemanaCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pagos = ref.watch(pagosPrevistosProvider);
    if (pagos.isEmpty) return const SizedBox.shrink();
    final r = resumenPagosSemana(pagos, hoyLima());
    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => Navigator.of(context)
            .push(MaterialPageRoute(builder: (_) => const ProgramadosScreen())),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: _ResumenSemana(r: r),
        ),
      ),
    );
  }
}

class _ResumenSemana extends StatelessWidget {
  const _ResumenSemana({required this.r});
  final ({double estaSemana, int nSemana, double atrasado, int nAtrasados}) r;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(Icons.event_note, color: MatixColors.accent),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  Text('Esta semana pagas ',
                      style: TextStyle(fontSize: 13, color: MatixColors.muted)),
                  MontoAnimado(r.estaSemana,
                      style: const TextStyle(
                          fontSize: 17, fontWeight: FontWeight.w800)),
                ],
              ),
              if (r.nAtrasados > 0)
                Text(
                  '${montoSoles(r.atrasado)} atrasado'
                  '${r.nAtrasados == 1 ? '' : ' (${r.nAtrasados} pagos)'}',
                  style: TextStyle(
                      fontSize: 13,
                      color: MatixColors.red,
                      fontWeight: FontWeight.w600),
                )
              else if (r.nSemana == 0)
                Text('Nada que pagar hasta el domingo.',
                    style: TextStyle(fontSize: 12, color: MatixColors.muted)),
            ],
          ),
        ),
        const Icon(Icons.chevron_right),
      ],
    );
  }
}

/// Cabecera de «Pagos por hacer»: resumen de la semana, atrasados en rojo y
/// el calendario del mes.
class PagosPorHacerCabecera extends ConsumerWidget {
  const PagosPorHacerCabecera({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pagos = ref.watch(pagosPrevistosProvider);
    final hoy = hoyLima();
    final atrasados = pagos.where((p) => p.atrasado).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: _ResumenSemana(r: resumenPagosSemana(pagos, hoy)),
          ),
        ),
        if (atrasados.isNotEmpty) ...[
          const SizedBox(height: 12),
          Text('Atrasados',
              style: TextStyle(
                  fontSize: 12,
                  color: MatixColors.red,
                  fontWeight: FontWeight.w700)),
          for (final p in atrasados) FilaPago(pago: p, hoy: hoy),
        ],
        const SizedBox(height: 12),
        CalendarioPagos(pagos: pagos, hoy: hoy),
      ],
    );
  }
}

class FilaPago extends ConsumerWidget {
  const FilaPago({super.key, required this.pago, required this.hoy});
  final PagoPrevisto pago;
  final DateTime hoy;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = pago;
    return ListTile(
      contentPadding: EdgeInsets.zero,
      dense: true,
      leading: Icon(
        p.origen == OrigenPago.deuda ? Icons.handshake_outlined : Icons.receipt_long,
        color: p.atrasado ? MatixColors.red : MatixColors.muted,
      ),
      title: Text(p.nombre),
      subtitle: Text(
        '${fechaCorta(p.fecha, hoy)} · ${montoSoles(p.monto)}',
        style: TextStyle(color: p.atrasado ? MatixColors.red : MatixColors.muted),
      ),
      trailing: p.sePuedePagar
          ? FilledButton.tonal(
              onPressed: () => pagarPrevisto(context, ref, p),
              child: const Text('Pagado'),
            )
          : null,
    );
  }
}

/// Calendario de pagos del mes: cada día con pagos lleva un punto (rojo si
/// está atrasado); al tocarlo, abajo salen esos pagos.
class CalendarioPagos extends StatefulWidget {
  const CalendarioPagos({super.key, required this.pagos, required this.hoy});
  final List<PagoPrevisto> pagos;
  final DateTime hoy;

  @override
  State<CalendarioPagos> createState() => _CalendarioPagosState();
}

class _CalendarioPagosState extends State<CalendarioPagos> {
  late DateTime _mes = DateTime(widget.hoy.year, widget.hoy.month);
  late int? _dia = widget.hoy.day;

  @override
  Widget build(BuildContext context) {
    final porDia = pagosPorDia(widget.pagos, _mes.year, _mes.month);
    final total = porDia.values
        .expand((l) => l)
        .fold<double>(0, (s, p) => s + p.monto);
    final primero = DateTime(_mes.year, _mes.month, 1);
    final dias = DateTime(_mes.year, _mes.month + 1, 0).day;
    final vacios = primero.weekday - 1;
    final esMesActual =
        _mes.year == widget.hoy.year && _mes.month == widget.hoy.month;
    final limite = DateTime(widget.hoy.year, widget.hoy.month + 1);
    final delDia = _dia == null ? const <PagoPrevisto>[] : (porDia[_dia] ?? const []);
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 4, 8, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                IconButton(
                  tooltip: 'Mes anterior',
                  onPressed: esMesActual
                      ? null
                      : () => setState(() {
                            _mes = DateTime(_mes.year, _mes.month - 1);
                            _dia = null;
                          }),
                  icon: const Icon(Icons.chevron_left),
                ),
                Expanded(
                  child: Column(
                    children: [
                      Text(
                        toBeginningOfSentenceCase(
                            DateFormat('MMMM yyyy', 'es').format(_mes)),
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      Text('${montoSoles(total)} en pagos',
                          style: TextStyle(fontSize: 12, color: MatixColors.muted)),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Mes siguiente',
                  onPressed: !DateTime(_mes.year, _mes.month + 1).isAfter(limite)
                      ? () => setState(() {
                            _mes = DateTime(_mes.year, _mes.month + 1);
                            _dia = null;
                          })
                      : null,
                  icon: const Icon(Icons.chevron_right),
                ),
              ],
            ),
            Row(
              children: [
                for (final l in const ['L', 'M', 'M', 'J', 'V', 'S', 'D'])
                  Expanded(
                    child: Center(
                      child: Text(l,
                          style: TextStyle(fontSize: 11, color: MatixColors.muted)),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 4),
            GridView.count(
              crossAxisCount: 7,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              childAspectRatio: 1.1,
              children: [
                for (var i = 0; i < vacios; i++) const SizedBox.shrink(),
                for (var d = 1; d <= dias; d++)
                  _Dia(
                    dia: d,
                    pagos: porDia[d] ?? const [],
                    hoy: esMesActual && d == widget.hoy.day,
                    elegido: d == _dia,
                    onTap: () => setState(() => _dia = d),
                  ),
              ],
            ),
            if (_dia != null) ...[
              const Divider(),
              if (delDia.isEmpty)
                Padding(
                  padding: const EdgeInsets.all(8),
                  child: Text('Nada que pagar ese día.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: MatixColors.muted)),
                )
              else
                for (final p in delDia) FilaPago(pago: p, hoy: widget.hoy),
            ],
          ],
        ),
      ),
    );
  }
}

class _Dia extends StatelessWidget {
  const _Dia({
    required this.dia,
    required this.pagos,
    required this.hoy,
    required this.elegido,
    required this.onTap,
  });
  final int dia;
  final List<PagoPrevisto> pagos;
  final bool hoy;
  final bool elegido;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final atrasado = pagos.any((p) => p.atrasado);
    final punto = atrasado ? MatixColors.red : MatixColors.accent;
    return InkWell(
      customBorder: const CircleBorder(),
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        margin: const EdgeInsets.all(2),
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: elegido ? MatixColors.accent.withValues(alpha: 0.18) : null,
          border: hoy ? Border.all(color: MatixColors.accent) : null,
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text('$dia',
                style: TextStyle(
                    fontSize: 13,
                    fontWeight: pagos.isEmpty ? FontWeight.w400 : FontWeight.w700)),
            if (pagos.isNotEmpty)
              Container(
                width: 5,
                height: 5,
                margin: const EdgeInsets.only(top: 2),
                decoration: BoxDecoration(color: punto, shape: BoxShape.circle),
              ),
          ],
        ),
      ),
    );
  }
}
