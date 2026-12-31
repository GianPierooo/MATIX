/// Cuerpo: un solo apartado con pestañas Entreno · Comida · Sueño; cada
/// pestaña lleva su dato de hoy (docs/Revision_Apartados.md §6). La carcasa es de
/// REDISEÑO; cada pestaña es de su área (EJERCICIO, NUTRICIÓN, SUEÑO).
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/formatos.dart';
import '../../../core/movimiento.dart';
import '../../../theme/area_colors.dart';
import '../../../theme/matix_colors.dart';
import '../../ejercicio/presentation/entreno_screen.dart';
import '../../ejercicio/providers/ejercicio_providers.dart';
import '../../nutricion/domain/perfil.dart';
import '../../nutricion/presentation/comida_compacta.dart';
import '../../nutricion/providers/nutricion_providers.dart';
import '../../sueno/presentation/sueno_screen.dart';
import '../../sueno/providers/sueno_providers.dart';
import 'piezas_cuerpo.dart';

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
          title: const Text(
            'Cuerpo',
            style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800),
          ),
          bottom: const PreferredSize(
            preferredSize: Size.fromHeight(68),
            child: _Pestanas(),
          ),
        ),
        body: const TabBarView(
          children: [EntrenoTab(), _ComidaTab(), SuenoTab()],
        ),
      ),
    );
  }
}

/// Las tres pestañas, cada una con su dato de hoy: el resumen y la
/// navegación son lo mismo.
class _Pestanas extends ConsumerWidget {
  const _Pestanas();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hoy = ref.watch(propuestaHoyProvider).valueOrNull;
    final comida = ref.watch(resumenDiaProvider(hoyLima())).valueOrNull;
    // Metas de hoy: ya traen el ajuste por día de entreno.
    final metas =
        ref.watch(metasDeHoyProvider).valueOrNull ?? MetasNutricion.porDefecto;
    final sueno = ref.watch(resumenSuenoCuerpoProvider);
    final entreno = hoy == null
        ? '...'
        : hoy.hecha != null
        ? 'Hecho'
        : hoy.propuesta.descanso
        ? 'Descanso'
        : '${hoy.propuesta.minutos} min';
    return Container(
      height: 60,
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: MatixColors.cardHi,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: MatixColors.hairline),
      ),
      child: TabBar(
        dividerHeight: 0,
        indicatorSize: TabBarIndicatorSize.tab,
        labelPadding: const EdgeInsets.symmetric(horizontal: 6),
        indicator: BoxDecoration(
          color: MatixColors.esOscuro
              ? Color.alphaBlend(
                  MatixColors.tinte.withValues(alpha: 0.14),
                  MatixColors.cardHi,
                )
              : MatixColors.card,
          borderRadius: BorderRadius.circular(14),
          boxShadow: MatixColors.esOscuro
              ? null
              : [
                  BoxShadow(
                    color: MatixColors.shadowSoft,
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  ),
                ],
        ),
        labelColor: MatixColors.text,
        unselectedLabelColor: MatixColors.text.withValues(alpha: 0.72),
        splashBorderRadius: BorderRadius.circular(14),
        onTap: (_) => Tacto.ligero(),
        tabs: [
          _pestana('Entreno', entreno, colorEntreno),
          _pestana(
            'Comida',
            comida == null
                ? '...'
                : '${numeroMatix(comida.total.kcal)} de '
                      '${numeroMatix(metas.kcal)}',
            AreaMatix.nutricion.fg,
          ),
          _pestana(
            'Sueño',
            sueno.valueOrNull?.replaceFirst(' anoche', '') ??
                (sueno.isLoading ? '...' : 'Sin dato'),
            colorSueno,
          ),
        ],
      ),
    );
  }

  Widget _pestana(String nombre, String dato, Color color) => Tab(
    height: 50,
    child: Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Text(
          nombre,
          style: TextStyle(
            fontSize: 12.5,
            height: 1.2,
            fontWeight: FontWeight.w600,
            color: color,
          ),
        ),
        const SizedBox(height: 2),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            dato,
            maxLines: 1,
            style: const TextStyle(
              fontSize: 14.5,
              height: 1.2,
              fontWeight: FontWeight.w700,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
        ),
      ],
    ),
  );
}

/// Pestaña Comida: la vista de NUTRICIÓN (una Column; el scroll lo pone la
/// carcasa).
class _ComidaTab extends ConsumerWidget {
  const _ComidaTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) => RefreshIndicator(
    onRefresh: () async {
      ref.invalidate(gustosComidaProvider);
      refrescarDia(ref, hoyLima());
    },
    child: SingleChildScrollView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: EdgeInsets.fromLTRB(16, 16, 16, finDeLista(context)),
      child: const ComidaCompacta(),
    ),
  );
}
