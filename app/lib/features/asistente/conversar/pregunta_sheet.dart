import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/comandos/fechas_es.dart' show ahoraLima;
import '../../../core/hub_refresh.dart';
import '../../../theme/matix_colors.dart';
import '../../matix/data/dictado_nativo_service.dart';
import '../../matix/data/matix_chat_local.dart';
import '../../matix/data/matix_chat_repository.dart' show ChatTurno;
import '../../matix/domain/respuesta_asistente.dart';
import '../../matix/providers/asistente_providers.dart';
import '../../matix/providers/matix_chat_providers.dart';
import '../aprendizaje/palabras_para_oir.dart';
import '../entender/cosa.dart';
import '../entender/guardar_cosas.dart';
import '../entender/refrescar.dart';
import 'conversador.dart';
import 'conversar_providers.dart';

/// Tras guardar UNA tarea o un plan en la hoja de anotar: el turno con la
/// primera pregunta, o null si no falta nada útil. No demora la hoja: si
/// tarda, se cierra como siempre.
Future<ChatTurno?> primeraPregunta(
  ProviderContainer cont,
  Cosa cosa,
  CosaGuardada g, {
  bool aviso = true,
}) async {
  final id = g.id;
  if (id == null ||
      cosa.tipo != TipoCosa.tarea && cosa.tipo != TipoCosa.evento ||
      !cont.read(asistenteLocalProvider)) {
    return null;
  }
  try {
    final c = cont.read(conversadorProvider);
    if (cont.read(matixChatRepositoryProvider) is! MatixChatLocal) return null;
    final u = g.deshacer;
    final f = c.empezar(
      cosa,
      esEvento: g.tablas.contains('eventos'),
      id: id,
      aviso: aviso,
      base: ChatTurno(
        respuesta: g.mensaje.endsWith('.') ? g.mensaje : '${g.mensaje}.',
        toolsUsadas: const [],
        tablasCambiadas: const [],
        correcciones: Conversador.chipsHoras(g.otrasHoras),
        deshacer: u == null
            ? null
            : DeshacerAccion(
                etiqueta: 'Deshacer',
                ejecutar: () async {
                  await u();
                  return 'Listo, lo deshice';
                },
              ),
      ),
      ahora: ahoraLima(),
    );
    final t = await f.timeout(
      const Duration(milliseconds: 2500),
      onTimeout: () {
        // Llegó tarde: no se deja una pregunta abierta que nadie vio.
        f.then((_) => c.cerrar()).ignore();
        return const ChatTurno(
          respuesta: '',
          toolsUsadas: [],
          tablasCambiadas: [],
        );
      },
    );
    return t.opciones == null && !t.correcciones.any((x) => Conversador.esAjuste(x.mensaje))
        ? null
        : t;
  } catch (_) {
    return null;
  }
}

/// La pregunta, en una hoja corta con botones, voz y texto. Devuelve el
/// último turno, o null si la cerró deslizando (lo anotado ya estaba).
Future<ChatTurno?> mostrarPregunta(BuildContext context, ChatTurno primero) =>
    showModalBottomSheet<ChatTurno>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => PreguntaSheet(primero: primero),
    );

class PreguntaSheet extends ConsumerStatefulWidget {
  const PreguntaSheet({super.key, required this.primero});
  final ChatTurno primero;

  @override
  ConsumerState<PreguntaSheet> createState() => _PreguntaSheetState();
}

class _PreguntaSheetState extends ConsumerState<PreguntaSheet> {
  late ChatTurno _turno = widget.primero;
  final _ctrl = TextEditingController();
  late final _dictado = DictadoNativoService(
    palabras: ref.read(palabrasParaOirProvider),
  );
  bool _enviando = false;
  bool _escuchando = false;
  late bool _cerrada = !ref.read(conversadorProvider).abierta;
  String? _nota;

  @override
  void initState() {
    super.initState();
    _dictado.enVivo.addListener(_alOir);
  }

  @override
  void dispose() {
    _dictado.enVivo.removeListener(_alOir);
    _dictado.cancelarSesion().ignore();
    _ctrl.dispose();
    super.dispose();
  }

  void _alOir() {
    final t = _dictado.enVivo.value.trim();
    if (_escuchando && mounted && t.isNotEmpty) _ctrl.text = t;
  }

  Future<void> _dictar() async {
    if (_escuchando) return _dictado.detener();
    FocusScope.of(context).unfocus();
    setState(() {
      _escuchando = true;
      _nota = null;
    });
    final t = (await _dictado.escuchar()).trim();
    if (!mounted) return;
    setState(() {
      _escuchando = false;
      final por = _dictado.fin?.aviso ?? '';
      if (por.isNotEmpty) {
        _nota = por;
      } else if (t.isEmpty && _dictado.fin == null) {
        _nota = 'No te escuché. Prueba otra vez o escríbelo.';
      }
    });
    // Si se cortó a la mitad, queda en el campo para revisarlo.
    if (t.isNotEmpty && _dictado.fin == null) await _responder(t);
  }

  static const _categoria = 'ponla en la categoría';
  static bool _seMuestra(ChipCorreccion c) =>
      c.mensaje.startsWith(_categoria) || Conversador.esAjuste(c.mensaje);

  Future<void> _responder(String texto) async {
    final dicho = texto.trim();
    if (dicho.isEmpty || _enviando) return;
    final cont = ProviderScope.containerOf(context, listen: false);
    setState(() {
      _enviando = true;
      _nota = null;
    });
    try {
      final t = await cont
          .read(matixChatRepositoryProvider)
          .enviar(historial: const [], mensaje: dicho);
      refrescarTablas(cont.invalidate, t.tablasCambiadas);
      invalidarHubEn(cont);
      if (!mounted) return;
      _ctrl.clear();
      final ofrece = t.correcciones.any(_seMuestra);
      if (cont.read(conversadorProvider).abierta || (ofrece && !_cerrada)) {
        _cerrada = ofrece && !cont.read(conversadorProvider).abierta;
        setState(() => _turno = t);
      } else {
        Navigator.pop(context, t);
        return;
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => _nota =
              'No pude guardar eso. Lo anotado sigue guardado; prueba otra vez.',
        );
      }
    }
    if (mounted) setState(() => _enviando = false);
  }

  @override
  Widget build(BuildContext context) {
    // La pregunta va aparte y más grande que lo que acaba de pasar.
    final texto = _turno.respuesta;
    final i = texto.indexOf('¿');
    final corte = i < 0 ? texto.length : i;
    final antes = texto.substring(0, corte).trim();
    final pregunta = texto.substring(corte).trim();
    final botones = [
      ...?_turno.opciones?.opciones,
      if (_turno.opciones == null) Conversador.asiEstaBien,
    ];
    Widget boton(String t, String manda) => OutlinedButton(
      onPressed: _enviando ? null : () => _responder(manda),
      child: Text(t),
    );
    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        0,
        20,
        16 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (antes.isNotEmpty)
                Text(
                  antes,
                  style: TextStyle(fontSize: 14, color: MatixColors.muted),
                ),
              if (pregunta.isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(
                  pregunta,
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: MatixColors.text,
                  ),
                ),
              ],
              const SizedBox(height: 14),
              Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  for (final c in _turno.correcciones)
                    if (_seMuestra(c))
                      boton(c.etiqueta, c.mensaje),
                  for (final o in botones) boton(o, o),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _ctrl,
                      textCapitalization: TextCapitalization.sentences,
                      textInputAction: TextInputAction.send,
                      onSubmitted: _responder,
                      decoration: InputDecoration(
                        hintText: _escuchando ? 'Te escucho' : 'O dímelo aquí',
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: _escuchando ? 'Terminar' : 'Hablar',
                    icon: Icon(_escuchando ? Icons.stop : Icons.mic_none),
                    onPressed: _enviando ? null : _dictar,
                  ),
                  IconButton(
                    tooltip: 'Enviar',
                    icon: const Icon(Icons.send),
                    onPressed: _enviando ? null : () => _responder(_ctrl.text),
                  ),
                ],
              ),
              if (_nota != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    _nota!,
                    style: TextStyle(fontSize: 13, color: MatixColors.red),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
