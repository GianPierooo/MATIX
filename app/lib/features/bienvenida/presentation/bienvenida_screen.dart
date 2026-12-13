/// Bienvenida del primer arranque (4 pasos, boceto fila 6): qué es Matix,
/// cómo anotar, tu nombre y lo que quieres lograr, y los avisos. La mascota
/// flota y cambia en cada paso (feliz, normal, piensa, celebra); el título y
/// el texto suben escalonados. Se puede saltar y volver a ver desde Más.
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/movimiento.dart';
import '../../../core/notificaciones_service.dart';
import '../../../theme/area_colors.dart';
import '../../../theme/matix_colors.dart';
import '../../../widgets/animados.dart';
import '../../../widgets/matix_personaje.dart';
import '../../perfil/presentation/perfil_screen.dart' show nombrePerfilProvider;
import '../bienvenida.dart';

class BienvenidaScreen extends ConsumerStatefulWidget {
  const BienvenidaScreen({super.key, this.alTerminar});

  /// Qué hacer al terminar. Sin él (abierta desde Más), se cierra la
  /// pantalla.
  final VoidCallback? alTerminar;

  @override
  ConsumerState<BienvenidaScreen> createState() => _BienvenidaScreenState();
}

class _BienvenidaScreenState extends ConsumerState<BienvenidaScreen> {
  static const _total = 4;
  final _paginas = PageController();
  final _nombre = TextEditingController();
  final _metas = <String>{};
  int _pagina = 0;
  bool _pidiendo = false;

  @override
  void initState() {
    super.initState();
    ref.read(nombrePerfilProvider.future).then((n) {
      if (mounted && _nombre.text.isEmpty) _nombre.text = n;
    }, onError: (_) {});
    metasElegidasBienvenida().then((m) {
      if (mounted && _metas.isEmpty) setState(() => _metas.addAll(m));
    });
  }

  @override
  void dispose() {
    _paginas.dispose();
    _nombre.dispose();
    super.dispose();
  }

  Future<void> _terminar() async {
    final n = _nombre.text.trim();
    if (n.isNotEmpty) {
      await ref.read(nombrePerfilProvider.notifier).guardar(n);
    }
    await guardarMetasBienvenida([
      for (final m in kMetasBienvenida)
        if (_metas.contains(m)) m,
    ]);
    await ref.read(bienvenidaVistaProvider.notifier).marcarVista();
    Tacto.exito();
    if (!mounted) return;
    if (widget.alTerminar != null) {
      widget.alTerminar!();
    } else {
      Navigator.of(context).maybePop();
    }
  }

  void _ir(int i) {
    FocusScope.of(context).unfocus();
    Tacto.ligero();
    _paginas.animateToPage(
      i,
      duration: duracionMov(context, MovMatix.media + MovMatix.corta),
      curve: MovMatix.curva,
    );
  }

  /// Último paso: pide el permiso de avisos y entra a la app (con o sin él).
  Future<void> _activarAvisos() async {
    if (_pidiendo) return;
    setState(() => _pidiendo = true);
    try {
      await ref.read(notificacionesServiceProvider).pedirPermisos();
    } catch (_) {}
    if (!mounted) return;
    setState(() => _pidiendo = false);
    await _terminar();
  }

  void _siguiente() {
    if (_pagina >= _total - 1) {
      _activarAvisos();
    } else {
      _ir(_pagina + 1);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ultima = _pagina == _total - 1;
    const textos = ['Empezar', 'Siguiente', 'Siguiente', 'Activar avisos'];
    return PopScope(
      canPop: _pagina == 0 && widget.alTerminar == null,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (_pagina > 0) _ir(_pagina - 1);
      },
      child: Scaffold(
        backgroundColor: MatixColors.bg,
        body: DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: const Alignment(-0.2, -1),
              end: const Alignment(0.2, 0.2),
              colors: [
                MatixColors.purple.withValues(
                  alpha: MatixColors.esOscuro ? 0.22 : 0.12,
                ),
                MatixColors.bg,
              ],
            ),
          ),
          child: SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
              child: Column(
                children: [
                  // Puntos que se estiran + Saltar (lleva a los avisos).
                  SizedBox(
                    height: 44,
                    child: Row(
                      children: [
                        for (var i = 0; i < _total; i++)
                          AnimatedContainer(
                            duration: duracionMov(context, MovMatix.media),
                            curve: MovMatix.curva,
                            margin: const EdgeInsets.only(right: 6),
                            width: i == _pagina ? 22 : 8,
                            height: 8,
                            decoration: BoxDecoration(
                              color: i == _pagina
                                  ? MatixColors.moradoFuerte
                                  : MatixColors.hairline,
                              borderRadius: BorderRadius.circular(4),
                            ),
                          ),
                        const Spacer(),
                        AnimatedOpacity(
                          opacity: ultima ? 0 : 1,
                          duration: duracionMov(context, MovMatix.corta),
                          child: TextButton(
                            onPressed: ultima ? null : () => _ir(_total - 1),
                            style: TextButton.styleFrom(
                              foregroundColor: MatixColors.muted,
                              minimumSize: const Size(44, 40),
                            ),
                            child: const Text(
                              'Saltar',
                              style: TextStyle(fontSize: 14),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: PageView(
                      controller: _paginas,
                      onPageChanged: (i) => setState(() => _pagina = i),
                      children: [
                        const _Paso(
                          gesto: GestoMatix.feliz,
                          titulo: 'Hola, soy Matix',
                          texto:
                              'Tu centro de mando: lo que tienes que hacer, tu '
                              'plata, tu comida y tus metas, en un solo lugar.',
                        ),
                        const _Paso(
                          gesto: GestoMatix.normal,
                          titulo: 'Anota en segundos',
                          texto:
                              'Toca el botón del centro y escribe como hablas: '
                              '"pagar luz mañana 5pm". Yo entiendo fechas, '
                              'montos y comidas, aun sin internet.',
                          abajo: _DemoAnotar(),
                        ),
                        _Paso(
                          gesto: GestoMatix.piensa,
                          titulo: '¿Cómo te llamo?',
                          texto:
                              'Y elige qué quieres lograr. Te ayudo a llegar '
                              'paso a paso.',
                          abajo: _NombreYMetas(
                            nombre: _nombre,
                            elegidas: _metas,
                            alCambiar: (m) => setState(() {
                              Tacto.ligero();
                              if (!_metas.remove(m)) _metas.add(m);
                            }),
                          ),
                        ),
                        const _Paso(
                          gesto: GestoMatix.celebra,
                          titulo: 'Te aviso a tiempo',
                          texto:
                              'Para recordarte pagos, tareas y metas necesito '
                              'permiso de notificaciones. Todo se programa en '
                              'tu teléfono, y eliges qué te aviso en Más.',
                        ),
                      ],
                    ),
                  ),
                  SizedBox(
                    width: double.infinity,
                    height: 56,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(16),
                        boxShadow: [
                          BoxShadow(
                            color: MatixColors.moradoFuerte.withValues(
                              alpha: 0.3,
                            ),
                            blurRadius: 20,
                            offset: const Offset(0, 8),
                          ),
                        ],
                      ),
                      child: FilledButton(
                        style: FilledButton.styleFrom(
                          backgroundColor: MatixColors.moradoFuerte,
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                        ),
                        onPressed: _pidiendo ? null : _siguiente,
                        child: AnimatedSwitcher(
                          duration: duracionMov(context, MovMatix.corta),
                          child: Text(
                            _pidiendo ? 'Pidiendo permiso...' : textos[_pagina],
                            key: ValueKey('$_pagina$_pidiendo'),
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  if (ultima) ...[
                    const SizedBox(height: 4),
                    TextButton(
                      onPressed: _pidiendo ? null : _terminar,
                      style: TextButton.styleFrom(
                        foregroundColor: MatixColors.muted,
                      ),
                      child: const Text('Ahora no'),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ─── Piezas ────────────────────────────────────────────────────────────────

/// Mascota que flota suave (8 px arriba y abajo, 3 s); quieta con
/// "reducir movimiento". Al cambiar de gesto da un pop.
class _Flota extends StatefulWidget {
  const _Flota({required this.gesto});
  final GestoMatix gesto;

  @override
  State<_Flota> createState() => _FlotaState();
}

class _FlotaState extends State<_Flota> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1500),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (menosMovimiento(context)) {
      _c.stop();
    } else if (!_c.isAnimating) {
      _c.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _c,
      builder: (context, hijo) => Transform.translate(
        offset: Offset(0, -8 * Curves.easeInOut.transform(_c.value)),
        child: hijo,
      ),
      child: Rebote(
        clave: widget.gesto,
        child: Container(
          width: 168,
          height: 168,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: RadialGradient(
              colors: [
                MatixColors.purple.withValues(alpha: 0.26),
                MatixColors.purple.withValues(alpha: 0),
              ],
            ),
          ),
          alignment: Alignment.center,
          child: MatixPersonaje(gesto: widget.gesto, size: 132),
        ),
      ),
    );
  }
}

class _Paso extends StatelessWidget {
  const _Paso({
    required this.gesto,
    required this.titulo,
    required this.texto,
    this.abajo,
  });

  final GestoMatix gesto;
  final String titulo;
  final String texto;
  final Widget? abajo;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, c) => SingleChildScrollView(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: c.maxHeight - 16),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              _Flota(gesto: gesto),
              const SizedBox(height: 14),
              Aparecer(
                orden: 1,
                child: Text(
                  titulo,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 28,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.5,
                    height: 1.15,
                    color: MatixColors.text,
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Aparecer(
                orden: 2,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 300),
                  child: Text(
                    texto,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 16,
                      height: 1.45,
                      color: MatixColors.muted,
                    ),
                  ),
                ),
              ),
              if (abajo != null) ...[
                const SizedBox(height: 18),
                Aparecer(orden: 3, child: abajo!),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Paso 3: nombre y chips de lo que quieres lograr.
class _NombreYMetas extends StatelessWidget {
  const _NombreYMetas({
    required this.nombre,
    required this.elegidas,
    required this.alCambiar,
  });
  final TextEditingController nombre;
  final Set<String> elegidas;
  final ValueChanged<String> alCambiar;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        TextField(
          controller: nombre,
          textCapitalization: TextCapitalization.words,
          textInputAction: TextInputAction.done,
          style: TextStyle(fontSize: 16, color: MatixColors.text),
          decoration: InputDecoration(
            hintText: 'Tu nombre',
            hintStyle: TextStyle(color: MatixColors.muted),
            filled: true,
            fillColor: MatixColors.card,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 16,
              vertical: 16,
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: BorderSide(
                color: MatixColors.purple.withValues(alpha: 0.3),
              ),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: BorderSide(color: MatixColors.moradoFuerte, width: 2),
            ),
          ),
        ),
        const SizedBox(height: 16),
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final m in kMetasBienvenida)
              _ChipMeta(
                texto: m,
                elegida: elegidas.contains(m),
                onTap: () => alCambiar(m),
              ),
          ],
        ),
      ],
    );
  }
}

class _ChipMeta extends StatelessWidget {
  const _ChipMeta({
    required this.texto,
    required this.elegida,
    required this.onTap,
  });
  final String texto;
  final bool elegida;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final d = duracionMov(context, MovMatix.corta);
    return Semantics(
      button: true,
      selected: elegida,
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedScale(
          scale: elegida ? 1.04 : 1,
          duration: d,
          curve: MovMatix.resorte,
          child: AnimatedContainer(
            duration: d,
            height: 40,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: elegida ? MatixColors.moradoFuerte : MatixColors.card,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: elegida
                    ? MatixColors.moradoFuerte
                    : MatixColors.hairline,
              ),
            ),
            child: Text(
              texto,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: elegida ? Colors.white : MatixColors.text,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Una caja que "escribe" ejemplos y muestra lo que Matix entendió.
class _DemoAnotar extends StatefulWidget {
  const _DemoAnotar();

  @override
  State<_DemoAnotar> createState() => _DemoAnotarState();
}

class _DemoAnotarState extends State<_DemoAnotar> {
  static const _ejemplos = [
    ('Pagar la luz mañana 5pm', 'Tarea · mañana 17:00', AreaMatix.tareas),
    ('Gasté 15 en almuerzo', 'Gasto · S/ 15.00 en Comida', AreaMatix.finanzas),
    ('2 vasos de agua', 'Agua · 500 ml', AreaMatix.nutricion),
  ];
  int _i = 0;
  Timer? _t;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _t?.cancel();
    if (!menosMovimiento(context)) {
      _t = Timer.periodic(const Duration(milliseconds: 2600), (_) {
        if (mounted) setState(() => _i = (_i + 1) % _ejemplos.length);
      });
    }
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final (texto, lectura, area) = _ejemplos[_i];
    final d = duracionMov(context, MovMatix.media);
    return SizedBox(
      width: 300,
      child: Column(
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            decoration: BoxDecoration(
              color: MatixColors.card,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: MatixColors.hairline),
              boxShadow: [
                BoxShadow(
                  color: MatixColors.shadowSoft,
                  blurRadius: 16,
                  offset: const Offset(0, 6),
                ),
              ],
            ),
            child: Row(
              children: [
                const MatixPersonaje(gesto: GestoMatix.piensa, size: 28),
                const SizedBox(width: 10),
                Expanded(
                  child: AnimatedSwitcher(
                    duration: d,
                    child: Text(
                      texto,
                      key: ValueKey(texto),
                      style: TextStyle(fontSize: 15, color: MatixColors.text),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          AnimatedSwitcher(
            duration: d,
            transitionBuilder: (c, a) => FadeTransition(
              opacity: a,
              child: ScaleTransition(
                scale: Tween<double>(begin: 0.9, end: 1).animate(a),
                child: c,
              ),
            ),
            child: Container(
              key: ValueKey(lectura),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              decoration: BoxDecoration(
                color: area.bg,
                borderRadius: BorderRadius.circular(999),
              ),
              child: Text(
                lectura,
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                  color: area.fg,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
