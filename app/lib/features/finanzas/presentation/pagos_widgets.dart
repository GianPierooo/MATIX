import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/movimiento.dart' show MovMatix, Tacto, duracionMov;
import '../../../theme/matix_colors.dart';
import '../../../widgets/animados.dart';
import '../domain/pagos.dart';
import '../providers/movimientos_providers.dart';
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
    Tacto.exito();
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
    // Sin pagos también se ve: así «Pagos por hacer» se encuentra sin ir al
    // menú ⋮ (antes la tarjeta desaparecía).
    if (pagos.isEmpty) {
      if (!ref.watch(programadosProvider).hasValue) {
        return const SizedBox.shrink();
      }
      return Card(
        child: ListTile(
          leading: Icon(Icons.event_repeat, color: MatixColors.accent),
          title: const Text('Pagos por hacer'),
          subtitle: const Text(
            'Agrega la luz, el internet o el alquiler y te aviso antes de '
            'cada pago.',
          ),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute(builder: (_) => const ProgramadosScreen()),
          ),
        ),
      );
    }
    final r = resumenPagosSemana(pagos, hoyLima());
    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => Navigator.of(context)
            .push(MaterialPageRoute(builder: (_) => const ProgramadosScreen())),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                r.nSemana + r.nAtrasados == 0
                    ? 'Pagos por hacer'
                    : 'Pagos por hacer · ${r.nSemana + r.nAtrasados} esta semana',
                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 6),
              _ResumenSemana(r: r),
            ],
          ),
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
                  ContadorAnimado(
                      valor: r.estaSemana,
                      formato: (v) => montoSoles(v.toDouble()),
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

/// Cabecera de «Pagos por hacer» (boceto fila 6): esta semana y resto del
/// mes, la tira de dos semanas con puntos en los días con pago, y la lista
/// de próximos con fecha grande. «Ya pagué» tacha la fila y registra el gasto.
class PagosPorHacerCabecera extends ConsumerStatefulWidget {
  const PagosPorHacerCabecera({super.key});

  @override
  ConsumerState<PagosPorHacerCabecera> createState() =>
      _PagosPorHacerCabeceraState();
}

class _PagosPorHacerCabeceraState extends ConsumerState<PagosPorHacerCabecera> {
  /// Pagados en esta visita: se quedan tachados en la lista aunque el
  /// programado ya haya pasado a su siguiente fecha.
  final Map<String, PagoPrevisto> _pagados = {};
  bool _verMes = false;

  Future<void> _pagar(PagoPrevisto p) async {
    await pagarPrevisto(context, ref, p);
    if (mounted) setState(() => _pagados[clavePago(p)] = p);
  }

  @override
  Widget build(BuildContext context) {
    final pagos = ref.watch(pagosPrevistosProvider);
    final hoy = hoyLima();
    final r = resumenPagosSemana(pagos, hoy);
    final resto = restoDelMes(pagos, hoy);
    final lista = [
      ...proximosPagos(pagos, hoy)
          .where((p) => !_pagados.containsKey(clavePago(p))),
      ..._pagados.values,
    ]..sort((a, b) {
        final pa = _pagados.containsKey(clavePago(a)) ? 1 : 0;
        final pb = _pagados.containsKey(clavePago(b)) ? 1 : 0;
        if (pa != pb) return pa - pb;
        if (a.atrasado != b.atrasado) return a.atrasado ? -1 : 1;
        return a.fecha.compareTo(b.fecha);
      });
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: _Cifra(
                titulo: 'Esta semana',
                valor: r.estaSemana + r.atrasado,
                alerta: r.nAtrasados > 0
                    ? '${montoSoles(r.atrasado)} atrasado'
                    : null,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(child: _Cifra(titulo: 'Resto del mes', valor: resto)),
          ],
        ),
        const SizedBox(height: 12),
        TiraDias(pagos: pagos, hoy: hoy),
        Align(
          alignment: Alignment.centerRight,
          child: TextButton.icon(
            onPressed: () => setState(() => _verMes = !_verMes),
            icon: Icon(_verMes ? Icons.expand_less : Icons.calendar_month),
            label: Text(_verMes ? 'Ocultar el mes' : 'Ver el mes'),
          ),
        ),
        if (_verMes) CalendarioPagos(pagos: pagos, hoy: hoy),
        const SizedBox(height: 4),
        Text('PRÓXIMOS',
            style: TextStyle(
                fontSize: 12,
                letterSpacing: 0.6,
                fontWeight: FontWeight.w600,
                color: MatixColors.muted)),
        const SizedBox(height: 8),
        if (lista.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Text('Nada que pagar en los próximos 30 días.',
                style: TextStyle(color: MatixColors.muted)),
          )
        else
          Card(
            child: Column(
              children: [
                for (final (i, p) in lista.indexed) ...[
                  if (i > 0) const Divider(height: 1),
                  FilaPagoGrande(
                    pago: p,
                    hoy: hoy,
                    pagado: _pagados.containsKey(clavePago(p)),
                    onPagar: () => _pagar(p),
                  ),
                ],
              ],
            ),
          ),
      ],
    );
  }
}

class _Cifra extends StatelessWidget {
  const _Cifra({required this.titulo, required this.valor, this.alerta});
  final String titulo;
  final double valor;
  final String? alerta;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(titulo, style: TextStyle(fontSize: 12, color: MatixColors.muted)),
            ContadorAnimado(
              valor: valor,
              formato: (v) => montoSoles(v.toDouble()),
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
            ),
            if (alerta != null)
              Text(alerta!,
                  style: TextStyle(
                      fontSize: 12,
                      color: MatixColors.red,
                      fontWeight: FontWeight.w600)),
          ],
        ),
      ),
    );
  }
}

/// Dos semanas desde el lunes de esta: hoy resaltado y un punto rojo en
/// los días con algún pago.
class TiraDias extends StatelessWidget {
  const TiraDias({super.key, required this.pagos, required this.hoy});
  final List<PagoPrevisto> pagos;
  final DateTime hoy;

  @override
  Widget build(BuildContext context) {
    final h = DateTime(hoy.year, hoy.month, hoy.day);
    final lunes = h.subtract(Duration(days: h.weekday - 1));
    final conPago = <DateTime>{
      for (final p in pagos)
        if (!p.atrasado) DateTime(p.fecha.year, p.fecha.month, p.fecha.day),
    };
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 10, 8, 10),
        child: Column(
          children: [
            for (final fila in const [0, 7])
              Row(
                children: [
                  for (var k = 0; k < 7; k++)
                    Expanded(
                      child: Builder(builder: (_) {
                        final d = DateTime(
                            lunes.year, lunes.month, lunes.day + fila + k);
                        final esHoy = d == h;
                        final tiene = conPago.contains(d);
                        return Container(
                          height: 36,
                          margin: const EdgeInsets.all(2),
                          decoration: BoxDecoration(
                            color: esHoy ? MatixColors.accent : null,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text('${d.day}',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight:
                                        esHoy ? FontWeight.w700 : FontWeight.w500,
                                    color: esHoy
                                        ? Colors.white
                                        : d.isBefore(h)
                                            ? MatixColors.muted
                                            : null,
                                  )),
                              Container(
                                width: 5,
                                height: 5,
                                margin: const EdgeInsets.only(top: 2),
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: tiene
                                      ? (esHoy ? Colors.white : MatixColors.red)
                                      : Colors.transparent,
                                ),
                              ),
                            ],
                          ),
                        );
                      }),
                    ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

/// Fila de la lista con la fecha grande a la izquierda. Lo atrasado o que
/// vence hoy va en rojo; lo pagado queda tachado.
class FilaPagoGrande extends StatelessWidget {
  const FilaPagoGrande({
    super.key,
    required this.pago,
    required this.hoy,
    required this.pagado,
    required this.onPagar,
  });
  final PagoPrevisto pago;
  final DateTime hoy;
  final bool pagado;
  final VoidCallback onPagar;

  @override
  Widget build(BuildContext context) {
    final p = pago;
    final h = DateTime(hoy.year, hoy.month, hoy.day);
    final dias = p.fecha.difference(h).inDays;
    final urgente = !pagado && (p.atrasado || dias <= 0);
    final color = pagado
        ? MatixColors.green
        : urgente
            ? MatixColors.red
            : dias <= 3
                ? MatixColors.amber
                : MatixColors.muted;
    final cuando = pagado
        ? 'Pagado hoy · se registró el gasto'
        : p.atrasado
            ? 'Atrasado · ${fechaCorta(p.fecha, hoy)}'
            : dias == 0
                ? 'Vence hoy'
                : dias == 1
                    ? 'Mañana'
                    : 'En $dias días';
    final mes = DateFormat('MMM', 'es').format(p.fecha).replaceAll('.', '').toUpperCase();
    return AnimatedOpacity(
      duration: duracionMov(context, MovMatix.media),
      opacity: pagado ? 0.6 : 1,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        child: Row(
          children: [
            SizedBox(
              width: 40,
              child: Column(
                children: [
                  Text(mes,
                      style: TextStyle(
                          fontSize: 11, fontWeight: FontWeight.w700, color: color)),
                  Text('${p.fecha.day}',
                      style: TextStyle(
                          fontSize: 18, fontWeight: FontWeight.w700, color: color)),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(p.nombre,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        decoration: pagado ? TextDecoration.lineThrough : null,
                      )),
                  Text(cuando, style: TextStyle(fontSize: 12, color: color)),
                ],
              ),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(montoSoles(p.monto),
                    style: const TextStyle(
                        fontSize: 15, fontWeight: FontWeight.w700)),
                const SizedBox(height: 4),
                if (pagado)
                  Text('Pagado',
                      style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: MatixColors.green))
                else if (p.sePuedePagar)
                  SizedBox(
                    height: 32,
                    child: FilledButton.tonal(
                      style: FilledButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                          textStyle: const TextStyle(
                              fontSize: 12, fontWeight: FontWeight.w700)),
                      onPressed: onPagar,
                      child: const Text('Ya pagué'),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Fila de pago del calendario del mes (con «Ya pagué»).
class FilaPago extends ConsumerWidget {
  const FilaPago({super.key, required this.pago, required this.hoy});
  final PagoPrevisto pago;
  final DateTime hoy;

  @override
  Widget build(BuildContext context, WidgetRef ref) => FilaPagoGrande(
        pago: pago,
        hoy: hoy,
        pagado: false,
        onPagar: () => pagarPrevisto(context, ref, pago),
      );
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
        duration: duracionMov(context, MovMatix.corta),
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
