/// Cuerpo: un solo apartado con pestañas Entreno · Comida · Sueño y un
/// resumen arriba (docs/Revision_Apartados.md §6). La carcasa es de
/// REDISEÑO; cada pestaña es de su área (EJERCICIO, NUTRICIÓN, SUEÑO).
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../theme/area_colors.dart';
import '../../../theme/matix_colors.dart';
import '../../../widgets/animados.dart';
import '../../ejercicio/presentation/entreno_screen.dart';
import '../../ejercicio/providers/ejercicio_providers.dart';
import '../../nutricion/domain/perfil.dart';
import '../../nutricion/presentation/acciones_nutricion.dart';
import '../../nutricion/presentation/nutricion_screen.dart';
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
          title: const Text('Cuerpo'),
          bottom: PreferredSize(
            preferredSize: const Size.fromHeight(126),
            child: Column(
              children: [
                const _ResumenCuerpo(),
                TabBar(
                  labelStyle: const TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                  ),
                  tabs: const [
                    Tab(text: 'Entreno'),
                    Tab(text: 'Comida'),
                    Tab(text: 'Sueño'),
                  ],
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
    final metas =
        ref.watch(metasNutricionProvider).valueOrNull ??
        MetasNutricion.porDefecto;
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

/// Pestaña Comida provisional hasta que NUTRICIÓN publique la suya compacta:
/// anillos de kcal y agua, Registrar y el acceso a todo Nutrición.
class _ComidaTab extends ConsumerWidget {
  const _ComidaTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final dia = hoyLima();
    final r = ref.watch(resumenDiaProvider(dia)).valueOrNull;
    final metas =
        ref.watch(metasNutricionProvider).valueOrNull ??
        MetasNutricion.porDefecto;
    final kcal = r?.total.kcal ?? 0;
    final agua = r?.aguaMl ?? 0;
    final c = AreaMatix.nutricion.fg;
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: [
            _AnilloConTexto(
              valor: metas.kcal <= 0 ? 0 : kcal / metas.kcal,
              color: c,
              arriba: '${kcal.round()}',
              abajo: 'de ${metas.kcal} kcal',
            ),
            _AnilloConTexto(
              valor: metas.aguaMl <= 0 ? 0 : agua / metas.aguaMl,
              color: MatixColors.accent,
              arriba: '${(agua / 1000).toStringAsFixed(1)} L',
              abajo: 'de ${(metas.aguaMl / 1000).toStringAsFixed(1)} L',
            ),
          ],
        ),
        const SizedBox(height: 24),
        FilledButton.icon(
          onPressed: () => registrarComida(context, ref, dia: dia),
          icon: const Icon(Icons.add),
          label: const Text('Registrar comida'),
        ),
        const SizedBox(height: 8),
        OutlinedButton(
          onPressed: () => Navigator.of(
            context,
          ).push(MaterialPageRoute(builder: (_) => const NutricionScreen())),
          child: const Text('Ver todo lo de hoy'),
        ),
      ],
    );
  }
}

class _AnilloConTexto extends StatelessWidget {
  const _AnilloConTexto({
    required this.valor,
    required this.color,
    required this.arriba,
    required this.abajo,
  });
  final double valor;
  final Color color;
  final String arriba;
  final String abajo;

  @override
  Widget build(BuildContext context) => AnilloAnimado(
    valor: valor,
    color: color,
    size: 120,
    grosor: 11,
    desborde: true,
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          arriba,
          style: TextStyle(
            fontSize: 19,
            fontWeight: FontWeight.w800,
            color: MatixColors.text,
          ),
        ),
        Text(abajo, style: TextStyle(fontSize: 11, color: MatixColors.muted)),
      ],
    ),
  );
}
