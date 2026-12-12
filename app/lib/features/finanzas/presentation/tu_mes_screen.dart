import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../theme/matix_colors.dart';
import '../../../widgets/estados.dart';
import '../domain/movimiento.dart';
import '../domain/planificacion.dart';
import '../providers/movimientos_providers.dart';
import 'captura_rapida_finanzas.dart' show hoyLima;
import 'formato_finanzas.dart';
import 'presupuestos_screen.dart';

const _meses = [
  'Enero', 'Febrero', 'Marzo', 'Abril', 'Mayo', 'Junio', //
  'Julio', 'Agosto', 'Septiembre', 'Octubre', 'Noviembre', 'Diciembre',
];

/// Aviso del tope más pasado, con lo que se gastó ahí el mes pasado.
/// `null` si ningún tope mensual se pasó. Puro, para probarlo.
String? avisoTopePasado({
  required List<AvancePresupuesto> avances,
  required String Function(String categoriaId) nombre,
  required double Function(Presupuesto p) gastadoMesPasado,
}) {
  final pasados =
      avances.where((a) => !a.presupuesto.semanal && a.restante < 0).toList()
        ..sort((a, b) => a.restante.compareTo(b.restante));
  if (pasados.isEmpty) return null;
  final a = pasados.first;
  final cat = nombre(a.presupuesto.categoriaId);
  final antes = gastadoMesPasado(a.presupuesto);
  final base = '$cat ya pasó su tope por ${montoSoles(-a.restante)}.';
  return antes > 0
      ? '$base El mes pasado gastaste ${montoSoles(antes)} ahí.'
      : base;
}

/// Finanzas > Tu mes (rediseño, fila 4): entró, salió y te queda este mes,
/// y en qué se fue la plata contra tu tope por categoría (barra verde,
/// ámbar o roja, la misma de Presupuestos). Se abre desde la tarjeta de
/// saldo de Finanzas.
class TuMesScreen extends ConsumerWidget {
  const TuMesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final movsAsync = ref.watch(movimientosListProvider);
    final topes =
        ref.watch(presupuestosProvider).valueOrNull ?? const <Presupuesto>[];
    final arbol = ref.watch(arbolCategoriasProvider);
    final hoy = hoyLima();

    return Scaffold(
      appBar: AppBar(title: const Text('Tu mes en plata')),
      body: movsAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, _) => EstadoError(
          texto: 'No pude cargar tus movimientos.',
          onReintentar: () => ref.invalidate(movimientosListProvider),
        ),
        data: (movs) {
          final r = resumenDeMes(movs, hoy.year, hoy.month);
          final avances = [
            for (final p in topes.where((p) => p.activo))
              avancePresupuesto(p, movs, arbol, hoy),
          ]..sort((a, b) => b.fraccion.compareTo(a.fraccion));
          final mesPasado = DateTime(hoy.year, hoy.month - 1, 15);
          final aviso = avisoTopePasado(
            avances: avances,
            nombre: (id) {
              final n = arbol.nombreCompleto(id);
              return n.isEmpty ? 'Una categoría' : n;
            },
            gastadoMesPasado: (p) =>
                avancePresupuesto(p, movs, arbol, mesPasado).gastado,
          );

          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
            children: [
              Text(
                _meses[hoy.month - 1],
                style: TextStyle(
                  fontSize: 26,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.5,
                  color: MatixColors.text,
                ),
              ),
              Text(
                'Cómo vas con tu plata',
                style: TextStyle(fontSize: 13, color: MatixColors.muted),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  _Kpi('Entró', montoSoles(r.ingresos), MatixColors.green),
                  const SizedBox(width: 8),
                  _Kpi('Salió', montoSoles(r.gastos), MatixColors.text),
                  const SizedBox(width: 8),
                  _Kpi(
                    'Te queda',
                    montoSoles(r.balance),
                    r.balance < 0 ? MatixColors.red : MatixColors.accent,
                  ),
                ],
              ),
              if (aviso != null) ...[
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: MatixColors.amber.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    aviso,
                    style: TextStyle(fontSize: 14, color: MatixColors.text),
                  ),
                ),
              ],
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 22, 4, 8),
                child: Text(
                  'EN QUÉ SE FUE · CON TU TOPE',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.8,
                    color: MatixColors.muted,
                  ),
                ),
              ),
              if (avances.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Text(
                    'Todavía no tienes topes. Ponle un tope a lo que más se '
                    'te va (comida, delivery, salidas) y aquí ves cómo vas.',
                    style: TextStyle(fontSize: 14, color: MatixColors.muted),
                  ),
                )
              else
                for (final a in avances)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: BarraPresupuesto(avance: a),
                  ),
              const SizedBox(height: 16),
              OutlinedButton(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const PresupuestosScreen()),
                ),
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                ),
                child: Text(
                  avances.isEmpty
                      ? 'Poner topes del mes'
                      : 'Cambiar topes del mes',
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _Kpi extends StatelessWidget {
  const _Kpi(this.titulo, this.valor, this.color);
  final String titulo;
  final String valor;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: MatixColors.card,
          border: Border.all(color: MatixColors.hairline),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              titulo,
              style: TextStyle(fontSize: 12, color: MatixColors.muted),
            ),
            const SizedBox(height: 4),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                valor,
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: color,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
