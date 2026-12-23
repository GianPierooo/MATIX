import '../../../widgets/estados.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/movimiento.dart';
import '../../../theme/matix_colors.dart';
import '../../../widgets/animados.dart';
import '../domain/perfil.dart';
import '../domain/registro.dart';
import '../domain/resumen_dia.dart';
import '../providers/nutricion_providers.dart';
import 'acciones_nutricion.dart';
import 'atajos_comida.dart';
import 'nutricion_screen.dart';
import 'widgets_nutricion.dart';

/// La pestaña "Comida" de Cuerpo (Vida), en chico: tres anillos (kcal,
/// proteína y agua), registrar en un toque (recientes, favoritas, lo de
/// ayer), +1 vaso y la entrada a Tus metas de comida (la pantalla completa
/// de Nutrición). La carcasa de pestañas es de REDISEÑO; esto es el
/// contenido.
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
        TarjetaNutri(
          child: resumenAsync.when(
            loading: () => const SizedBox(
              height: 2 * 68 + 16,
              child: Esqueleto(filas: 2, alto: 56),
            ),
            error: (_, _) => Row(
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
            data: (r) {
              final t = r.total;
              return Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceAround,
                    children: [
                      _Anillo(
                        etiqueta: 'Calorías',
                        valor: t.kcal / metas.kcal,
                        color: colorKcal(t.kcal, metas.kcal),
                        desborde: true,
                        centro: '${t.kcal.round()}',
                        pie: 'de ${metas.kcal}',
                      ),
                      _Anillo(
                        etiqueta: 'Proteína',
                        valor: t.proteina / metas.proteina,
                        color: MatixColors.purple,
                        centro: '${t.proteina.round()} g',
                        pie: 'de ${metas.proteina} g',
                      ),
                      _Anillo(
                        etiqueta: 'Agua',
                        valor: r.aguaMl / metas.aguaMl,
                        color: MatixColors.accent,
                        centro: litros(r.aguaMl),
                        pie: 'de ${litros(metas.aguaMl)}',
                      ),
                    ],
                  ),
                  if (r.registros.isEmpty) ...[
                    const SizedBox(height: 10),
                    Text(
                      'Aún no anotas nada hoy. Empieza por lo último que comiste.',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 13, color: MatixColors.muted),
                    ),
                  ],
                  if (ajuste != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      ajuste.texto,
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 12, color: MatixColors.muted),
                    ),
                  ],
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: FilledButton.icon(
                          onPressed: () =>
                              registrarComida(context, ref, dia: hoy),
                          icon: const Icon(Icons.add),
                          label: const Text('Registrar'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Rebote(
                        clave: r.aguaMl,
                        child: FilledButton.tonalIcon(
                          onPressed: () => agregarVaso(context, ref, hoy),
                          icon: const Icon(Icons.water_drop_outlined),
                          label: Text('+$vaso ml'),
                        ),
                      ),
                    ],
                  ),
                ],
              );
            },
          ),
        ),
        // Lo que comió hoy, a la vista: antes solo estaban los totales y la
        // lista quedaba escondida en la pantalla completa.
        if (resumenAsync.valueOrNull case final r?
            when r.registros.isNotEmpty) ...[
          const SizedBox(height: 10),
          _LoDeHoy(r),
        ],
        AtajosComida(dia: hoy),
        Builder(
          builder: (ctx) => TarjetaNutri(
            onTap: () => Navigator.of(
              ctx,
            ).push(rutaDesdeTarjeta(ctx, const NutricionScreen())),
            child: Row(
              children: [
                Icon(Icons.flag_outlined, color: MatixColors.accent),
                const SizedBox(width: 12),
                const Expanded(
                  child: Text(
                    'Todo el día y tus metas',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
                Icon(Icons.chevron_right, color: MatixColors.muted),
              ],
            ),
          ),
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

class _Anillo extends StatelessWidget {
  const _Anillo({
    required this.etiqueta,
    required this.valor,
    required this.color,
    required this.centro,
    required this.pie,
    this.desborde = false,
  });
  final String etiqueta;
  final double valor;
  final Color color;
  final String centro;
  final String pie;
  final bool desborde;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      AnilloAnimado(
        valor: valor.isFinite ? valor : 0,
        color: color,
        size: 88,
        grosor: 9,
        desborde: desborde,
        child: Text(
          centro,
          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
        ),
      ),
      const SizedBox(height: 4),
      Text(etiqueta, style: const TextStyle(fontSize: 12)),
      Text(pie, style: TextStyle(fontSize: 11, color: MatixColors.muted)),
    ],
  );
}
