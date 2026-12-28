import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/error_amable.dart';
import '../../../core/movimiento.dart';
import '../../../theme/matix_colors.dart';
import '../../../widgets/estados.dart';
import '../../../widgets/tarjeta_matix.dart';
import '../application/grabadora.dart';
import '../application/ingles_providers.dart';
import '../data/idiomas_repository.dart';
import '../domain/frases_ingles.dart';
import 'frases_screen.dart';

const int _segundos = 60;

/// Un minuto hablando sin guion, una vez por semana. Se escucha, se anota lo
/// que faltó y se compara con el primero.
class MinutoScreen extends ConsumerStatefulWidget {
  const MinutoScreen({super.key});

  @override
  ConsumerState<MinutoScreen> createState() => _MinutoScreenState();
}

class _MinutoScreenState extends ConsumerState<MinutoScreen>
    with WidgetsBindingObserver {
  Timer? _reloj;
  DateTime? _desde;
  String? _archivo;
  bool _ocupado = false;

  /// La práctica que está sonando.
  String? _suena;

  bool get _grabando => _desde != null;
  int get _van => _desde == null
      ? 0
      : DateTime.now().difference(_desde!).inSeconds.clamp(0, _segundos);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _reloj?.cancel();
    super.dispose();
  }

  /// Sale de la app a medias: se guarda lo que haya.
  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s == AppLifecycleState.paused && _grabando) _parar();
  }

  Future<void> _empezar() async {
    if (_ocupado) return;
    setState(() => _ocupado = true);
    final archivo = 'minuto-${DateTime.now().millisecondsSinceEpoch}.m4a';
    var ok = false;
    String? error;
    try {
      ok = await ref.read(grabadoraProvider).empezar(archivo);
    } catch (e) {
      error = 'No pude grabar. ${explicarError(e)}';
    }
    if (!mounted) return;
    setState(() {
      _ocupado = false;
      if (!ok) return;
      _archivo = archivo;
      _desde = DateTime.now();
      _suena = null;
    });
    if (!ok) {
      _decir(
        error ??
            'Falta el permiso del micrófono. Actívalo en los ajustes del '
                'teléfono.',
      );
      return;
    }
    _reloj = Timer.periodic(const Duration(milliseconds: 250), (_) {
      if (!mounted) return;
      if (_van >= _segundos) {
        _parar();
      } else {
        setState(() {});
      }
    });
  }

  Future<void> _parar() async {
    final van = _van, archivo = _archivo;
    if (!_grabando || archivo == null) return;
    _reloj?.cancel();
    final g = ref.read(grabadoraProvider);
    final c = ProviderScope.containerOf(context, listen: false);
    final tema = _tema(_minutos());
    setState(() {
      _desde = null;
      _archivo = null;
      _ocupado = true;
    });
    try {
      if (van < 5) {
        await g.descartar();
        _decir('Fue muy corto. Prueba al menos unos segundos.');
      } else {
        await g.parar();
        Tacto.exito();
        await anotarDiaIngles(
          c,
          TipoPractica.minuto,
          cuenta: van,
          tema: tema.$1,
          archivo: archivo,
        );
      }
    } catch (e) {
      _decir('No pude guardarlo. ${explicarError(e)}');
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  void _decir(String t) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(SnackBar(content: Text(t)));
  }

  List<Practica> _minutos() => [
    for (final p in ref.read(practicasInglesProvider).valueOrNull ?? const [])
      if (p.tipo == TipoPractica.minuto) p,
  ];

  (String, String) _tema(List<Practica> m) =>
      kTemasMinuto[m.length % kTemasMinuto.length];

  Future<void> _oir(Practica p) async {
    final g = ref.read(grabadoraProvider);
    if (_suena == p.id) return g.callar();
    final a = p.archivo;
    if (a == null || !await g.existe(a)) {
      _decir('Ese audio está en el teléfono donde lo grabaste.');
      return;
    }
    try {
      await g.reproducir(
        a,
        alTerminar: () {
          if (mounted && _suena == p.id) setState(() => _suena = null);
        },
      );
      if (mounted) setState(() => _suena = p.id);
    } catch (e) {
      _decir('No pude reproducirlo. ${explicarError(e)}');
    }
  }

  Future<void> _borrar(Practica p) async {
    final si = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('¿Borrar esta grabación?'),
        content: const Text('El audio no se puede recuperar.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(c).pop(false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(c).pop(true),
            child: const Text('Borrar'),
          ),
        ],
      ),
    );
    if (si != true || !mounted) return;
    try {
      await ref.read(idiomasRepositoryProvider).borrarPractica(p.id);
      if (p.archivo != null) {
        await ref.read(grabadoraProvider).borrar(p.archivo!);
      }
    } catch (e) {
      _decir('No pude borrarla. ${explicarError(e)}');
    }
    ref.invalidate(practicasInglesProvider);
  }

  @override
  Widget build(BuildContext context) {
    // Vivo mientras la pantalla esté abierta: al salir suelta el micrófono.
    ref.watch(grabadoraProvider);
    final a = ref.watch(practicasInglesProvider);
    final lista = [
      for (final p in a.valueOrNull ?? const <Practica>[])
        if (p.tipo == TipoPractica.minuto) p,
    ];
    final tema = _tema(lista);
    final gris = TextStyle(fontSize: 14, height: 1.4, color: MatixColors.muted);
    return Scaffold(
      appBar: AppBar(title: const Text('Tu minuto')),
      body: a.isLoading && !a.hasValue
          ? const Padding(
              padding: EdgeInsets.all(20),
              child: Esqueleto(filas: 3, alto: 110),
            )
          : a.hasError && !a.hasValue
          ? EstadoError(
              texto: 'No pude cargar tus grabaciones.',
              onReintentar: () => ref.invalidate(practicasInglesProvider),
            )
          : ListView(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
              children: [
                TarjetaMatix(
                  child: Column(
                    children: [
                      Text(tema.$1, textAlign: TextAlign.center, style: gris),
                      const SizedBox(height: 6),
                      Text(
                        tema.$2,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 22,
                          height: 1.3,
                          fontWeight: FontWeight.w700,
                          color: MatixColors.text,
                        ),
                      ),
                      const SizedBox(height: 18),
                      Text(
                        '${_grabando ? _segundos - _van : _segundos}',
                        style: TextStyle(
                          fontSize: 48,
                          fontWeight: FontWeight.w700,
                          color: _grabando
                              ? MatixColors.red
                              : MatixColors.muted,
                        ),
                      ),
                      const SizedBox(height: 12),
                      SizedBox(
                        width: double.infinity,
                        height: 54,
                        child: FilledButton.icon(
                          onPressed: _ocupado
                              ? null
                              : _grabando
                              ? _parar
                              : _empezar,
                          icon: Icon(_grabando ? Icons.stop : Icons.mic),
                          label: Text(_grabando ? 'Terminar' : 'Grabar'),
                        ),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        'Sin leer y sin parar. Si te falta una palabra, da la '
                        'vuelta y sigue. El audio se queda en tu teléfono.',
                        textAlign: TextAlign.center,
                        style: gris,
                      ),
                    ],
                  ),
                ),
                if (lista.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  Text(
                    'Escúchate y anota lo que te faltó: esas frases son tu '
                    'tarea de la semana.',
                    style: gris,
                  ),
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    onPressed: _grabando
                        ? null
                        : () async {
                            if (await agregarFrase(context)) {
                              _decir('Ya está en tu repaso.');
                            }
                          },
                    icon: const Icon(Icons.add),
                    label: const Text('Agregar una frase que me faltó'),
                  ),
                  const SizedBox(height: 16),
                ],
                for (final (i, p) in lista.indexed)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: IconButton.filledTonal(
                      tooltip: _suena == p.id ? 'Parar' : 'Escuchar',
                      icon: Icon(
                        _suena == p.id ? Icons.stop : Icons.play_arrow,
                      ),
                      onPressed: _grabando ? null : () => _oir(p),
                    ),
                    title: Text(
                      i == lista.length - 1 && lista.length > 1
                          ? 'El primero'
                          : DateFormat("d 'de' MMMM", 'es').format(p.dia),
                    ),
                    subtitle: Text(
                      [?p.tema, '${p.cuenta} segundos'].join(' · '),
                    ),
                    trailing: IconButton(
                      tooltip: 'Borrar',
                      icon: Icon(
                        Icons.delete_outline,
                        color: MatixColors.muted,
                      ),
                      onPressed: _grabando ? null : () => _borrar(p),
                    ),
                  ),
              ],
            ),
    );
  }
}
