import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../theme/matix_colors.dart';
import '../domain/motivo_error.dart';
import '../domain/ajuste.dart';
import '../providers/nutricion_providers.dart';
import 'widgets_nutricion.dart';

/// Propuesta del ajuste semanal de la meta (fase N4). Solo aparece cuando la
/// tendencia del peso se aleja del ritmo elegido; tú decides.
class TarjetaAjusteSemanal extends ConsumerStatefulWidget {
  const TarjetaAjusteSemanal({super.key});

  @override
  ConsumerState<TarjetaAjusteSemanal> createState() =>
      _TarjetaAjusteSemanalState();
}

class _TarjetaAjusteSemanalState extends ConsumerState<TarjetaAjusteSemanal> {
  bool _guardando = false;

  Future<void> _decidir(PropuestaAjuste a, {required bool aceptar}) async {
    setState(() => _guardando = true);
    try {
      final perfil = await ref.read(perfilNutricionProvider.future);
      final hoy = hoyLima();
      final nuevo = aceptar
          ? aplicarAjuste(perfil, a, hoy)
          : perfil.copyWith(ajusteRevisadoEn: hoy);
      await ref.read(nutricionRepoProvider).guardarPerfil(nuevo);
      ref.invalidate(perfilNutricionProvider);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            aceptar
                ? 'Listo: tu meta cambió ${a.kcal > 0 ? '+' : ''}${a.kcal} kcal.'
                : 'Lo vuelvo a revisar la próxima semana.',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('No pude guardar. ${motivoError(e)}')),
      );
    } finally {
      if (mounted) setState(() => _guardando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final a = ref.watch(propuestaAjusteProvider).valueOrNull;
    if (a == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TarjetaNutri(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.trending_up, color: MatixColors.accent),
                const SizedBox(width: 8),
                const Text(
                  'Ajuste de la semana',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(a.texto, style: const TextStyle(fontSize: 13, height: 1.3)),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  onPressed: _guardando
                      ? null
                      : () => _decidir(a, aceptar: false),
                  child: const Text('Ahora no'),
                ),
                const SizedBox(width: 8),
                FilledButton(
                  onPressed: _guardando
                      ? null
                      : () => _decidir(a, aceptar: true),
                  child: Text(
                    '${a.kcal > 0 ? 'Subir' : 'Bajar'} ${a.kcal.abs()} kcal',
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
