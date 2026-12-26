import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/sonido/ambientes.dart';
import '../../../core/sonido/sonido_matix.dart';
import '../../../theme/matix_colors.dart';

/// Ajustes > Sonidos (docs/Sonidos.md): interruptor general, efectos,
/// volumen propio, estilo con "Escuchar" y los ambientes, que solo suenan
/// cuando los inicias tú.
class SonidosScreen extends ConsumerWidget {
  const SonidosScreen({super.key});

  static const _nombres = {
    EfectoMatix.aparicion: 'Aparece Matix',
    EfectoMatix.guardado: 'Guardado',
    EfectoMatix.completado: 'Tarea completada',
    EfectoMatix.meta: 'Meta cumplida',
    EfectoMatix.error: 'Algo no salió',
    EfectoMatix.borrar: 'Borrado',
    EfectoMatix.dictadoInicio: 'Empiezas a dictar',
    EfectoMatix.dictadoFin: 'Terminas de dictar',
    EfectoMatix.conteo: 'Cuenta del entreno',
    EfectoMatix.finDescanso: 'Fin del descanso',
  };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final a = ref.watch(ajustesSonidoProvider);
    final n = ref.read(ajustesSonidoProvider.notifier);
    final sonido = ref.read(sonidoMatixProvider);
    final amb = ref.watch(ambienteProvider);
    final apagado = !a.activo;

    return Scaffold(
      appBar: AppBar(title: const Text('Sonidos')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Sonidos de Matix'),
            subtitle: const Text('Apágalo y Matix queda en silencio total'),
            value: a.activo,
            onChanged: (v) {
              n.cambiar(a.copyWith(activo: v));
              if (!v) ref.read(ambienteProvider.notifier).detener();
            },
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Efectos'),
            subtitle: const Text(
              'Al guardar, completar, borrar y celebrar. Respetan el modo '
              'silencio y no cortan tu música.',
            ),
            value: a.efectos,
            onChanged: apagado
                ? null
                : (v) => n.cambiar(a.copyWith(efectos: v)),
          ),
          const SizedBox(height: 8),
          Text('Volumen', style: Theme.of(context).textTheme.titleMedium),
          Slider(
            value: a.volumen,
            divisions: 20,
            label: '${(a.volumen * 100).round()} %',
            onChanged: apagado
                ? null
                : (v) => n.cambiar(a.copyWith(volumen: v)),
            onChangeEnd: (v) {
              sonido.escuchar(EfectoMatix.guardado);
            },
          ),
          const SizedBox(height: 16),
          Text('Estilo', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 4),
          RadioGroup<EstiloSonido>(
            groupValue: a.estilo,
            onChanged: (e) {
              if (e == null) return;
              n.cambiar(a.copyWith(estilo: e));
            },
            child: Column(
              children: [
                for (final e in EstiloSonido.values)
                  RadioListTile<EstiloSonido>(
                    contentPadding: EdgeInsets.zero,
                    value: e,
                    title: Text(e.titulo),
                    subtitle: Text(e.detalle),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Text('Escuchar', style: Theme.of(context).textTheme.titleMedium),
          Text(
            'Cómo suena cada uno con el estilo elegido.',
            style: TextStyle(fontSize: 13, color: MatixColors.muted),
          ),
          for (final e in EfectoMatix.values)
            ListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              title: Text(_nombres[e] ?? e.clave),
              trailing: IconButton(
                tooltip: 'Escuchar ${_nombres[e] ?? e.clave}',
                icon: const Icon(Icons.play_arrow_rounded),
                onPressed: apagado ? null : () => sonido.escuchar(e),
              ),
            ),
          const SizedBox(height: 16),
          Text('Ambientes', style: Theme.of(context).textTheme.titleMedium),
          Text(
            'Suenan hasta que se acabe el tiempo, con una bajada suave al '
            'final, y siguen con la pantalla bloqueada. Al iniciar uno se '
            'pausa tu música. Si entra una llamada se pausan; si se '
            'desconectan los audífonos, se detienen.',
            style: TextStyle(fontSize: 13, color: MatixColors.muted),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            children: [
              for (final t in Temporizador.values)
                ChoiceChip(
                  label: Text(t.titulo),
                  selected: amb.temporizador == t,
                  onSelected: apagado
                      ? null
                      : (_) => ref
                            .read(ambienteProvider.notifier)
                            .cambiarTemporizador(t),
                ),
            ],
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Para dormir'),
            subtitle: const Text(
              'En la primera media hora se vuelve más oscuro y más bajo, '
              'poco a poco.',
            ),
            value: amb.paraDormir,
            onChanged: apagado
                ? null
                : (v) =>
                      ref.read(ambienteProvider.notifier).cambiarParaDormir(v),
          ),
          Slider(
            value: a.volumenAmbiente,
            divisions: 20,
            label: 'Ambiente ${(a.volumenAmbiente * 100).round()} %',
            onChanged: apagado
                ? null
                : (v) => n.cambiar(a.copyWith(volumenAmbiente: v)),
          ),
          for (final am in AmbienteMatix.values)
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(am.titulo),
              subtitle: Text(
                amb.ambiente == am && amb.enPausa ? 'En pausa' : am.detalle,
              ),
              trailing: IconButton(
                tooltip: amb.ambiente == am
                    ? 'Detener ${am.titulo}'
                    : 'Iniciar ${am.titulo}',
                icon: Icon(
                  amb.ambiente == am
                      ? Icons.stop_circle_outlined
                      : Icons.play_circle_outline,
                ),
                onPressed: apagado
                    ? null
                    : () {
                        final c = ref.read(ambienteProvider.notifier);
                        amb.ambiente == am
                            ? c.detener(fundido: const Duration(seconds: 2))
                            : c.iniciar(am);
                      },
              ),
            ),
        ],
      ),
    );
  }
}
