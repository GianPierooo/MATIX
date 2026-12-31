/// Lo de hoy en Entreno: la propuesta lista para empezar, los ajustes de un
/// toque, lo que harás y tu semana.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/comandos/fechas_es.dart' show ahoraLima;
import '../../../core/movimiento.dart';
import '../../../theme/matix_colors.dart';
import '../../cuerpo/presentation/piezas_cuerpo.dart';
import '../domain/entreno_hoy.dart';
import '../domain/plan_semanal.dart';
import '../domain/progresiones.dart';
import '../domain/propuesta_hoy.dart';
import '../domain/rutina.dart';
import '../domain/sesion.dart';
import '../providers/ejercicio_providers.dart';
import 'box_screen.dart';
import 'cierre_salida.dart';
import 'entreno_screen.dart' show elegirYEmpezar;
import 'progresiones_screen.dart';
import 'salida_vivo_screen.dart';
import 'widgets_entreno.dart';

/// Abre la salida en vivo con la propuesta [p].
Future<void> empezarPropuesta(BuildContext context, Propuesta p) =>
    Navigator.of(context).push<void>(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => SalidaVivoScreen(propuesta: p),
      ),
    );

class HeroeEntreno extends ConsumerWidget {
  const HeroeEntreno(this.h, {super.key});
  final EntrenoHoy h;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = h.propuesta;
    final aj = ref.watch(ajustesHoyProvider);
    final acc = ref.read(ajustesHoyProvider.notifier);
    if (h.hecha case final s?) return _hecho(context, ref, s);

    // Día de box en tu plan: ahí manda el temporizador de rounds.
    final plan = ref.watch(entrenoDeHoyProvider).valueOrNull;
    if (plan?.tipo == TipoEntreno.box && plan!.pendiente && !aj.noPuedo) {
      return HeroeCuerpo(
        colores: heroeEntreno,
        antetitulo: 'Hoy, en tu plan',
        titulo: 'Box',
        motivo: 'Rounds con campana, ${plan.minutosEstimados} min.',
        children: [
          const SizedBox(height: 16),
          BotonHeroe(
            'Empezar',
            onTap: () => Navigator.of(
              context,
            ).push<void>(MaterialPageRoute(builder: (_) => const BoxScreen())),
          ),
        ],
      );
    }

    if (p.descanso) {
      return HeroeCuerpo(
        colores: heroeCalma,
        antetitulo: 'Hoy',
        titulo: p.titulo,
        motivo: p.motivo,
        children: [
          const SizedBox(height: 16),
          BotonHeroe(
            aj.noPuedo ? 'Al final sí puedo' : 'Entrenar igual',
            principal: false,
            onTap: () => acc.poner(
              aj.noPuedo
                  ? aj.copyWith(noPuedo: false)
                  : aj.copyWith(igual: true),
            ),
          ),
          const SizedBox(height: 4),
        ],
      );
    }

    final donde = p.lugar == Lugar.casa ? 'en casa' : 'en el parque';
    return HeroeCuerpo(
      colores: p.tipo == TipoPropuesta.suave ? heroeCalma : heroeEntreno,
      antetitulo: p.tipo == TipoPropuesta.suave
          ? 'Hoy suave · ${p.minutos} min'
          : 'Hoy, $donde · ${p.minutos} min',
      titulo: p.titulo,
      motivo: p.motivo,
      children: [
        if (p.cuando != null) ...[
          const SizedBox(height: 8),
          Row(
            children: [
              const Icon(Icons.schedule, size: 16, color: Colors.white),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  '${p.cuando}.',
                  style: const TextStyle(fontSize: 13.5, color: Colors.white),
                ),
              ),
            ],
          ),
        ],
        if (p.trote > 0) ...[const SizedBox(height: 14), RutaSalida(p)],
        const SizedBox(height: 16),
        BotonHeroe('Empezar', onTap: () => empezarPropuesta(context, p)),
        EnlaceHeroe('Ya lo hice', onTap: () => mostrarYaLoHice(context, p)),
      ],
    );
  }

  Widget _hecho(BuildContext context, WidgetRef ref, Sesion s) {
    final hoy = diaDe(ahoraLima());
    final sigue = h.semana
        .where((d) => d.dia == hoy.add(const Duration(days: 1)))
        .firstOrNull;
    final partes = [
      if ((s.duracionMin ?? 0) > 0) '${s.duracionMin} min',
      if (s.carrera != null) '${s.carrera!.minutos} de trote',
      if (s.series.isNotEmpty) '${s.series.length} series',
      if (s.sensacion != null)
        'se sintió ${s.sensacion!.etiqueta.toLowerCase()}',
    ];
    return HeroeCuerpo(
      colores: heroeHecho,
      antetitulo: 'Hoy ya cumpliste',
      titulo: s.titulo,
      motivo: [
        if (partes.isNotEmpty) '${partes.join(', ')}.',
        if (sigue != null && sigue.etiqueta.isNotEmpty)
          'Mañana: ${sigue.etiqueta.toLowerCase()}.',
      ].join(' '),
      children: [
        const SizedBox(height: 16),
        BotonHeroe(
          'Entrenar otra vez',
          principal: false,
          onTap: () => elegirYEmpezar(context, ref),
        ),
        const SizedBox(height: 4),
      ],
    );
  }
}

/// El dibujo de la salida: trote de ida, bloque y trote de vuelta.
class RutaSalida extends StatelessWidget {
  const RutaSalida(this.p, {super.key});
  final Propuesta p;

  @override
  Widget build(BuildContext context) {
    final bloque = p.tipo == TipoPropuesta.trote ? 'Estirar' : 'Barras';
    Widget pie(String t, TextAlign a, int flex) => Expanded(
      flex: flex,
      child: Text(
        t,
        textAlign: a,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w600,
          color: Colors.white,
        ),
      ),
    );
    final conVuelta = p.vuelta > 0;
    return Semantics(
      label:
          'Trote ${p.ida} min, $bloque ${p.minutosFuerza} min'
          '${conVuelta ? ', vuelta ${p.vuelta} min' : ''}',
      excludeSemantics: true,
      child: Column(
        children: [
          TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: 1),
            duration: duracionMov(context, const Duration(milliseconds: 700)),
            curve: Curves.easeOutCubic,
            builder: (_, t, _) => CustomPaint(
              size: const Size(double.infinity, 40),
              painter: _PintorRuta(t, conVuelta: conVuelta),
            ),
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              pie('Trote ${p.ida} min', TextAlign.left, 1),
              pie(
                '$bloque ${p.minutosFuerza} min',
                conVuelta ? TextAlign.center : TextAlign.right,
                1,
              ),
              if (conVuelta) pie('Vuelta ${p.vuelta} min', TextAlign.right, 1),
            ],
          ),
        ],
      ),
    );
  }
}

class _PintorRuta extends CustomPainter {
  _PintorRuta(this.t, {required this.conVuelta});
  final double t;
  final bool conVuelta;

  @override
  void paint(Canvas c, Size s) {
    const naranja = Color(0xFFFFB37A);
    final base = s.height - 6;
    const alto = 6.0;
    final a = conVuelta ? s.width * 0.36 : s.width * 0.55;
    final b = conVuelta ? s.width * 0.64 : s.width - 6;
    Path curva(double x1, double y1, double x2, double y2) => Path()
      ..moveTo(x1, y1)
      ..cubicTo((x1 + x2) / 2, y1, (x1 + x2) / 2, y2, x2, y2);
    final ida = curva(6, base, a, alto);
    final vuelta = curva(b, alto, s.width - 6, base);
    Paint lapiz(Color x) => Paint()
      ..color = x
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 4;
    // Se dibuja en orden: ida, bloque, vuelta.
    double tramo(double desde, double hasta) =>
        ((t - desde) / (hasta - desde)).clamp(0.0, 1.0);
    for (final m in ida.computeMetrics()) {
      c.drawPath(m.extractPath(0, m.length * tramo(0, 0.45)), lapiz(naranja));
    }
    final tb = tramo(0.45, 0.7);
    if (tb > 0) {
      c.drawLine(
        Offset(a, alto),
        Offset(a + (b - a) * tb, alto),
        lapiz(Colors.white),
      );
    }
    if (conVuelta) {
      for (final m in vuelta.computeMetrics()) {
        final fin = m.length * tramo(0.7, 1);
        for (var d = 0.0; d < fin; d += 11) {
          c.drawPath(
            m.extractPath(d, (d + 4).clamp(0, fin).toDouble()),
            lapiz(naranja),
          );
        }
      }
    }
    void punto(Offset o, Color x) => c.drawCircle(o, 5.5, Paint()..color = x);
    punto(Offset(6, base), naranja);
    if (tb > 0) punto(Offset(a, alto), Colors.white);
    if (tb >= 1) punto(Offset(b, alto), Colors.white);
    if (conVuelta && t >= 1) punto(Offset(s.width - 6, base), naranja);
  }

  @override
  bool shouldRepaint(_PintorRuta o) => o.t != t || o.conVuelta != conVuelta;
}

/// Los ajustes de un toque. Tocar uno activo lo quita.
class AjustesDeHoy extends ConsumerWidget {
  const AjustesDeHoy({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final a = ref.watch(ajustesHoyProvider);
    void poner(AjustesHoy x) => ref.read(ajustesHoyProvider.notifier).poner(x);
    Widget pildora(String t, bool activa, AjustesHoy alTocar) => PildoraAjuste(
      t,
      activa: activa,
      color: colorEntreno,
      onTap: () => poner(alTocar),
    );
    return FilaPildoras(
      children: [
        for (final m in const [15, 30, 45])
          pildora('$m min', a.minutos == m, a.copyWith(minutos: m)),
        pildora('Estoy cansado', a.cansado, a.copyWith(cansado: !a.cansado)),
        pildora(
          'En casa',
          a.lugar == Lugar.casa,
          a.lugar == Lugar.casa
              ? a.copyWith(lugar: Lugar.parque)
              : a.copyWith(lugar: Lugar.casa, solo: Solo.todo),
        ),
        pildora(
          'Solo barras',
          a.solo == Solo.barras,
          a.solo == Solo.barras
              ? a.copyWith(solo: Solo.todo)
              : a.copyWith(solo: Solo.barras, lugar: Lugar.parque),
        ),
        pildora(
          'Solo trote',
          a.solo == Solo.trote,
          a.solo == Solo.trote
              ? a.copyWith(solo: Solo.todo)
              : a.copyWith(solo: Solo.trote, lugar: Lugar.parque),
        ),
        pildora('Hoy no puedo', a.noPuedo, a.copyWith(noPuedo: !a.noPuedo)),
      ],
    );
  }
}

/// "Lo que harás": cada ejercicio con sus series. Tocar uno de tus
/// progresiones deja hacerlo más fácil o más difícil.
class LoQueHaras extends ConsumerStatefulWidget {
  const LoQueHaras(this.p, {super.key});
  final Propuesta p;

  @override
  ConsumerState<LoQueHaras> createState() => _LoQueHarasState();
}

class _LoQueHarasState extends ConsumerState<LoQueHaras> {
  bool _verSupuestos = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.p;
    final n = p.supuestos.length;
    return TarjetaCuerpo(
      titulo: 'Lo que harás',
      children: [
        const SizedBox(height: 4),
        for (final (i, e) in p.ejercicios.indexed) ...[
          if (i > 0) Divider(height: 1, color: MatixColors.hairline),
          _FilaEjercicio(e),
        ],
        if (n > 0) ...[
          Divider(height: 1, color: MatixColors.hairline),
          InkWell(
            onTap: () => setState(() => _verSupuestos = !_verSupuestos),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 44),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      n == 1
                          ? 'Asumí algo que no sé de ti'
                          : 'Asumí $n cosas que no sé de ti',
                      style: TextStyle(fontSize: 13, color: MatixColors.muted),
                    ),
                  ),
                  AnimatedRotation(
                    turns: _verSupuestos ? 0.5 : 0,
                    duration: duracionMov(context, MovMatix.media),
                    child: Icon(Icons.expand_more, color: MatixColors.muted),
                  ),
                ],
              ),
            ),
          ),
          AnimatedSize(
            duration: duracionMov(context, MovMatix.media),
            curve: Curves.easeOut,
            alignment: Alignment.topCenter,
            child: _verSupuestos
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final s in p.supuestos)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Text(
                            s,
                            style: TextStyle(
                              fontSize: 13.5,
                              color: MatixColors.text,
                            ),
                          ),
                        ),
                    ],
                  )
                : const SizedBox(width: double.infinity),
          ),
        ],
      ],
    );
  }
}

class _FilaEjercicio extends ConsumerWidget {
  const _FilaEjercicio(this.e);
  final EjercicioRutina e;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = e.progresion == null ? null : progresionDe(e.progresion!);
    return InkWell(
      onTap: p == null ? null : () => _cambiar(context, ref, p),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 46),
        child: Row(
          children: [
            Expanded(
              child: Text(
                e.nombre,
                style: TextStyle(fontSize: 15, color: MatixColors.text),
              ),
            ),
            const SizedBox(width: 8),
            Text(
              e.prescripcion,
              style: TextStyle(
                fontSize: 14,
                color: MatixColors.muted,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
            if (p != null)
              Padding(
                padding: const EdgeInsets.only(left: 6),
                child: Icon(Icons.tune, size: 16, color: MatixColors.muted),
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _cambiar(
    BuildContext context,
    WidgetRef ref,
    Progresion p,
  ) async {
    final i = e.nivel ?? 0;
    int? vecino(int paso) {
      for (var j = i + paso; j >= 0 && j <= p.ultimo; j += paso) {
        if (!esLastrado(p, j)) return j;
      }
      return null;
    }

    final facil = vecino(-1);
    final dificil = vecino(1);
    final r = await showModalBottomSheet<int>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Text(
                e.nombre,
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            if (facil != null)
              ListTile(
                leading: const Icon(Icons.south_rounded),
                title: const Text('Más fácil'),
                subtitle: Text(p.nivel(facil).nombre),
                onTap: () => Navigator.pop(ctx, facil),
              ),
            if (dificil != null)
              ListTile(
                leading: const Icon(Icons.north_rounded),
                title: const Text('Más difícil'),
                subtitle: Text(p.nivel(dificil).nombre),
                onTap: () => Navigator.pop(ctx, dificil),
              ),
            ListTile(
              leading: const Icon(Icons.stairs_outlined),
              title: const Text('Ver toda la escalera'),
              onTap: () => Navigator.pop(ctx, -1),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (r == null || !context.mounted) return;
    if (r < 0) {
      await Navigator.of(context).push<void>(
        MaterialPageRoute(builder: (_) => const ProgresionesScreen()),
      );
      return;
    }
    try {
      await ref.read(ejercicioRepoProvider).ponerNivel(p.clave, r);
      ref.invalidate(nivelesProvider);
      if (context.mounted) {
        avisar(context, 'Listo, tu nivel ahora es ${p.nivel(r).nombre}.');
      }
    } catch (err) {
      if (context.mounted) avisarError(context, err);
    }
  }
}

/// "Tu semana": lo hecho, lo que vendría y cuánto llevas de cada cosa.
class TuSemana extends StatelessWidget {
  const TuSemana(this.h, {super.key, this.onTap});
  final EntrenoHoy h;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final hoy = diaDe(ahoraLima());
    final a = h.avance;
    return TarjetaCuerpo(
      titulo: 'Tu semana',
      children: [
        const SizedBox(height: 10),
        Row(
          children: [
            for (final (i, d) in h.semana.indexed) ...[
              if (i > 0) const SizedBox(width: 5),
              Expanded(child: _Dia(d, esHoy: d.dia == hoy)),
            ],
          ],
        ),
        const SizedBox(height: 6),
        for (final p in Pilar.values)
          FilaAvance(
            etiqueta: p.etiqueta,
            valor: (a.dias[p] ?? 0) / metaDiasPilar,
            texto: '${a.dias[p] ?? 0} de $metaDiasPilar días',
            color: colorEntreno,
          ),
        FilaAvance(
          etiqueta: 'Trote',
          valor: a.metaTrote <= 0 ? 0 : a.troteMin / a.metaTrote,
          texto: '${a.troteMin} de ${a.metaTrote} min',
          color: colorEntreno,
        ),
      ],
    );
  }
}

class _Dia extends StatelessWidget {
  const _Dia(this.d, {required this.esHoy});
  final DiaSemana d;
  final bool esHoy;

  @override
  Widget build(BuildContext context) {
    final hecho = d.hecho != null;
    final c = colorEntreno;
    return Semantics(
      label:
          '${inicialesDias[d.dia.weekday - 1]}: '
          '${d.etiqueta.isEmpty ? 'sin registro' : d.etiqueta}'
          '${hecho ? ', hecho' : ''}${esHoy ? ', hoy' : ''}',
      excludeSemantics: true,
      child: Column(
        children: [
          Text(
            inicialesDias[d.dia.weekday - 1],
            style: TextStyle(
              fontSize: 12,
              fontWeight: esHoy ? FontWeight.w800 : FontWeight.w500,
              color: esHoy ? c : MatixColors.muted,
            ),
          ),
          const SizedBox(height: 4),
          AnimatedContainer(
            duration: duracionMov(context, MovMatix.media),
            height: 40,
            alignment: Alignment.center,
            padding: const EdgeInsets.symmetric(horizontal: 3),
            decoration: BoxDecoration(
              color: hecho ? c : MatixColors.cardHi,
              borderRadius: BorderRadius.circular(11),
            ),
            foregroundDecoration: BoxDecoration(
              borderRadius: BorderRadius.circular(11),
              border: esHoy ? Border.all(color: c, width: 2) : null,
            ),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                d.etiqueta,
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: hecho
                      ? MatixColors.tintaSobre(c)
                      : d.previsto == TipoPropuesta.descanso
                      ? MatixColors.muted
                      : MatixColors.text,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
