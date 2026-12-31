import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/comandos/fechas_es.dart' show ahoraLima;
import '../../../core/movimiento.dart';
import '../../../theme/area_colors.dart';
import '../../cuerpo/presentation/piezas_cuerpo.dart';
import '../../ejercicio/providers/ejercicio_providers.dart';
import '../domain/perfil.dart';
import '../domain/recomendar_comida.dart';
import '../domain/registro.dart';
import '../providers/nutricion_providers.dart';
import 'acciones_nutricion.dart';

/// "Qué como ahora": una comida concreta, con sus porciones y lo que aporta.
/// Se registra con un toque; "Dame otra" pasa a la siguiente y se recuerda.
class SugerenciaComida extends ConsumerStatefulWidget {
  const SugerenciaComida({super.key});

  @override
  ConsumerState<SugerenciaComida> createState() => _SugerenciaComidaState();
}

class _SugerenciaComidaState extends ConsumerState<SugerenciaComida> {
  /// El momento que elegiste (null: el que toca por la hora).
  Momento? _elegido;
  bool _guardando = false;

  Future<void> _loComi(Recomendacion r, DateTime hoy) async {
    setState(() => _guardando = true);
    final ok = await comerSugerencia(context, ref, r, hoy);
    if (!mounted) return;
    setState(() {
      _guardando = false;
      if (ok) _elegido = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final hoy = hoyLima();
    final catalogo = ref.watch(catalogoNutricionProvider).valueOrNull;
    final dia = ref.watch(resumenDiaProvider(hoy)).valueOrNull;
    // Sin catálogo o sin el día no hay de dónde sacar cifras: no se inventa.
    if (catalogo == null || dia == null) return const SizedBox.shrink();
    final metas =
        ref.watch(metasDeHoyProvider).valueOrNull ?? MetasNutricion.porDefecto;
    final entreno = ref.watch(entrenoDeHoyProvider).valueOrNull?.hecho ?? false;
    final entrenara =
        !entreno &&
        (ref.watch(propuestaHoyProvider).valueOrNull?.propuesta.entrena ??
            false);
    final registradas = {for (final r in dia.registros) r.comida};
    final momento =
        _elegido ??
        momentoAhora(
          ahora: ahoraLima(),
          registradas: registradas,
          entreno: entreno,
          entrenara: entrenara,
        );
    final recientes = <RegistroComida>[
      ...dia.registros,
      for (var i = 1; i <= 2; i++)
        ...?ref
            .watch(resumenDiaProvider(hoy.subtract(Duration(days: i))))
            .valueOrNull
            ?.registros,
    ];
    final r = momento == null
        ? null
        : recomendar(
            momento: momento,
            catalogo: catalogo,
            metas: metas,
            comido: dia.total,
            gustos: ref.watch(gustosComidaProvider).valueOrNull ?? const {},
            recientes: recientes,
            pasadas: ref.watch(pasadasHoyProvider((hoy, momento))),
            entreno: entreno,
          ).firstOrNull;
    if (momento != null && r == null) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AnimatedSwitcher(
          duration: duracionMov(context, MovMatix.media),
          child: r == null
              ? HeroeCuerpo(
                  key: const ValueKey('nada'),
                  colores: heroeCalma,
                  antetitulo: 'Tu comida de hoy',
                  titulo: 'Por ahora, listo',
                  motivo: ahoraLima().hour < 4
                      ? 'Es hora de dormir. En la mañana te digo qué '
                            'desayunar.'
                      : 'Ya anotaste lo de esta hora. Si te quedó hambre, '
                            'elige abajo.',
                )
              : _tarjeta(r, hoy),
        ),
        const SizedBox(height: 12),
        FilaPildoras(
          children: [
            for (final m in Momento.values)
              PildoraAjuste(
                m.etiqueta,
                activa: m == momento,
                color: AreaMatix.nutricion.fg,
                onTap: () => setState(() => _elegido = m),
              ),
          ],
        ),
      ],
    );
  }

  Widget _tarjeta(Recomendacion r, DateTime hoy) {
    final m = r.macros;
    Widget cifra(String n, String t) => Text.rich(
      TextSpan(
        children: [
          TextSpan(
            text: n,
            style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w800),
          ),
          TextSpan(text: ' $t', style: const TextStyle(fontSize: 14)),
        ],
      ),
      style: const TextStyle(color: Colors.white),
    );
    return HeroeCuerpo(
      key: ValueKey(r.combo.clave),
      colores: heroeComida,
      antetitulo: r.momento.comida == Comida.snack
          ? r.momento.etiqueta
          : 'Para ${r.momento.para}',
      titulo: r.combo.titulo,
      motivo: '${r.detalle}.',
      children: [
        const SizedBox(height: 12),
        Wrap(
          spacing: 18,
          runSpacing: 4,
          children: [
            cifra('${m.kcal.round()}', 'kcal'),
            cifra('${m.proteina.round()} g', 'de proteína'),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          r.porQue,
          style: const TextStyle(
            fontSize: 14,
            height: 1.35,
            color: Color(0xD9FFFFFF),
          ),
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              child: BotonHeroe(
                'Lo comí',
                onTap: _guardando ? null : () => _loComi(r, hoy),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: BotonHeroe(
                'Dame otra',
                principal: false,
                onTap: _guardando
                    ? null
                    : () {
                        Tacto.ligero();
                        pasarSugerencia(ref, r, hoy);
                      },
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
      ],
    );
  }
}
