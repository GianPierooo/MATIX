import '../../../widgets/estados.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/formatos.dart';
import '../../../core/movimiento.dart';
import '../../../theme/area_colors.dart';
import '../../../theme/matix_colors.dart';
import '../../../widgets/animados.dart';
import '../../cuerpo/presentation/piezas_cuerpo.dart';
import '../domain/perfil.dart';
import '../domain/registro.dart';
import '../domain/resumen_dia.dart';
import '../providers/nutricion_providers.dart';
import 'acciones_nutricion.dart';
import 'atajos_comida.dart';
import 'nutricion_screen.dart';
import 'sugerencia_comida.dart';
import 'widgets_nutricion.dart';

/// La pestaña "Comida" de Cuerpo: qué comer ahora (se registra con un
/// toque), cómo va el día, lo que ya comiste y tus atajos. El detalle y las
/// metas viven en la pantalla completa de Nutrición.
class ComidaCompacta extends ConsumerWidget {
  const ComidaCompacta({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hoy = hoyLima();
    final resumenAsync = ref.watch(resumenDiaProvider(hoy));
    final metas =
        ref.watch(metasDeHoyProvider).valueOrNull ?? MetasNutricion.porDefecto;
    final vaso = ref.watch(perfilNutricionProvider).valueOrNull?.vasoMl ?? 250;
    final ajuste = ref.watch(ajusteEntrenoHoyProvider).valueOrNull;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SugerenciaComida(),
        const SizedBox(height: 12),
        resumenAsync.when(
          loading: () => const SizedBox(
            height: 2 * 68 + 16,
            child: Esqueleto(filas: 2, alto: 56),
          ),
          error: (_, _) => TarjetaCuerpo(
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'No pude cargar tu comida de hoy.',
                      style: TextStyle(color: MatixColors.muted),
                    ),
                  ),
                  TextButton(
                    onPressed: () => refrescarDia(ref, hoy),
                    child: const Text('Reintentar'),
                  ),
                ],
              ),
            ],
          ),
          data: (r) => _TuDia(r: r, metas: metas, vaso: vaso, hoy: hoy),
        ),
        if (ajuste != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 8, 4, 0),
            child: Text(
              ajuste.texto,
              style: TextStyle(fontSize: 13, color: MatixColors.muted),
            ),
          ),
        const SizedBox(height: 12),
        if (resumenAsync.valueOrNull case final r?
            when r.registros.isNotEmpty) ...[
          _LoDeHoy(r),
          const SizedBox(height: 12),
        ],
        AtajosComida(dia: hoy),
        Builder(
          builder: (ctx) => FilaAcceso(
            icono: Icons.flag_outlined,
            titulo: 'Todo el día y tus metas',
            detalle: 'Con tu talla y edad, la meta sale a tu medida',
            onTap: () => Navigator.of(
              ctx,
            ).push(rutaDesdeTarjeta(ctx, const NutricionScreen())),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(6, 4, 6, 0),
          child: Text(
            'Son ideas generales, no una dieta. Si tienes una condición de '
            'salud, pregúntale a tu médico o nutricionista.',
            style: TextStyle(fontSize: 12.5, color: MatixColors.muted),
          ),
        ),
      ],
    );
  }
}

class _TuDia extends ConsumerWidget {
  const _TuDia({
    required this.r,
    required this.metas,
    required this.vaso,
    required this.hoy,
  });
  final ResumenDia r;
  final MetasNutricion metas;
  final int vaso;
  final DateTime hoy;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = r.total;
    return TarjetaCuerpo(
      titulo: 'Tu día',
      children: [
        FilaAvance(
          etiqueta: 'Calorías',
          valor: t.kcal / metas.kcal,
          texto: '${numeroMatix(t.kcal)} de ${numeroMatix(metas.kcal)}',
          color: colorKcal(t.kcal, metas.kcal),
        ),
        FilaAvance(
          etiqueta: 'Proteína',
          valor: t.proteina / metas.proteina,
          texto: '${t.proteina.round()} de ${metas.proteina} g',
          color: AreaMatix.nutricion.fg,
        ),
        FilaAvance(
          etiqueta: 'Agua',
          valor: r.aguaMl / metas.aguaMl,
          texto: '${litros(r.aguaMl)} de ${litros(metas.aguaMl)}',
          color: MatixColors.accent,
        ),
        if (r.registros.isEmpty) ...[
          const SizedBox(height: 12),
          Text(
            'Aún no anotas nada hoy.',
            style: TextStyle(fontSize: 13.5, color: MatixColors.muted),
          ),
        ],
        const SizedBox(height: 14),
        Row(
          children: [
            Expanded(
              child: FilledButton.tonal(
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(46),
                ),
                onPressed: () => registrarComida(context, ref, dia: hoy),
                child: const Text('Registrar otra cosa'),
              ),
            ),
            const SizedBox(width: 8),
            Rebote(
              clave: r.aguaMl,
              child: FilledButton.tonalIcon(
                style: FilledButton.styleFrom(minimumSize: const Size(0, 46)),
                onPressed: () => agregarVaso(context, ref, hoy),
                icon: const Icon(Icons.water_drop_outlined),
                label: Text('+$vaso ml'),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// "Lo que comiste hoy": cada comida con lo que tiene y sus kcal. Tocar
/// abre el día completo (ahí se edita o se borra).
class _LoDeHoy extends StatelessWidget {
  const _LoDeHoy(this.r);
  final ResumenDia r;

  @override
  Widget build(BuildContext context) {
    void abrir() => Navigator.of(
      context,
    ).push(rutaDesdeTarjeta(context, const NutricionScreen()));
    var orden = 0;
    return TarjetaNutri(
      onTap: abrir,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Lo que comiste hoy',
            style: TextStyle(fontWeight: FontWeight.w700),
          ),
          for (final c in Comida.values)
            if (r.de(c) case final items when items.isNotEmpty) ...[
              Padding(
                padding: const EdgeInsets.only(top: 10, bottom: 2),
                child: Text(
                  '${c.etiqueta.toUpperCase()} · ${r.totalDe(c).kcal.round()} kcal',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.6,
                    color: MatixColors.muted,
                  ),
                ),
              ),
              for (final it in items)
                Aparecer(
                  orden: orden++ < 8 ? orden : 0,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 3),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            it.nombre,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          '${it.macros.kcal.round()} kcal',
                          style: TextStyle(
                            fontSize: 13,
                            color: MatixColors.muted,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
        ],
      ),
    );
  }
}
