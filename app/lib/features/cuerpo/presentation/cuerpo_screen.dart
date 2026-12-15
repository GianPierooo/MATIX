/// Cuerpo: un solo apartado con pestañas Entreno · Comida · Sueño y un
/// resumen arriba (docs/Revision_Apartados.md §6). La carcasa es de
/// REDISEÑO; cada pestaña es de su área (EJERCICIO, NUTRICIÓN, SUEÑO).
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/movimiento.dart';
import '../../../theme/area_colors.dart';
import '../../../theme/matix_colors.dart';
import '../../../widgets/animados.dart';
import '../../ejercicio/presentation/entreno_screen.dart';
import '../../ejercicio/providers/ejercicio_providers.dart';
import '../../nutricion/domain/perfil.dart';
import '../../nutricion/presentation/comida_compacta.dart';
import '../../nutricion/providers/nutricion_providers.dart';
import '../../sueno/presentation/sueno_screen.dart';
import '../../sueno/providers/sueno_providers.dart';

enum PestanaCuerpo { entreno, comida, sueno }

/// Color de Entreno (naranja vivo), legible en claro y oscuro.
Color get colorEntreno =>
    MatixColors.esOscuro ? const Color(0xFFFF8F5A) : const Color(0xFFD9541E);

/// Color de Sueño.
Color get colorSueno => MatixColors.purple;

class CuerpoScreen extends StatelessWidget {
  const CuerpoScreen({super.key, this.pestana = PestanaCuerpo.entreno});
  final PestanaCuerpo pestana;

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 3,
      initialIndex: pestana.index,
      child: Scaffold(
        appBar: AppBar(
          titleSpacing: 0,
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Cuerpo',
                style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
              ),
              Text(
                'Entreno, comida y sueño',
                style: TextStyle(fontSize: 13, color: MatixColors.muted),
              ),
            ],
          ),
          bottom: PreferredSize(
            preferredSize: const Size.fromHeight(130),
            child: Column(
              children: [
                const _ResumenCuerpo(),
                // Pestañas como control segmentado (boceto fila 7).
                Container(
                  height: 40,
                  margin: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                  padding: const EdgeInsets.all(3),
                  // Pista opaca: en claro un gris azulado muy suave, en
                  // oscuro una superficie algo más alta que el fondo. Así
                  // las pestañas no elegidas siempre se leen.
                  decoration: BoxDecoration(
                    color: MatixColors.cardHi,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: MatixColors.hairline),
                  ),
                  child: TabBar(
                    dividerHeight: 0,
                    indicatorSize: TabBarIndicatorSize.tab,
                    indicator: BoxDecoration(
                      color: MatixColors.esOscuro
                          ? Color.alphaBlend(
                              MatixColors.tinte.withValues(alpha: 0.10),
                              MatixColors.cardHi,
                            )
                          : MatixColors.card,
                      borderRadius: BorderRadius.circular(10),
                      boxShadow: MatixColors.esOscuro
                          ? null
                          : [
                              BoxShadow(
                                color: MatixColors.shadowSoft,
                                blurRadius: 6,
                                offset: const Offset(0, 2),
                              ),
                            ],
                    ),
                    labelColor: MatixColors.text,
                    unselectedLabelColor: MatixColors.text.withValues(
                      alpha: 0.72,
                    ),
                    labelStyle: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                    ),
                    unselectedLabelStyle: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                    ),
                    splashBorderRadius: BorderRadius.circular(10),
                    onTap: (_) => Tacto.ligero(),
                    tabs: const [
                      Tab(text: 'Entreno'),
                      Tab(text: 'Comida'),
                      Tab(text: 'Sueño'),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        body: const TabBarView(
          children: [EntrenoTab(), _ComidaTab(), SuenoTab()],
        ),
      ),
    );
  }
}

/// Resumen de arriba: entreno de hoy, anillo de comida y horas dormidas.
class _ResumenCuerpo extends ConsumerWidget {
  const _ResumenCuerpo();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final entreno = ref.watch(entrenoDeHoyProvider).valueOrNull;
    final comida = ref.watch(resumenDiaProvider(hoyLima())).valueOrNull;
    // Metas de hoy: ya traen el ajuste por día de entreno.
    final metas =
        ref.watch(metasDeHoyProvider).valueOrNull ?? MetasNutricion.porDefecto;
    final sueno = ref.watch(resumenSuenoCuerpoProvider).valueOrNull;
    final frac = comida == null || metas.kcal <= 0
        ? 0.0
        : comida.total.kcal / metas.kcal;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: SizedBox(
        height: 70,
        child: Row(
          children: [
            Expanded(
              child: _Dato(
                color: colorEntreno,
                icono: Icons.fitness_center_outlined,
                titulo: 'Entreno',
                texto: entreno?.textoCorto ?? '...',
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _Dato(
                color: AreaMatix.nutricion.fg,
                icono: Icons.restaurant_outlined,
                titulo: 'Comida',
                texto: comida == null
                    ? '...'
                    : '${NumberFormat.decimalPattern('es').format(comida.total.kcal.round())} kcal',
                anillo: frac,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _Dato(
                color: colorSueno,
                icono: Icons.bedtime_outlined,
                titulo: 'Sueño',
                texto: sueno ?? 'Sin registro',
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Dato extends StatelessWidget {
  const _Dato({
    required this.color,
    required this.icono,
    required this.titulo,
    required this.texto,
    this.anillo,
  });
  final Color color;
  final IconData icono;
  final String titulo;
  final String texto;
  final double? anillo;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(10, 8, 8, 8),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            color.withValues(alpha: MatixColors.esOscuro ? 0.22 : 0.14),
            color.withValues(alpha: MatixColors.esOscuro ? 0.08 : 0.04),
          ],
        ),
      ),
      child: Row(
        children: [
          if (anillo != null) ...[
            AnilloAnimado(
              valor: anillo!,
              color: color,
              size: 30,
              grosor: 4,
              child: Icon(icono, size: 13, color: color),
            ),
            const SizedBox(width: 6),
          ],
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    if (anillo == null) ...[
                      Icon(icono, size: 13, color: color),
                      const SizedBox(width: 3),
                    ],
                    Flexible(
                      child: Text(
                        titulo,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11.5,
                          color: MatixColors.muted,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  texto,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12.5,
                    height: 1.15,
                    fontWeight: FontWeight.w700,
                    color: MatixColors.text,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Pestaña Comida: la vista compacta de NUTRICIÓN (una Column; el scroll
/// lo pone la carcasa).
class _ComidaTab extends StatelessWidget {
  const _ComidaTab();

  @override
  Widget build(BuildContext context) => const SingleChildScrollView(
    padding: EdgeInsets.fromLTRB(16, 16, 16, 32),
    child: ComidaCompacta(),
  );
}
