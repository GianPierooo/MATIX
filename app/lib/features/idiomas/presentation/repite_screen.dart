import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/movimiento.dart';
import '../../../theme/matix_colors.dart';
import '../../../widgets/animados.dart';
import '../../matix/data/dictado_nativo_service.dart';
import '../application/ingles_providers.dart';
import '../data/idiomas_repository.dart';
import '../domain/comparar.dart';
import '../domain/repaso.dart';
import 'boton_oir.dart';

/// Escucha, repite y mira qué palabras te reconoció el teléfono.
class RepiteScreen extends ConsumerStatefulWidget {
  const RepiteScreen({super.key, required this.frases});
  final List<Tarjeta> frases;

  @override
  ConsumerState<RepiteScreen> createState() => _RepiteScreenState();
}

class _RepiteScreenState extends ConsumerState<RepiteScreen> {
  late final DictadoNativoService _oido = ref.read(oidoInglesProvider)(
    (v) => mejorVersion(_texto, v),
  );
  int _i = 0;
  bool _escuchando = false;
  bool _terminado = false;
  Comparacion? _r;
  String? _aviso;
  int _hechas = 0;

  String get _texto => widget.frases[_i].texto;

  @override
  void initState() {
    super.initState();
    _oido.enVivo.addListener(_enVivo);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) oirEnIngles(context, ref, _texto);
    });
  }

  /// Apenas la dijo entera, no hace falta esperar el silencio.
  void _enVivo() {
    if (!_escuchando || !mounted) return;
    if (comparar(_texto, _oido.enVivo.value).completa) _oido.terminarSesion();
    setState(() {});
  }

  @override
  void deactivate() {
    ref.read(vozInglesProvider).callar();
    super.deactivate();
  }

  @override
  void dispose() {
    _oido.enVivo.removeListener(_enVivo);
    _oido.terminarSesion();
    super.dispose();
  }

  Future<void> _hablar() async {
    if (_escuchando) {
      await _oido.terminarSesion();
      return;
    }
    await ref.read(vozInglesProvider).callar();
    if (!mounted) return;
    setState(() {
      _escuchando = true;
      _r = null;
      _aviso = null;
    });
    final oido = await _oido.escuchar(limite: const Duration(seconds: 20));
    if (!mounted) return;
    setState(() {
      _escuchando = false;
      if (oido.trim().isEmpty) {
        _aviso = switch (_oido.fin) {
          FinDictado.sinInternet || FinDictado.sinReconocedor =>
            'No pude oírte en inglés. Descarga el inglés en el dictado de tu '
                'teléfono, o conéctate a internet. Igual repítela en voz alta.',
          FinDictado.sinPermiso => FinDictado.sinPermiso.aviso,
          _ => 'No te oí. Acércate un poco y prueba otra vez.',
        };
        return;
      }
      _r = comparar(_texto, oido);
      _hechas++;
    });
    _r?.completa == true ? Tacto.exito() : Tacto.ligero();
  }

  Future<void> _siguiente() async {
    if (_escuchando) await _oido.terminarSesion();
    if (!mounted) return;
    if (_i + 1 < widget.frases.length) {
      setState(() {
        _i++;
        _r = null;
        _aviso = null;
      });
      await oirEnIngles(context, ref, _texto);
      return;
    }
    setState(() => _terminado = true);
    if (_hechas == 0) return;
    final c = ProviderScope.containerOf(context, listen: false);
    try {
      await anotarDiaIngles(
        c,
        TipoPractica.repetir,
        cuenta: _hechas,
        cuentaElDia: _hechas >= kMinimoFrases,
      );
    } catch (_) {
      // Es solo el registro: la práctica ya la hizo.
    }
  }

  @override
  Widget build(BuildContext context) {
    final n = widget.frases.length;
    return Scaffold(
      appBar: AppBar(
        title: Text(_terminado ? 'Repite conmigo' : '${_i + 1} de $n'),
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
          child: _terminado ? _fin(context) : _frase(context, n),
        ),
      ),
    );
  }

  Widget _frase(BuildContext context, int n) {
    final r = _r;
    final gris = TextStyle(fontSize: 14, color: MatixColors.muted);
    return Column(
      children: [
        BarraAnimada(valor: _i / n, color: MatixColors.purple),
        Expanded(
          child: Center(
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text.rich(
                    TextSpan(
                      children: r == null
                          ? [TextSpan(text: _texto)]
                          : [
                              for (final p in r.palabras)
                                TextSpan(
                                  text: '${p.texto} ',
                                  style: TextStyle(
                                    color: p.bien
                                        ? MatixColors.green
                                        : MatixColors.amber,
                                    decoration: p.bien
                                        ? null
                                        : TextDecoration.underline,
                                  ),
                                ),
                            ],
                    ),
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 28,
                      height: 1.35,
                      fontWeight: FontWeight.w700,
                      color: MatixColors.text,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    widget.frases[_i].es,
                    textAlign: TextAlign.center,
                    style: gris,
                  ),
                  const SizedBox(height: 12),
                  BotonesOir(_texto),
                  const SizedBox(height: 12),
                  if (_escuchando)
                    Text(
                      _oido.enVivo.value.isEmpty
                          ? 'Te escucho…'
                          : _oido.enVivo.value,
                      textAlign: TextAlign.center,
                      style: gris,
                    )
                  else if (r != null)
                    Text(
                      r.completa
                          ? 'Se entendió todo'
                          : 'El teléfono entendió ${r.bien} de ${r.total}. '
                                'Escucha las subrayadas y prueba otra vez.',
                      textAlign: TextAlign.center,
                      style: gris,
                    )
                  else if (_aviso != null)
                    Text(_aviso!, textAlign: TextAlign.center, style: gris),
                ],
              ),
            ),
          ),
        ),
        Row(
          children: [
            Expanded(
              child: SizedBox(
                height: 54,
                child: FilledButton.icon(
                  onPressed: _hablar,
                  icon: Icon(_escuchando ? Icons.stop : Icons.mic),
                  label: Text(
                    _escuchando
                        ? 'Listo'
                        : r == null
                        ? 'Repetir'
                        : 'Otra vez',
                  ),
                ),
              ),
            ),
            const SizedBox(width: 10),
            SizedBox(
              height: 54,
              child: OutlinedButton(
                onPressed: _siguiente,
                child: Text(_i + 1 < n ? 'Siguiente' : 'Terminar'),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _fin(BuildContext context) => Center(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          'Bien ahí',
          style: TextStyle(
            fontSize: 26,
            fontWeight: FontWeight.w700,
            color: MatixColors.text,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          _hechas == 0
              ? 'La próxima, dilas en voz alta: es lo que más suelta.'
              : _hechas == 1
              ? 'Repetiste 1 vez en voz alta.'
              : 'Repetiste $_hechas veces en voz alta.',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 15, color: MatixColors.muted),
        ),
        const SizedBox(height: 24),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Volver'),
        ),
      ],
    ),
  );
}
