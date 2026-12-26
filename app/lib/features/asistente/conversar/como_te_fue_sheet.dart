import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/comandos/fechas_es.dart' show ahoraLima, limaAInstante;
import '../../../core/hub_refresh.dart';
import '../../../theme/matix_colors.dart';
import '../../tareas/domain/tarea.dart';
import '../../tareas/providers/tareas_providers.dart';
import 'asunto.dart';
import 'conversador.dart';
import 'conversar_providers.dart';

/// Abre "¿Cómo te fue?" de la tarea [id] (la tarjeta de Hoy).
Future<void> mostrarComoTeFue(BuildContext context, String id) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => ComoTeFue(tareaId: id),
    );

enum _Paso { comoFue, cuanto, freno, falto, rato }

/// Dos toques como mucho: cómo fue y, según eso, cuánto tomó o qué frenó.
class ComoTeFue extends ConsumerStatefulWidget {
  const ComoTeFue({super.key, required this.tareaId});
  final String tareaId;

  @override
  ConsumerState<ComoTeFue> createState() => _ComoTeFueState();
}

class _ComoTeFueState extends ConsumerState<ComoTeFue> {
  Tarea? _t;
  _Paso _paso = _Paso.comoFue;
  bool _ocupado = false;
  String? _error;
  int _minutos = 30;
  List<DateTime> _ratos = const [];
  final _falto = TextEditingController();

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  @override
  void dispose() {
    _falto.dispose();
    super.dispose();
  }

  Future<void> _cargar() async {
    try {
      final t = await ref
          .read(tareasRepositoryProvider)
          .obtener(widget.tareaId);
      if (!mounted) return;
      setState(() {
        _t = t;
        _error = null;
        if (t.completada) _paso = _Paso.cuanto;
      });
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'No pude abrir la tarea. Revisa tu conexión.');
      }
    }
  }

  Asunto get _asunto => asuntoDe(_t!.titulo);

  Future<void> _anotar(String que, String como, {String? valor}) => ref
      .read(habitosRepoProvider)
      .anotar(_asunto, que, como, valor: valor, tareaId: widget.tareaId);

  /// Corre [f]; si falla lo dice y deja todo como estaba.
  Future<void> _hacer(Future<void> Function() f) async {
    if (_ocupado) return;
    setState(() {
      _ocupado = true;
      _error = null;
    });
    try {
      await f();
    } catch (_) {
      _error = 'No pude guardarlo. Revisa tu conexión e inténtalo otra vez.';
    }
    if (mounted) setState(() => _ocupado = false);
  }

  void _cerrar(String aviso) {
    ref.invalidate(avisosSeguimientoProvider);
    ref.invalidate(loAprendidoProvider);
    invalidarHub(ref);
    final m = ScaffoldMessenger.maybeOf(context);
    Navigator.pop(context);
    m
      ?..clearSnackBars()
      ..showSnackBar(SnackBar(content: Text(aviso)));
  }

  Future<void> _listo() => _hacer(() async {
    await ref
        .read(tareasRepositoryProvider)
        .marcarCompletada(widget.tareaId, completada: true);
    _paso = _Paso.cuanto;
  });

  Future<void> _tomo(int? min) => _hacer(() async {
    if (min != null) await _anotar('minutos', 'dato', valor: '$min');
    await _anotar('seguimiento', 'listo');
    if (mounted)
      _cerrar(min == null ? 'Bien ahí.' : 'Bien ahí, lo tengo en cuenta.');
  });

  /// Busca otros ratos libres de [min] minutos.
  Future<void> _buscar(int min) async {
    final t = _t!;
    _minutos = min;
    _ratos = ratosLibres(
      await ref.read(agendaLibreProvider)(),
      ahoraLima(),
      min: min,
      excluirTareaId: t.id,
    );
    _paso = _Paso.rato;
  }

  Future<void> _separar(DateTime pared) => _hacer(() async {
    final ini = limaAInstante(pared);
    await ref.read(tareasRepositoryProvider).actualizar(widget.tareaId, {
      'bloque_inicio': ini.toIso8601String(),
      'bloque_fin': ini.add(Duration(minutes: _minutos)).toIso8601String(),
    });
    if (mounted) {
      _cerrar('Separado: ${Conversador.momento(pared, ahoraLima())}');
    }
  });

  int get _duroAntes {
    final i = _t?.bloqueInicio, f = _t?.bloqueFin;
    final m = i == null || f == null ? 30 : f.difference(i).inMinutes;
    return m < 10 ? 30 : m;
  }

  List<Widget> _opciones() {
    Widget b(String t, Future<void> Function() f) => OutlinedButton(
      onPressed: _ocupado ? null : f,
      style: OutlinedButton.styleFrom(
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 16),
      ),
      child: Text(t),
    );
    switch (_paso) {
      case _Paso.comoFue:
        return [
          b('La terminé', _listo),
          b(
            'Avancé una parte',
            () async => setState(() => _paso = _Paso.freno),
          ),
          b('No pude', () async => setState(() => _paso = _Paso.freno)),
        ];
      case _Paso.cuanto:
        return [
          for (final (t, m) in const [
            ('15 minutos', 15), ('30 minutos', 30), ('1 hora', 60), //
            ('2 horas', 120), ('4 horas', 240),
          ])
            b(t, () => _tomo(m)),
          b('No me acuerdo', () => _tomo(null)),
        ];
      case _Paso.freno:
        return [
          b(
            'Me faltó tiempo',
            () => _hacer(() async {
              await _buscar(_duroAntes);
              await _anotar('seguimiento', 'no_pude', valor: 'tiempo');
            }),
          ),
          b('Me faltó algo', () async => setState(() => _paso = _Paso.falto)),
          b(
            'Depende de otra persona',
            () => _hacer(() async {
              await _anotar('seguimiento', 'espera', valor: 'otro');
              if (mounted)
                _cerrar('Te vuelvo a preguntar en tres días, en Hoy.');
            }),
          ),
          b(
            'No tuve ganas',
            () => _hacer(() async {
              await _buscar(10);
              await _anotar('seguimiento', 'no_pude', valor: 'ganas');
            }),
          ),
        ];
      case _Paso.falto:
        return [
          TextField(
            controller: _falto,
            autofocus: true,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(
              labelText: '¿Qué te faltó?',
              hintText: 'La foto carnet',
            ),
            onChanged: (_) => setState(() {}),
          ),
          FilledButton(
            onPressed: _ocupado || _falto.text.trim().isEmpty
                ? null
                : () => _hacer(() async {
                    final que = _falto.text.trim();
                    await ref
                        .read(tareasRepositoryProvider)
                        .crearSubtarea(
                          tareaId: widget.tareaId,
                          titulo: 'Conseguir: $que',
                        );
                    await _anotar('seguimiento', 'no_pude', valor: 'falto');
                    if (mounted) _cerrar('Lo puse como paso de la tarea.');
                  }),
            child: const Text('Ponerlo como paso'),
          ),
        ];
      case _Paso.rato:
        return [
          for (final r in _ratos)
            b(_mayus(Conversador.momento(r, ahoraLima())), () => _separar(r)),
          b('Ahora no', () async => _cerrar('Sigue en tus tareas, sin apuro.')),
        ];
    }
  }

  static String _mayus(String s) => s[0].toUpperCase() + s.substring(1);

  String get _pregunta => switch (_paso) {
    _Paso.comoFue => '¿Cómo te fue?',
    _Paso.cuanto => '¿Cuánto te tomó?',
    _Paso.freno => '¿Qué te frenó?',
    _Paso.falto => 'Lo ponemos primero',
    _Paso.rato when _ratos.isEmpty =>
      'No encontré un rato libre esta semana. Elige el día en la tarea.',
    _Paso.rato when _minutos == 10 => 'Solo 10 minutos para arrancar. ¿Cuándo?',
    _Paso.rato => 'Busquemos otro rato',
  };

  @override
  Widget build(BuildContext context) {
    final t = _t;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        0,
        20,
        20 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (t == null && _error == null)
              const Padding(
                padding: EdgeInsets.all(32),
                child: Center(child: CircularProgressIndicator()),
              ),
            if (t != null) ...[
              Text(
                t.titulo,
                style: TextStyle(fontSize: 13, color: MatixColors.muted),
              ),
              const SizedBox(height: 4),
              Text(
                _pregunta,
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: MatixColors.text,
                ),
              ),
              const SizedBox(height: 16),
              for (final w in _opciones())
                Padding(padding: const EdgeInsets.only(bottom: 8), child: w),
            ],
            if (_error != null) ...[
              Text(_error!, style: TextStyle(color: MatixColors.red)),
              if (t == null)
                TextButton(onPressed: _cargar, child: const Text('Reintentar')),
            ],
          ],
        ),
      ),
    );
  }
}
