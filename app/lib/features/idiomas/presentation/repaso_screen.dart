import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/error_amable.dart';
import '../../../core/movimiento.dart';
import '../../../theme/matix_colors.dart';
import '../../../widgets/animados.dart';
import '../../metas/providers/metas_providers.dart';
import '../application/ingles_providers.dart';
import '../data/idiomas_repository.dart';
import '../domain/repaso.dart';
import 'boton_oir.dart';
import 'repite_screen.dart';

/// Una frase a la vez: la ve en español, la dice en inglés, comprueba y
/// marca cómo le fue. Las que no salen vuelven al final de la sesión.
class RepasoScreen extends ConsumerStatefulWidget {
  const RepasoScreen({super.key, required this.frases});
  final List<Tarjeta> frases;

  @override
  ConsumerState<RepasoScreen> createState() => _RepasoScreenState();
}

class _RepasoScreenState extends ConsumerState<RepasoScreen> {
  late final List<Tarjeta> _cola = [...widget.frases];

  /// Ya respondidas una vez: al volver no se guardan de nuevo.
  final _respondidas = <String>{};
  int _i = 0;
  bool _abierta = false;
  bool _guardando = false;
  bool _terminada = false;

  Tarjeta get _t => _cola[_i];

  void _ver() {
    setState(() => _abierta = true);
    oirEnIngles(context, ref, _t.texto);
  }

  Future<void> _guardar(Tarjeta nueva, {bool vuelve = false}) async {
    if (_guardando) return;
    final t = _t;
    setState(() => _guardando = true);
    try {
      if (!_respondidas.contains(t.llave)) {
        await ref.read(idiomasRepositoryProvider).guardarTarjeta(nueva);
        _respondidas.add(t.llave);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _guardando = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('No pude guardarla. ${explicarError(e)}')),
      );
      return;
    }
    if (!mounted) return;
    Tacto.ligero();
    if (vuelve) _cola.add(t);
    final fin = _i + 1 >= _cola.length;
    setState(() {
      _guardando = false;
      if (fin) {
        _terminada = true;
      } else {
        _i++;
        _abierta = false;
      }
    });
    if (fin) await _cerrar();
  }

  Future<void> _cerrar() async {
    final c = ProviderScope.containerOf(context, listen: false);
    celebrar(context, texto: 'Inglés de hoy, hecho');
    try {
      await anotarDiaIngles(
        c,
        TipoPractica.repaso,
        cuenta: _respondidas.length,
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Tus frases quedaron, pero no pude marcar el día. '
              '${explicarError(e)}',
            ),
          ),
        );
      }
    } finally {
      c.invalidate(tarjetasInglesProvider);
    }
  }

  void _responder(Respuesta r) =>
      _guardar(responder(_t, r, hoyMetas()), vuelve: r == Respuesta.noMeSalio);

  @override
  void deactivate() {
    ref.read(vozInglesProvider).callar();
    super.deactivate();
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      // Si sale a medias, lo respondido ya quedó guardado.
      onPopInvokedWithResult: (_, _) {
        if (_respondidas.isNotEmpty && !_terminada) {
          final c = ProviderScope.containerOf(context, listen: false);
          c.invalidate(tarjetasInglesProvider);
          if (_respondidas.length >= kMinimoFrases) {
            anotarDiaIngles(
              c,
              TipoPractica.repaso,
              cuenta: _respondidas.length,
            ).catchError((_) {});
          }
        }
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(
            _terminada ? 'Listo por hoy' : '${_i + 1} de ${_cola.length}',
          ),
        ),
        body: SafeArea(child: _terminada ? _fin(context) : _frase(context)),
      ),
    );
  }

  Widget _frase(BuildContext context) {
    final t = _t;
    final repetida = _respondidas.contains(t.llave);
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
      child: Column(
        children: [
          BarraAnimada(valor: _i / _cola.length, color: MatixColors.purple),
          Expanded(
            child: Center(
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      repetida
                          ? 'Otra vez'
                          : t.esNueva
                          ? 'Frase nueva'
                          : 'Repaso',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: MatixColors.purple,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      t.es,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 24,
                        height: 1.3,
                        fontWeight: FontWeight.w600,
                        color: MatixColors.text,
                      ),
                    ),
                    const SizedBox(height: 24),
                    if (!_abierta)
                      Text(
                        'Dila en inglés, en voz alta. Si no sale, no pasa nada.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 14,
                          color: MatixColors.muted,
                        ),
                      )
                    else ...[
                      Text(
                        t.texto,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 26,
                          height: 1.3,
                          fontWeight: FontWeight.w700,
                          color: MatixColors.purple,
                        ),
                      ),
                      const SizedBox(height: 12),
                      BotonesOir(t.texto),
                    ],
                  ],
                ),
              ),
            ),
          ),
          if (!_abierta)
            SizedBox(
              width: double.infinity,
              height: 54,
              child: FilledButton(
                onPressed: _ver,
                child: const Text('Ver y escuchar'),
              ),
            )
          else ...[
            if (t.esNueva && !repetida)
              TextButton(
                onPressed: _guardando
                    ? null
                    : () => _guardar(yaMeLaSe(t, hoyMetas())),
                child: const Text('Ya me la sé, no la repitas'),
              ),
            Row(
              children: [
                for (final (i, r) in Respuesta.values.indexed) ...[
                  if (i > 0) const SizedBox(width: 8),
                  Expanded(
                    child: SizedBox(
                      height: 54,
                      child: FilledButton.tonal(
                        style: FilledButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                          backgroundColor: switch (r) {
                            Respuesta.noMeSalio => MatixColors.red,
                            Respuesta.meCosto => MatixColors.amber,
                            Respuesta.meSalio => MatixColors.green,
                          }.withValues(alpha: 0.18),
                          foregroundColor: MatixColors.text,
                        ),
                        onPressed: _guardando ? null : () => _responder(r),
                        child: Text(
                          r.etiqueta,
                          textAlign: TextAlign.center,
                          style: const TextStyle(fontSize: 14),
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _fin(BuildContext context) {
    final n = _respondidas.length;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              n == 1 ? '1 frase hoy' : '$n frases hoy',
              style: TextStyle(
                fontSize: 26,
                fontWeight: FontWeight.w700,
                color: MatixColors.text,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Ahora repítelas para soltar la lengua. Son unos minutos.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 15, color: MatixColors.muted),
            ),
            const SizedBox(height: 24),
            SizedBox(
              width: double.infinity,
              height: 54,
              child: FilledButton(
                onPressed: () => Navigator.of(context).pushReplacement(
                  MaterialPageRoute<void>(
                    builder: (_) =>
                        RepiteScreen(frases: widget.frases.take(8).toList()),
                  ),
                ),
                child: const Text('Repetirlas en voz alta'),
              ),
            ),
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Terminar aquí'),
            ),
          ],
        ),
      ),
    );
  }
}
