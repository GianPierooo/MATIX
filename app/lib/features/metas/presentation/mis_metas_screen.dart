import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/movimiento.dart';
import '../../../theme/area_colors.dart';
import '../../../theme/matix_colors.dart';
import '../../../widgets/refresco_matix.dart';
import '../../../theme/matix_spacing.dart';
import '../../../widgets/estados.dart';
import '../../../widgets/matix_personaje.dart';
import '../../proyectos/providers/proyectos_providers.dart';
import '../domain/resumen_meta.dart';
import '../providers/fuentes_metas.dart';
import '../providers/metas_providers.dart';
import '../providers/porques_providers.dart';
import 'acciones_metas.dart';
import 'editor_meta_screen.dart';
import 'tarjeta_motivacion.dart';
import 'widgets_metas.dart';

/// "Mis metas" (Vida > Metas): metas propias, proyectos, habilidades y las de
/// Plata y Cuerpo en un solo lugar, con filtros y lo que pide un empujón
/// arriba.
class MisMetasScreen extends ConsumerStatefulWidget {
  const MisMetasScreen({super.key});

  @override
  ConsumerState<MisMetasScreen> createState() => _MisMetasScreenState();
}

class _MisMetasScreenState extends ConsumerState<MisMetasScreen> {
  FiltroMetas _filtro = FiltroMetas.todas;

  void _nueva() => Navigator.of(
    context,
  ).push(MaterialPageRoute(builder: (_) => const EditorMetaScreen()));

  @override
  Widget build(BuildContext context) {
    final todas = ref.watch(todasLasMetasProvider);
    final visibles = todas.metas.where((m) => _filtro.incluye(m.area)).toList();
    final enCurso = visibles.where((m) => m.estado.enCurso).toList();
    final resto = visibles.where((m) => !m.estado.enCurso).toList();
    final nCurso = todas.metas.where((m) => m.estado.enCurso).length;
    final nEmpujon = todas.metas.where((m) => m.estado.requiereAtencion).length;
    final subtitulo = [
      nCurso == 1 ? '1 en curso' : '$nCurso en curso',
      if (nEmpujon > 0)
        nEmpujon == 1
            ? '1 necesita un empujón'
            : '$nEmpujon necesitan un empujón',
    ].join(' · ');

    var orden = 0;
    Widget fila(ResumenMeta r) {
      Widget? accion;
      if (r.area == AreaMeta.general) {
        final mc = ref.watch(metaPorIdProvider(r.id));
        if (mc != null) accion = BotonAvanceRapido(mc);
      }
      return Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Aparecer(
          key: ValueKey('${r.area.name}:${r.id}'),
          orden: orden++,
          child: TarjetaMeta(meta: r, accion: accion),
        ),
      );
    }

    final vacioTotal =
        todas.metas.isEmpty && !todas.cargando && todas.areasConError.isEmpty;

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: RefrescoMatix(
          onRefresh: () async {
            ref.invalidate(metasProvider);
            ref.invalidate(porquesProvider);
            ref.invalidate(proyectosListProvider);
            ref.invalidate(resumenMetasFinanzasProvider);
            ref.invalidate(resumenMetasNutricionProvider);
            ref.invalidate(resumenMetasEjercicioProvider);
            ref.invalidate(resumenMetasSuenoProvider);
          },
          child: ListView(
            padding: EdgeInsets.fromLTRB(
              20,
              12,
              20,
              MatixLayout.scrollBottom(context),
            ),
            children: [
              Row(
                children: [
                  if (Navigator.of(context).canPop())
                    IconButton(
                      tooltip: 'Volver',
                      onPressed: () => Navigator.of(context).maybePop(),
                      icon: const Icon(Icons.chevron_left),
                    ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Mis metas',
                          style: TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.w700,
                            color: MatixColors.text,
                          ),
                        ),
                        if (todas.metas.isNotEmpty)
                          Text(
                            subtitulo,
                            style: TextStyle(
                              fontSize: 13,
                              color: nEmpujon > 0
                                  ? MatixColors.amber
                                  : MatixColors.muted,
                            ),
                          ),
                      ],
                    ),
                  ),
                  SizedBox(
                    width: 44,
                    height: 44,
                    child: IconButton.filled(
                      tooltip: 'Nueva meta',
                      style: IconButton.styleFrom(
                        backgroundColor: AreaMatix.matix.fg,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      onPressed: _nueva,
                      icon: const Icon(Icons.add, color: Colors.white),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              // Mis porqués: la motivación de hoy y, al tocarla, todos.
              const TarjetaMotivacion(),
              const SizedBox(height: 14),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    for (final f in FiltroMetas.values)
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: ChoiceChip(
                          label: Text(f.etiqueta),
                          selected: _filtro == f,
                          showCheckmark: false,
                          onSelected: (_) {
                            Tacto.ligero();
                            setState(() => _filtro = f);
                          },
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              if (todas.cargando && todas.metas.isEmpty)
                const Esqueleto(filas: 4, alto: 86, dentro: true),
              for (final a in todas.areasConError)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Text(
                    'No pude cargar las metas de ${a.etiqueta}. Desliza para '
                    'reintentar.',
                    style: TextStyle(fontSize: 13, color: MatixColors.amber),
                  ),
                ),
              if (vacioTotal)
                EstadoVacio(
                  gesto: GestoMatix.feliz,
                  texto: 'Todavía no tienes metas',
                  ejemplo:
                      'Ponte una y yo te ayudo a llevar el ritmo: leer 12 '
                      'libros, ir al gimnasio 3 veces por semana o terminar '
                      'ese curso.',
                  accion: 'Ponerme una meta',
                  onAccion: _nueva,
                )
              else if (visibles.isEmpty && !todas.cargando)
                Padding(
                  padding: const EdgeInsets.only(top: 24),
                  child: Text(
                    'Nada en ${_filtro.etiqueta} por ahora.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: MatixColors.muted),
                  ),
                ),
              ...enCurso.map(fila),
              if (resto.isNotEmpty) ...[
                Padding(
                  padding: const EdgeInsets.only(top: 10, bottom: 10),
                  child: Text(
                    'Cumplidas y en pausa',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: MatixColors.muted,
                    ),
                  ),
                ),
                ...resto.map(fila),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
