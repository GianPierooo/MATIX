import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../theme/matix_colors.dart';
import '../../../theme/matix_spacing.dart';
import '../../../widgets/matix_personaje.dart';
import '../domain/resumen_meta.dart';
import '../providers/fuentes_metas.dart';
import '../providers/metas_providers.dart';
import 'acciones_metas.dart';
import 'editor_meta_screen.dart';
import 'widgets_metas.dart';

/// "Mis metas" (dentro de Vida): junta las metas generales, las de Finanzas y
/// las de Nutrición, con las que necesitan atención arriba.
class MisMetasScreen extends ConsumerWidget {
  const MisMetasScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final todas = ref.watch(todasLasMetasProvider);
    final generales = ref.watch(metasProvider);
    final atencion = todas.metas
        .where((m) => m.estado.requiereAtencion)
        .toList();
    final enMarcha = todas.metas
        .where(
          (m) =>
              !m.estado.requiereAtencion &&
              m.estado != EstadoAvanceMeta.cumplida &&
              m.estado != EstadoAvanceMeta.pausada,
        )
        .toList();
    final resto = todas.metas
        .where(
          (m) =>
              m.estado == EstadoAvanceMeta.cumplida ||
              m.estado == EstadoAvanceMeta.pausada,
        )
        .toList();

    Widget fila(ResumenMeta r) {
      Widget? accion;
      if (r.area == AreaMeta.general) {
        final mc = ref.watch(metaPorIdProvider(r.id));
        if (mc != null) accion = BotonAvanceRapido(mc);
      }
      return Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: TarjetaMeta(meta: r, accion: accion),
      );
    }

    Widget seccion(String t) => Padding(
      padding: const EdgeInsets.only(top: 8, bottom: 10),
      child: Text(
        t,
        style: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.2,
          color: MatixColors.muted,
        ),
      ),
    );

    final vacio =
        todas.metas.isEmpty && !todas.cargando && todas.areasConError.isEmpty;

    return Scaffold(
      appBar: AppBar(title: const Text('Mis metas')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => Navigator.of(
          context,
        ).push(MaterialPageRoute(builder: (_) => const EditorMetaScreen())),
        icon: const Icon(Icons.add),
        label: const Text('Nueva meta'),
      ),
      body: RefreshIndicator(
        onRefresh: () async {
          ref.invalidate(metasProvider);
          ref.invalidate(resumenMetasFinanzasProvider);
          ref.invalidate(resumenMetasNutricionProvider);
          ref.invalidate(resumenMetasEjercicioProvider);
          ref.invalidate(resumenMetasSuenoProvider);
        },
        child: ListView(
          padding: EdgeInsets.fromLTRB(
            20,
            8,
            20,
            MatixLayout.scrollBottom(context) + 72,
          ),
          children: [
            if (todas.cargando && todas.metas.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 24),
                child: LinearProgressIndicator(
                  minHeight: 3,
                  color: MatixColors.accent,
                  backgroundColor: MatixColors.hairline,
                ),
              ),
            for (final a in todas.areasConError)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Text(
                  a == AreaMeta.general
                      ? 'No pude cargar tus metas. Desliza para reintentar.'
                      : 'No pude cargar las metas de ${a.etiqueta}.',
                  style: TextStyle(fontSize: 13, color: MatixColors.amber),
                ),
              ),
            if (vacio) const _Vacio(),
            if (atencion.isNotEmpty) ...[
              seccion('NECESITAN UN EMPUJÓN'),
              ...atencion.map(fila),
            ],
            if (enMarcha.isNotEmpty) ...[
              seccion('EN MARCHA'),
              ...enMarcha.map(fila),
            ],
            if (resto.isNotEmpty) ...[
              seccion('CUMPLIDAS Y EN PAUSA'),
              ...resto.map(fila),
            ],
            if (generales.hasValue && generales.value!.isEmpty && !vacio)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  'Ponte una meta propia: un hábito, un número o algo por '
                  'terminar.',
                  style: TextStyle(fontSize: 13, color: MatixColors.muted),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _Vacio extends StatelessWidget {
  const _Vacio();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 40),
      child: Column(
        children: [
          const MatixPersonaje(gesto: GestoMatix.feliz, size: 88),
          const SizedBox(height: 16),
          Text(
            'Todavía no tienes metas',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w700,
              color: MatixColors.text,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Ponte una y yo te ayudo a llevar el ritmo: leer 12 libros, ir al '
            'gimnasio 3 veces por semana o terminar ese curso.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 14, color: MatixColors.muted),
          ),
        ],
      ),
    );
  }
}
