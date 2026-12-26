import 'package:matix/core/formatos.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/areas_visibles.dart';
import '../../../core/comandos/fechas_es.dart' show ahoraLima;
import '../../../core/movimiento.dart';
import '../../../core/universidad_activa.dart';
import '../../../theme/area_colors.dart';
import '../../../theme/matix_colors.dart';
import '../../../widgets/estados.dart';
import '../../../widgets/matix_personaje.dart';
import '../../apuntes/domain/apunte.dart';
import '../../apuntes/presentation/editor_apunte_screen.dart';
import '../../apuntes/providers/apuntes_providers.dart';
import '../../cursos/domain/curso.dart';
import '../../ejercicio/domain/sesion.dart';
import '../../ejercicio/presentation/historial_screen.dart';
import '../../ejercicio/providers/ejercicio_providers.dart';
import '../../eventos/domain/evento.dart';
import '../../eventos/presentation/nuevo_evento_screen.dart';
import '../../eventos/providers/eventos_providers.dart';
import '../../finanzas/domain/deudas.dart';
import '../../finanzas/domain/movimiento.dart';
import '../../finanzas/domain/planificacion.dart';
import '../../finanzas/presentation/deudas_screen.dart';
import '../../finanzas/presentation/editor_movimiento_screen.dart';
import '../../finanzas/presentation/formato_finanzas.dart';
import '../../finanzas/presentation/programados_screen.dart';
import '../../finanzas/providers/movimientos_providers.dart';
import '../../metas/domain/meta.dart';
import '../../metas/domain/motivacion.dart';
import '../../metas/presentation/detalle_meta_screen.dart';
import '../../metas/presentation/mis_porques_screen.dart';
import '../../metas/providers/metas_providers.dart';
import '../../metas/providers/porques_providers.dart';
import '../../nutricion/domain/registro.dart';
import '../../nutricion/presentation/nutricion_screen.dart';
import '../../nutricion/providers/nutricion_providers.dart';
import '../../proyectos/domain/proyecto.dart';
import '../../proyectos/presentation/detalle_proyecto_screen.dart';
import '../../proyectos/providers/proyectos_providers.dart';
import '../../tareas/domain/tarea.dart';
import '../../tareas/presentation/nueva_tarea_screen.dart';
import '../../tareas/providers/tareas_providers.dart';
import '../../universidad/presentation/detalle_curso_screen.dart';
import '../../universidad/providers/universidad_providers.dart';
import '../domain/buscador.dart';
import '../domain/item_busqueda.dart';

/// Búsqueda global sobre todo lo cargado en el teléfono (sin consultas
/// extra a la base y sin IA). El buscador está en `domain/buscador.dart`:
/// palabras en cualquier orden, sin tildes, singular o plural, con un
/// error de tecleo, y filtros escritos normal ("tareas vencidas", "gastos
/// de más de 50 en diciembre", "eventos de mañana").
class BusquedaScreen extends ConsumerStatefulWidget {
  const BusquedaScreen({super.key});
  @override
  ConsumerState<BusquedaScreen> createState() => _BusquedaScreenState();
}

/// Las búsquedas recientes viven solo en el teléfono.
const kBusquedasRecientes = 'matix.busquedas_recientes';
const _maxRecientes = 8;

class _BusquedaScreenState extends ConsumerState<BusquedaScreen> {
  final _ctrl = TextEditingController();
  String _q = '';
  final _filtro = <TipoBusqueda>{};
  List<String> _recientes = const [];

  // El índice se arma una vez por cada cambio de datos, no por tecla.
  List<Object?> _fuentes = const [];
  IndiceBusqueda? _indice;
  Map<String, _Destino> _destinos = const {};

  @override
  void initState() {
    super.initState();
    _cargarRecientes();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _cargarRecientes() async {
    try {
      final p = await SharedPreferences.getInstance();
      final r = p.getStringList(kBusquedasRecientes) ?? const [];
      if (mounted) setState(() => _recientes = r);
    } catch (_) {
      // Sin preferencias no hay recientes; la búsqueda sigue igual.
    }
  }

  Future<void> _guardarReciente() async {
    final t = _q.trim();
    if (t.length < 2) return;
    final r = [
      t,
      ..._recientes.where((x) => x.toLowerCase() != t.toLowerCase()),
    ].take(_maxRecientes).toList();
    setState(() => _recientes = r);
    try {
      final p = await SharedPreferences.getInstance();
      await p.setStringList(kBusquedasRecientes, r);
    } catch (_) {
      // Si no se guarda, vale hasta cerrar la pantalla.
    }
  }

  Future<void> _borrarRecientes() async {
    setState(() => _recientes = const []);
    try {
      final p = await SharedPreferences.getInstance();
      await p.remove(kBusquedasRecientes);
    } catch (_) {}
  }

  void _poner(String t) {
    _ctrl.text = t;
    _ctrl.selection = TextSelection.collapsed(offset: t.length);
    setState(() => _q = t);
  }

  void _abrir(Widget w) {
    _guardarReciente();
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => w));
  }

  @override
  Widget build(BuildContext context) {
    final ocultas = ref.watch(areasOcultasProvider);
    bool ver(AreaMatix a) => areaVisible(ocultas, a);
    final uni = ref.watch(universidadActivaProvider);

    // Fuentes: solo las áreas que se ven.
    final tareas = ref.watch(tareasProvider);
    final eventos = ref.watch(eventosProvider);
    final proyectos = ver(AreaMatix.proyectos)
        ? ref.watch(proyectosListProvider)
        : null;
    final finanzas = ver(AreaMatix.finanzas);
    final movs = finanzas ? ref.watch(movimientosListProvider) : null;
    final programados = finanzas ? ref.watch(programadosProvider) : null;
    final deudas = finanzas ? ref.watch(deudasProvider) : null;
    final apuntes = ver(AreaMatix.apuntes)
        ? ref.watch(apuntesListProvider)
        : null;
    final cursos = uni ? ref.watch(cursosListProvider) : null;
    final metas = ref.watch(metasProvider);
    final porques = ref.watch(porquesProvider);
    final comidas = ver(AreaMatix.nutricion)
        ? ref.watch(historialNutricionProvider)
        : null;
    final entrenos = ref.watch(sesionesProvider);

    // Lo principal decide "cargando" o "falló"; las áreas extra suman cuando
    // llegan, sin bloquear.
    final principales = <AsyncValue<Object?>?>[
      tareas,
      eventos,
      proyectos,
      movs,
      apuntes,
      cursos,
    ].whereType<AsyncValue<Object?>>();
    final cargando = principales.any((a) => a.isLoading && !a.hasValue);
    final fallo = principales.any((a) => a.hasError && !a.hasValue);
    void reintentar() {
      ref.invalidate(tareasProvider);
      ref.invalidate(eventosProvider);
      ref.invalidate(proyectosListProvider);
      ref.invalidate(movimientosListProvider);
      ref.invalidate(apuntesListProvider);
      ref.invalidate(cursosListProvider);
    }

    final fuentes = <Object?>[
      tareas.valueOrNull,
      eventos.valueOrNull,
      proyectos?.valueOrNull,
      movs?.valueOrNull,
      programados?.valueOrNull,
      deudas?.valueOrNull,
      apuntes?.valueOrNull,
      cursos?.valueOrNull,
      metas.valueOrNull,
      porques.valueOrNull,
      comidas?.valueOrNull,
      entrenos.valueOrNull,
    ];
    if (_indice == null || !_mismas(fuentes, _fuentes)) {
      _fuentes = fuentes;
      final destinos = <String, _Destino>{};
      final items = <ItemBusqueda>[];
      void add(ItemBusqueda it, String? sub, _Abrir abrir) {
        final clave = '${it.tipo.name}:${it.id}';
        items.add(
          ItemBusqueda(
            id: clave,
            tipo: it.tipo,
            titulo: it.titulo,
            extras: it.extras,
            fecha: it.fecha,
            monto: it.monto,
            hecho: it.hecho,
            ingreso: it.ingreso,
          ),
        );
        destinos[clave] = _Destino(sub, abrir);
      }

      _llenar(
        add,
        tareas: tareas.valueOrNull,
        eventos: eventos.valueOrNull,
        proyectos: proyectos?.valueOrNull,
        movs: movs?.valueOrNull,
        programados: programados?.valueOrNull,
        deudas: deudas?.valueOrNull,
        apuntes: apuntes?.valueOrNull,
        cursos: cursos?.valueOrNull,
        metas: metas.valueOrNull,
        porques: porques.valueOrNull,
        comidas: comidas?.valueOrNull,
        entrenos: entrenos.valueOrNull,
      );
      _indice = IndiceBusqueda(items);
      _destinos = destinos;
    }

    final escrito = _q.trim();
    final r = escrito.isEmpty
        ? null
        : _indice!.buscar(escrito, DateTime.now(), soloTipos: _filtro);
    // Los chips cuentan sin el filtro tocado, para poder cambiar de área.
    final sinFiltro = r == null
        ? null
        : _filtro.isEmpty
        ? r
        : _indice!.buscar(escrito, DateTime.now());
    final conteo = <TipoBusqueda, int>{};
    for (final e in sinFiltro?.resultados ?? const <Encontrado>[]) {
      conteo[e.item.tipo] = (conteo[e.item.tipo] ?? 0) + 1;
    }
    final resultados = r?.resultados ?? const <Encontrado>[];

    return Scaffold(
      appBar: AppBar(
        title: TextField(
          controller: _ctrl,
          autofocus: true,
          textInputAction: TextInputAction.search,
          decoration: const InputDecoration(
            hintText: 'Busca en todo Matix',
            border: InputBorder.none,
          ),
          style: TextStyle(fontSize: 16, color: MatixColors.text),
          onChanged: (v) => setState(() => _q = v),
          onSubmitted: (_) => _guardarReciente(),
        ),
        actions: [
          if (_q.isNotEmpty)
            IconButton(
              tooltip: 'Borrar búsqueda',
              icon: const Icon(Icons.close),
              onPressed: () {
                _ctrl.clear();
                setState(() {
                  _q = '';
                  _filtro.clear();
                });
              },
            ),
        ],
      ),
      body: escrito.isEmpty
          ? _Inicio(
              recientes: _recientes,
              onElegir: _poner,
              onBorrar: _borrarRecientes,
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (conteo.isNotEmpty)
                  _Chips(
                    conteo: conteo,
                    elegidos: _filtro,
                    onCambio: (t) => setState(
                      () => _filtro.contains(t)
                          ? _filtro.remove(t)
                          : _filtro.add(t),
                    ),
                  ),
                Expanded(
                  child: resultados.isEmpty && cargando
                      ? const Esqueleto(filas: 4)
                      : resultados.isEmpty && fallo
                      ? EstadoError(
                          texto: 'No pude buscar en todo. Revisa tu internet.',
                          onReintentar: reintentar,
                        )
                      : resultados.isEmpty
                      ? _SinResultados(
                          texto: escrito,
                          quisisteDecir: r?.quisisteDecir,
                          onSugerencia: _poner,
                          onCrearTarea: () =>
                              _abrir(NuevaTareaScreen(tituloInicial: escrito)),
                        )
                      : _ListaPerezosa(
                          filas: _escalonar([
                            if (r?.total != null)
                              () => _Total(
                                total: r!.total!,
                                cuantos: resultados.length,
                              ),
                            () => _Section(_resumen(resultados.length)),
                            for (final e in resultados)
                              () => _Tile(
                                area: _areaDe(e.item.tipo),
                                titulo: e.item.titulo,
                                subtitulo: _subtitulo(e),
                                onTap: () {
                                  _guardarReciente();
                                  _destinos[e.item.id]!.abrir(context, ref);
                                },
                              ),
                          ]),
                        ),
                ),
              ],
            ),
    );
  }

  String _subtitulo(Encontrado e) {
    final d = _destinos[e.item.id];
    final partes = [
      e.item.tipo.singular,
      if (d?.sub != null && d!.sub!.isNotEmpty) d.sub!,
      if (e.repeticiones > 1) 'se repite',
    ];
    return partes.join(' · ');
  }
}

/// "¿Cuánto gasté…?": el total de los gastos encontrados, arriba.
class _Total extends StatelessWidget {
  const _Total({required this.total, required this.cuantos});
  final double total;
  final int cuantos;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: AreaMatix.finanzas.fg.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Gastaste',
              style: TextStyle(fontSize: 13, color: MatixColors.muted),
            ),
            const SizedBox(height: 2),
            Text(
              montoSoles(total),
              style: TextStyle(
                fontSize: 26,
                fontWeight: FontWeight.w700,
                color: MatixColors.text,
              ),
            ),
            Text(
              cuantos == 1 ? 'en 1 gasto' : 'en $cuantos gastos',
              style: TextStyle(fontSize: 12, color: MatixColors.muted),
            ),
          ],
        ),
      ),
    );
  }
}

String _resumen(int n) => n == 1 ? '1 resultado' : '$n resultados';

bool _mismas(List<Object?> a, List<Object?> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (!identical(a[i], b[i])) return false;
  }
  return true;
}

AreaMatix _areaDe(TipoBusqueda t) => switch (t) {
  TipoBusqueda.tarea => AreaMatix.tareas,
  TipoBusqueda.evento => AreaMatix.agenda,
  TipoBusqueda.movimiento ||
  TipoBusqueda.pago ||
  TipoBusqueda.deuda => AreaMatix.finanzas,
  TipoBusqueda.proyecto => AreaMatix.proyectos,
  TipoBusqueda.apunte => AreaMatix.apuntes,
  TipoBusqueda.curso => AreaMatix.universidad,
  TipoBusqueda.comida || TipoBusqueda.entreno => AreaMatix.nutricion,
  TipoBusqueda.meta || TipoBusqueda.porque => AreaMatix.matix,
};

String _cuando(DateTime instante) =>
    fechaYHoraMatix(ahoraLima(instante), 'd MMM', union: ' · ');

String _dia(DateTime instante) {
  final l = ahoraLima(instante);
  const m = [
    'ene', 'feb', 'mar', 'abr', 'may', 'jun', //
    'jul', 'ago', 'set', 'oct', 'nov', 'dic',
  ];
  return '${l.day} ${m[l.month - 1]}';
}

class _Destino {
  const _Destino(this.sub, this.abrir);
  final String? sub;
  final _Abrir abrir;
}

/// Cómo se abre un resultado: una pantalla o la hoja del elemento.
typedef _Abrir = void Function(BuildContext context, WidgetRef ref);

_Abrir _pantalla(Widget Function() w) =>
    (c, _) => Navigator.of(c).push(MaterialPageRoute(builder: (_) => w()));

typedef _Agregar = void Function(ItemBusqueda it, String? sub, _Abrir abrir);

/// Convierte lo cargado de cada área en items del buscador.
void _llenar(
  _Agregar add, {
  required List<Tarea>? tareas,
  required List<Evento>? eventos,
  required List<Proyecto>? proyectos,
  required List<Movimiento>? movs,
  required List<Programado>? programados,
  required List<Deuda>? deudas,
  required List<Apunte>? apuntes,
  required List<Curso>? cursos,
  required List<MetaCompleta>? metas,
  required List<Porque>? porques,
  required List<RegistroComida>? comidas,
  required List<Sesion>? entrenos,
}) {
  for (final t in tareas ?? const <Tarea>[]) {
    add(
      ItemBusqueda(
        id: t.id,
        tipo: TipoBusqueda.tarea,
        titulo: t.titulo,
        extras: [if (t.nota != null) t.nota!],
        fecha: t.venceEn,
        hecho: t.completada,
      ),
      t.completada
          ? 'Hecha'
          : t.venceEn == null
          ? 'Sin fecha'
          : _cuando(t.venceEn!),
      _pantalla(() => NuevaTareaScreen(tareaId: t.id)),
    );
  }
  for (final e in eventos ?? const <Evento>[]) {
    add(
      ItemBusqueda(
        id: e.id,
        tipo: TipoBusqueda.evento,
        titulo: e.titulo,
        extras: [
          if (e.ubicacion != null) e.ubicacion!,
          if (e.descripcion != null) e.descripcion!,
        ],
        fecha: e.iniciaEn,
      ),
      _cuando(e.iniciaEn),
      _pantalla(() => NuevoEventoScreen(evento: e)),
    );
  }
  for (final p in proyectos ?? const <Proyecto>[]) {
    add(
      ItemBusqueda(
        id: p.id,
        tipo: TipoBusqueda.proyecto,
        titulo: p.nombre,
        extras: [
          if (p.descripcion != null) p.descripcion!,
          if (p.lineaMeta != null) p.lineaMeta!,
        ],
      ),
      p.avance == null ? p.estado.label : '${p.estado.label} · ${p.avance} %',
      _pantalla(() => DetalleProyectoScreen(proyectoId: p.id)),
    );
  }
  for (final m in movs ?? const <Movimiento>[]) {
    add(
      ItemBusqueda(
        id: m.id,
        tipo: TipoBusqueda.movimiento,
        titulo: m.nota.isEmpty ? m.categoria : m.nota,
        extras: [m.categoria, ...m.etiquetas],
        fecha: m.fecha,
        monto: m.monto,
        ingreso: m.tipo == TipoMovimiento.ingreso,
      ),
      '${_dia(m.fecha)} · ${montoSoles(m.monto)}',
      _pantalla(() => EditorMovimientoScreen(movimientoId: m.id)),
    );
  }
  for (final p in programados ?? const <Programado>[]) {
    add(
      ItemBusqueda(
        id: p.id,
        tipo: TipoBusqueda.pago,
        titulo: p.nombre,
        extras: [p.nota, ...p.etiquetas],
        fecha: p.proximaFecha,
        monto: p.monto,
      ),
      '${_dia(p.proximaFecha)} · ${montoSoles(p.monto)}',
      _pantalla(() => EditorProgramadoScreen(actual: p)),
    );
  }
  for (final d in deudas ?? const <Deuda>[]) {
    add(
      ItemBusqueda(
        id: d.id,
        tipo: TipoBusqueda.deuda,
        titulo: d.persona,
        extras: [d.nota],
        fecha: d.vence,
        monto: d.monto,
        hecho: d.cerrada,
      ),
      '${d.direccion == DireccionDeuda.debo ? 'Le debo' : 'Me debe'}'
      ' ${montoSoles(d.monto)}${d.cerrada ? ' · cerrada' : ''}',
      (c, r) => abrirDetalleDeuda(c, r, d),
    );
  }
  for (final a in apuntes ?? const <Apunte>[]) {
    add(
      ItemBusqueda(
        id: a.id,
        tipo: TipoBusqueda.apunte,
        titulo: a.titulo,
        extras: [a.contenido, ...a.etiquetas],
      ),
      a.contenido.isEmpty ? null : a.contenido,
      _pantalla(() => EditorApunteScreen(apunteId: a.id)),
    );
  }
  for (final c in cursos ?? const <Curso>[]) {
    add(
      ItemBusqueda(
        id: c.id,
        tipo: TipoBusqueda.curso,
        titulo: c.nombre,
        extras: [if (c.profesor != null) c.profesor!],
      ),
      c.profesor,
      _pantalla(() => DetalleCursoScreen(cursoId: c.id)),
    );
  }
  for (final mc in metas ?? const <MetaCompleta>[]) {
    final m = mc.meta;
    add(
      ItemBusqueda(
        id: m.id,
        tipo: TipoBusqueda.meta,
        titulo: m.titulo,
        extras: [
          if (m.porque != null) m.porque!,
          if (m.siguientePaso != null) m.siguientePaso!,
        ],
        fecha: m.fechaLimite,
        hecho: m.estado != EstadoGuardado.activa,
      ),
      m.siguientePaso,
      _pantalla(() => DetalleMetaScreen(metaId: m.id)),
    );
  }
  for (final p in porques ?? const <Porque>[]) {
    add(
      ItemBusqueda(id: p.id, tipo: TipoBusqueda.porque, titulo: p.texto),
      p.tipo.etiqueta,
      (c, _) => editarPorque(c, actual: p),
    );
  }
  for (final c in comidas ?? const <RegistroComida>[]) {
    add(
      ItemBusqueda(
        id: c.id,
        tipo: TipoBusqueda.comida,
        titulo: c.nombre,
        fecha: c.comidoEn,
      ),
      _dia(c.comidoEn),
      _pantalla(
        () => NutricionScreen(diaInicial: soloDia(ahoraLima(c.comidoEn))),
      ),
    );
  }
  for (final s in entrenos ?? const <Sesion>[]) {
    final id = s.id;
    if (id == null) continue;
    add(
      ItemBusqueda(
        id: id,
        tipo: TipoBusqueda.entreno,
        titulo: s.titulo,
        extras: [if (s.notas != null) s.notas!],
        fecha: s.dia,
      ),
      _dia(s.dia),
      _pantalla(() => HistorialScreen(sesionInicial: s)),
    );
  }
}

/// Filtros tocables: un chip por área con resultados.
class _Chips extends StatelessWidget {
  const _Chips({
    required this.conteo,
    required this.elegidos,
    required this.onCambio,
  });
  final Map<TipoBusqueda, int> conteo;
  final Set<TipoBusqueda> elegidos;
  final ValueChanged<TipoBusqueda> onCambio;

  @override
  Widget build(BuildContext context) {
    final tipos = [
      for (final t in TipoBusqueda.values)
        if (conteo.containsKey(t) || elegidos.contains(t)) t,
    ];
    return SizedBox(
      height: 48,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        children: [
          for (final t in tipos)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: FilterChip(
                label: Text('${t.etiqueta} ${conteo[t] ?? 0}'),
                selected: elegidos.contains(t),
                onSelected: (_) {
                  Tacto.ligero();
                  onCambio(t);
                },
              ),
            ),
        ],
      ),
    );
  }
}

/// Antes de escribir: las búsquedas recientes y ejemplos de filtros.
class _Inicio extends StatelessWidget {
  const _Inicio({
    required this.recientes,
    required this.onElegir,
    required this.onBorrar,
  });
  final List<String> recientes;
  final ValueChanged<String> onElegir;
  final VoidCallback onBorrar;

  static const _ejemplos = [
    'tareas vencidas',
    'eventos de mañana',
    'gastos de más de 50 este mes',
    'apuntes de inglés',
  ];

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(0, 8, 0, 24),
      children: [
        if (recientes.isNotEmpty) ...[
          Row(
            children: [
              const Expanded(child: _Section('Recientes')),
              TextButton(onPressed: onBorrar, child: const Text('Borrar')),
              const SizedBox(width: 12),
            ],
          ),
          for (final r in recientes)
            ListTile(
              dense: true,
              leading: Icon(Icons.history, color: MatixColors.muted),
              title: Text(r, style: TextStyle(color: MatixColors.text)),
              onTap: () => onElegir(r),
            ),
        ],
        const _Section('Prueba con'),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final e in _ejemplos)
                ActionChip(label: Text(e), onPressed: () => onElegir(e)),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(22, 18, 22, 0),
          child: Text(
            'Busca tareas, eventos, plata, proyectos, metas, apuntes, cursos, '
            'comidas y entrenos. No importan las tildes ni el orden de las '
            'palabras.',
            style: TextStyle(color: MatixColors.muted, fontSize: 13),
          ),
        ),
      ],
    );
  }
}

/// Resultados perezosos: solo se construyen las filas que se ven.
class _ListaPerezosa extends StatelessWidget {
  const _ListaPerezosa({required this.filas});
  final List<Widget Function()> filas;

  @override
  Widget build(BuildContext context) => ListView.builder(
    padding: const EdgeInsets.fromLTRB(0, 0, 0, 24),
    itemCount: filas.length,
    itemBuilder: (_, i) => filas[i](),
  );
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

/// Las primeras filas entran escalonadas; desde la novena (las que llegan
/// al desplazar) aparecen sin espera, para no sentir retraso.
List<Widget Function()> _escalonar(List<Widget Function()> filas) => [
  for (var i = 0; i < filas.length; i++)
    () => Aparecer(orden: i < 9 ? i : 0, child: filas[i]()),
];

/// Sin resultados: "¿Quisiste decir…?" si algo se parece, y crear la tarea
/// con lo escrito.
class _SinResultados extends StatelessWidget {
  const _SinResultados({
    required this.texto,
    required this.onSugerencia,
    required this.onCrearTarea,
    this.quisisteDecir,
  });
  final String texto;
  final String? quisisteDecir;
  final ValueChanged<String> onSugerencia;
  final VoidCallback onCrearTarea;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      child: Column(
        children: [
          const SizedBox(height: 12),
          if (quisisteDecir != null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: ActionChip(
                avatar: const Icon(Icons.search, size: 18),
                label: Text('¿Quisiste decir «$quisisteDecir»?'),
                onPressed: () => onSugerencia(quisisteDecir!),
              ),
            ),
          EstadoVacio(
            gesto: GestoMatix.piensa,
            texto: 'No encontré nada con eso.',
            ejemplo: 'Prueba con otra palabra, o créala como tarea.',
            accion: 'Crear tarea «${_corto(texto)}»',
            onAccion: onCrearTarea,
          ),
        ],
      ),
    );
  }
}

String _corto(String t) => t.length <= 28 ? t : '${t.substring(0, 27)}…';

class _Section extends StatelessWidget {
  const _Section(this.t);
  final String t;
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(22, 12, 22, 6),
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
