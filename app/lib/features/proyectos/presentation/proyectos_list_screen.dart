import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../theme/area_colors.dart';
import '../../../theme/matix_colors.dart';
import '../../../theme/matix_spacing.dart';
import '../../../widgets/estados.dart';
import '../../tareas/domain/tarea.dart';
import '../../tareas/providers/tareas_providers.dart';
import '../domain/proyecto.dart';
import '../providers/proyectos_providers.dart';
import 'detalle_proyecto_screen.dart';
import 'nuevo_proyecto_screen.dart';
import '../../../widgets/refresco_matix.dart';
import '../../../core/movimiento.dart';
import '../../../widgets/animados.dart';

/// Proyectos (rediseño): los 3 activos con su meta, avance y SIGUIENTE; las
/// skills aparte; en pausa y terminados plegados en dos filas.
class ProyectosListScreen extends ConsumerWidget {
  const ProyectosListScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lista = ref.watch(proyectosListProvider);
    final tareas = ref.watch(tareasProvider).valueOrNull ?? const <Tarea>[];

    return Scaffold(
      appBar: AppBar(
        title: const Text('Proyectos'),
        actions: [
          IconButton(
            tooltip: 'Nuevo proyecto',
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const NuevoProyectoScreen()),
            ),
            icon: const Icon(Icons.add),
          ),
        ],
      ),
      body: lista.when(
        loading: () => const Esqueleto(filas: 3, alto: 96),
        error: (_, _) => EstadoError(
          texto: 'No pude cargar tus proyectos.',
          onReintentar: () => ref.invalidate(proyectosListProvider),
        ),
        data: (proyectos) {
          final activos =
              proyectos.where((p) => p.esActivo && !p.esSkill).toList()..sort(
                (a, b) => (a.prioridad ?? 99).compareTo(b.prioridad ?? 99),
              );
          final skills =
              proyectos.where((p) => p.esActivo && p.esSkill).toList()
                ..sort((a, b) => a.nombre.compareTo(b.nombre));
          final pausa = proyectos
              .where((p) => p.estado == EstadoProyecto.aparcado)
              .toList();
          final terminados = proyectos
              .where((p) => p.estado == EstadoProyecto.terminado)
              .toList();
          String? siguiente(Proyecto p) {
            final id = p.tareaSiguienteId;
            if (id == null) return null;
            for (final t in tareas) {
              if (t.id == id) return t.titulo;
            }
            return null;
          }

          return RefrescoMatix(
            onRefresh: () async => ref.invalidate(proyectosListProvider),
            child: ListView(
              padding: EdgeInsets.fromLTRB(
                20,
                4,
                20,
                MatixLayout.bottomNavGuard(context),
              ),
              children: [
                Align(
                  alignment: Alignment.centerRight,
                  child: Text(
                    '${activos.length} de 3 activos',
                    style: TextStyle(fontSize: 13, color: MatixColors.muted),
                  ),
                ),
                const SizedBox(height: 8),
                if (activos.isEmpty)
                  SizedBox(
                    height: 220,
                    child: EstadoVacio(
                      texto: 'Aún no tienes proyectos activos.',
                      ejemplo: 'Puedes tener hasta 3 a la vez.',
                      accion: 'Nuevo proyecto',
                      onAccion: () => Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => const NuevoProyectoScreen(),
                        ),
                      ),
                    ),
                  ),
                for (final (i, p) in activos.indexed)
                  Aparecer(
                    key: ValueKey(p.id),
                    orden: i,
                    child: TarjetaProyecto(
                      proyecto: p,
                      siguiente: siguiente(p),
                    ),
                  ),
                if (skills.isNotEmpty) ...[
                  const _Titulo('HABILIDADES'),
                  for (final p in skills)
                    TarjetaProyecto(proyecto: p, siguiente: siguiente(p)),
                ],
                if (pausa.isNotEmpty || terminados.isNotEmpty) ...[
                  const _Titulo('EN PAUSA Y TERMINADOS'),
                  Container(
                    decoration: BoxDecoration(
                      color: MatixColors.card,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: MatixColors.hairline),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: Column(
                      children: [
                        _FilaGrupo(
                          'En pausa',
                          pausa,
                          'Nada en pausa por ahora.',
                        ),
                        Divider(height: 1, color: MatixColors.hairline),
                        _FilaGrupo(
                          'Terminados',
                          terminados,
                          'Aún no terminas ninguno.',
                        ),
                      ],
                    ),
                  ),
                ],
                if (activos.length >= 3)
                  Padding(
                    padding: const EdgeInsets.only(top: 14),
                    child: Text(
                      'Para empezar otro, pausa o termina uno de los 3.',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 13, color: MatixColors.muted),
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _Titulo extends StatelessWidget {
  const _Titulo(this.t);
  final String t;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 12, bottom: 8),
    child: Text(
      t,
      style: TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w600,
        letterSpacing: 0.6,
        color: MatixColors.muted,
      ),
    ),
  );
}

/// "Meta: línea de meta · 20 dic".
String? textoMeta(Proyecto p) {
  final f = p.fechaMeta == null
      ? null
      : DateFormat('d MMM', 'es').format(p.fechaMeta!);
  final partes = [?p.lineaMeta, ?f];
  return partes.isEmpty ? null : partes.join(' · ');
}

class TarjetaProyecto extends StatelessWidget {
  const TarjetaProyecto({super.key, required this.proyecto, this.siguiente});
  final Proyecto proyecto;
  final String? siguiente;

  @override
  Widget build(BuildContext context) {
    final p = proyecto;
    final naranja = AreaMatix.proyectos.fg;
    final quieto = p.diasQuieto >= 14;
    final tagBg = quieto
        ? (p.enRiesgo
              ? MatixColors.amber.withValues(alpha: 0.16)
              : MatixColors.hairline)
        : MatixColors.green.withValues(alpha: 0.14);
    final tagFg = quieto
        ? (p.enRiesgo ? MatixColors.amber : MatixColors.muted)
        : MatixColors.green;
    final meta = textoMeta(p);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Material(
        color: MatixColors.card,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: MatixColors.hairline),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () => Navigator.of(context).push(
            rutaDesdeTarjeta<void>(
              context,
              DetalleProyectoScreen(proyectoId: p.id),
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        p.nombre,
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: MatixColors.text,
                        ),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: tagBg,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        p.etiquetaEstado,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: tagFg,
                        ),
                      ),
                    ),
                  ],
                ),
                if (meta != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    'Meta: $meta',
                    style: TextStyle(fontSize: 13, color: MatixColors.muted),
                  ),
                ],
                if (p.avance != null) ...[
                  const SizedBox(height: 10),
                  BarraAnimada(
                    valor: p.avance! / 100,
                    alto: 6,
                    color: naranja,
                    fondo: AreaMatix.proyectos.bg,
                  ),
                ],
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: AreaMatix.proyectos.bg,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(
                    children: [
                      Text(
                        'SIGUIENTE',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: naranja,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          siguiente ?? 'Definir qué sigue',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 14,
                            color: siguiente == null
                                ? MatixColors.muted
                                : MatixColors.text,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _FilaGrupo extends StatelessWidget {
  const _FilaGrupo(this.titulo, this.lista, this.vacio);
  final String titulo;
  final List<Proyecto> lista;
  final String vacio;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: () => Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) =>
            _ListaSimple(titulo: titulo, lista: lista, vacio: vacio),
      ),
    ),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Row(
        children: [
          Expanded(
            child: Text(
              titulo,
              style: TextStyle(fontSize: 15, color: MatixColors.text),
            ),
          ),
          Text(
            '${lista.length}',
            style: TextStyle(fontSize: 14, color: MatixColors.muted),
          ),
          const SizedBox(width: 6),
          Icon(Icons.chevron_right, color: MatixColors.muted),
        ],
      ),
    ),
  );
}

class _ListaSimple extends StatelessWidget {
  const _ListaSimple({
    required this.titulo,
    required this.lista,
    required this.vacio,
  });
  final String titulo;
  final List<Proyecto> lista;
  final String vacio;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(titulo)),
    body: lista.isEmpty
        ? EstadoVacio(texto: vacio)
        : ListView(
            padding: const EdgeInsets.all(16),
            children: [
              for (final p in lista)
                Card(
                  child: ListTile(
                    title: Text(p.nombre),
                    subtitle: textoMeta(p) == null ? null : Text(textoMeta(p)!),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => DetalleProyectoScreen(proyectoId: p.id),
                      ),
                    ),
                  ),
                ),
            ],
          ),
  );
}
