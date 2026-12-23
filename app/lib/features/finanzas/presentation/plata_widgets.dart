import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/movimiento.dart' show MovMatix, Tacto, duracionMov;
import '../../../theme/matix_colors.dart';
import '../../../widgets/animados.dart';
import '../application/plata_prefs.dart';
import '../application/tipo_cambio.dart';
import '../domain/analitica_finanzas.dart';
import '../domain/asistente_plata.dart';
import '../domain/catalogo_finanzas.dart';
import '../domain/medidores_finanzas.dart' show faltaSaldo;
import '../domain/movimiento.dart';
import '../domain/planificacion.dart';
import '../providers/movimientos_providers.dart';
import 'asistente_plata.dart';
import 'captura_rapida_finanzas.dart' show hoyLima;
import 'cuentas_screen.dart';
import 'formato_finanzas.dart';
import 'iconos_finanzas.dart' show iconoCuenta;
import 'resumen_tope_mes.dart' show colorDeFraccion, editarTopeMes;

const _verdeOscuro = Color(0xFF17703A);
const _verdeClaro = Color(0xFF2FA463);

String _soles(num v) => v < 0 ? '−${montoSoles(-v.toDouble())}' : montoSoles(v.toDouble());

/// Invitación al asistente de primer uso (sin cuentas y sin haberlo hecho).
class AsistentePlataBanner extends ConsumerWidget {
  const AsistentePlataBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cuentas = ref.watch(cuentasFinProvider).valueOrNull;
    final prefs = ref.watch(prefsPlataProvider);
    if (cuentas == null ||
        !ofrecerAsistente(cuentas: cuentas, hecho: prefs.asistenteHecho)) {
      return const SizedBox.shrink();
    }
    return Card(
      color: MatixColors.accent.withValues(alpha: 0.08),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Arma tu Plata en 3 pasos',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
            const SizedBox(height: 4),
            Text('Tus cuentas con su saldo, el día que te pagan y lo que '
                'pagas cada mes. Toma un minuto y puedes saltar lo que quieras.',
                style: TextStyle(fontSize: 13, color: MatixColors.muted)),
            const SizedBox(height: 12),
            Row(
              children: [
                FilledButton(
                  onPressed: () => abrirAsistentePlata(context),
                  child: const Text('Empezar'),
                ),
                const SizedBox(width: 8),
                TextButton(
                  onPressed: () =>
                      ref.read(prefsPlataProvider.notifier).terminarAsistente(),
                  child: const Text('Ahora no'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// 1 · Saldo total, en verde; al tocarlo se abre el detalle por cuenta.
class SaldoTotalCard extends ConsumerStatefulWidget {
  const SaldoTotalCard({super.key});

  @override
  ConsumerState<SaldoTotalCard> createState() => _SaldoTotalCardState();
}

class _SaldoTotalCardState extends ConsumerState<SaldoTotalCard> {
  bool _abierto = false;

  @override
  Widget build(BuildContext context) {
    final cuentas = (ref.watch(cuentasFinProvider).valueOrNull ?? const <Cuenta>[])
        .where((c) => !c.archivada)
        .toList();
    if (cuentas.isEmpty) return const SizedBox.shrink();
    final saldos = ref.watch(saldosCuentasProvider);
    final enSoles = ref.watch(saldosSolesProvider);
    final tc = ref.watch(usaDolaresProvider)
        ? ref.watch(tipoCambioProvider)
        : null;
    final apartado = ref
            .watch(apartadoCuentasProvider)
            .values
            .fold<double>(0, (s, v) => s + v) +
        ref.watch(apartadoSinCuentaProvider);
    // El total va en soles: las cuentas en dólares, al tipo de cambio de hoy.
    final total = cuentas.fold<double>(0, (t, c) => t + (enSoles[c.id] ?? 0));
    final sinSaldo = cuentas.where((c) => faltaSaldo(c, saldos[c.id] ?? 0)).length;
    return Semantics(
      button: true,
      label: 'Tienes ${_soles(total)} en total. Toca para ver tus cuentas.',
      child: GestureDetector(
        onTap: () {
          Tacto.ligero();
          setState(() => _abierto = !_abierto);
        },
        child: Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(22),
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [_verdeOscuro, _verdeClaro],
            ),
          ),
          child: AnimatedSize(
            duration: duracionMov(context, MovMatix.media),
            curve: MovMatix.curva,
            alignment: Alignment.topCenter,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      'Tienes en total · ${cuentas.length} '
                      '${cuentas.length == 1 ? 'cuenta' : 'cuentas'}',
                      style: const TextStyle(fontSize: 13, color: Colors.white70),
                    ),
                    const Spacer(),
                    AnimatedRotation(
                      turns: _abierto ? 0.5 : 0,
                      duration: duracionMov(context, MovMatix.corta),
                      child: const Icon(Icons.expand_more, color: Colors.white70),
                    ),
                  ],
                ),
                ContadorAnimado(
                  valor: total,
                  formato: _soles,
                  style: const TextStyle(
                    fontSize: 34,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.8,
                    color: Colors.white,
                  ),
                ),
                if (tc != null)
                  Text(
                    tc.linea,
                    style: const TextStyle(fontSize: 12.5, color: Colors.white70),
                  ),
                if (apartado > 0)
                  Text('${montoSoles(apartado)} apartado para tus metas',
                      style: const TextStyle(fontSize: 12.5, color: Colors.white70)),
                if (sinSaldo > 0 && !_abierto)
                  Text(
                    sinSaldo == 1
                        ? 'A una cuenta le falta su saldo'
                        : 'A $sinSaldo cuentas les falta su saldo',
                    style: const TextStyle(fontSize: 12.5, color: Colors.white),
                  ),
                if (_abierto) ...[
                  const SizedBox(height: 10),
                  for (final c in cuentas)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Row(
                        children: [
                          Icon(iconoCuenta(c.tipo), size: 18, color: Colors.white70),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(c.nombre,
                                style: const TextStyle(
                                    color: Colors.white, fontSize: 14)),
                          ),
                          Text(
                            faltaSaldo(c, saldos[c.id] ?? 0)
                                ? 'Falta saldo'
                                : c.moneda.esDolar
                                ? '${(saldos[c.id] ?? 0) < 0 ? '−' : ''}'
                                      '${montoMoneda(saldos[c.id] ?? 0, c.moneda)}'
                                : _soles(saldos[c.id] ?? 0),
                            style: const TextStyle(
                                color: Colors.white,
                                fontSize: 14,
                                fontWeight: FontWeight.w600),
                          ),
                        ],
                      ),
                    ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      _BotonClaro(
                        texto: sinSaldo > 0 ? 'Poner saldos' : 'Ajustar saldos',
                        onTap: () => abrirAsistentePlata(context),
                      ),
                      const SizedBox(width: 8),
                      _BotonClaro(
                        texto: 'Cuentas',
                        onTap: () => Navigator.of(context).push(MaterialPageRoute(
                            builder: (_) => const CuentasScreen())),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _BotonClaro extends StatelessWidget {
  const _BotonClaro({required this.texto, required this.onTap});
  final String texto;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => OutlinedButton(
        style: OutlinedButton.styleFrom(
          foregroundColor: Colors.white,
          side: const BorderSide(color: Colors.white54),
          minimumSize: const Size(0, 40),
        ),
        onPressed: onTap,
        child: Text(texto),
      );
}

/// 2 · Este mes: entró, salió y te queda, con la barra del gasto contra tu
/// tope (verde, ámbar al 80 %, rojo al pasarte). Tocar pone o cambia el tope.
class EsteMesCard extends ConsumerWidget {
  const EsteMesCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final movs = ref.watch(movimientosListProvider).valueOrNull ?? const <Movimiento>[];
    final tope = ref.watch(topeMesProvider).valueOrNull;
    final arbol = ref.watch(arbolCategoriasProvider);
    final prefs = ref.watch(prefsPlataProvider);
    final hoy0 = hoyLima();
    // Por quincena se muestra el día de pago que llega primero.
    final diaPago = switch ((prefs.diaPago, prefs.diaPago2)) {
      (final a?, final b?) =>
        diasParaPago(b, hoy0) < diasParaPago(a, hoy0) ? b : a,
      (final a, _) => a,
    };
    final hoy = hoyLima();
    final r = resumenDeMes(movs, hoy.year, hoy.month);
    final avance = tope == null ? null : avancePresupuesto(tope, movs, arbol, hoy);
    final fr = avance?.fraccion ?? 0;
    final String pie;
    final Color colorPie;
    if (avance == null) {
      pie = 'Ponte un tope de gasto y te aviso al 80 % y al pasarte.';
      colorPie = MatixColors.accent;
    } else if (avance.restante < 0) {
      pie = 'Te pasaste del tope por ${montoSoles(-avance.restante)}.';
      colorPie = MatixColors.red;
    } else {
      pie = 'Del tope te quedan ${montoSoles(avance.restante)}, unos '
          '${montoSoles(avance.porDia)} por día.';
      colorPie = avance.nivel == NivelPresupuesto.bien
          ? MatixColors.muted
          : MatixColors.amber;
    }
    // Con aire a la derecha: a 320 px «Salió» y «Te queda» no se pegan.
    Widget cifra(String t, double v, Color c) => Expanded(
          child: Padding(
            padding: const EdgeInsets.only(right: 8),
            child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(t, style: TextStyle(fontSize: 12, color: MatixColors.muted)),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: ContadorAnimado(
                  valor: v,
                  formato: _soles,
                  style: TextStyle(
                      fontSize: 18, fontWeight: FontWeight.w800, color: c),
                ),
              ),
            ],
          ),
          ),
        );
    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => editarTopeMes(context, ref, actual: tope?.monto),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Text('Este mes',
                      style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
                  const Spacer(),
                  if (diaPago != null)
                    Text(textoDiaPago(diaPago, hoy),
                        style: TextStyle(fontSize: 12, color: MatixColors.muted)),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  cifra('Entró', r.ingresos, MatixColors.green),
                  cifra('Salió', r.gastos, MatixColors.text),
                  cifra('Te queda', r.balance,
                      r.balance < 0 ? MatixColors.red : MatixColors.text),
                ],
              ),
              if (avance != null) ...[
                const SizedBox(height: 12),
                BarraAnimada(
                  valor: fr,
                  color: colorDeFraccion(fr),
                  alerta: fr >= 1,
                ),
                const SizedBox(height: 4),
                Text(
                  'Gastaste ${(fr * 100).round()} % de tu tope de '
                  '${montoSoles(avance.monto)}',
                  style: TextStyle(fontSize: 12, color: MatixColors.muted),
                ),
              ],
              const SizedBox(height: 6),
              Text(pie, style: TextStyle(fontSize: 12.5, color: colorPie)),
            ],
          ),
        ),
      ),
    );
  }
}

/// 5 · En qué se va la plata: los gastos del mes por categoría, con barras
/// que se llenan. Las 5 más grandes y el resto junto.
class EnQueSeVaCard extends ConsumerWidget {
  const EnQueSeVaCard({super.key, this.alTocar});
  final VoidCallback? alTocar;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final movs = ref.watch(movimientosListProvider).valueOrNull ?? const <Movimiento>[];
    final hoy = hoyLima();
    final cats = gastosPorCategoria(movimientosDeMes(movs, hoy.year, hoy.month));
    if (cats.isEmpty) return const SizedBox.shrink();
    final filas = topCategorias(cats, 5);
    final total = cats.fold<double>(0, (s, c) => s + c.total);
    final mayor = filas.first.total;
    const colores = [
      Color(0xFF5B47E0),
      Color(0xFF17703A),
      Color(0xFFC2410C),
      Color(0xFF0E7490),
      Color(0xFFB45309),
      Color(0xFF64748B),
    ];
    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: alTocar,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('En qué se va la plata',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
              const SizedBox(height: 10),
              for (final (i, c) in filas.indexed)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                              child: Text(c.categoria,
                                  style: const TextStyle(fontSize: 13.5))),
                          Text(
                            '${montoSoles(c.total)} · '
                            '${(c.total / total * 100).round()} %',
                            style: const TextStyle(
                                fontSize: 13, fontWeight: FontWeight.w600),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      BarraAnimada(
                        valor: c.total / mayor,
                        color: colores[i % colores.length],
                        alto: 6,
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
