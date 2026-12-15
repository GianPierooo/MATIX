import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/errores_legibles.dart';
import '../../../core/movimiento.dart';
import '../../../theme/matix_colors.dart';
import '../../../widgets/estados.dart';
import '../providers/apuntes_providers.dart';

class EditorApunteScreen extends ConsumerStatefulWidget {
  const EditorApunteScreen({super.key, this.apunteId, this.avisoOcr});
  final String? apunteId;

  /// Capa 7 · Paso 1: si la pantalla se abre tras un "apunte desde
  /// foto" y el OCR falló, ese mensaje se pinta como banner ámbar.
  /// Null en cualquier otro caso.
  final String? avisoOcr;

  @override
  ConsumerState<EditorApunteScreen> createState() => _EditorApunteScreenState();
}

class _EditorApunteScreenState extends ConsumerState<EditorApunteScreen> {
  final _titulo = TextEditingController();
  final _contenido = TextEditingController();
  final _etiquetas = TextEditingController();
  bool _cargando = false;
  bool _guardando = false;
  String? _error;
  bool get _esEdicion => widget.apunteId != null;

  /// True si la carga del apunte falló: el formulario NO se muestra, así
  /// no se puede guardar encima del apunte real con campos vacíos.
  bool _cargaFallida = false;

  /// Lo que había al abrir (o tras cargar), para saber si hay cambios sin
  /// guardar al salir.
  String _original = '';
  String get _actual =>
      '${_titulo.text}\u0000${_contenido.text}\u0000${_etiquetas.text}';
  bool get _hayCambios => _actual != _original;

  @override
  void initState() {
    super.initState();
    _original = _actual;
    for (final c in [_titulo, _contenido, _etiquetas]) {
      c.addListener(_alCambiar);
    }
    if (_esEdicion) _cargar();
  }

  /// Repinta solo cuando cambia si hay o no cambios (para el PopScope).
  bool _sucioPintado = false;
  void _alCambiar() {
    if (_hayCambios != _sucioPintado && mounted) {
      setState(() => _sucioPintado = _hayCambios);
    }
  }

  @override
  void dispose() {
    _titulo.dispose();
    _contenido.dispose();
    _etiquetas.dispose();
    super.dispose();
  }

  Future<void> _cargar() async {
    setState(() {
      _cargando = true;
      _cargaFallida = false;
      _error = null;
    });
    try {
      final a = await ref.read(apuntesRepoProvider).obtener(widget.apunteId!);
      if (!mounted) return;
      setState(() {
        _titulo.text = a.titulo;
        _contenido.text = a.contenido;
        _etiquetas.text = a.etiquetas.join(', ');
        _original = _actual;
        _sucioPintado = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _cargaFallida = true;
        _error = textoDeError(e);
      });
    } finally {
      if (mounted) setState(() => _cargando = false);
    }
  }

  Future<void> _guardar() async {
    if (_titulo.text.trim().isEmpty) {
      setState(() => _error = 'Pon un título');
      return;
    }
    setState(() {
      _guardando = true;
      _error = null;
    });
    try {
      final tags = _etiquetas.text
          .split(',')
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty)
          .toList();
      if (_esEdicion) {
        await ref.read(apuntesRepoProvider).actualizar(widget.apunteId!, {
          'titulo': _titulo.text.trim(),
          'contenido': _contenido.text,
          'etiquetas': tags,
        });
      } else {
        await ref
            .read(apuntesRepoProvider)
            .crear(
              titulo: _titulo.text.trim(),
              contenido: _contenido.text,
              etiquetas: tags,
            );
      }
      ref.invalidate(apuntesListProvider);
      _original = _actual;
      Tacto.exito();
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      if (mounted) setState(() => _error = textoDeError(e));
    } finally {
      if (mounted) setState(() => _guardando = false);
    }
  }

  Future<void> _borrar() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Borrar apunte'),
        content: const Text(
          'Se va a la papelera. Puedes recuperarlo durante 30 días.',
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
    if (ok != true || !mounted) return;
    try {
      await ref.read(apuntesRepoProvider).borrar(widget.apunteId!);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(textoDeError(e))));
      }
      return;
    }
    ref.invalidate(apuntesListProvider);
    _original = _actual;
    if (mounted) Navigator.of(context).pop();
  }

  /// Al salir con cambios sin guardar, pregunta antes de perderlos.
  Future<void> _alSalir(bool yaSalio, Object? _) async {
    if (yaSalio) return;
    final salir = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('¿Salir sin guardar?'),
        content: const Text('Perderás lo que escribiste.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Seguir editando'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Salir'),
          ),
        ],
      ),
    );
    if (salir == true && mounted) {
      _original = _actual;
      setState(() => _sucioPintado = false);
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_hayCambios || _cargaFallida,
      onPopInvokedWithResult: _alSalir,
      child: Scaffold(
        appBar: AppBar(
          title: Text(_esEdicion ? 'Editar apunte' : 'Nuevo apunte'),
          actions: [
            if (_esEdicion && !_cargando && !_cargaFallida)
              IconButton(
                tooltip: 'Borrar apunte',
                icon: Icon(Icons.delete_outline, color: MatixColors.red),
                onPressed: _guardando ? null : _borrar,
              ),
          ],
        ),
        body: _cargando
            ? const Padding(
                padding: EdgeInsets.all(16),
                child: Esqueleto(filas: 3, alto: 80),
              )
            : _cargaFallida
            ? EstadoError(
                texto: _error ?? kFalloGenerico,
                onReintentar: _cargar,
              )
            : SafeArea(
                child: ListView(
                  padding: const EdgeInsets.all(20),
                  children: [
                    if (widget.avisoOcr != null) ...[
                      _BannerOcrFallo(mensaje: widget.avisoOcr!),
                      const SizedBox(height: 16),
                    ],
                    TextField(
                      controller: _titulo,
                      decoration: const InputDecoration(labelText: 'Título'),
                      autofocus: !_esEdicion,
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _contenido,
                      decoration: const InputDecoration(
                        labelText: 'Contenido',
                        alignLabelWithHint: true,
                      ),
                      minLines: 6,
                      maxLines: 20,
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _etiquetas,
                      decoration: const InputDecoration(
                        labelText: 'Etiquetas (separadas por coma)',
                        hintText: 'ej. idea, urgente, matix',
                      ),
                    ),
                    if (_error != null) ...[
                      const SizedBox(height: 16),
                      Text(_error!, style: TextStyle(color: MatixColors.red)),
                    ],
                    const SizedBox(height: 24),
                    FilledButton(
                      onPressed: _guardando ? null : _guardar,
                      child: _guardando
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                color: Colors.white,
                                strokeWidth: 2.2,
                              ),
                            )
                          : Text(_esEdicion ? 'Guardar' : 'Crear apunte'),
                    ),
                  ],
                ),
              ),
      ),
    );
  }
}

class _BannerOcrFallo extends StatelessWidget {
  const _BannerOcrFallo({required this.mensaje});
  final String mensaje;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: MatixColors.amber.withValues(alpha: 0.12),
        border: Border.all(color: MatixColors.amber.withValues(alpha: 0.45)),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: EdgeInsets.only(top: 1),
            child: Icon(Icons.image_search, color: MatixColors.amber, size: 20),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              mensaje,
              style: TextStyle(
                fontSize: 12.5,
                color: MatixColors.text,
                height: 1.4,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
