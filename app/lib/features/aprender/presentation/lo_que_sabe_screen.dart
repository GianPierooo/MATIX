import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/aprender/aprender_providers.dart';
import '../../../core/aprender/memoria.dart';
import '../../../core/aprender/motor.dart';
import '../../../core/aprender/sabido.dart';
import '../../../theme/area_colors.dart';
import '../../../theme/matix_colors.dart';
import '../../asistente/conversar/conversar_providers.dart';
import '../../asistente/entender/por_confirmar.dart';
import '../../finanzas/providers/movimientos_providers.dart';
import '../../tareas/providers/tareas_providers.dart';
import '../providers/lo_que_sabe_providers.dart';

/// "Lo que Matix sabe de ti": todo lo aprendido, por área y con el porqué.
/// Se corrige, se olvida de a una o entero, y se pausa. Sin IA.
class LoQueSabeScreen extends ConsumerStatefulWidget {
  const LoQueSabeScreen({super.key});

  @override
  ConsumerState<LoQueSabeScreen> createState() => _LoQueSabeScreenState();
}

/// Las áreas que se pueden pausar.
const _pausables = {
  AreaAprender.plata,
  AreaAprender.tareas,
  AreaAprender.avisos,
  AreaAprender.sueno,
  AreaAprender.chat,
};

/// Si el botón de pausa del área manda. El chat va aparte: la pausa general
/// no lo toca, así que su botón vale siempre.
bool _conBoton(AreaAprender a, Memoria m) =>
    _pausables.contains(a) && (a == AreaAprender.chat || !m.pausaTotal);

/// Cuántas se ven de un área antes de "Ver las demás".
const _aLaVista = 5;

class _LoQueSabeScreenState extends ConsumerState<LoQueSabeScreen> {
  final _abiertas = <AreaAprender>{};
  bool _leida = false;

  @override
  void initState() {
    super.initState();
    ref.read(memoriaAprenderProvider.notifier).listo.then((_) {
      if (mounted) setState(() => _leida = true);
    });
  }

  MemoriaAprenderNotifier get _memoria =>
      ref.read(memoriaAprenderProvider.notifier);

  Future<void> _olvidar(Sabido s) async {
    final t = s.tema;
    await (t != null ? _memoria.olvidar(t) : s.alOlvidar!());
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(content: Text('Olvidado. Empiezo a mirar de cero.')),
      );
  }

  Future<void> _corregir(Sabido s) async {
    String? nuevo;
    if (s.esHora) {
      final m = int.parse(s.valor!);
      final h = await showTimePicker(
        context: context,
        initialTime: TimeOfDay(hour: m ~/ 60, minute: m % 60),
        helpText: '¿Qué hora es la buena?',
      );
      if (h != null) nuevo = '${h.hour * 60 + h.minute}';
    } else {
      nuevo = await showModalBottomSheet<String>(
        context: context,
        showDragHandle: true,
        isScrollControlled: true,
        backgroundColor: MatixColors.card,
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.7,
        ),
        builder: (ctx) => ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.only(bottom: 24),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Text(
                '¿Cuál es la buena?',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: MatixColors.text,
                ),
              ),
            ),
            for (final e in s.opciones.entries)
              ListTile(
                title: Text(e.value),
                trailing: e.key == s.valor
                    ? Icon(Icons.check, color: MatixColors.accent)
                    : null,
                onTap: () => Navigator.pop(ctx, e.key),
              ),
          ],
        ),
      );
    }
    if (nuevo != null) await _memoria.corregir(s.tema!, nuevo);
  }

  Future<void> _olvidarTodo() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('¿Olvidar todo lo que sé de ti?'),
        content: const Text(
          'Borro lo aprendido y vuelvo a mirar de cero. Tus movimientos, '
          'tareas y atajos no se tocan. No se puede deshacer.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(
              'Olvidar todo',
              style: TextStyle(color: MatixColors.red),
            ),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    await olvidarTodoLoSabido(
      ProviderScope.containerOf(context, listen: false),
    );
  }

  @override
  Widget build(BuildContext context) {
    final todo = ref.watch(todoLoSabidoProvider);
    final memoria = ref.watch(memoriaAprenderProvider);
    final movs = ref.watch(movimientosListProvider);
    final tareas = ref.watch(tareasProvider);
    final cargando =
        !_leida ||
        (movs.isLoading && !movs.hasValue) ||
        (tareas.isLoading && !tareas.hasValue);
    final fallo =
        (movs.hasError && !movs.hasValue) ||
        (tareas.hasError && !tareas.hasValue);

    final frase = _leida
        ? fraseDeLaSemana(todo, memoria, DateTime.now())
        : null;
    if (frase != null && memoria.frase?.clave != frase.id) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _memoria.verFrase(frase.id);
      });
    }

    final areas = [
      for (final a in AreaAprender.values)
        if (todo.any((s) => s.area == a) ||
            (_leida && _conBoton(a, memoria) && memoria.pausadas.contains(a)))
          a,
    ];

    return Scaffold(
      backgroundColor: MatixColors.bg,
      appBar: AppBar(title: const Text('Lo que Matix sabe de ti')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          Text(
            'Solo cuento lo que repites; no uso IA. Con dos veces te lo '
            'ofrezco y con tres lo dejo puesto, siempre a la vista. En tu '
            'plata nunca decido por ti.',
            style: TextStyle(fontSize: 13, color: MatixColors.muted),
          ),
          if (frase != null) ...[
            const SizedBox(height: 12),
            _Frase(
              sabido: frase,
              onSi: () => aceptarFrase(_memoria, frase),
              onNo: () => rechazarFrase(_memoria, frase),
            ),
          ],
          if (fallo) ...[
            const SizedBox(height: 16),
            _Nota(
              'No pude cargar todo. Puede faltar algo aquí.',
              boton: 'Reintentar',
              onBoton: () {
                ref.invalidate(movimientosListProvider);
                ref.invalidate(tareasProvider);
              },
            ),
          ],
          if (cargando)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 40),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (areas.isEmpty && !fallo)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 32),
              child: Text(
                memoria.pausaTotal
                    ? 'Estoy en pausa: no miro ni propongo nada.'
                    : 'Todavía no sé nada de ti. Usa la app como siempre y '
                          'aquí verás lo que voy notando.',
                textAlign: TextAlign.center,
                style: TextStyle(color: MatixColors.muted),
              ),
            )
          else
            for (final a in areas)
              ..._area(a, todo, memoria.pausadas.contains(a)),
          const _Rotulo('CÓMO APRENDO'),
          SwitchListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 4),
            title: const Text('Aprender de tu plata, tus horas y tus avisos'),
            subtitle: const Text(
              'Apagado no miro ni propongo. Lo del chat va aparte',
            ),
            value: _leida && !memoria.pausaTotal,
            onChanged: _leida ? (v) => _memoria.pausarTodo(!v) : null,
          ),
          SwitchListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 4),
            title: const Text('Matix me pregunta lo que falta'),
            subtitle: const Text('Hasta tres preguntas, después de guardar'),
            value: ref.watch(mePreguntaProvider).value ?? true,
            onChanged: ref.read(mePreguntaProvider.notifier).poner,
          ),
          SwitchListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 4),
            title: const Text('Confirmar pagos y deudas antes de guardar'),
            subtitle: const Text('También las metas, por voz o escritas'),
            value: ref.watch(confirmarPagosProvider).value ?? true,
            onChanged: ref.read(confirmarPagosProvider.notifier).poner,
          ),
          if (todo.isNotEmpty) ...[
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                onPressed: _olvidarTodo,
                child: Text(
                  'Olvidar todo',
                  style: TextStyle(color: MatixColors.red),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  List<Widget> _area(AreaAprender a, List<Sabido> todo, bool pausada) {
    final suyos = [
      for (final s in todo)
        if (s.area == a) s,
    ]..sort((x, y) => _orden(x).compareTo(_orden(y)));
    final abierta = _abiertas.contains(a) || suyos.length <= _aLaVista + 1;
    final visibles = abierta ? suyos : suyos.take(_aLaVista).toList();
    // Con la pausa general, el interruptor de abajo es el que manda.
    final conPausa = _conBoton(a, ref.read(memoriaAprenderProvider));
    return [
      _Rotulo(
        a.nombre.toUpperCase(),
        area: _color(a),
        accion: !conPausa
            ? null
            : TextButton(
                onPressed: () => _memoria.pausar(a, !pausada),
                child: Text(pausada ? 'Reanudar' : 'Pausar'),
              ),
      ),
      if (pausada && conPausa)
        _Nota(switch (a) {
          AreaAprender.plata =>
            'En pausa: no miro ni propongo nada de tu plata.',
          AreaAprender.chat => 'En pausa: no uso ni aprendo tus palabras.',
          AreaAprender.avisos =>
            'En pausa: tus avisos suenan como siempre y no te pregunto si '
                'los bajo.',
          AreaAprender.sueno =>
            'En pausa: no miro a qué hora te acuestas ni lo que pides en la '
                'cama. Sin plan gradual: la rutina va a tu hora guardada.',
          _ => 'En pausa: no miro a qué hora terminas tus tareas.',
        }),
      for (final s in visibles)
        _Tarjeta(
          key: ValueKey(s.id),
          sabido: s,
          onOlvidar: () => _olvidar(s),
          onCorregir: s.sePuedeCorregir ? () => _corregir(s) : null,
        ),
      if (!abierta)
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton(
            onPressed: () => setState(() => _abiertas.add(a)),
            child: Text('Ver las otras ${suyos.length - _aLaVista}'),
          ),
        ),
    ];
  }

  static int _orden(Sabido s) => switch (s.nivel) {
    NivelAprender.puesto => 0,
    NivelAprender.sugiere => 1,
    NivelAprender.nada => 2,
  };

  static AreaMatix _color(AreaAprender a) => switch (a) {
    AreaAprender.plata => AreaMatix.finanzas,
    AreaAprender.tareas || AreaAprender.avisos => AreaMatix.tareas,
    AreaAprender.agenda => AreaMatix.agenda,
    AreaAprender.comida || AreaAprender.entreno => AreaMatix.nutricion,
    AreaAprender.sueno || AreaAprender.chat => AreaMatix.matix,
  };
}

class _Rotulo extends StatelessWidget {
  const _Rotulo(this.texto, {this.area, this.accion});
  final String texto;
  final AreaMatix? area;
  final Widget? accion;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 16, 0, 6),
    child: ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 40),
      child: Row(
        children: [
          Expanded(
            child: Text(
              texto,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.8,
                color: area?.fg ?? MatixColors.muted,
              ),
            ),
          ),
          ?accion,
        ],
      ),
    ),
  );
}

class _Tarjeta extends StatelessWidget {
  const _Tarjeta({
    super.key,
    required this.sabido,
    required this.onOlvidar,
    required this.onCorregir,
  });
  final Sabido sabido;
  final VoidCallback onOlvidar;
  final VoidCallback? onCorregir;

  @override
  Widget build(BuildContext context) {
    // Solo lo del motor dice qué hace con lo que sabe; lo del chat ya lo
    // cuenta en su propio detalle.
    final que = sabido.tema == null
        ? null
        : sabido.nivel == NivelAprender.puesto
        ? 'Lo dejo puesto'
        : 'Te lo ofrezco';
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.fromLTRB(14, 10, 4, 10),
      decoration: BoxDecoration(
        color: MatixColors.card,
        border: Border.all(color: MatixColors.hairline),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  sabido.texto,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: MatixColors.text,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  que == null ? sabido.porque : '${sabido.porque}. $que',
                  style: TextStyle(fontSize: 13, color: MatixColors.muted),
                ),
              ],
            ),
          ),
          if (onCorregir != null)
            IconButton(
              tooltip: 'Corregir',
              icon: Icon(Icons.edit_outlined, color: MatixColors.muted),
              onPressed: onCorregir,
            ),
          IconButton(
            tooltip: 'Olvidar',
            icon: Icon(Icons.close, color: MatixColors.muted),
            onPressed: onOlvidar,
          ),
        ],
      ),
    );
  }
}

/// Lo único que Matix comenta por su cuenta, a lo más una vez por semana.
class _Frase extends StatelessWidget {
  const _Frase({required this.sabido, required this.onSi, required this.onNo});
  final Sabido sabido;
  final VoidCallback onSi;
  final VoidCallback onNo;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.fromLTRB(14, 14, 14, 8),
    decoration: BoxDecoration(
      color: AreaMatix.matix.bg,
      borderRadius: BorderRadius.circular(12),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          sabido.pregunta!,
          style: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w600,
            color: MatixColors.text,
          ),
        ),
        const SizedBox(height: 4),
        Wrap(
          children: [
            TextButton(onPressed: onSi, child: const Text('Sí, déjalo así')),
            TextButton(onPressed: onNo, child: const Text('No, olvídalo')),
          ],
        ),
      ],
    ),
  );
}

class _Nota extends StatelessWidget {
  const _Nota(this.texto, {this.boton, this.onBoton});
  final String texto;
  final String? boton;
  final VoidCallback? onBoton;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
    child: Row(
      children: [
        Expanded(
          child: Text(
            texto,
            style: TextStyle(fontSize: 13, color: MatixColors.muted),
          ),
        ),
        if (boton != null) TextButton(onPressed: onBoton, child: Text(boton!)),
      ],
    ),
  );
}
