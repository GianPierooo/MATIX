/// Bienvenida del primer arranque (4 pantallas): qué es Matix, cómo anotar
/// y cómo abrir el chat, tu nombre y tus áreas, y los avisos con su
/// explicación. Se puede saltar y volver a ver desde Más.
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/areas_visibles.dart';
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

  /// Qué hacer al terminar o saltar. Sin él (abierta desde Más), se cierra
  /// la pantalla.
  final VoidCallback? alTerminar;

  @override
  ConsumerState<BienvenidaScreen> createState() => _BienvenidaScreenState();
}

class _BienvenidaScreenState extends ConsumerState<BienvenidaScreen> {
  static const _total = 4;
  final _paginas = PageController();
  final _nombre = TextEditingController();
  int _pagina = 0;

  @override
  void initState() {
    super.initState();
    ref.read(nombrePerfilProvider.future).then((n) {
      if (mounted && _nombre.text.isEmpty) _nombre.text = n;
    }, onError: (_) {});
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
    await ref.read(bienvenidaVistaProvider.notifier).marcarVista();
    Tacto.exito();
    if (!mounted) return;
    if (widget.alTerminar != null) {
      widget.alTerminar!();
    } else {
      Navigator.of(context).maybePop();
    }
  }

  void _siguiente() {
    FocusScope.of(context).unfocus();
    if (_pagina >= _total - 1) {
      _terminar();
      return;
    }
    Tacto.ligero();
    _paginas.nextPage(
      duration: duracionMov(context, MovMatix.media + MovMatix.corta),
      curve: MovMatix.curva,
    );
  }

  @override
  Widget build(BuildContext context) {
    final ultima = _pagina == _total - 1;
    return PopScope(
      canPop: _pagina == 0 && widget.alTerminar == null,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (_pagina > 0) {
          _paginas.previousPage(
            duration: duracionMov(context, MovMatix.media),
            curve: MovMatix.curva,
          );
        }
      },
      child: Scaffold(
        backgroundColor: MatixColors.bg,
        body: DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                MatixColors.purple.withValues(alpha: 0.16),
                MatixColors.bg,
                MatixColors.bg,
              ],
            ),
          ),
          child: SafeArea(
            child: Column(
              children: [
                Align(
                  alignment: Alignment.centerRight,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(8, 4, 8, 0),
                    child: AnimatedOpacity(
                      opacity: ultima ? 0 : 1,
                      duration: duracionMov(context, MovMatix.corta),
                      child: TextButton(
                        onPressed: ultima ? null : _terminar,
                        child: const Text('Saltar'),
                      ),
                    ),
                  ),
                ),
                Expanded(
                  child: PageView(
                    controller: _paginas,
                    onPageChanged: (i) => setState(() => _pagina = i),
                    children: [
                      const _PaginaHola(),
                      const _PaginaAnotar(),
                      _PaginaTu(nombre: _nombre),
                      const _PaginaAvisos(),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 8, 24, 20),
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
                                ? MatixColors.purple
                                : MatixColors.hairline,
                            borderRadius: BorderRadius.circular(8),
                          ),
                        ),
                      const Spacer(),
                      FilledButton(
                        style: FilledButton.styleFrom(
                          backgroundColor: MatixColors.moradoFuerte,
                          foregroundColor: Colors.white,
                          minimumSize: const Size(140, 50),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                        ),
                        onPressed: _siguiente,
                        child: AnimatedSwitcher(
                          duration: duracionMov(context, MovMatix.corta),
                          child: Text(
                            ultima ? 'Empezar' : 'Siguiente',
                            key: ValueKey(ultima),
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                    ],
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

// ─── Piezas comunes ────────────────────────────────────────────────────────

/// Mascota sobre un halo de color que respira.
class _Halo extends StatelessWidget {
  const _Halo({required this.gesto, this.color});
  final GestoMatix gesto;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final c = color ?? MatixColors.purple;
    return Pulso(
      amplitud: 0.035,
      child: Container(
        width: 168,
        height: 168,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: RadialGradient(
            colors: [c.withValues(alpha: 0.30), c.withValues(alpha: 0)],
          ),
        ),
        alignment: Alignment.center,
        child: MatixPersonaje(gesto: gesto, size: 120),
      ),
    );
  }
}

class _Pagina extends StatelessWidget {
  const _Pagina({
    required this.arriba,
    required this.titulo,
    required this.texto,
    this.abajo,
  });

  final Widget arriba;
  final String titulo;
  final String texto;
  final Widget? abajo;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(28, 8, 28, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Center(child: Aparecer(child: arriba)),
          const SizedBox(height: 24),
          Aparecer(
            orden: 2,
            child: Text(
              titulo,
              style: TextStyle(
                fontSize: 28,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.6,
                height: 1.15,
                color: MatixColors.text,
              ),
            ),
          ),
          const SizedBox(height: 10),
          Aparecer(
            orden: 3,
            child: Text(
              texto,
              style: TextStyle(
                fontSize: 16,
                height: 1.45,
                color: MatixColors.muted,
              ),
            ),
          ),
          if (abajo != null) ...[
            const SizedBox(height: 20),
            Aparecer(orden: 4, child: abajo!),
          ],
        ],
      ),
    );
  }
}

class _Rasgo extends StatelessWidget {
  const _Rasgo(this.area, this.texto);
  final AreaMatix area;
  final String texto;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: area.bg,
              borderRadius: BorderRadius.circular(11),
            ),
            child: Icon(area.icono, size: 19, color: area.fg),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              texto,
              style: TextStyle(fontSize: 15, color: MatixColors.text),
            ),
          ),
        ],
      ),
    );
  }
}

// ─── 1. Hola ───────────────────────────────────────────────────────────────

class _PaginaHola extends StatelessWidget {
  const _PaginaHola();

  @override
  Widget build(BuildContext context) {
    return const _Pagina(
      arriba: _Halo(gesto: GestoMatix.feliz),
      titulo: 'Hola, soy Matix',
      texto:
          'Tu centro de mando. Tareas, agenda, plata, comida y apuntes en un '
          'solo lugar, para que nada se te olvide.',
      abajo: Column(
        children: [
          _Rasgo(AreaMatix.tareas, 'Lo de hoy, primero y a la vista'),
          _Rasgo(AreaMatix.agenda, 'Tu día en una línea de tiempo'),
          _Rasgo(AreaMatix.finanzas, 'Cuánto gastas, sin hacer cuentas'),
        ],
      ),
    );
  }
}

// ─── 2. Anotar y conversar ─────────────────────────────────────────────────

class _PaginaAnotar extends StatelessWidget {
  const _PaginaAnotar();

  @override
  Widget build(BuildContext context) {
    return const _Pagina(
      arriba: _DemoAnotar(),
      titulo: 'Anota en segundos',
      texto:
          'Toca el botón Matix del centro, o la barra «Anota algo» en Hoy, y '
          'escribe como hablas. Matix entiende fechas, montos y comidas, '
          'aun sin internet.',
      abajo: _DemoMantener(),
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

/// "Mantén presionado para conversar": el botón con una onda que crece.
class _DemoMantener extends StatefulWidget {
  const _DemoMantener();

  @override
  State<_DemoMantener> createState() => _DemoMantenerState();
}

class _DemoMantenerState extends State<_DemoMantener>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1800),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (menosMovimiento(context)) {
      _c.stop();
    } else if (!_c.isAnimating) {
      _c.repeat();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: MatixColors.purple.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 56,
            height: 56,
            child: AnimatedBuilder(
              animation: _c,
              builder: (context, hijo) => Stack(
                alignment: Alignment.center,
                children: [
                  Container(
                    width: 36 + 20 * _c.value,
                    height: 36 + 20 * _c.value,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: MatixColors.purple.withValues(
                          alpha: (1 - _c.value) * 0.6,
                        ),
                        width: 2,
                      ),
                    ),
                  ),
                  hijo!,
                ],
              ),
              child: const MatixPersonaje(size: 36),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              'Mantén presionado el botón Matix para conversar conmigo.',
              style: TextStyle(
                fontSize: 14.5,
                fontWeight: FontWeight.w600,
                color: MatixColors.text,
                height: 1.35,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ─── 3. Tú ─────────────────────────────────────────────────────────────────

class _PaginaTu extends ConsumerWidget {
  const _PaginaTu({required this.nombre});
  final TextEditingController nombre;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ocultas = ref.watch(areasOcultasProvider);
    return _Pagina(
      arriba: const _Halo(gesto: GestoMatix.normal),
      titulo: '¿Cómo te llamo?',
      texto:
          'Y elige qué quieres llevar. Lo que apagues no se borra: solo se '
          'esconde, y lo vuelves a prender en Más.',
      abajo: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            controller: nombre,
            textCapitalization: TextCapitalization.words,
            textInputAction: TextInputAction.done,
            style: TextStyle(fontSize: 17, color: MatixColors.text),
            decoration: InputDecoration(
              hintText: 'Tu nombre',
              hintStyle: TextStyle(color: MatixColors.muted),
              filled: true,
              fillColor: MatixColors.card,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide.none,
              ),
            ),
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final a in areasConInterruptor)
                FilterChip(
                  avatar: Icon(a.icono, size: 18, color: a.fg),
                  label: Text(a.etiqueta),
                  selected: areaVisible(ocultas, a),
                  showCheckmark: false,
                  selectedColor: a.bg,
                  side: BorderSide(
                    color: areaVisible(ocultas, a)
                        ? a.fg.withValues(alpha: 0.5)
                        : MatixColors.hairline,
                  ),
                  onSelected: (v) {
                    Tacto.ligero();
                    ref.read(areasOcultasProvider.notifier).mostrar(a, v);
                  },
                ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            'Tus metas (ahorrar, entrenar, leer…) las armas cuando quieras '
            'desde Vida.',
            style: TextStyle(fontSize: 13, color: MatixColors.muted),
          ),
        ],
      ),
    );
  }
}

// ─── 4. Avisos ─────────────────────────────────────────────────────────────

class _PaginaAvisos extends ConsumerStatefulWidget {
  const _PaginaAvisos();

  @override
  ConsumerState<_PaginaAvisos> createState() => _PaginaAvisosState();
}

class _PaginaAvisosState extends ConsumerState<_PaginaAvisos> {
  bool? _concedido;
  bool _pidiendo = false;

  Future<void> _pedir() async {
    setState(() => _pidiendo = true);
    var ok = false;
    try {
      ok = await ref.read(notificacionesServiceProvider).pedirPermisos();
    } catch (_) {}
    if (!mounted) return;
    if (ok) Tacto.exito();
    setState(() {
      _pidiendo = false;
      _concedido = ok;
    });
  }

  @override
  Widget build(BuildContext context) {
    final ok = _concedido == true;
    return _Pagina(
      arriba: Rebote(
        clave: ok,
        child: _Halo(
          gesto: ok ? GestoMatix.celebra : GestoMatix.normal,
          color: MatixColors.amber,
        ),
      ),
      titulo: 'Que las cosas vuelvan a ti',
      texto:
          'Te aviso antes de cada tarea y evento, con botones para marcarla '
          'hecha o dejarla para después sin abrir la app. Todo se programa en '
          'tu teléfono: nada sale a internet.',
      abajo: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(50),
              foregroundColor: ok ? MatixColors.green : MatixColors.text,
              side: BorderSide(
                color: ok ? MatixColors.green : MatixColors.hairline,
              ),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
            onPressed: ok || _pidiendo ? null : _pedir,
            icon: Icon(
              ok
                  ? Icons.check_circle_rounded
                  : Icons.notifications_active_outlined,
            ),
            label: Text(
              ok
                  ? 'Avisos activados'
                  : (_pidiendo ? 'Pidiendo permiso…' : 'Activar avisos'),
            ),
          ),
          if (_concedido == false) ...[
            const SizedBox(height: 10),
            Text(
              'No hay permiso todavía. Lo puedes dar luego en Más, '
              'Notificaciones.',
              style: TextStyle(fontSize: 13, color: MatixColors.muted),
            ),
          ],
        ],
      ),
    );
  }
}
