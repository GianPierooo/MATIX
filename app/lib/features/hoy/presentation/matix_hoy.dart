/// Matix protagonista de Hoy: grande, vivo y con algo útil que decir.
///
/// - Reacciona a la hora y a tu día ([estadoMatixHoy]): saluda de mañana,
///   celebra cuando cierras todo, se preocupa con lo atrasado y duerme de
///   noche. El cambio de ánimo es con transición (pose, halo y tarjeta).
/// - Sale un poco del borde de su tarjeta, con sombra en el piso y luz
///   propia. Entra con intención una sola vez por apertura de la app, mira
///   hacia la tarjeta de AHORA y después se calma (flota suave).
/// - Al tocarlo rebota, hace un gesto y cambia la frase (tus datos y tu
///   porqué del día, sin IA). Cuando completas algo en Hoy, celebra.
/// - Con "reducir movimiento" queda quieto, en su pose. Con la pestaña
///   oculta, los tickers se silencian (TickerMode) y la animación del
///   personaje se pausa ([MatixAnimado]).
library;

import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/movimiento.dart';
import '../../../theme/matix_colors.dart';
import '../../../widgets/matix_animado.dart';
import '../../../widgets/matix_personaje.dart';
import '../domain/animo_matix.dart';

/// Lado del personaje (sobre [kMinLadoAnimado]: se anima).
const kLadoMatixHoy = 104.0;

/// En pantallas angostas (tarjeta de menos de 300) baja un poco, para que
/// el saludo y la frase no queden apretados.
const kLadoMatixHoyAngosto = 88.0;

/// Aire entre el borde izquierdo de la tarjeta y Matix: se lee intencional,
/// no pisando el borde.
const kAireMatixHoy = 14.0;

/// Cuánto sale Matix por encima de su tarjeta.
const kSalienteMatixHoy = 22.0;

/// La motivación del día como una frase más de Matix.
class FraseMotivacion {
  const FraseMotivacion({
    required this.etiqueta,
    required this.texto,
    required this.alAbrir,
  });

  /// "Para hoy", "Tu porqué"...
  final String etiqueta;
  final String texto;

  /// Abre "Mis porqués".
  final VoidCallback alAbrir;
}

class MatixHoy extends StatefulWidget {
  const MatixHoy({
    super.key,
    required this.saludo,
    required this.estado,
    this.motivacion,
    this.hechasHoy = 0,
    this.miraAbajo = false,
  });

  /// "Buenos días, Gian".
  final String saludo;
  final EstadoMatixHoy estado;
  final FraseMotivacion? motivacion;

  /// Lo que completaste hoy: si sube con la pantalla abierta, celebra.
  final int hechasHoy;

  /// Hay una tarjeta de AHORA debajo: Matix se inclina hacia ella.
  final bool miraAbajo;

  /// La entrada se ve una vez por apertura de la app.
  static bool _yaEntro = false;

  @visibleForTesting
  static void reiniciarEntrada() => _yaEntro = false;

  @override
  State<MatixHoy> createState() => _MatixHoyState();
}

/// Una frase en pantalla: texto y, si es la motivación, su acceso.
typedef _Frase = ({String texto, FraseMotivacion? motivacion});

class _MatixHoyState extends State<MatixHoy> with TickerProviderStateMixin {
  /// Reposo: flotar y respirar (lento y corto: no distrae).
  late final AnimationController _vida = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 5200),
  );

  /// El gesto de un toque, de un logro o de un cambio de ánimo.
  late final AnimationController _gesto = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 700),
    value: 1,
  );

  /// Entrada (una vez) y, al final, la mirada hacia AHORA.
  late final AnimationController _entrada = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2600),
    value: 1,
  );

  int _frase = 0;
  int _toques = 0;
  EstadoMatix? _animacion;
  bool _arranco = false;

  @override
  void initState() {
    super.initState();
    _animacion = _animacionDe(widget.estado.animo);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final quieto = menosMovimiento(context);
    if (!_arranco) {
      _arranco = true;
      if (!MatixHoy._yaEntro && !quieto) {
        // Entra una sola vez: cae desde arriba, rebota y mira hacia AHORA.
        if (_animacion == EstadoMatix.saluda ||
            widget.estado.animo == AnimoMatix.atento) {
          _animacion = EstadoMatix.entrada;
        }
        _entrada.forward(from: 0);
      }
      MatixHoy._yaEntro = true;
    }
    if (quieto) {
      _vida
        ..stop()
        ..value = 0;
      _entrada.value = 1;
    } else if (!_vida.isAnimating) {
      _vida.repeat();
    }
  }

  @override
  void didUpdateWidget(MatixHoy old) {
    super.didUpdateWidget(old);
    final quieto = menosMovimiento(context);
    if (widget.hechasHoy > old.hechasHoy) {
      // Completaste algo aquí mismo: celebra en el momento.
      _frase = 0;
      _animacion = EstadoMatix.celebra;
      _toques++;
      if (!quieto) _gesto.forward(from: 0);
    } else if (old.estado.animo != widget.estado.animo) {
      // Cambió su día (se hizo de noche, algo se atrasó): otro gesto.
      _frase = 0;
      _animacion = _animacionDe(widget.estado.animo);
      _toques++;
      if (!quieto) _gesto.forward(from: 0);
    }
    if (_frase >= _frases.length) _frase = 0;
  }

  @override
  void dispose() {
    _vida.dispose();
    _gesto.dispose();
    _entrada.dispose();
    super.dispose();
  }

  /// Las frases de su ánimo y tu porqué del día: de mañana va segundo; el
  /// resto del día, al final.
  List<_Frase> get _frases {
    final base = <_Frase>[
      for (final f in widget.estado.frases) (texto: f, motivacion: null),
    ];
    final m = widget.motivacion;
    if (m == null) return base;
    final _Frase frase = (texto: m.texto, motivacion: m);
    final i = widget.estado.animo == AnimoMatix.saluda
        ? math.min(1, base.length)
        : base.length;
    return [...base.take(i), frase, ...base.skip(i)];
  }

  static EstadoMatix? _animacionDe(AnimoMatix a) => switch (a) {
    AnimoMatix.saluda => EstadoMatix.saluda,
    AnimoMatix.celebra => EstadoMatix.celebra,
    _ => null,
  };

  static GestoMatix _poseDe(AnimoMatix a) => switch (a) {
    AnimoMatix.saluda => GestoMatix.feliz,
    AnimoMatix.atento => GestoMatix.feliz,
    AnimoMatix.preocupado => GestoMatix.sorpresa,
    AnimoMatix.celebra => GestoMatix.celebra,
    AnimoMatix.duerme => GestoMatix.duerme,
  };

  /// El color del halo según el ánimo.
  static Color _tono(AnimoMatix a) => switch (a) {
    AnimoMatix.preocupado => MatixColors.amber,
    AnimoMatix.celebra => MatixColors.green,
    AnimoMatix.duerme => const Color(0xFF5B6BD8),
    _ => MatixColors.purple,
  };

  void _tocar() {
    Tacto.ligero();
    setState(() {
      final n = _frases.length;
      _frase = n == 0 ? 0 : (_frase + 1) % n;
      _toques++;
      // Al tocarlo hace un gesto: explica si está atento, saluda de mañana,
      // celebra otra vez si ya cerraste todo. Dormido o preocupado, solo
      // rebota (no se pone a bailar con algo atrasado).
      _animacion = switch (widget.estado.animo) {
        AnimoMatix.atento => EstadoMatix.explica,
        AnimoMatix.saluda => EstadoMatix.saluda,
        AnimoMatix.celebra => EstadoMatix.celebra,
        _ => null,
      };
    });
    if (!menosMovimiento(context)) _gesto.forward(from: 0);
  }

  @override
  Widget build(BuildContext context) {
    final animo = widget.estado.animo;
    final frases = _frases;
    final actual = frases[_frase.clamp(0, frases.length - 1)];
    final oscuro = MatixColors.esOscuro;
    final larga = duracionMov(context, MovMatix.larga);
    final media = duracionMov(context, MovMatix.media);
    // El tono cambia con transición (no de golpe) en halo, borde y fondo.
    return TweenAnimationBuilder<Color?>(
      tween: ColorTween(end: _tono(animo)),
      duration: larga,
      curve: MovMatix.curva,
      builder: (context, c, _) {
        final tono = c ?? _tono(animo);
        // Fondo opaco (mezclado con la tarjeta): la sombra no se ve a través.
        final arriba = Color.alphaBlend(
          tono.withValues(alpha: oscuro ? 0.24 : 0.14),
          MatixColors.card,
        );
        final abajo = Color.alphaBlend(
          MatixColors.purple.withValues(alpha: oscuro ? 0.10 : 0.04),
          MatixColors.card,
        );
        return LayoutBuilder(
          builder: (context, caja) {
            final lado = caja.maxWidth < 300
                ? kLadoMatixHoyAngosto
                : kLadoMatixHoy;
            return _tarjeta(
              context,
              lado: lado,
              animo: animo,
              tono: tono,
              arriba: arriba,
              abajo: abajo,
              actual: actual,
              frases: frases,
              media: media,
            );
          },
        );
      },
    );
  }

  Widget _tarjeta(
    BuildContext context, {
    required double lado,
    required AnimoMatix animo,
    required Color tono,
    required Color arriba,
    required Color abajo,
    required _Frase actual,
    required List<_Frase> frases,
    required Duration media,
  }) {
    final oscuro = MatixColors.esOscuro;
    return Semantics(
      container: true,
      hint: frases.length > 1 ? 'Toca a Matix para otra frase' : null,
      child: Padding(
        padding: const EdgeInsets.only(top: kSalienteMatixHoy),
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(26),
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [arriba, abajo],
                ),
                border: Border.all(
                  color: Color.alphaBlend(
                    tono.withValues(alpha: 0.30),
                    MatixColors.hairline,
                  ),
                ),
                boxShadow: [
                  BoxShadow(
                    // Suave y metida bajo la tarjeta (spread negativo): que
                    // no se lea como otra tarjeta asomando por abajo.
                    color: tono.withValues(alpha: oscuro ? 0.18 : 0.14),
                    blurRadius: 26,
                    spreadRadius: -6,
                    offset: const Offset(0, 8),
                  ),
                ],
              ),
              child: Material(
                type: MaterialType.transparency,
                borderRadius: BorderRadius.circular(26),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: _tocar,
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      minHeight: lado - kSalienteMatixHoy + 14,
                    ),
                    child: Padding(
                      padding: EdgeInsets.fromLTRB(
                        kAireMatixHoy + lado + 8,
                        14,
                        16,
                        12,
                      ),
                      child: _Textos(
                        saludo: widget.saludo,
                        frase: actual,
                        total: frases.length,
                        indice: _frase,
                        tono: tono,
                        duracion: media,
                      ),
                    ),
                  ),
                ),
              ),
            ),
            // Matix sale por arriba de la tarjeta; tocarlo es tocarla.
            Positioned(
              left: kAireMatixHoy,
              top: -kSalienteMatixHoy,
              child: GestureDetector(
                onTap: _tocar,
                child: ExcludeSemantics(child: _escenario(animo, tono, lado)),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Matix con su halo, su luz y su sombra en el piso; de noche, sus "z".
  Widget _escenario(AnimoMatix animo, Color tono, double lado) {
    final anim = _animacion;
    final personaje = anim != null
        ? MatixAnimado(
            key: ValueKey('anim-$_toques-${anim.name}'),
            estado: anim,
            size: lado,
          )
        : MatixPersonaje(
            key: ValueKey('pose-${_poseDe(animo).name}'),
            gesto: _poseDe(animo),
            size: lado,
          );
    final quieto = menosMovimiento(context);
    return SizedBox(
      width: lado,
      height: lado + 12,
      child: AnimatedBuilder(
        animation: Listenable.merge([_vida, _gesto, _entrada]),
        builder: (context, hijo) {
          final v = _vida.value;
          final g = _gesto.value;
          final e = _entrada.value;
          // Entrada (0 → 0.45): cae desde arriba y rebota.
          final cae = MovMatix.resorte.transform((e / 0.45).clamp(0.0, 1.0));
          // Mirada a AHORA (0.55 → 1): se inclina y vuelve a calmarse.
          final mira = e < 0.55 ? 0.0 : math.sin(math.pi * (e - 0.55) / 0.45);
          // Dormido flota más bajo; despierto, apenas (se calma).
          final amplitud = animo == AnimoMatix.duerme ? 1.5 : 2.5;
          final flota = math.sin(2 * math.pi * v) * amplitud;
          final respira = 0.94 + 0.06 * (0.5 + 0.5 * math.sin(2 * math.pi * v));
          // Rebote (toque o logro); preocupado tiembla.
          final salto = g < 1 ? math.sin(math.pi * g) : 0.0;
          final temblor = g < 1 && animo == AnimoMatix.preocupado
              ? math.sin(g * math.pi * 6) * (1 - g) * 0.12
              : 0.0;
          // Inclinado hacia la tarjeta de AHORA (abajo a la derecha).
          final hacia = widget.miraAbajo && animo != AnimoMatix.duerme
              ? 0.05
              : 0.0;
          final angulo = temblor + hacia + 0.10 * mira;
          final alto = flota - 12 * salto - 60 * (1 - cae);
          // La sombra del piso se achica cuando sube.
          final sombra = (1 - (-alto).clamp(0.0, 40.0) / 50).clamp(0.3, 1.0);
          return Opacity(
            opacity: cae.clamp(0.0, 1.0),
            child: Stack(
              alignment: Alignment.center,
              clipBehavior: Clip.none,
              children: [
                // Sombra en el piso: un círculo difuso estirado a lo ancho
                // (óvalo), que se achica y aclara cuando Matix sube.
                Positioned(
                  bottom: 0,
                  child: Transform.scale(
                    scaleX: 4.2 * sombra,
                    scaleY: sombra,
                    child: Container(
                      width: 16,
                      height: 14,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: RadialGradient(
                          colors: [
                            Colors.black.withValues(
                              alpha:
                                  (MatixColors.esOscuro ? 0.45 : 0.20) * sombra,
                            ),
                            Colors.black.withValues(alpha: 0),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                // Halo que respira, del color del ánimo.
                Transform.scale(
                  scale: respira,
                  child: Container(
                    width: lado,
                    height: lado,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: RadialGradient(
                        colors: [
                          tono.withValues(alpha: 0.42),
                          tono.withValues(alpha: 0.0),
                        ],
                      ),
                    ),
                  ),
                ),
                Transform.translate(
                  offset: Offset(3 * mira, alto - 6 + 4 * mira),
                  child: Transform.rotate(
                    angle: angulo,
                    child: Transform.scale(
                      scaleX: 1 + 0.06 * salto,
                      scaleY: 1 - 0.04 * salto,
                      child: hijo,
                    ),
                  ),
                ),
                // Su luz: un brillo arriba a la izquierda.
                Positioned(
                  left: lado * 0.16,
                  top: lado * 0.10 + alto,
                  child: IgnorePointer(
                    child: Container(
                      width: lado * 0.30,
                      height: lado * 0.30,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: RadialGradient(
                          colors: [
                            Colors.white.withValues(alpha: 0.22),
                            Colors.white.withValues(alpha: 0),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                if (animo == AnimoMatix.duerme && !quieto)
                  for (var i = 0; i < 3; i++) _zeta(i, v, tono),
              ],
            ),
          );
        },
        child: AnimatedSwitcher(
          duration: duracionMov(context, MovMatix.larga),
          switchInCurve: MovMatix.resorte,
          switchOutCurve: MovMatix.salida,
          transitionBuilder: (hijo, a) => FadeTransition(
            opacity: a,
            child: ScaleTransition(
              scale: Tween<double>(begin: 0.85, end: 1).animate(a),
              child: hijo,
            ),
          ),
          child: personaje,
        ),
      ),
    );
  }

  /// Una "z" que sube y se desvanece, desfasada de las otras.
  Widget _zeta(int i, double v, Color tono) {
    final p = (v * 2 + i / 3) % 1;
    return Positioned(
      right: 2 + 7.0 * i - 4 * p,
      top: 8 - 20 * p,
      child: Opacity(
        opacity: (math.sin(math.pi * p)).clamp(0.0, 1.0),
        child: Text(
          'z',
          style: TextStyle(
            fontSize: 12 + 4.0 * i,
            fontWeight: FontWeight.w800,
            color: Color.alphaBlend(
              tono.withValues(alpha: 0.85),
              MatixColors.text,
            ),
          ),
        ),
      ),
    );
  }
}

/// Saludo, la frase (con su acceso si es tu porqué) y los puntos.
class _Textos extends StatelessWidget {
  const _Textos({
    required this.saludo,
    required this.frase,
    required this.total,
    required this.indice,
    required this.tono,
    required this.duracion,
  });

  final String saludo;
  final _Frase frase;
  final int total;
  final int indice;
  final Color tono;
  final Duration duracion;

  @override
  Widget build(BuildContext context) {
    final m = frase.motivacion;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            saludo,
            key: const ValueKey('hoy-saludo'),
            maxLines: 1,
            softWrap: false,
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.5,
              color: MatixColors.text,
            ),
          ),
        ),
        const SizedBox(height: 4),
        AnimatedSwitcher(
          duration: duracion,
          switchInCurve: MovMatix.curva,
          switchOutCurve: MovMatix.salida,
          layoutBuilder: (actual, previos) => Stack(
            alignment: Alignment.topLeft,
            children: [...previos, if (actual != null) actual],
          ),
          transitionBuilder: (hijo, a) => FadeTransition(
            opacity: a,
            child: SlideTransition(
              position: Tween(
                begin: const Offset(0, 0.25),
                end: Offset.zero,
              ).animate(a),
              child: hijo,
            ),
          ),
          child: Column(
            key: ValueKey('frase-${frase.texto}'),
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (m != null)
                Text(
                  m.etiqueta,
                  style: TextStyle(
                    fontSize: 12,
                    letterSpacing: 0.3,
                    fontWeight: FontWeight.w700,
                    color: tono,
                  ),
                ),
              Text(
                frase.texto,
                // Con letra grande, 4 renglones: la frase entra entera en
                // 320 px. Con letra normal, 3 (AHORA sin deslizar).
                maxLines: MediaQuery.textScalerOf(context).scale(10) > 11
                    ? 4
                    : 3,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 14,
                  height: 1.35,
                  fontWeight: m != null ? FontWeight.w600 : FontWeight.w500,
                  color: MatixColors.text.withValues(alpha: 0.85),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 6),
        SizedBox(
          height: 32,
          child: Row(
            children: [
              if (total > 1) _Puntos(total: total, actual: indice, color: tono),
              const Spacer(),
              if (m != null)
                TextButton(
                  onPressed: m.alAbrir,
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    minimumSize: const Size(44, 32),
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    foregroundColor: tono,
                  ),
                  child: const Text('Mis porqués'),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Puntos que dicen cuántas frases hay y en cuál vas.
class _Puntos extends StatelessWidget {
  const _Puntos({
    required this.total,
    required this.actual,
    required this.color,
  });
  final int total;
  final int actual;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final d = duracionMov(context, MovMatix.corta);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < total; i++)
          AnimatedContainer(
            duration: d,
            curve: MovMatix.curva,
            margin: const EdgeInsets.only(right: 4),
            width: i == actual ? 14 : 5,
            height: 5,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(3),
              color: i == actual
                  ? color
                  : MatixColors.muted.withValues(alpha: 0.35),
            ),
          ),
      ],
    );
  }
}
