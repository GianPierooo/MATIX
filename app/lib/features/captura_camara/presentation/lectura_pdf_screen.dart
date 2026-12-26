import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../theme/matix_button_styles.dart';
import '../../../theme/matix_colors.dart';
import '../../../theme/matix_spacing.dart';
import '../../../theme/matix_typography.dart';
import '../application/lectura_pdf_controller.dart';
import 'resultado_ocr_screen.dart';

/// Lee un PDF en el teléfono y pasa lo entendido a la misma pantalla de la
/// foto (texto editable + tipo), donde él confirma antes de guardar nada.
///
/// Cubre: clave (se pide, no se guarda), muchas páginas (elegir tramo),
/// avance página por página con Cancelar, y cualquier fallo con un mensaje
/// claro y un botón para salir.
class LecturaPdfScreen extends ConsumerStatefulWidget {
  const LecturaPdfScreen({
    super.key,
    required this.ruta,
    required this.nombre,
    this.esCopia = true,
  });

  /// Ruta del PDF en el teléfono ('' o 'MUY_PESADO' si no se pudo copiar).
  final String ruta;
  final String nombre;

  /// La ruta es una copia temporal nuestra: se borra al terminar.
  final bool esCopia;

  @override
  ConsumerState<LecturaPdfScreen> createState() => _LecturaPdfScreenState();
}

class _LecturaPdfScreenState extends ConsumerState<LecturaPdfScreen> {
  final _clave = TextEditingController();
  final _desde = TextEditingController();
  final _hasta = TextEditingController();
  bool _verClave = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref
          .read(lecturaPdfControllerProvider.notifier)
          .abrir(
            ruta: widget.ruta,
            nombre: widget.nombre,
            esCopia: widget.esCopia,
          );
    });
  }

  @override
  void dispose() {
    _clave.dispose();
    _desde.dispose();
    _hasta.dispose();
    super.dispose();
  }

  void _enviarClave() {
    final c = _clave.text;
    _clave.clear();
    if (c.isEmpty) return;
    ref.read(lecturaPdfControllerProvider.notifier).conClave(c);
  }

  void _leerTramo(EstadoPdf e) {
    final d = int.tryParse(_desde.text.trim()) ?? e.desde;
    final h = int.tryParse(_hasta.text.trim()) ?? e.hasta;
    ref.read(lecturaPdfControllerProvider.notifier).leer(d, h);
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<EstadoPdf>(lecturaPdfControllerProvider, (antes, e) {
      if (antes?.fase == e.fase) return;
      if (e.fase == FasePdf.listo) {
        Navigator.of(context).pushReplacement(
          MaterialPageRoute(
            builder: (_) => ResultadoOcrScreen(
              textoInicial: e.texto,
              destino: e.destino,
              aviso: e.aviso,
              tituloSugerido: e.nombre,
              desdePdf: true,
            ),
          ),
        );
      } else if (e.fase == FasePdf.eligePaginas) {
        _desde.text = '${e.desde}';
        _hasta.text = '${e.hasta}';
      }
    });
    final e = ref.watch(lecturaPdfControllerProvider);
    final cuerpo = switch (e.fase) {
      FasePdf.inicial || FasePdf.abriendo || FasePdf.listo => const _Cargando(
        texto: 'Abriendo el PDF…',
      ),
      FasePdf.pideClave => _pideClave(e),
      FasePdf.eligePaginas => _eligePaginas(e),
      FasePdf.leyendo => _leyendo(e),
      FasePdf.error => _error(e),
    };
    return Scaffold(
      appBar: AppBar(
        title: Text(
          e.nombre.isEmpty ? 'Leer PDF' : e.nombre,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(MatixSpacing.xl),
          child: cuerpo,
        ),
      ),
    );
  }

  Widget _pideClave(EstadoPdf e) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Este PDF tiene clave', style: MatixText.subtitle),
        const SizedBox(height: MatixSpacing.m),
        Text(
          e.claveMala
              ? 'Esa clave no lo abre. Revísala e inténtalo otra vez.'
              : 'Escríbela para leerlo. Solo la uso para abrirlo ahora: no '
                    'la guardo en ninguna parte.',
          style: MatixText.small.copyWith(
            color: e.claveMala ? MatixColors.red : null,
          ),
        ),
        const SizedBox(height: MatixSpacing.l),
        TextField(
          controller: _clave,
          autofocus: true,
          obscureText: !_verClave,
          enableSuggestions: false,
          autocorrect: false,
          keyboardType: TextInputType.visiblePassword,
          textInputAction: TextInputAction.done,
          onSubmitted: (_) => _enviarClave(),
          decoration: InputDecoration(
            labelText: 'Clave del PDF',
            border: const OutlineInputBorder(),
            suffixIcon: IconButton(
              tooltip: _verClave ? 'Ocultar' : 'Mostrar',
              icon: Icon(
                _verClave
                    ? Icons.visibility_off_outlined
                    : Icons.visibility_outlined,
              ),
              onPressed: () => setState(() => _verClave = !_verClave),
            ),
          ),
        ),
        const SizedBox(height: MatixSpacing.l),
        FilledButton(
          onPressed: _enviarClave,
          style: MatixButtonStyles.primarioMedio,
          child: const Text('Abrir'),
        ),
        const SizedBox(height: MatixSpacing.m),
        OutlinedButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancelar'),
        ),
      ],
    );
  }

  Widget _eligePaginas(EstadoPdf e) {
    InputDecoration deco(String t) =>
        InputDecoration(labelText: t, border: const OutlineInputBorder());
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Tiene ${e.total} páginas', style: MatixText.subtitle),
        const SizedBox(height: MatixSpacing.m),
        Text(
          'Leo hasta $kMaxPaginasPdf páginas a la vez para no trabar el '
          'teléfono. Elige cuáles:',
          style: MatixText.small,
        ),
        const SizedBox(height: MatixSpacing.l),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _desde,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: deco('Desde'),
              ),
            ),
            const SizedBox(width: MatixSpacing.m),
            Expanded(
              child: TextField(
                controller: _hasta,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: deco('Hasta'),
              ),
            ),
          ],
        ),
        const SizedBox(height: MatixSpacing.l),
        FilledButton(
          onPressed: () => _leerTramo(e),
          style: MatixButtonStyles.primarioMedio,
          child: const Text('Leer estas páginas'),
        ),
        const SizedBox(height: MatixSpacing.m),
        OutlinedButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancelar'),
        ),
      ],
    );
  }

  Widget _leyendo(EstadoPdf e) {
    final cuantas = e.hasta - e.desde + 1;
    final hechas = (e.actual - e.desde).clamp(0, cuantas);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: MatixSpacing.xl),
        Text(
          cuantas == 1
              ? 'Leyendo la página…'
              : 'Leyendo página ${e.actual} de ${e.hasta}…',
          style: MatixText.bodyLg,
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: MatixSpacing.l),
        LinearProgressIndicator(value: cuantas == 0 ? null : hechas / cuantas),
        const SizedBox(height: MatixSpacing.m),
        Text(
          'Todo se lee aquí en tu teléfono; el archivo no sale de él.',
          style: MatixText.small,
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: MatixSpacing.xl),
        OutlinedButton(
          onPressed: () =>
              ref.read(lecturaPdfControllerProvider.notifier).cancelar(),
          child: const Text('Cancelar'),
        ),
      ],
    );
  }

  Widget _error(EstadoPdf e) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: MatixSpacing.xl),
        Icon(Icons.info_outline, color: MatixColors.amber, size: 32),
        const SizedBox(height: MatixSpacing.m),
        Text(
          e.error ?? 'No pude leer el PDF.',
          style: MatixText.bodyLg,
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: MatixSpacing.xl),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(),
          style: MatixButtonStyles.primarioMedio,
          child: const Text('Volver'),
        ),
        const SizedBox(height: MatixSpacing.m),
        OutlinedButton(
          onPressed: () => Navigator.of(context).pushReplacement(
            MaterialPageRoute(
              builder: (_) => const ResultadoOcrScreen(
                textoInicial: '',
                destino: DestinoOcr.apunte,
                aviso: 'Escribe a mano lo que necesitas del PDF.',
                desdePdf: true,
              ),
            ),
          ),
          child: const Text('Escribirlo a mano'),
        ),
      ],
    );
  }
}

class _Cargando extends StatelessWidget {
  const _Cargando({required this.texto});
  final String texto;
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 80),
      child: Column(
        children: [
          const CircularProgressIndicator(),
          const SizedBox(height: MatixSpacing.l),
          Text(texto, style: MatixText.body),
        ],
      ),
    );
  }
}
