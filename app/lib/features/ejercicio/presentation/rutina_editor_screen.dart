import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../theme/matix_colors.dart';
import '../application/acciones_entreno.dart';
import '../domain/alternativas.dart';
import '../domain/entrenador.dart';
import '../domain/plantillas.dart';
import '../domain/progresiones.dart';
import '../domain/rutina.dart';
import '../providers/ejercicio_providers.dart';
import 'entreno_screen.dart' show empezarRutina;
import 'alternativas_sheet.dart';
import 'widgets_entreno.dart';

/// Crear o editar una rutina.
class RutinaEditorScreen extends ConsumerStatefulWidget {
  const RutinaEditorScreen({super.key, this.rutina});
  final Rutina? rutina;

  @override
  ConsumerState<RutinaEditorScreen> createState() => _RutinaEditorState();
}

class _RutinaEditorState extends ConsumerState<RutinaEditorScreen> {
  late final _nombre = TextEditingController(text: widget.rutina?.nombre ?? '');
  late Enfoque _enfoque = widget.rutina?.enfoque ?? Enfoque.otro;
  late List<EjercicioRutina> _ejs = [...?widget.rutina?.ejercicios];
  bool _guardando = false;
  bool _cambios = false;

  @override
  void dispose() {
    _nombre.dispose();
    super.dispose();
  }

  void _tocar(VoidCallback f) => setState(() {
    f();
    _cambios = true;
  });

  Rutina get _actual => (widget.rutina ?? const Rutina(nombre: '')).copyWith(
    nombre: _nombre.text.trim().isEmpty ? 'Mi rutina' : _nombre.text.trim(),
    enfoque: _enfoque,
    ejercicios: _ejs,
  );

  Future<Rutina?> _guardar({bool salir = true}) async {
    setState(() => _guardando = true);
    try {
      final r = await ref.read(ejercicioRepoProvider).guardarRutina(_actual);
      refrescarEntreno(ref);
      _cambios = false;
      if (mounted && salir) Navigator.of(context).pop(true);
      return r;
    } catch (e) {
      if (mounted) avisarError(context, e);
      return null;
    } finally {
      if (mounted) setState(() => _guardando = false);
    }
  }

  Future<void> _archivar() async {
    final id = widget.rutina?.id;
    if (id == null) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('¿Archivar esta rutina?'),
        content: const Text(
          'Sale de tu lista y del plan. Tu historial con ella se queda.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Archivar'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await ref.read(ejercicioRepoProvider).archivarRutina(id);
      refrescarEntreno(ref);
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) avisarError(context, e);
    }
  }

  Future<void> _editar(int? i) async {
    final niveles = ref.read(nivelesProvider).valueOrNull ?? const {};
    final res = await showModalBottomSheet<EjercicioRutina>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) =>
          HojaEjercicio(inicial: i == null ? null : _ejs[i], niveles: niveles),
    );
    if (res == null) return;
    _tocar(() => i == null ? _ejs.add(res) : _ejs[i] = res);
  }

  @override
  Widget build(BuildContext context) {
    final nueva = widget.rutina?.id == null;
    return PopScope(
      canPop: !_cambios,
      onPopInvokedWithResult: (popped, _) async {
        if (popped) return;
        final r = await showDialog<String>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('¿Guardas los cambios?'),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, 'no'),
                child: const Text('Descartar'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(ctx, 'si'),
                child: const Text('Guardar'),
              ),
            ],
          ),
        );
        if (!context.mounted) return;
        if (r == 'si') {
          await _guardar();
        } else if (r == 'no') {
          setState(() => _cambios = false);
          Navigator.of(context).pop();
        }
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(nueva ? 'Nueva rutina' : 'Rutina'),
          actions: [
            if (!nueva)
              IconButton(
                tooltip: 'Archivar',
                onPressed: _archivar,
                icon: const Icon(Icons.archive_outlined),
              ),
            TextButton(
              onPressed: _guardando ? null : _guardar,
              child: const Text('Guardar'),
            ),
          ],
        ),
        floatingActionButton: _ejs.isEmpty
            ? null
            : FloatingActionButton.extended(
                backgroundColor: colorEntreno,
                foregroundColor: MatixColors.tintaSobre(colorEntreno),
                onPressed: () async {
                  final r = _cambios || nueva
                      ? await _guardar(salir: false)
                      : widget.rutina;
                  if (r != null && context.mounted) {
                    await empezarRutina(context, ref, r);
                  }
                },
                icon: const Icon(Icons.play_arrow_rounded),
                label: const Text('Empezar'),
              ),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 120),
          children: [
            TextField(
              controller: _nombre,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(labelText: 'Nombre'),
              onChanged: (_) => _cambios = true,
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final e in Enfoque.values)
                  ChoiceChip(
                    label: Text(e.etiqueta),
                    selected: e == _enfoque,
                    onSelected: (_) => _tocar(() => _enfoque = e),
                  ),
              ],
            ),
            TituloSeccion(
              'Ejercicios',
              accion: 'Agregar',
              onAccion: () => _editar(null),
            ),
            if (_ejs.isEmpty)
              Text(
                'Agrega tu primer ejercicio.',
                style: TextStyle(color: MatixColors.muted),
              ),
            for (final (i, e) in _ejs.indexed)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: TarjetaEntreno(
                  onTap: () => _editar(i),
                  padding: const EdgeInsets.fromLTRB(14, 8, 4, 8),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              e.nombre,
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            Text(
                              '${e.prescripcion} · descanso ${e.descansoSeg} s'
                              '${e.progresion != null && e.nivel == null ? ' · sigue tu nivel' : ''}',
                              style: TextStyle(
                                fontSize: 12,
                                color: MatixColors.muted,
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: 'Subir',
                        onPressed: i == 0
                            ? null
                            : () => _tocar(() {
                                final x = _ejs.removeAt(i);
                                _ejs.insert(i - 1, x);
                              }),
                        icon: const Icon(Icons.arrow_upward, size: 18),
                      ),
                      IconButton(
                        tooltip: 'Quitar',
                        onPressed: () =>
                            _tocar(() => _ejs = [..._ejs]..removeAt(i)),
                        icon: const Icon(Icons.delete_outline, size: 20),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Hoja para crear o editar un ejercicio.
class HojaEjercicio extends StatefulWidget {
  const HojaEjercicio({super.key, this.inicial, required this.niveles});
  final EjercicioRutina? inicial;
  final Map<String, int> niveles;

  @override
  State<HojaEjercicio> createState() => _HojaEjercicioState();
}

class _HojaEjercicioState extends State<HojaEjercicio> {
  late EjercicioRutina _e = widget.inicial ?? const EjercicioRutina(nombre: '');
  late final _nombre = TextEditingController(text: _e.nombre);
  late final _nota = TextEditingController(text: _e.nota ?? '');

  @override
  void dispose() {
    _nombre.dispose();
    _nota.dispose();
    super.dispose();
  }

  Widget _paso(
    String t,
    int valor,
    ValueChanged<int> cambiar, {
    int paso = 1,
    String sufijo = '',
  }) => Row(
    children: [
      Expanded(child: Text(t)),
      IconButton(
        tooltip: 'Menos',
        onPressed: () => cambiar(valor - paso),
        icon: const Icon(Icons.remove_circle_outline),
      ),
      SizedBox(
        width: 56,
        child: Text(
          '$valor$sufijo',
          textAlign: TextAlign.center,
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
      ),
      IconButton(
        tooltip: 'Más',
        onPressed: () => cambiar(valor + paso),
        icon: const Icon(Icons.add_circle_outline),
      ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final p = progresionDe(_e.progresion);
    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        0,
        20,
        20 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            DropdownButtonFormField<String?>(
              initialValue: _e.progresion,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Progresión'),
              items: [
                const DropdownMenuItem(
                  value: null,
                  child: Text('Ninguna (ejercicio libre)'),
                ),
                for (final x in progresiones)
                  DropdownMenuItem(value: x.clave, child: Text(x.nombre)),
              ],
              onChanged: (c) => setState(() {
                final px = progresionDe(c);
                _e = c == null
                    ? _e.copyWith(quitarProgresion: true, quitarNivel: true)
                    : resolverEjercicio(
                        _e.copyWith(progresion: c, quitarNivel: true),
                        widget.niveles,
                      ).copyWith(quitarNivel: true);
                if (px != null) _nombre.text = _e.nombre;
              }),
            ),
            if (p != null) ...[
              const SizedBox(height: 8),
              DropdownButtonFormField<int?>(
                initialValue: _e.nivel,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Variante'),
                items: [
                  DropdownMenuItem(
                    value: null,
                    child: Text(
                      'Mi nivel (${p.nivel(widget.niveles[p.clave] ?? 0).nombre})',
                    ),
                  ),
                  for (final (i, n) in p.niveles.indexed)
                    DropdownMenuItem(value: i, child: Text(n.nombre)),
                ],
                onChanged: (i) => setState(() {
                  _e = i == null
                      ? _e.copyWith(quitarNivel: true)
                      : _e.copyWith(nivel: i);
                  final r = resolverEjercicio(_e, widget.niveles);
                  _e = _e.copyWith(tipo: r.tipo);
                  _nombre.text = r.nombre;
                }),
              ),
            ],
            const SizedBox(height: 8),
            TextField(
              controller: _nombre,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(labelText: 'Nombre'),
            ),
            const SizedBox(height: 12),
            SegmentedButton<TipoEjercicio>(
              segments: [
                for (final t in TipoEjercicio.values)
                  ButtonSegment(value: t, label: Text(t.etiqueta)),
              ],
              selected: {_e.tipo},
              onSelectionChanged: (s) =>
                  setState(() => _e = _e.copyWith(tipo: s.first)),
            ),
            const SizedBox(height: 8),
            _paso(
              _e.tipo == TipoEjercicio.rondas ? 'Rondas' : 'Series',
              _e.series,
              (v) => setState(() => _e = _e.copyWith(series: v.clamp(1, 20))),
            ),
            if (_e.tipo == TipoEjercicio.reps) ...[
              _paso(
                'Reps mínimas',
                _e.repsMin,
                (v) => setState(() {
                  final m = v.clamp(1, 200);
                  _e = _e.copyWith(
                    repsMin: m,
                    repsMax: _e.repsMax < m ? m : null,
                  );
                }),
              ),
              _paso(
                'Reps meta',
                _e.repsMax,
                (v) => setState(() {
                  final m = v.clamp(1, 200);
                  _e = _e.copyWith(
                    repsMax: m,
                    repsMin: _e.repsMin > m ? m : null,
                  );
                }),
              ),
            ],
            if (_e.tipo == TipoEjercicio.tiempo)
              _paso(
                'Segundos',
                _e.segundos,
                (v) => setState(
                  () => _e = _e.copyWith(segundos: v.clamp(5, 1800)),
                ),
                paso: 5,
                sufijo: ' s',
              ),
            _paso(
              'Descanso',
              _e.descansoSeg,
              (v) => setState(
                () => _e = _e.copyWith(descansoSeg: v.clamp(0, 600)),
              ),
              paso: 15,
              sufijo: ' s',
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Por lado'),
              value: _e.porLado,
              onChanged: (v) => setState(() => _e = _e.copyWith(porLado: v)),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Con lastre (anoto el peso)'),
              value: _e.lastre,
              onChanged: (v) => setState(() => _e = _e.copyWith(lastre: v)),
            ),
            if (alternativasDe(_e.copyWith(nombre: _nombre.text)).isNotEmpty)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: () async {
                    final actual = _e.copyWith(nombre: _nombre.text.trim());
                    final a = await elegirAlternativa(context, actual);
                    if (a == null || !mounted) return;
                    setState(() {
                      _e = cambiarPor(actual, a);
                      _nombre.text = a.nombre;
                      _nota.text = a.tecnica;
                    });
                  },
                  icon: const Icon(Icons.swap_horiz),
                  label: const Text('Cambiar por una alternativa'),
                ),
              ),
            TextField(
              controller: _nota,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(
                labelText: 'Tu técnica clave (opcional)',
                hintText:
                    tecnicaDe(_e.progresion) ?? 'Codos pegados, baja lento',
              ),
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                style: FilledButton.styleFrom(backgroundColor: colorEntreno),
                onPressed: () {
                  final n = _nombre.text.trim();
                  if (n.isEmpty) {
                    avisar(context, 'Ponle nombre al ejercicio.');
                    return;
                  }
                  final nota = _nota.text.trim();
                  Navigator.pop(
                    context,
                    nota.isEmpty
                        ? _e.copyWith(nombre: n, quitarNota: true)
                        : _e.copyWith(nombre: n, nota: nota),
                  );
                },
                child: Text(widget.inicial == null ? 'Agregar' : 'Listo'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Elegir plantillas (o empezar una rutina vacía).
class PlantillasScreen extends ConsumerStatefulWidget {
  const PlantillasScreen({super.key});

  @override
  ConsumerState<PlantillasScreen> createState() => _PlantillasScreenState();
}

class _PlantillasScreenState extends ConsumerState<PlantillasScreen> {
  final _elegidas = <String>{};
  bool _ocupado = false;

  Future<void> _agregar() async {
    setState(() => _ocupado = true);
    try {
      await usarPlantillas(ref, [
        for (final p in todasLasPlantillas)
          if (_elegidas.contains(p.clave)) p,
      ]);
      if (!mounted) return;
      avisar(
        context,
        'Listo, ya están en tus rutinas. Arma tu semana en Plan semanal.',
      );
      Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) avisarError(context, e);
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ya = {
      for (final r
          in ref.watch(rutinasProvider).valueOrNull ?? const <Rutina>[])
        r.plantilla,
    };
    Widget fila(Plantilla p) {
      final tiene = ya.contains(p.clave);
      return CheckboxListTile(
        value: tiene || _elegidas.contains(p.clave),
        onChanged: tiene
            ? null
            : (v) => setState(
                () => v == true
                    ? _elegidas.add(p.clave)
                    : _elegidas.remove(p.clave),
              ),
        title: Text(p.rutina.nombre),
        subtitle: Text(
          tiene
              ? 'Ya la tienes'
              : '${p.descripcion} ${p.rutina.ejercicios.length} ejercicios, '
                    'unos ${p.rutina.minutosEstimados} min.',
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Plantillas')),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: FilledButton(
            style: FilledButton.styleFrom(backgroundColor: colorEntreno),
            onPressed: _elegidas.isEmpty || _ocupado ? null : _agregar,
            child: Text(
              _elegidas.isEmpty
                  ? 'Elige una o más'
                  : 'Agregar ${_elegidas.length}',
            ),
          ),
        ),
      ),
      body: ListView(
        children: [
          ListTile(
            leading: const Icon(Icons.add),
            title: const Text('Rutina vacía'),
            subtitle: const Text('Arma la tuya desde cero'),
            onTap: () => Navigator.of(context).pushReplacement(
              MaterialPageRoute(builder: (_) => const RutinaEditorScreen()),
            ),
          ),
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: Text(
              'En casa',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
          for (final p in plantillasBasicas) fila(p),
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: Text(
              'Bloque 2 · Fuerza máxima',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
          for (final p in plantillasBloque2) fila(p),
        ],
      ),
    );
  }
}
