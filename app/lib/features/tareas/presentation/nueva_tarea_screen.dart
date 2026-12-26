import 'package:matix/core/formatos.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/aprender/aprender_providers.dart';
import '../../../core/aprender/motor.dart';
import '../../../core/comandos/fechas_es.dart';
import '../../../core/errores_legibles.dart';
import '../../../core/movimiento.dart';
import '../../../core/hub_refresh.dart';
import '../../../core/universidad_activa.dart';
import '../../../core/undo_snackbar.dart';
import '../../../widgets/estados.dart';
import '../../../core/urgencia.dart';
import '../../../theme/matix_colors.dart';
import '../../../theme/matix_button_styles.dart';
import '../../eventos/presentation/nuevo_evento_screen.dart';
import '../domain/aprendido_tareas.dart';
import '../domain/cuando_tarea.dart';
import '../domain/selectores.dart';
import '../domain/tarea.dart';
import '../providers/aprendido_tareas_providers.dart';
import '../providers/tareas_providers.dart';
import 'dividir_en_pasos_sheet.dart';
import 'widgets/mover_hueco.dart';
import 'widgets/selector_tarea_evento.dart';

class NuevaTareaScreen extends ConsumerStatefulWidget {
  const NuevaTareaScreen({super.key, this.tareaId, this.tituloInicial});

  /// Título de arranque de un alta (viene del selector Tarea/Evento).
  final String? tituloInicial;

  /// Si viene, la pantalla edita una tarea existente. Si es null, crea
  /// una nueva.
  final String? tareaId;

  @override
  ConsumerState<NuevaTareaScreen> createState() => _NuevaTareaScreenState();
}

class _NuevaTareaScreenState extends ConsumerState<NuevaTareaScreen> {
  final _formKey = GlobalKey<FormState>();
  final _tituloCtrl = TextEditingController();
  final _notaCtrl = TextEditingController();
  final _nuevaSubCtrl = TextEditingController();

  DateTime? _venceEn;
  DateTime? _recordarEn;

  /// El vencimiento como se cargó: si cambia al guardar, el bloque viejo
  /// (del planificador) se quita para que no mande sobre la fecha nueva.
  DateTime? _venceOriginal;
  bool _moviendo = false;

  /// La hora que puso Matix con lo aprendido, mientras siga puesta.
  ({Conclusion c, DateTime puesta})? _horaDeMatix;

  /// El día salió de un chip y la hora es la de fábrica: solo así vale la
  /// pena ofrecer otra. Si la eligió Gian, no se le discute.
  bool _horaDeFabrica = false;
  Prioridad _prioridad = Prioridad.media;
  Repeticion? _repeticion;
  Repeticion? _repeticionOriginal;
  String? _categoriaId;
  String? _cursoId;
  String? _proyectoId;

  /// Push Capa 3b: si está en true, esta tarea NO manda nudges de
  /// urgencia (interruptor por tarea). Se persiste en el hub
  /// (`tareas.nudges_silenciada`) para que el cerebro lo respete.
  bool _nudgesSilenciados = false;

  bool _cargandoInicial = false;
  bool _cargaFallida = false;
  bool _guardando = false;
  String? _error;

  bool get _esEdicion => widget.tareaId != null;

  @override
  void initState() {
    super.initState();
    if (_esEdicion) {
      _cargarTarea();
    } else if (widget.tituloInicial != null) {
      _tituloCtrl.text = widget.tituloInicial!;
    }
  }

  @override
  void dispose() {
    _tituloCtrl.dispose();
    _notaCtrl.dispose();
    _nuevaSubCtrl.dispose();
    super.dispose();
  }

  Future<void> _cargarTarea() async {
    setState(() {
      _cargandoInicial = true;
      _cargaFallida = false;
      _error = null;
    });
    try {
      final t = await ref
          .read(tareasRepositoryProvider)
          .obtener(widget.tareaId!);
      if (!mounted) return;
      setState(() {
        _tituloCtrl.text = t.titulo;
        _notaCtrl.text = t.nota ?? '';
        _venceEn = _aPared(t.venceEn);
        _venceOriginal = _venceEn;
        _recordarEn = _aPared(t.recordarEn);
        _prioridad = t.prioridad;
        _repeticion = _repeticionOriginal = t.repeticion;
        _categoriaId = t.categoriaId;
        _cursoId = t.cursoId;
        _proyectoId = t.proyectoId;
        _nudgesSilenciados = t.nudgesSilenciada;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _cargaFallida = true;
        _error = textoDeError(e);
      });
    } finally {
      if (mounted) setState(() => _cargandoInicial = false);
    }
  }

  /// Tras mover al hueco: trae SOLO las fechas nuevas, sin pisar lo que el
  /// usuario esté escribiendo en el título, la nota u otros campos.
  Future<void> _refrescarFechas() async {
    try {
      final t = await ref
          .read(tareasRepositoryProvider)
          .obtener(widget.tareaId!);
      if (!mounted) return;
      setState(() {
        _venceEn = _aPared(t.venceEn);
        _venceOriginal = _venceEn;
        _recordarEn = _aPared(t.recordarEn);
      });
    } catch (_) {
      // Si no se pudo releer, el formulario se queda como está.
    }
  }

  Conclusion? _horaSabida(DateTime? dia) => horaAprendida(
    _tituloCtrl.text,
    ref.read(senalesTareasProvider),
    memoria: ref.read(memoriaAprenderProvider),
    ahora: DateTime.now(),
    dia: dia,
  );

  /// Un chip de día. Si aún no había hora y Matix está seguro de a qué hora
  /// terminas cosas así, pone esa en vez de las 9 (y lo dice abajo).
  void _elegirDia(DateTime? v) {
    final sinHora = _venceEn == null;
    final c = v != null && sinHora ? _horaSabida(v) : null;
    setState(() {
      if (v == null) _horaDeMatix = null;
      if (v == null || sinHora) _horaDeFabrica = v != null;
      if (c != null && c.puesto) {
        final f = conHoraDe(c, v!);
        // Si hoy esa hora ya pasó, queda la que daba el chip.
        if (f.isAfter(ahoraLima())) {
          _horaDeMatix = (c: c, puesta: f);
          _horaDeFabrica = false;
          _venceEn = f;
          return;
        }
      }
      _venceEn = v;
    });
  }

  /// "Mejor a las 9": quita la hora de Matix y él lo toma en cuenta.
  void _quitarHoraDeMatix() {
    final h = _horaDeMatix, v = _venceEn;
    if (h == null || v == null) return;
    ref.read(memoriaAprenderProvider.notifier).deshacer(h.c.tema, h.c.valor);
    setState(() {
      _horaDeMatix = null;
      _horaDeFabrica = false;
      _venceEn = fechaCuando(
        DateTime.utc(v.year, v.month, v.day),
        ahoraLima(),
      );
    });
  }

  Future<void> _guardar() async {
    if (_guardando) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;
    if (_repeticion != null && _venceEn == null) {
      setState(() => _error = 'Para que se repita, ponle una fecha.');
      return;
    }
    if (_recordarEn != null &&
        _venceEn != null &&
        _recordarEn!.isAfter(_venceEn!)) {
      setState(
        () => _error = 'El recordatorio es posterior al vencimiento. Ajústalo.',
      );
      return;
    }
    setState(() {
      _guardando = true;
      _error = null;
    });
    final repo = ref.read(tareasRepositoryProvider);
    try {
      if (_esEdicion) {
        await repo.actualizar(widget.tareaId!, {
          'titulo': _tituloCtrl.text.trim(),
          'nota': _notaCtrl.text.trim().isEmpty ? null : _notaCtrl.text.trim(),
          'vence_en': _aInstante(_venceEn)?.toIso8601String(),
          'prioridad': _prioridad.toJson(),
          'categoria_id': _categoriaId,
          'curso_id': _cursoId,
          'proyecto_id': _proyectoId,
          'repeticion': _repeticion?.toJson(),
          // Solo si cambió la fecha o la repetición: si no, conserva su día.
          if (_repeticion != Repeticion.mensual)
            'repeticion_dia': null
          else if (_repeticionOriginal != Repeticion.mensual ||
              _venceEn?.day != _venceOriginal?.day ||
              _venceEn?.month != _venceOriginal?.month)
            'repeticion_dia': _venceEn?.day,
          'recordar_en': _aInstante(_recordarEn)?.toIso8601String(),
          'nudges_silenciada': _nudgesSilenciados,
          if (_venceEn != _venceOriginal) ...{
            'bloque_inicio': null,
            'bloque_fin': null,
          },
        });
      } else {
        await repo.crear(
          titulo: _tituloCtrl.text.trim(),
          nota: _notaCtrl.text.trim().isEmpty ? null : _notaCtrl.text.trim(),
          venceEn: _aInstante(_venceEn),
          prioridad: _prioridad,
          categoriaId: _categoriaId,
          cursoId: _cursoId,
          proyectoId: _proyectoId,
          repeticion: _repeticion,
          recordarEn: _aInstante(_recordarEn),
        );
      }
      final h = _horaDeMatix;
      if (h != null && cambioLaHora(h.puesta, _venceEn)) {
        ref
            .read(memoriaAprenderProvider.notifier)
            .deshacer(h.c.tema, h.c.valor);
      }
      ref.invalidate(tareasProvider);
      Tacto.exito();
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      if (mounted) setState(() => _error = textoDeError(e));
    } finally {
      if (mounted) setState(() => _guardando = false);
    }
  }

  /// Planificador local: la pasa al siguiente hueco libre de tu agenda
  /// (se guarda al toque, con deshacer).
  Future<void> _alSiguienteHueco() async {
    setState(() => _moviendo = true);
    try {
      final t = await ref
          .read(tareasRepositoryProvider)
          .obtener(widget.tareaId!);
      if (!mounted) return;
      final ok = await moverAlSiguienteHueco(
        context,
        ref,
        t,
        alDeshacer: () {
          if (mounted) _refrescarFechas();
        },
      );
      if (ok && mounted) await _refrescarFechas();
    } catch (_) {
      if (mounted) setState(() => _error = kSinAgenda);
    } finally {
      if (mounted) setState(() => _moviendo = false);
    }
  }

  Future<void> _confirmarBorrar() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Borrar tarea'),
        content: const Text(
          'La tarea se mueve a la papelera. Puedes restaurarla desde '
          'Ajustes → Papelera.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: MatixColors.red),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Borrar'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    final repo = ref.read(tareasRepositoryProvider);
    final tareaId = widget.tareaId!;
    // Guardamos el título para el snackbar antes de borrar.
    final titulo = _tituloCtrl.text.trim();
    try {
      await repo.borrar(tareaId);
      if (!mounted) return;
      final refrescar = invalidadorHub(context);
      refrescar();
      Navigator.of(context).pop();
      // El usuario ya volvió a la lista — el snackbar aparece allí
      // sobre el Scaffold padre. El ScaffoldMessenger es de toda
      // la app, así que funciona.
      mostrarSnackbarDeshacer(
        context,
        mensaje: titulo.isEmpty
            ? 'Tarea en la papelera'
            : '«$titulo» en la papelera',
        onUndo: (app) async {
          await repo.restaurar(tareaId);
          invalidarHubEn(app);
        },
      );
    } catch (e) {
      if (mounted) setState(() => _error = textoDeError(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    // Desde que abre, para que lo aprendido ya esté al tocar un día.
    ref.watch(senalesTareasProvider);
    ref.watch(memoriaAprenderProvider);
    final cats = ref.watch(categoriasProvider);
    final cursos = ref.watch(cursosProvider);
    final proys = ref.watch(proyectosProvider);
    // Con Universidad apagada, "Curso" sobra (salvo que la tarea ya tenga uno).
    final conCurso =
        ref.watch(universidadActivaProvider) || _cursoId != null;

    return Scaffold(
      appBar: AppBar(
        title: Text(_esEdicion ? 'Editar tarea' : 'Nueva tarea'),
        actions: [
          if (_esEdicion)
            IconButton(
              tooltip: 'Borrar',
              onPressed: _guardando ? null : _confirmarBorrar,
              icon: Icon(Icons.delete_outline, color: MatixColors.red),
            ),
          const SizedBox(width: 4),
        ],
      ),
      body: _cargandoInicial
          ? const Esqueleto(filas: 6)
          : _cargaFallida
          // Sin el formulario: guardar campos vacíos pisaría la tarea real.
          ? EstadoError(
              texto: _error ?? kFalloGenerico,
              onReintentar: _cargarTarea,
            )
          : SafeArea(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
                children: [
                  Form(
                    key: _formKey,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (!_esEdicion) ...[
                          SelectorTareaEvento(
                            esEvento: false,
                            onCambiar: () {
                              final t = _tituloCtrl.text.trim();
                              Navigator.of(context).pushReplacement(
                                MaterialPageRoute(
                                  builder: (_) => NuevoEventoScreen(
                                    tituloInicial: t.isEmpty ? null : t,
                                  ),
                                ),
                              );
                            },
                          ),
                          const SizedBox(height: 12),
                        ],
                        TextFormField(
                          controller: _tituloCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Título',
                          ),
                          autofocus: !_esEdicion,
                          validator: (s) => (s == null || s.trim().isEmpty)
                              ? 'Pon un título'
                              : null,
                        ),
                        const SizedBox(height: 12),
                        TextFormField(
                          controller: _notaCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Nota (opcional)',
                          ),
                          minLines: 1,
                          maxLines: 4,
                        ),

                        // Dividir en pasos (sin IA): plantilla según el
                        // tipo de tarea o pasos escritos a mano; quedan como
                        // subtareas. Solo al editar (la tarea ya existe).
                        if (_esEdicion) ...[
                          const SizedBox(height: 12),
                          OutlinedButton.icon(
                            onPressed: _guardando
                                ? null
                                : () => abrirDividirEnPasos(
                                    context,
                                    tareaId: widget.tareaId!,
                                    titulo: _tituloCtrl.text.trim(),
                                    nota: _notaCtrl.text.trim(),
                                  ),
                            icon: const Icon(
                              Icons.account_tree_outlined,
                              size: 18,
                            ),
                            label: const Text('Dividir en pasos'),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: MatixColors.accent,
                              side: BorderSide(color: MatixColors.accent),
                            ),
                          ),
                        ],

                        const _SeccionTitulo('Prioridad'),
                        _PrioridadSelector(
                          actual: _prioridad,
                          onChanged: (p) => setState(() => _prioridad = p),
                        ),

                        const _SeccionTitulo('Cuándo'),
                        _ChipsCuando(
                          valor: _venceEn,
                          onCambiar: _elegirDia,
                        ),
                        const SizedBox(height: 8),
                        _DateTimeRow(
                          valor: _venceEn,
                          onPick: (v) => setState(() {
                            _venceEn = v;
                            _horaDeFabrica = false;
                          }),
                          onClear: () => _elegirDia(null),
                          placeholder: 'Elegir día y hora',
                        ),
                        ListenableBuilder(
                          listenable: _tituloCtrl,
                          builder: (_, _) => _HoraDeSiempre(
                            puesta: _horaDeMatix,
                            sabida: _horaDeFabrica ? _horaSabida(_venceEn) : null,
                            valor: _venceEn,
                            onQuitar: _quitarHoraDeMatix,
                            onPoner: (f) => setState(() {
                              _venceEn = f;
                              _horaDeFabrica = false;
                            }),
                          ),
                        ),
                        if (_esEdicion)
                          Align(
                            alignment: Alignment.centerLeft,
                            child: TextButton.icon(
                              onPressed: (_guardando || _moviendo)
                                  ? null
                                  : _alSiguienteHueco,
                              icon: const Icon(Icons.event_available, size: 18),
                              label: const Text(
                                'Mover al siguiente hueco libre',
                              ),
                            ),
                          ),
                        // Cuenta regresiva viva: la presión se ve en el
                        // detalle, no se grita.
                        if (_venceEn != null)
                          Padding(
                            padding: const EdgeInsets.only(top: 8, left: 2),
                            child: ContadorUrgencia(
                              objetivo: _aInstante(_venceEn)!,
                              fondo: true,
                            ),
                          ),
                        // Urgencia-2: interruptor de nudges por tarea. Solo
                        // tiene sentido al editar una tarea con plazo.
                        if (_esEdicion && _venceEn != null)
                          Padding(
                            padding: const EdgeInsets.only(top: 4),
                            child: SwitchListTile(
                              contentPadding: EdgeInsets.zero,
                              dense: true,
                              value: !_nudgesSilenciados,
                              onChanged: (v) =>
                                  setState(() => _nudgesSilenciados = !v),
                              title: Text(
                                'Avisos de urgencia',
                                style: TextStyle(
                                  fontSize: 14,
                                  color: MatixColors.text,
                                ),
                              ),
                              subtitle: Text(
                                _nudgesSilenciados
                                    ? 'Apagados para esta tarea'
                                    : 'Te avisaré más seguido al acercarse',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: MatixColors.muted,
                                ),
                              ),
                            ),
                          ),

                        const _SeccionTitulo('Avisarme'),
                        _DateTimeRow(
                          valor: _recordarEn,
                          onPick: (v) => setState(() => _recordarEn = v),
                          onClear: () => setState(() => _recordarEn = null),
                          placeholder: 'Sin recordatorio',
                        ),

                        const _SeccionTitulo('Se repite'),
                        _RepeticionSelector(
                          actual: _repeticion,
                          onChanged: (r) => setState(() => _repeticion = r),
                        ),

                        if (conCurso) ...[
                          const _SeccionTitulo('Curso'),
                          _DropdownRef(
                            datos: cursos,
                            seleccionado: _cursoId,
                            onChanged: (id) => setState(() => _cursoId = id),
                            itemNombre: (c) => (c as CursoRef).nombre,
                            itemId: (c) => (c as CursoRef).id,
                            placeholder: 'Sin curso',
                          ),
                        ],

                        const _SeccionTitulo('Categoría'),
                        _DropdownRef(
                          datos: cats,
                          seleccionado: _categoriaId,
                          onChanged: (id) => setState(() => _categoriaId = id),
                          itemNombre: (c) => (c as CategoriaRef).nombre,
                          itemId: (c) => (c as CategoriaRef).id,
                          placeholder: 'Sin categoría',
                        ),

                        const _SeccionTitulo('Proyecto'),
                        _DropdownRef(
                          datos: proys,
                          seleccionado: _proyectoId,
                          onChanged: (id) => setState(() => _proyectoId = id),
                          itemNombre: (p) {
                            final ref = p as ProyectoRef;
                            return ref.esActivo
                                ? ref.nombre
                                : '${ref.nombre}  ·  ${ref.estado}';
                          },
                          itemId: (p) => (p as ProyectoRef).id,
                          placeholder: 'Sin proyecto',
                        ),
                      ],
                    ),
                  ),

                  if (_esEdicion) ...[
                    const _SeccionTitulo('Subtareas'),
                    _SubtareasInline(tareaId: widget.tareaId!),
                  ],

                  if (_error != null) ...[
                    const SizedBox(height: 16),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: MatixColors.red.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        _error!,
                        style: TextStyle(color: MatixColors.red, fontSize: 13),
                      ),
                    ),
                  ],

                  const SizedBox(height: 24),
                  FilledButton(
                    onPressed: _guardando ? null : _guardar,
                    style: MatixButtonStyles.primarioAlto,
                    child: AnimatedSwitcher(
                      duration: MovMatix.corta,
                      child: Text(
                        _guardando
                            ? 'Guardando...'
                            : (_esEdicion ? 'Guardar cambios' : 'Crear tarea'),
                        key: ValueKey(_guardando),
                      ),
                    ),
                  ),
                ],
              ),
            ),
    );
  }
}

/// Hoy, Mañana, el próximo viernes (o lunes) y Sin fecha, a un toque.
class _ChipsCuando extends StatelessWidget {
  const _ChipsCuando({required this.valor, required this.onCambiar});
  final DateTime? valor;
  final ValueChanged<DateTime?> onCambiar;

  @override
  Widget build(BuildContext context) {
    // Hora de pared de Lima, aunque el teléfono esté en otra zona.
    final ahora = ahoraLima();
    final hoy = DateTime.utc(ahora.year, ahora.month, ahora.day);
    final manana = DateTime.utc(hoy.year, hoy.month, hoy.day + 1);
    final otro = diaAtajo(ahora);
    bool esDia(DateTime d) =>
        valor != null &&
        valor!.year == d.year &&
        valor!.month == d.month &&
        valor!.day == d.day;
    final opciones = <(String, DateTime?)>[
      ('Hoy', hoy),
      ('Mañana', manana),
      (nombreDia(otro), otro),
      ('Sin fecha', null),
    ];
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final (n, d) in opciones)
          ChoiceChip(
            label: Text(n),
            selected: d == null ? valor == null : esDia(d),
            showCheckmark: false,
            selectedColor: MatixColors.accent.withValues(alpha: 0.14),
            labelStyle: TextStyle(
              fontWeight: FontWeight.w600,
              color: (d == null ? valor == null : esDia(d))
                  ? MatixColors.accent
                  : MatixColors.text,
            ),
            onSelected: (_) => onCambiar(
              d == null ? null : fechaCuando(d, ahora, previa: valor),
            ),
          ),
      ],
    );
  }
}

/// Lo que Matix sabe de la hora: dice por qué la puso, o la ofrece si todavía
/// no está seguro. Si no sabe nada, no ocupa lugar.
class _HoraDeSiempre extends StatelessWidget {
  const _HoraDeSiempre({
    required this.puesta,
    required this.sabida,
    required this.valor,
    required this.onQuitar,
    required this.onPoner,
  });

  final ({Conclusion c, DateTime puesta})? puesta;
  final Conclusion? sabida;
  final DateTime? valor;
  final VoidCallback onQuitar;
  final ValueChanged<DateTime> onPoner;

  String _porque(Conclusion c) => c.dichoPorTi
      ? 'me dijiste que terminas cosas así a esa hora'
      : 'a esa hora terminas cosas así, '
            '${c.porque[0].toLowerCase()}${c.porque.substring(1)}';

  @override
  Widget build(BuildContext context) {
    final v = valor, p = puesta;
    if (v == null) return const SizedBox.shrink();
    if (p != null && !cambioLaHora(p.puesta, v)) {
      return Padding(
        padding: const EdgeInsets.only(top: 8, left: 2),
        child: Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              'Puse ${lasHora(p.c.valor)}: ${_porque(p.c)}.',
              style: TextStyle(fontSize: 13, color: MatixColors.muted),
            ),
            TextButton(onPressed: onQuitar, child: const Text('Mejor otra')),
          ],
        ),
      );
    }
    final c = sabida;
    if (p != null || c == null) return const SizedBox.shrink();
    final f = conHoraDe(c, v);
    if (!cambioLaHora(f, v) || !f.isAfter(ahoraLima())) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ActionChip(
            avatar: Icon(Icons.schedule, size: 18, color: MatixColors.accent),
            label: Text('Mejor a ${lasHora(c.valor)}'),
            onPressed: () => onPoner(f),
          ),
          Text(
            '${_porque(c)[0].toUpperCase()}${_porque(c).substring(1)}.',
            style: TextStyle(fontSize: 12, color: MatixColors.muted),
          ),
        ],
      ),
    );
  }
}

class _SeccionTitulo extends StatelessWidget {
  const _SeccionTitulo(this.text);
  final String text;
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(0, 24, 0, 10),
      child: Text(
        text.toUpperCase(),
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

class _PrioridadSelector extends StatelessWidget {
  const _PrioridadSelector({required this.actual, required this.onChanged});
  final Prioridad actual;
  final ValueChanged<Prioridad> onChanged;

  @override
  Widget build(BuildContext context) {
    final colores = {
      Prioridad.alta: MatixColors.red,
      Prioridad.media: MatixColors.amber,
      Prioridad.baja: MatixColors.accent,
    };
    return Wrap(
      spacing: 8,
      children: Prioridad.values.map((p) {
        final activo = p == actual;
        final color = colores[p]!;
        return InkWell(
          onTap: () => onChanged(p),
          borderRadius: BorderRadius.circular(99),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
            decoration: BoxDecoration(
              color: activo ? color : MatixColors.card,
              borderRadius: BorderRadius.circular(99),
            ),
            child: Text(
              p.label,
              style: TextStyle(
                fontSize: 13,
                fontWeight: activo ? FontWeight.w600 : FontWeight.w500,
                color: activo ? Colors.white : MatixColors.muted,
              ),
            ),
          ),
        );
      }).toList(),
    );
  }
}

class _RepeticionSelector extends StatelessWidget {
  const _RepeticionSelector({required this.actual, required this.onChanged});
  final Repeticion? actual;
  final ValueChanged<Repeticion?> onChanged;

  @override
  Widget build(BuildContext context) {
    final opciones = <(String, Repeticion?)>[
      ('Una vez', null),
      ('Diaria', Repeticion.diaria),
      ('Semanal', Repeticion.semanal),
      ('Mensual', Repeticion.mensual),
      ('Anual', Repeticion.anual),
    ];
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: opciones.map((opt) {
        final activo = opt.$2 == actual;
        return InkWell(
          onTap: () => onChanged(opt.$2),
          borderRadius: BorderRadius.circular(99),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            decoration: BoxDecoration(
              color: activo ? MatixColors.accent : MatixColors.card,
              borderRadius: BorderRadius.circular(99),
            ),
            child: Text(
              opt.$1,
              style: TextStyle(
                fontSize: 13,
                fontWeight: activo ? FontWeight.w600 : FontWeight.w500,
                color: activo ? Colors.white : MatixColors.muted,
              ),
            ),
          ),
        );
      }).toList(),
    );
  }
}

class _DateTimeRow extends StatelessWidget {
  const _DateTimeRow({
    required this.valor,
    required this.onPick,
    required this.onClear,
    required this.placeholder,
  });
  final DateTime? valor;
  final ValueChanged<DateTime?> onPick;
  final VoidCallback onClear;
  final String placeholder;

  Future<void> _pick(BuildContext context) async {
    final ahora = ahoraLima();
    final fecha = await showDatePicker(
      context: context,
      initialDate: valor ?? ahora,
      firstDate: DateTime(ahora.year - 1),
      lastDate: DateTime(ahora.year + 5),
    );
    if (fecha == null) return;
    if (!context.mounted) return;
    final hora = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(valor ?? ahora),
    );
    if (hora == null) return;
    onPick(
      DateTime.utc(fecha.year, fecha.month, fecha.day, hora.hour, hora.minute),
    );
  }

  @override
  Widget build(BuildContext context) {
    final hasVal = valor != null;
    return Row(
      children: [
        Expanded(
          child: InkWell(
            onTap: () => _pick(context),
            borderRadius: BorderRadius.circular(12),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
              decoration: BoxDecoration(
                color: MatixColors.card,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  Icon(Icons.event, size: 18, color: MatixColors.muted),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      hasVal
                          ? fechaYHoraMatix(
                              valor!,
                              'EEE d MMM',
                              union: ' a las ',
                            )
                          : placeholder,
                      style: TextStyle(
                        fontSize: 14,
                        color: hasVal ? MatixColors.text : MatixColors.muted,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        if (hasVal)
          IconButton(
            tooltip: 'Quitar',
            onPressed: onClear,
            icon: Icon(Icons.close, color: MatixColors.muted),
          ),
      ],
    );
  }
}

class _DropdownRef extends StatelessWidget {
  const _DropdownRef({
    required this.datos,
    required this.seleccionado,
    required this.onChanged,
    required this.itemNombre,
    required this.itemId,
    required this.placeholder,
  });
  final AsyncValue<List<Object>> datos;
  final String? seleccionado;
  final ValueChanged<String?> onChanged;
  final String Function(Object item) itemNombre;
  final String Function(Object item) itemId;
  final String placeholder;

  @override
  Widget build(BuildContext context) {
    return datos.when(
      loading: () => Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: MatixColors.card,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Text(
          'Cargando…',
          style: TextStyle(color: MatixColors.muted, fontSize: 13),
        ),
      ),
      error: (e, _) => Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: MatixColors.red.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Text(
          textoDeError(e),
          style: TextStyle(color: MatixColors.red, fontSize: 12),
        ),
      ),
      data: (items) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 14),
        decoration: BoxDecoration(
          color: MatixColors.card,
          borderRadius: BorderRadius.circular(12),
        ),
        child: DropdownButtonHideUnderline(
          child: DropdownButton<String?>(
            value: seleccionado,
            isExpanded: true,
            dropdownColor: MatixColors.cardHi,
            iconEnabledColor: MatixColors.muted,
            hint: Text(
              placeholder,
              style: TextStyle(color: MatixColors.muted, fontSize: 14),
            ),
            items: [
              DropdownMenuItem<String?>(
                value: null,
                child: Text(
                  placeholder,
                  style: TextStyle(color: MatixColors.muted, fontSize: 14),
                ),
              ),
              ...items.map((it) {
                // cast genérico
                final raw = it as dynamic;
                return DropdownMenuItem<String?>(
                  value: itemId(raw as Object),
                  child: Text(
                    itemNombre(raw),
                    style: TextStyle(color: MatixColors.text, fontSize: 14),
                  ),
                );
              }),
            ],
            onChanged: onChanged,
          ),
        ),
      ),
    );
  }
}

// ─── Subtareas inline ────────────────────────────────────────────────────

class _SubtareasInline extends ConsumerStatefulWidget {
  const _SubtareasInline({required this.tareaId});
  final String tareaId;
  @override
  ConsumerState<_SubtareasInline> createState() => _SubtareasInlineState();
}

class _SubtareasInlineState extends ConsumerState<_SubtareasInline> {
  final _nuevaCtrl = TextEditingController();
  bool _agregando = false;

  @override
  void dispose() {
    _nuevaCtrl.dispose();
    super.dispose();
  }

  /// Corre un cambio de subtarea y refresca; si falla (sin internet), lo
  /// dice en vez de quedarse callado.
  Future<void> _seguro(Future<void> Function() op) async {
    try {
      await op();
      ref.invalidate(subtareasDeProvider(widget.tareaId));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(SnackBar(content: Text(textoDeError(e))));
    }
  }

  Future<void> _agregar() async {
    // Dos Enter seguidos no crean la subtarea dos veces.
    if (_agregando) return;
    final t = _nuevaCtrl.text.trim();
    if (t.isEmpty) return;
    setState(() => _agregando = true);
    final repo = ref.read(tareasRepositoryProvider);
    try {
      final actuales = await ref.read(
        subtareasDeProvider(widget.tareaId).future,
      );
      await repo.crearSubtarea(
        tareaId: widget.tareaId,
        titulo: t,
        orden: actuales.length,
      );
      _nuevaCtrl.clear();
      ref.invalidate(subtareasDeProvider(widget.tareaId));
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
          ..clearSnackBars()
          ..showSnackBar(SnackBar(content: Text(textoDeError(e))));
      }
    } finally {
      if (mounted) setState(() => _agregando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final repo = ref.watch(tareasRepositoryProvider);
    final subs = ref.watch(subtareasDeProvider(widget.tareaId));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        subs.when(
          loading: () =>
              const SizedBox(height: 96, child: Esqueleto(filas: 2, alto: 40)),
          error: (e, _) => Text(
            'No pude cargar las subtareas. ${textoDeError(e)}',
            style: TextStyle(color: MatixColors.red, fontSize: 12),
          ),
          data: (lista) => Column(
            children: lista
                .map(
                  (s) => Container(
                    margin: const EdgeInsets.only(bottom: 6),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: MatixColors.card,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Row(
                      children: [
                        Semantics(
                          button: true,
                          checked: s.completada,
                          label: s.titulo,
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: () => _seguro(
                              () => repo.actualizarSubtarea(s.id, {
                                'completada': !s.completada,
                              }),
                            ),
                            child: Container(
                              width: 20,
                              height: 20,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: s.completada
                                    ? MatixColors.green
                                    : Colors.transparent,
                                border: s.completada
                                    ? null
                                    : Border.all(
                                        color: MatixColors.tinte.withValues(
                                          alpha: 0.18,
                                        ),
                                        width: 1.6,
                                      ),
                              ),
                              child: s.completada
                                  ? Icon(
                                      Icons.check,
                                      size: 13,
                                      color: MatixColors.bg,
                                    )
                                  : null,
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            s.titulo,
                            style: TextStyle(
                              fontSize: 13.5,
                              color: s.completada
                                  ? MatixColors.muted
                                  : MatixColors.text,
                              decoration: s.completada
                                  ? TextDecoration.lineThrough
                                  : TextDecoration.none,
                            ),
                          ),
                        ),
                        IconButton(
                          tooltip: 'Borrar subtarea',
                          iconSize: 18,
                          onPressed: () =>
                              _seguro(() => repo.borrarSubtarea(s.id)),
                          icon: Icon(
                            Icons.delete_outline,
                            color: MatixColors.muted,
                          ),
                        ),
                      ],
                    ),
                  ),
                )
                .toList(),
          ),
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _nuevaCtrl,
                decoration: const InputDecoration(
                  hintText: 'Añadir subtarea',
                  isDense: true,
                ),
                onSubmitted: (_) => _agregar(),
              ),
            ),
            const SizedBox(width: 8),
            IconButton(
              tooltip: 'Añadir subtarea',
              onPressed: _agregando ? null : _agregar,
              icon: Icon(Icons.add_circle, color: MatixColors.accent),
            ),
          ],
        ),
      ],
    );
  }
}

/// El formulario guarda las fechas como hora de pared de Lima (contenedor
/// UTC, ver `fechas_es.dart`): así Hoy, Mañana y el selector proponen la
/// hora de Lima aunque el teléfono esté en otra zona. Al guardar se pasa al
/// instante real.
DateTime? _aPared(DateTime? instante) =>
    instante == null ? null : ahoraLima(instante);

DateTime? _aInstante(DateTime? pared) =>
    pared == null ? null : limaAInstante(pared);
