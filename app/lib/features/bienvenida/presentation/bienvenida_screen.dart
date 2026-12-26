/// Bienvenida del primer arranque (4 pasos, boceto fila 6): qué es Matix,
/// cómo anotar, lo que quieres lograr, y los avisos. La mascota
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
import '../../../widgets/matix_animado.dart';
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
  String _nombre = 'Gian';
  final _metas = <String>{};
  int _pagina = 0;
  bool _pidiendo = false;

  @override
  void initState() {
    super.initState();
    // Los bytes de las primeras animaciones, listos antes de que se vean.
    MatixAnimado.precargar(const [
      EstadoMatix.entrada,
      EstadoMatix.saluda,
      EstadoMatix.explica,
    ]);
    // Gian es el único usuario: no se le pregunta el nombre. Se saluda
    // con el del perfil si existe y, si no, con "Gian".
    ref.read(nombrePerfilProvider.future).then((n) {
      final limpio = n.trim();
      if (mounted && limpio.isNotEmpty) setState(() => _nombre = limpio);
    }, onError: (_) {});
    metasElegidasBienvenida().then((m) {
      if (mounted && _metas.isEmpty) setState(() => _metas.addAll(m));
    });
  }

  @override
  void dispose() {
    _paginas.dispose();
    super.dispose();
  }

  Future<void> _terminar() async {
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
                          animacion: EstadoMatix.entrada,
                          titulo: 'Hola, soy Matix',
                          texto:
                              'Tu centro de mando: lo que tienes que hacer, tu '
                              'plata, tu comida y tus metas, en un solo lugar.',
                        ),
                        const _Paso(
                          gesto: GestoMatix.normal,
                          animacion: EstadoMatix.explica,
                          titulo: 'Anota en segundos',
                          texto:
                              'Toca el botón del centro y escribe como hablas: '
                              '"pagar luz mañana 5pm". Yo entiendo fechas, '
                              'montos y comidas, aun sin internet.',
                          abajo: _DemoAnotar(),
                        ),
                        _Paso(
                          gesto: GestoMatix.piensa,
                          animacion: EstadoMatix.piensa,
                          titulo: 'Hola, $_nombre',
                          texto:
                              'Elige qué quieres lograr. Te ayudo a llegar '
                              'paso a paso.',
                          abajo: _Metas(
                            elegidas: _metas,
                            alCambiar: (m) => setState(() {
                              Tacto.ligero();
                              if (!_metas.remove(m)) _metas.add(m);
                            }),
                          ),
                        ),
                        const _Paso(
                          gesto: GestoMatix.celebra,
                          animacion: EstadoMatix.celebra,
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
/// "reducir movimiento". Al cambiar de gesto da un pop. Con [animacion],
/// Matix se mueve (entrada, explica, piensa, celebra) y descansa en su pose.
class _Flota extends StatefulWidget {
  const _Flota({required this.gesto, this.animacion});
  final GestoMatix gesto;
  final EstadoMatix? animacion;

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
          child: widget.animacion == null
              ? MatixPersonaje(gesto: widget.gesto, size: 132)
              : MatixAnimado(estado: widget.animacion!, size: 132),
        ),
      ),
    );
  }
}

class _Paso extends StatelessWidget {
  const _Paso({
    required this.gesto,
    this.animacion,
    required this.titulo,
    required this.texto,
    this.abajo,
  });

  final GestoMatix gesto;
  final EstadoMatix? animacion;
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
              _Flota(gesto: gesto, animacion: animacion),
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

/// Paso 3: chips de lo que quieres lograr.
class _Metas extends StatelessWidget {
  const _Metas({required this.elegidas, required this.alCambiar});
  final Set<String> elegidas;
  final ValueChanged<String> alCambiar;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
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
    // Bug del iPhone (26-dic): con `alignment` y sin ancho propio, cada
    // opción se estiraba a todo el ancho dentro del Wrap, la elegida (sólida
    // y agrandada) se salía y se cortaba en recto, y se confundía con
    // "Siguiente". Ahora mide lo que su texto, y elegida va en tono suave
    // con borde y check: se distingue de la no elegida y del botón.
    final morado = MatixColors.moradoFuerte;
    final fondo = elegida
        ? Color.alphaBlend(
            morado.withValues(alpha: MatixColors.esOscuro ? 0.32 : 0.12),
            MatixColors.card,
          )
        : MatixColors.card;
    final tinta = elegida
        ? (MatixColors.esOscuro ? Colors.white : morado)
        : MatixColors.text;
    return Semantics(
      button: true,
      selected: elegida,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(22),
          child: AnimatedContainer(
            duration: d,
            curve: MovMatix.curva,
            constraints: const BoxConstraints(minHeight: 44),
            padding: EdgeInsets.fromLTRB(elegida ? 12 : 16, 10, 16, 10),
            decoration: BoxDecoration(
              color: fondo,
              borderRadius: BorderRadius.circular(22),
              border: Border.all(
                color: elegida ? morado : MatixColors.hairline,
                width: elegida ? 1.5 : 1,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                AnimatedSize(
                  duration: d,
                  curve: MovMatix.curva,
                  child: elegida
                      ? Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: Icon(
                            Icons.check_rounded,
                            size: 18,
                            color: tinta,
                          ),
                        )
                      : const SizedBox.shrink(),
                ),
                Flexible(
                  child: Text(
                    texto,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: tinta,
                    ),
                  ),
                ),
              ],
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
