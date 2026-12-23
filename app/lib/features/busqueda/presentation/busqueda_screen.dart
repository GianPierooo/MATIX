import 'package:matix/core/formatos.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:intl/intl.dart';

import '../../../core/areas_visibles.dart';
import '../../../core/comandos/fechas_es.dart' show normFecha, ahoraLima;
import '../../../theme/area_colors.dart';
import '../../../theme/matix_colors.dart';
import '../../eventos/domain/evento.dart';
import '../../eventos/presentation/nuevo_evento_screen.dart';
import '../../eventos/providers/eventos_providers.dart';
import '../../finanzas/domain/movimiento.dart';
import '../../finanzas/presentation/editor_movimiento_screen.dart';
import '../../finanzas/presentation/formato_finanzas.dart';
import '../../finanzas/providers/movimientos_providers.dart';
import '../../apuntes/domain/apunte.dart';
import '../../apuntes/presentation/editor_apunte_screen.dart';
import '../../apuntes/providers/apuntes_providers.dart';
import '../../cursos/domain/curso.dart';
import '../../proyectos/domain/proyecto.dart';
import '../../proyectos/presentation/detalle_proyecto_screen.dart';
import '../../proyectos/providers/proyectos_providers.dart';
import '../../tareas/domain/tarea.dart';
import '../../tareas/presentation/nueva_tarea_screen.dart';
import '../../tareas/providers/tareas_providers.dart';
import '../../universidad/presentation/detalle_curso_screen.dart';
import '../../universidad/providers/universidad_providers.dart';
import '../../../core/universidad_activa.dart';
import '../../../widgets/estados.dart';
import '../../../widgets/matix_personaje.dart';
import '../../../core/movimiento.dart';

/// Búsqueda global por texto sobre todo lo cargado en cliente.
/// Filtra sobre los providers cacheados — no hace queries extra a la
/// base ni al servidor.
class BusquedaScreen extends ConsumerStatefulWidget {
  const BusquedaScreen({super.key});
  @override
  ConsumerState<BusquedaScreen> createState() => _BusquedaScreenState();
}

class _BusquedaScreenState extends ConsumerState<BusquedaScreen> {
  final _ctrl = TextEditingController();
  String _q = '';

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ocultas = ref.watch(areasOcultasProvider);
    bool ver(AreaMatix a) => areaVisible(ocultas, a);
    final proyectos = ver(AreaMatix.proyectos)
        ? ref.watch(proyectosListProvider).valueOrNull ?? const <Proyecto>[]
        : const <Proyecto>[];
    final tareas = ref.watch(tareasProvider).valueOrNull ?? const <Tarea>[];
    final eventos = ref.watch(eventosProvider).valueOrNull ?? const <Evento>[];
    final movs = ver(AreaMatix.finanzas)
        ? ref.watch(movimientosListProvider).valueOrNull ?? const <Movimiento>[]
        : const <Movimiento>[];
    final apuntes = ver(AreaMatix.apuntes)
        ? ref.watch(apuntesListProvider).valueOrNull ?? const <Apunte>[]
        : const <Apunte>[];
    final cursos = ref.watch(universidadActivaProvider)
        ? ref.watch(cursosListProvider).valueOrNull ?? const <Curso>[]
        : const <Curso>[];

    // Si alguna fuente aún carga o falló, "Sin resultados" mentiría.
    final uniActiva = ref.watch(universidadActivaProvider);
    final estados = <AsyncValue<Object?>>[
      ref.watch(tareasProvider),
      ref.watch(eventosProvider),
      if (ver(AreaMatix.proyectos)) ref.watch(proyectosListProvider),
      if (ver(AreaMatix.finanzas)) ref.watch(movimientosListProvider),
      if (ver(AreaMatix.apuntes)) ref.watch(apuntesListProvider),
      if (uniActiva) ref.watch(cursosListProvider),
    ];
    final cargando = estados.any((a) => a.isLoading && !a.hasValue);
    final fallo = estados.any((a) => a.hasError && !a.hasValue);
    void reintentar() {
      ref.invalidate(tareasProvider);
      ref.invalidate(eventosProvider);
      ref.invalidate(proyectosListProvider);
      ref.invalidate(movimientosListProvider);
      ref.invalidate(apuntesListProvider);
      ref.invalidate(cursosListProvider);
    }

    final q = normFecha(_q.trim());
    bool hay(String? t) => t != null && normFecha(t).contains(q);
    final dia = DateFormat('d MMM', 'es');
    void abrir(Widget w) =>
        Navigator.of(context).push(MaterialPageRoute(builder: (_) => w));

    final grupos = q.isEmpty
        ? const <_Grupo>[]
        : <_Grupo>[
            _Grupo('TAREAS', AreaMatix.tareas, [
              for (final t in tareas)
                if (hay(t.titulo) || hay(t.nota))
                  _Res(
                    t.titulo,
                    t.completada
                        ? 'Hecha'
                        : t.venceEn == null
                        ? 'Sin fecha'
                        : fechaYHoraMatix(ahoraLima(t.venceEn!), 'd MMM', union: ' · '),
                    () => abrir(NuevaTareaScreen(tareaId: t.id)),
                  ),
            ]),
            _Grupo('EVENTOS', AreaMatix.agenda, [
              for (final e in eventos)
                if (hay(e.titulo) || hay(e.ubicacion))
                  _Res(
                    e.titulo,
                    fechaYHoraMatix(ahoraLima(e.iniciaEn), 'd MMM', union: ' · '),
                    () => abrir(NuevoEventoScreen(evento: e)),
                  ),
            ]),
            _Grupo('FINANZAS', AreaMatix.finanzas, [
              for (final m in movs)
                if (hay(m.nota) || hay(m.categoria))
                  _Res(
                    m.nota.isEmpty ? m.categoria : m.nota,
                    '${dia.format(m.fecha)} · ${montoSoles(m.monto)}',
                    () => abrir(EditorMovimientoScreen(movimientoId: m.id)),
                  ),
            ]),
            _Grupo('PROYECTOS', AreaMatix.proyectos, [
              for (final p in proyectos)
                if (hay(p.nombre) || hay(p.descripcion) || hay(p.lineaMeta))
                  _Res(
                    p.nombre,
                    p.avance == null
                        ? p.estado.label
                        : '${p.estado.label} · ${p.avance} %',
                    () => abrir(DetalleProyectoScreen(proyectoId: p.id)),
                  ),
            ]),
            _Grupo('APUNTES', AreaMatix.apuntes, [
              for (final a in apuntes)
                if (hay(a.titulo) || hay(a.contenido) || a.etiquetas.any(hay))
                  _Res(
                    a.titulo,
                    a.contenido.isEmpty ? null : a.contenido,
                    () => abrir(EditorApunteScreen(apunteId: a.id)),
                  ),
            ]),
            _Grupo('CURSOS', AreaMatix.universidad, [
              for (final c in cursos)
                if (hay(c.nombre) || hay(c.profesor))
                  _Res(
                    c.nombre,
                    c.profesor,
                    () => abrir(DetalleCursoScreen(cursoId: c.id)),
                  ),
            ]),
          ].where((g) => g.items.isNotEmpty).toList();

    return Scaffold(
      appBar: AppBar(
        title: TextField(
          controller: _ctrl,
          autofocus: true,
          decoration: const InputDecoration(
            hintText: 'Busca en todo Matix',
            border: InputBorder.none,
          ),
          style: TextStyle(fontSize: 16, color: MatixColors.text),
          onChanged: (v) => setState(() => _q = v),
        ),
        actions: [
          if (_q.isNotEmpty)
            IconButton(
              tooltip: 'Borrar búsqueda',
              icon: const Icon(Icons.close),
              onPressed: () {
                _ctrl.clear();
                setState(() => _q = '');
              },
            ),
        ],
      ),
      body: q.isEmpty
          ? const _Hint()
          : grupos.isEmpty && cargando
          ? const Esqueleto(filas: 4)
          : grupos.isEmpty && fallo
          ? EstadoError(
              texto: 'No pude buscar en todo. Revisa tu internet.',
              onReintentar: reintentar,
            )
          : grupos.isEmpty
          ? const _SinResultados()
          : _ListaPerezosa(
              filas: _escalonar([
                for (final g in grupos) ...[
                  () => _Section('${g.titulo} · ${g.items.length}'),
                  for (final r in g.items)
                    () => _Tile(
                      area: g.area,
                      titulo: r.titulo,
                      subtitulo: r.sub,
                      onTap: r.onTap,
                    ),
                ],
              ]),
            ),
    );
  }
}

/// Resultados perezosos: solo se construyen las filas que se ven.
class _ListaPerezosa extends StatelessWidget {
  const _ListaPerezosa({required this.filas});
  final List<Widget Function()> filas;

  @override
  Widget build(BuildContext context) => ListView.builder(
    padding: const EdgeInsets.fromLTRB(0, 8, 0, 24),
    itemCount: filas.length,
    itemBuilder: (_, i) => filas[i](),
  );
}

class _Grupo {
  const _Grupo(this.titulo, this.area, this.items);
  final String titulo;
  final AreaMatix area;
  final List<_Res> items;
}

class _Res {
  const _Res(this.titulo, this.sub, this.onTap);
  final String titulo;
  final String? sub;
  final VoidCallback onTap;
}

class _Tile extends StatelessWidget {
  const _Tile({
    required this.area,
    required this.titulo,
    required this.onTap,
    this.subtitulo,
  });
  final AreaMatix area;
  final String titulo;
  final String? subtitulo;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 3, 16, 3),
      child: Material(
        color: MatixColors.card,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: area.fg,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        titulo,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: MatixColors.text,
                        ),
                      ),
                      if (subtitulo != null) ...[
                        const SizedBox(height: 2),
                        Text(
                          subtitulo!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12,
                            color: MatixColors.muted,
                          ),
                        ),
                      ],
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

class _Hint extends StatelessWidget {
  const _Hint();
  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: EdgeInsets.all(32),
      child: Text(
        'Busca tareas, eventos, gastos, apuntes, proyectos y cursos.',
        textAlign: TextAlign.center,
        style: TextStyle(color: MatixColors.muted),
      ),
    ),
  );
}

/// Las primeras filas entran escalonadas; desde la novena (las que llegan
/// al desplazar) aparecen sin espera, para no sentir retraso.
List<Widget Function()> _escalonar(List<Widget Function()> filas) => [
  for (var i = 0; i < filas.length; i++)
    () => Aparecer(orden: i < 9 ? i : 0, child: filas[i]()),
];

class _SinResultados extends StatelessWidget {
  const _SinResultados();
  @override
  Widget build(BuildContext context) => const EstadoVacio(
    gesto: GestoMatix.piensa,
    texto: 'No hay coincidencias.',
    ejemplo: 'Prueba con otra palabra o una parte del nombre.',
  );
}

class _Section extends StatelessWidget {
  const _Section(this.t);
  final String t;
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(22, 16, 22, 6),
      child: Text(
        t.toUpperCase(),
        style: TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.w700,
          letterSpacing: 1.0,
          color: MatixColors.muted,
        ),
      ),
    );
  }
}
