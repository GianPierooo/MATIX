import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/comandos/fechas_es.dart' show ahoraLima;
import '../../../core/movimiento.dart';
import '../../../theme/matix_colors.dart';
import '../../../widgets/animados.dart';
import '../../../widgets/estados.dart';
import '../../../widgets/matix_personaje.dart';
import '../../cuerpo/presentation/piezas_cuerpo.dart' show finDeLista;
import '../application/acciones_sueno.dart';
import '../application/recuperar_sueno.dart';
import '../data/alarma_nativa.dart';
import '../data/salud_nativa.dart';
import '../data/sueno_rapido_nativo.dart';
import '../domain/ajuste_sueno.dart';
import '../domain/avisos_sueno.dart';
import '../domain/completar_noche.dart';
import '../domain/estimar_dormido.dart';
import '../domain/horario_sueno.dart';
import '../domain/registro_sueno.dart';
import '../providers/sueno_providers.dart';
import '../../modo_cama/presentation/modo_cama_screen.dart' show abrirModoCama;
import 'hora_dormir.dart';

/// Sueño como pantalla suelta (mientras llega la carcasa de Cuerpo).
class SuenoScreen extends StatelessWidget {
  const SuenoScreen({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Sueño')),
    body: const SuenoTab(),
  );
}

const _diasCortos = ['Lun', 'Mar', 'Mié', 'Jue', 'Vie', 'Sáb', 'Dom'];
const _diasLargos = [
  'lunes',
  'martes',
  'miércoles',
  'jueves',
  'viernes',
  'sábado',
  'domingo',
];

/// La pestaña Sueño de Cuerpo (sin Scaffold).
class SuenoTab extends ConsumerStatefulWidget {
  const SuenoTab({super.key});

  @override
  ConsumerState<SuenoTab> createState() => _SuenoTabState();
}

class _SuenoTabState extends ConsumerState<SuenoTab>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    // Al volver de Ajustes (permisos) o de la alarma.
    if (s == AppLifecycleState.resumed) {
      ref.invalidate(estadoAlarmaProvider);
      ref.read(accionesSuenoProvider).alVolver();
    }
  }

  Future<void> _refrescar() async {
    ref.invalidate(horarioSuenoProvider);
    ref.invalidate(nochesSuenoProvider);
    ref.invalidate(estadoAlarmaProvider);
    await ref
        .read(nochesSuenoProvider.future)
        .catchError((_) => <NocheSueno>[]);
  }

  @override
  Widget build(BuildContext context) {
    final horario = ref.watch(horarioSuenoProvider);
    final noches = ref.watch(nochesSuenoProvider);
    if (horario.hasError || noches.hasError) {
      return _Error(onReintentar: _refrescar);
    }
    final h = horario.valueOrNull;
    final n = noches.valueOrNull;
    if (h == null || n == null) {
      return const Padding(
        padding: EdgeInsets.fromLTRB(16, 12, 16, 0),
        child: Esqueleto(filas: 4, alto: 120),
      );
    }
    final ahora = DateTime.now();
    final anoche = nocheDeDespertar(ahora);
    final porConfirmar = n
        .where((x) => x.noche == anoche && x.completa && x.dormidoPorConfirmar)
        .firstOrNull;
    // Noches viejas sin hora de dormir (anoche se completa en Anoche).
    final omitidas = ref.watch(omitidasSuenoProvider).valueOrNull ?? const {};
    final viejas = nochesSinHoraDeDormir(
      n,
      omitidas: omitidas,
    ).where((x) => x.noche != anoche).toList();
    return RefreshIndicator(
      onRefresh: _refrescar,
      child: ListView(
        padding: EdgeInsets.fromLTRB(16, 16, 16, finDeLista(context)),
        children: [
          for (final (i, t) in [
            _Anoche(horario: h, noches: n, ahora: ahora),
            if (porConfirmar != null) _DormidoCard(noche: porConfirmar),
            if (viejas.isNotEmpty)
              _CompletarCard(horario: h, noches: n, faltan: viejas),
            _Ahora(horario: h, noches: n, ahora: ahora),
            if (ref.watch(ajusteSuenoProvider).valueOrNull != null)
              const _AjusteCard(),
            _Semana(horario: h, noches: n, ahora: ahora),
            if (n.isNotEmpty) _UltimasNoches(horario: h, noches: n),
            const _AlarmaCard(),
            const _ModoCamaCard(),
            _HorarioCard(horario: h),
            // Formas de anotar sin abrir la app: se configuran una vez.
            _Plegado(
              titulo: 'Anotar sin abrir la app',
              children: [
                if (SaludNativa.soportado) const _SaludCard(),
                if (SuenoRapidoNativo.esAndroid ||
                    defaultTargetPlatform == TargetPlatform.iOS)
                  const _RapidoCard(),
                if (SuenoRapidoNativo.esAndroid) const _EstimarCard(),
              ],
            ),
          ].indexed) ...[
            if (i > 0) const SizedBox(height: 12),
            Aparecer(orden: i, child: t),
          ],
        ],
      ),
    );
  }
}

/// Lo que se configura una vez y no hace falta ver cada día.
class _Plegado extends StatefulWidget {
  const _Plegado({required this.titulo, required this.children});
  final String titulo;
  final List<Widget> children;

  @override
  State<_Plegado> createState() => _PlegadoState();
}

class _PlegadoState extends State<_Plegado> {
  bool _abierto = false;

  @override
  Widget build(BuildContext context) {
    if (widget.children.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextButton(
          style: TextButton.styleFrom(
            foregroundColor: MatixColors.text,
            minimumSize: const Size.fromHeight(48),
            padding: const EdgeInsets.symmetric(horizontal: 6),
          ),
          onPressed: () => setState(() => _abierto = !_abierto),
          child: Row(
            children: [
              Expanded(child: Text(widget.titulo)),
              Icon(_abierto ? Icons.expand_less : Icons.expand_more),
            ],
          ),
        ),
        if (_abierto)
          for (final w in widget.children)
            Padding(padding: const EdgeInsets.only(top: 12), child: w),
      ],
    );
  }
}

class _Tarjeta extends StatelessWidget {
  const _Tarjeta({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => Material(
    color: MatixColors.card,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(20),
      side: BorderSide(color: MatixColors.hairline),
    ),
    child: Padding(padding: const EdgeInsets.all(16), child: child),
  );
}

class _Titulo extends StatelessWidget {
  const _Titulo(this.texto);
  final String texto;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Text(
      texto,
      style: TextStyle(
        color: MatixColors.muted,
        fontSize: 12,
        fontWeight: FontWeight.w700,
        letterSpacing: 0.6,
      ),
    ),
  );
}

class _Error extends StatelessWidget {
  const _Error({required this.onReintentar});
  final Future<void> Function() onReintentar;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text(
            'No pude cargar tu sueño. Revisa tu conexión y vuelve a intentar.',
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 12),
          FilledButton(
            onPressed: onReintentar,
            child: const Text('Reintentar'),
          ),
        ],
      ),
    ),
  );
}

/// Cabecera del boceto Sueño (lienzo fila 7): cuánto dormiste anoche, en
/// una tarjeta índigo con la mascota.
const _estiloAnoche = TextStyle(
  color: Colors.white,
  fontSize: 26,
  fontWeight: FontWeight.w700,
);

class _Anoche extends StatelessWidget {
  const _Anoche({
    required this.horario,
    required this.noches,
    required this.ahora,
  });

  final HorarioSueno horario;
  final List<NocheSueno> noches;
  final DateTime ahora;

  @override
  Widget build(BuildContext context) {
    final p = ahoraLima(ahora);
    final dia = DateTime.utc(
      p.year,
      p.month,
      p.day,
    ).subtract(const Duration(days: 1));
    final n = noches.where((x) => x.noche == dia).firstOrNull;
    final d = n?.dormido;
    final String? grande;
    final String chico;
    // Se levantó pero falta a qué hora se durmió: se completa aquí mismo.
    final faltaDormir = n != null && n.despertado != null && n.acostado == null;
    if (d == null) {
      grande = 'Sin dato';
      chico = faltaDormir
          ? 'Te levantaste a las ${horaAmPm(minutoLima(n.despertado!))}; '
                'falta a qué hora te dormiste'
          : n?.acostado != null
          ? 'Te acostaste a las ${horaAmPm(minutoLima(n!.acostado!))}; '
                'falta la hora de levantarte'
          : 'Toca "Me voy a dormir" esta noche y lo cuento yo';
    } else {
      grande = null;
      chico =
          '${horaAmPm(minutoLima(n!.acostado!))} a '
          '${horaAmPm(minutoLima(n.despertado!))} · '
          '${estadoNoche(n, horario)}';
    }
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF1E1B4B), Color(0xFF4338CA)],
        ),
        boxShadow: const [
          BoxShadow(
            color: Color(0x4D1E1B4B),
            blurRadius: 22,
            offset: Offset(0, 10),
          ),
        ],
      ),
      child: Row(
        children: [
          AnilloAnimado(
            valor: d == null ? 0 : d.inMinutes / kSuenoIdeal.inMinutes,
            color: Colors.white,
            fondo: const Color(0x33FFFFFF),
            size: 76,
            grosor: 5,
            child: const MatixPersonaje(gesto: GestoMatix.duerme, size: 52),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Anoche',
                  style: TextStyle(color: Color(0xD9FFFFFF), fontSize: 13),
                ),
                if (grande != null)
                  Text(grande, style: _estiloAnoche)
                else
                  ContadorAnimado(
                    valor: d!.inMinutes,
                    formato: (v) => duracionTexto(Duration(minutes: v.round())),
                    style: _estiloAnoche,
                  ),
                Text(
                  chico,
                  style: const TextStyle(
                    color: Color(0xD9FFFFFF),
                    fontSize: 13,
                  ),
                ),
                if (faltaDormir) ...[
                  const SizedBox(height: 8),
                  FilledButton.tonal(
                    onPressed: () => mostrarPreguntaHoraDormir(
                      context,
                      noche: n,
                      horario: horario,
                      noches: noches,
                    ),
                    child: const Text('Completar'),
                  ),
                ] else if (d == null) ...[
                  const SizedBox(height: 8),
                  Consumer(
                    builder: (context, ref, _) => FilledButton.tonal(
                      onPressed: () => editarNocheSueno(
                        context,
                        ref,
                        horario,
                        n ?? NocheSueno(noche: dia, fuente: FuenteSueno.manual),
                      ),
                      child: const Text('Anotar a mano'),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Lo de ahora: el botón grande que toca según la hora, el plan de esta noche
/// y el consejo de hoy.
class _Ahora extends ConsumerStatefulWidget {
  const _Ahora({
    required this.horario,
    required this.noches,
    required this.ahora,
  });

  final HorarioSueno horario;
  final List<NocheSueno> noches;
  final DateTime ahora;

  @override
  ConsumerState<_Ahora> createState() => _AhoraState();
}

class _AhoraState extends ConsumerState<_Ahora> {
  bool _guardando = false;

  /// Sube con cada toque guardado: hace saltar el botón.
  int _toques = 0;

  Future<void> _accion(AccionSueno a) async {
    setState(() => _guardando = true);
    final acc = ref.read(accionesSuenoProvider);
    try {
      String mensaje;
      var cumplio = false;
      NocheSueno? sinHora;
      if (a == AccionSueno.meVoyADormir) {
        await acc.meVoyADormir();
        mensaje = 'Listo, anoté tu hora. Que descanses.';
      } else {
        cumplio = false;
        await acc.yaEstoyDespierto();
        // Como el boceto: al confirmar, cuánto dormiste.
        final noches = await ref.read(nochesSuenoProvider.future);
        final n = noches
            .where((n) => n.noche == nocheDeDespertar(DateTime.now()))
            .firstOrNull;
        cumplio = n != null && nocheCumplida(n, widget.horario);
        if (n != null && n.acostado == null && n.despertado != null) {
          sinHora = n;
        }
        final d = n?.dormido;
        mensaje = d == null
            ? 'Buen día. Anoté a qué hora te levantaste.'
            : 'Buen día. Dormiste ${duracionTexto(d)}.';
      }
      if (!mounted) return;
      Tacto.exito();
      setState(() => _toques++);
      if (cumplio) {
        // Cumplió sus horas: fiesta corta (sin confeti si pide menos
        // movimiento).
        celebrar(context, texto: 'Cumpliste tus horas');
      }
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(mensaje)));
      // No tocó "Me voy a dormir": se pregunta ahí mismo, sin inventarla.
      if (sinHora != null) {
        final noches = await ref.read(nochesSuenoProvider.future);
        if (!mounted) return;
        await mostrarPreguntaHoraDormir(
          context,
          noche: sinHora,
          horario: widget.horario,
          noches: noches,
        );
      }
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No pude guardarlo. Intenta otra vez.')),
      );
    } finally {
      if (mounted) setState(() => _guardando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final h = widget.horario;
    // "Completar" vive en Anoche; aquí solo dormir y despertar.
    final avisos =
        avisosSueno(
            horario: h,
            noches: widget.noches,
            ahora: widget.ahora,
          ).where((a) => a.accion != AccionSueno.completarNoche).toList()
          ..sort((a, b) => b.prioridad.compareTo(a.prioridad));
    final aviso = avisos.firstOrNull;
    final noche = h.proximaNoche(widget.ahora);
    final enCurso = noche.contiene(widget.ahora);
    final consejo = consejoDeHoy(widget.noches, h, widget.ahora);
    final dormir = horaAmPm(minutoLima(noche.inicio));
    final despertar = horaAmPm(minutoLima(noche.fin));
    return _Tarjeta(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _Titulo(enCurso ? 'ESTA NOCHE' : 'TU PRÓXIMA NOCHE'),
          Row(
            children: [
              Icon(Icons.bedtime_outlined, color: MatixColors.purple),
              const SizedBox(width: 8),
              Text(dormir, style: Theme.of(context).textTheme.headlineSmall),
              const SizedBox(width: 10),
              Icon(Icons.arrow_forward, size: 18, color: MatixColors.muted),
              const SizedBox(width: 10),
              Icon(Icons.wb_sunny_outlined, color: MatixColors.amber),
              const SizedBox(width: 8),
              Text(despertar, style: Theme.of(context).textTheme.headlineSmall),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            '${duracionTexto(noche.duracion)} si cumples'
            '${noche.alarma ? '' : ' · sin alarma'}',
            style: TextStyle(color: MatixColors.muted),
          ),
          if (consejo != null) ...[const SizedBox(height: 10), Text(consejo)],
          const SizedBox(height: 14),
          if (aviso != null) ...[
            Text(aviso.detalle, style: TextStyle(color: MatixColors.muted)),
            const SizedBox(height: 8),
            Rebote(
              clave: _toques,
              child: SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: _guardando ? null : () => _accion(aviso.accion),
                  icon: Icon(
                    aviso.accion == AccionSueno.meVoyADormir
                        ? Icons.bedtime
                        : Icons.wb_sunny,
                  ),
                  label: Text(aviso.textoAccion),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(52),
                  ),
                ),
              ),
            ),
          ] else
            Rebote(
              clave: _toques,
              child: Row(
                children: [
                  for (final (i, (texto, accion)) in const [
                    ('Me voy a dormir', AccionSueno.meVoyADormir),
                    ('Ya estoy despierto', AccionSueno.yaEstoyDespierto),
                  ].indexed) ...[
                    if (i > 0) const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size.fromHeight(48),
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                        ),
                        onPressed: _guardando ? null : () => _accion(accion),
                        child: FittedBox(child: Text(texto)),
                      ),
                    ),
                  ],
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// Gráfico de las últimas 7 noches con la franja ideal de 7 a 8 h.
class _Semana extends StatelessWidget {
  const _Semana({
    required this.horario,
    required this.noches,
    required this.ahora,
  });

  final HorarioSueno horario;
  final List<NocheSueno> noches;
  final DateTime ahora;

  @override
  Widget build(BuildContext context) {
    final barras = semana(noches, horario, ahora);
    final prom = promedioHoras(barras);
    final r = racha(noches, horario, ahora);
    final p = progresoMetaSueno(noches, horario, ahora);
    final sinMov = menosMovimiento(context);
    if (barras.every((b) => b.horas == null)) {
      return _Tarjeta(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const _Titulo('TU SEMANA'),
            Text(
              'Con tu primera noche anotada verás aquí cuánto duermes y si '
              'llegas a tu meta de 7 a 8 h.',
              style: TextStyle(color: MatixColors.muted),
            ),
          ],
        ),
      );
    }
    return _Tarjeta(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const _Titulo('TU SEMANA'),
          Row(
            children: [
              _Dato(
                valor: prom == null ? null : prom * 60,
                formato: (v) => duracionTexto(Duration(minutes: v.round())),
                etiqueta: 'promedio',
              ),
              _Dato(
                valor: r,
                etiqueta: r == 1 ? 'noche seguida' : 'noches seguidas',
              ),
              _Dato(
                valor: p.cumplidas,
                formato: (v) => '${v.round()} de 7',
                etiqueta: 'esta semana',
              ),
            ],
          ),
          const SizedBox(height: 16),
          SizedBox(
            height: 160,
            child: BarChart(
              BarChartData(
                minY: 0,
                maxY: 10,
                gridData: const FlGridData(show: false),
                borderData: FlBorderData(show: false),
                barTouchData: BarTouchData(enabled: false),
                rangeAnnotations: RangeAnnotations(
                  horizontalRangeAnnotations: [
                    HorizontalRangeAnnotation(
                      y1: kSuenoMinimo.inMinutes / 60,
                      y2: kSuenoIdeal.inMinutes / 60,
                      color: MatixColors.green.withValues(alpha: 0.15),
                    ),
                  ],
                ),
                titlesData: FlTitlesData(
                  topTitles: const AxisTitles(),
                  rightTitles: const AxisTitles(),
                  leftTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 28,
                      interval: 2,
                      getTitlesWidget: (v, _) => Text(
                        '${v.toInt()}h',
                        style: TextStyle(
                          color: MatixColors.muted,
                          fontSize: 10,
                        ),
                      ),
                    ),
                  ),
                  bottomTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      getTitlesWidget: (v, _) {
                        final i = v.toInt();
                        if (i < 0 || i >= barras.length) {
                          return const SizedBox.shrink();
                        }
                        return Text(
                          _diasCortos[barras[i].noche.weekday - 1],
                          style: TextStyle(
                            color: MatixColors.muted,
                            fontSize: 11,
                          ),
                        );
                      },
                    ),
                  ),
                ),
                barGroups: [
                  for (var i = 0; i < barras.length; i++)
                    BarChartGroupData(
                      x: i,
                      barRods: [
                        BarChartRodData(
                          toY: (barras[i].horas ?? 0).clamp(0, 10).toDouble(),
                          width: 16,
                          borderRadius: BorderRadius.circular(5),
                          // Boceto fila 7: índigo si cumplió, ámbar si no.
                          color: barras[i].cumplida
                              ? const Color(0xFF4338CA)
                              : MatixColors.amber,
                        ),
                      ],
                    ),
                ],
              ),
              duration: sinMov
                  ? Duration.zero
                  : const Duration(milliseconds: 350),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'La franja verde es tu meta: de 7 a 8 h. En índigo, las noches '
            'cumplidas (horas y hora de acostarte); en ámbar, las que no.',
            style: TextStyle(color: MatixColors.muted, fontSize: 12),
          ),
        ],
      ),
    );
  }
}

class _Dato extends StatelessWidget {
  const _Dato({required this.valor, this.formato, required this.etiqueta});

  /// null: aún no hay dato ("-").
  final num? valor;
  final String Function(num v)? formato;
  final String etiqueta;

  static const _estilo = TextStyle(fontSize: 18, fontWeight: FontWeight.w700);

  @override
  Widget build(BuildContext context) => Expanded(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (valor == null)
          const Text('-', style: _estilo)
        else
          ContadorAnimado(valor: valor!, formato: formato, style: _estilo),
        Text(
          etiqueta,
          style: TextStyle(color: MatixColors.muted, fontSize: 12),
        ),
      ],
    ),
  );
}

/// Estado de la alarma del teléfono, permisos y respaldo.
class _AlarmaCard extends ConsumerWidget {
  const _AlarmaCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final estado = ref.watch(estadoAlarmaProvider).valueOrNull;
    final prefs =
        ref.watch(prefsSuenoProvider).valueOrNull ?? const PrefsSueno();
    final nativa = ref.read(alarmaNativaProvider);
    final acc = ref.read(accionesSuenoProvider);
    final falta = estado?.falta;
    final tipoTexto = switch (estado?.tipo) {
      TipoAlarma.android =>
        'Alarma de Matix: suena aunque el teléfono esté en silencio o '
            'bloqueado.',
      TipoAlarma.alarmKit =>
        'Alarma del iPhone (AlarmKit): suena en silencio y con Concentración. '
            'El botón grande la apaga.',
      TipoAlarma.avisos =>
        'Tu iPhone tiene una versión anterior a iOS 26: te aviso 3 veces '
            'seguidas, pero no suena con el modo silencio.',
      _ => 'Este dispositivo no pone alarmas.',
    };
    Future<void> guardar(PrefsSueno p) async {
      await ref.read(prefsSuenoProvider.notifier).guardar(p);
      await acc.sincronizar();
    }

    return _Tarjeta(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const _Titulo('ALARMA Y RUTINA'),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Alarma de despertar'),
            subtitle: Text(tipoTexto),
            value: prefs.alarma,
            onChanged: estado?.tipo == TipoAlarma.ninguna
                ? null
                : (v) => guardar(prefs.copyWith(alarma: v)),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Rutina de la noche'),
            subtitle: const Text(
              'Te aviso una hora antes y 15 min antes, con el botón '
              '"Me voy a dormir".',
            ),
            value: prefs.rutina,
            onChanged: (v) => guardar(prefs.copyWith(rutina: v)),
          ),
          if (prefs.alarma &&
              (estado?.tipo == TipoAlarma.android ||
                  estado?.tipo == TipoAlarma.alarmKit))
            _ParaLevantarte(
              prefs: prefs,
              estado: estado!,
              guardar: guardar,
              muestra: () => ref.read(alarmaNativaProvider).muestraSuave(),
            ),
          if (prefs.alarma && falta != null) ...[
            const SizedBox(height: 6),
            Row(
              children: [
                Icon(Icons.info_outline, color: MatixColors.amber, size: 18),
                const SizedBox(width: 8),
                Expanded(child: Text(falta)),
              ],
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              children: [
                if (estado != null &&
                    (!estado.autorizada || estado.permiso == 'sin_decidir'))
                  FilledButton.tonal(
                    onPressed: () async {
                      await nativa.pedirPermiso();
                      ref.invalidate(estadoAlarmaProvider);
                      await acc.sincronizar();
                    },
                    child: const Text('Dar permiso'),
                  ),
                if (estado?.tipo == TipoAlarma.android &&
                    estado!.autorizada &&
                    !estado.pantallaCompleta)
                  FilledButton.tonal(
                    onPressed: nativa.abrirAjustesPantallaCompleta,
                    child: const Text('Permitir pantalla completa'),
                  ),
              ],
            ),
          ],
          if (estado?.tipo == TipoAlarma.android) ...[
            const SizedBox(height: 4),
            TextButton.icon(
              onPressed: () async {
                final h = await ref.read(horarioSuenoProvider.future);
                final sig = h.proximasAlarmas(DateTime.now(), n: 1);
                final m = sig.isEmpty
                    ? h.dia(1).despertar
                    : minutoLima(sig.first);
                final ok = await nativa.crearEnReloj(
                  hora: m ~/ 60,
                  minuto: m % 60,
                  mensaje: 'Matix: ya tienes que levantarte',
                );
                if (!context.mounted || ok) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('No encontré la app Reloj.')),
                );
              },
              icon: const Icon(Icons.alarm_add_outlined),
              label: const Text('Ponerla también en el Reloj (respaldo)'),
            ),
            Text(
              'En el Honor, quita la optimización de batería de Matix (Más > '
              'Notificaciones) para que la alarma no falle.',
              style: TextStyle(color: MatixColors.muted, fontSize: 12),
            ),
          ],
        ],
      ),
    );
  }
}

/// Lo que la hace más difícil de ignorar, ajustable. Solo lo que el sistema
/// deja: en iPhone el botón de apagar es de Apple, así que no hay suma.
class _ParaLevantarte extends StatelessWidget {
  const _ParaLevantarte({
    required this.prefs,
    required this.estado,
    required this.guardar,
    required this.muestra,
  });

  final PrefsSueno prefs;
  final EstadoAlarma estado;
  final Future<void> Function(PrefsSueno) guardar;

  /// Toca la muestra del despertar suave; false si no se pudo.
  final Future<bool> Function() muestra;

  Future<void> _escuchar(BuildContext context) async {
    final ok = await muestra();
    if (!ok) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('No pude tocar la muestra.')),
        );
      }
      return;
    }
    if (!prefs.muestraSuave) await guardar(prefs.copyWith(muestraSuave: true));
  }

  @override
  Widget build(BuildContext context) {
    final android = estado.tipo == TipoAlarma.android;
    final min = kComprobarDePie.inMinutes;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 4),
        Text(
          'Para levantarte de verdad',
          style: Theme.of(context).textTheme.titleSmall,
        ),
        if (android)
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Apagarla resolviendo una suma'),
            subtitle: const Text(
              'Una suma corta para que no la apagues dormido. Si no '
              'puedes, mantén presionado "Apagar sin la suma".',
            ),
            value: prefs.reto,
            onChanged: (v) => guardar(prefs.copyWith(reto: v)),
          ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text('Volver a sonar a los $min min'),
          subtitle: Text(
            'Después de apagarla suena otra vez para ver si sigues de pie; '
            'un toque en "Sí, estoy de pie" la calla.',
          ),
          value: prefs.comprobar,
          onChanged: (v) => guardar(prefs.copyWith(comprobar: v)),
        ),
        if (android) ...[
          SwitchListTile(
            key: const ValueKey('despertar-suave'),
            contentPadding: EdgeInsets.zero,
            title: const Text('Despertar suave'),
            subtitle: Text(
              prefs.muestraSuave
                  ? 'El primer minuto sube despacio un sonido suave. Si no la '
                        'apagas en 60 s, suena la alarma de siempre con '
                        'vibración. Al posponer y al volver a sonar suena '
                        'firme.'
                  : 'Primero escucha cómo suena; después lo puedes prender.',
            ),
            value: prefs.suave,
            onChanged: prefs.muestraSuave || prefs.suave
                ? (v) => guardar(prefs.copyWith(suave: v))
                : null,
          ),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: () => _escuchar(context),
              icon: const Icon(Icons.play_arrow),
              label: const Text('Escuchar muestra'),
            ),
          ),
        ],
        const SizedBox(height: 4),
        Text('Veces que puedes posponer ($min min cada una)'),
        const SizedBox(height: 6),
        SegmentedButton<int>(
          segments: [
            for (final n in const [0, 1, 2, 3])
              ButtonSegment(value: n, label: Text(n == 0 ? 'Ninguna' : '$n')),
          ],
          selected: {prefs.posponerMax},
          onSelectionChanged: (s) =>
              guardar(prefs.copyWith(posponerMax: s.first)),
          showSelectedIcon: false,
        ),
        if (!android) ...[
          const SizedBox(height: 6),
          Text(
            'En iPhone el botón de apagar es del sistema: no puedo pedirte '
            'una suma, pero sí limitar el posponer y volver a sonar.',
            style: TextStyle(color: MatixColors.muted, fontSize: 12),
          ),
        ],
        const SizedBox(height: 4),
      ],
    );
  }
}

/// Entrada al Modo cama (prueba): conversar con Matix echado en la cama.
class _ModoCamaCard extends StatelessWidget {
  const _ModoCamaCard();

  @override
  Widget build(BuildContext context) {
    return _Tarjeta(
      child: Row(
        children: [
          const Icon(Icons.bed_outlined),
          const SizedBox(width: 12),
          const Expanded(
            child: Text(
              'Modo cama: la hora, lo de mañana y Matix para conversar, '
              'con la pantalla oscura.',
            ),
          ),
          const SizedBox(width: 8),
          FilledButton.tonal(
            onPressed: () => abrirModoCama(context),
            child: const Text('Abrir'),
          ),
        ],
      ),
    );
  }
}

/// Leer el sueño de Health Connect (opcional). Los toques mandan: Salud
/// solo llena las noches en que no tocaste los botones.
class _SaludCard extends ConsumerWidget {
  const _SaludCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final estado = ref.watch(estadoSaludProvider).valueOrNull;
    final prefs =
        ref.watch(prefsSuenoProvider).valueOrNull ?? const PrefsSueno();
    final salud = ref.read(saludNativaProvider);
    final acc = ref.read(accionesSuenoProvider);
    final disp = estado?.disponible;
    final app = defaultTargetPlatform == TargetPlatform.iOS
        ? 'Salud'
        : 'Health Connect';

    Future<void> importar() async {
      final n = await acc.importarDeSalud();
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            n == 0
                ? 'No había noches nuevas en $app.'
                : n == 1
                ? 'Traje 1 noche de $app.'
                : 'Traje $n noches de $app.',
          ),
        ),
      );
    }

    Future<void> activar(bool v) async {
      await ref
          .read(prefsSuenoProvider.notifier)
          .guardar(prefs.copyWith(salud: v));
      if (!v) return;
      var permiso = estado?.permiso ?? false;
      if (!permiso) {
        permiso = await salud.pedirPermiso();
        ref.invalidate(estadoSaludProvider);
      }
      if (permiso) await importar();
    }

    final String detalle;
    if (disp == DisponibleSalud.faltaInstalar) {
      detalle =
          'Para leer tu sueño del reloj o de otra app, instala Health '
          'Connect.';
    } else if (disp != DisponibleSalud.disponible) {
      detalle = 'Este teléfono no tiene $app.';
    } else if (prefs.salud && !(estado?.permiso ?? false)) {
      detalle = 'Falta darle permiso a Matix para leer tu sueño.';
    } else {
      detalle =
          'Si un reloj u otra app guarda tu sueño, lo traigo para las '
          'noches en que no tocaste los botones. Tus toques siempre mandan.';
    }

    return _Tarjeta(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _Titulo(app.toUpperCase()),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text('Leer mi sueño de $app'),
            subtitle: Text(detalle),
            value: prefs.salud && disp == DisponibleSalud.disponible,
            onChanged: disp == DisponibleSalud.disponible ? activar : null,
          ),
          Wrap(
            spacing: 8,
            children: [
              if (disp == DisponibleSalud.faltaInstalar)
                FilledButton.tonal(
                  onPressed: () async {
                    await salud.abrirInstalar();
                    ref.invalidate(estadoSaludProvider);
                  },
                  child: const Text('Instalar Health Connect'),
                ),
              if (prefs.salud &&
                  disp == DisponibleSalud.disponible &&
                  !(estado?.permiso ?? false))
                FilledButton.tonal(
                  onPressed: () async {
                    final ok = await salud.pedirPermiso();
                    ref.invalidate(estadoSaludProvider);
                    if (ok) await importar();
                  },
                  child: const Text('Dar permiso'),
                ),
              if (prefs.salud && (estado?.permiso ?? false))
                TextButton.icon(
                  onPressed: importar,
                  icon: const Icon(Icons.sync),
                  label: const Text('Traer ahora'),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// En la mañana: "¿Te dormiste como a las 11:20 pm?" con la hora que Matix
/// estimó del último uso del teléfono. Solo aparece si hay una por confirmar.
class _DormidoCard extends ConsumerWidget {
  const _DormidoCard({required this.noche});
  final NocheSueno noche;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final acc = ref.read(accionesSuenoProvider);
    final est = noche.dormidoEn!;
    final estilo = Theme.of(context).textTheme.bodyMedium;

    Future<void> confirmar(DateTime? en, String texto) async {
      await acc.confirmarDormido(noche, en);
      Tacto.exito();
      if (!context.mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(texto)));
    }

    Future<void> otraHora() async {
      final m = minutoLima(est);
      final t = await showTimePicker(
        context: context,
        helpText: '¿A qué hora te dormiste?',
        initialTime: TimeOfDay(hour: m ~/ 60, minute: m % 60),
      );
      if (t == null) return;
      final en = instanteDeNoche(noche.noche, t.hour * 60 + t.minute);
      if (!en.isAfter(noche.acostado!) || !en.isBefore(noche.despertado!)) {
        if (!context.mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Esa hora queda fuera de la noche (entre que te acostaste y '
              'despertaste).',
            ),
          ),
        );
        return;
      }
      await confirmar(
        en,
        'Listo, anoté que te dormiste a las '
        '${horaAmPm(minutoLima(en))}.',
      );
    }

    return _Tarjeta(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const _Titulo('¿A QUÉ HORA TE DORMISTE?'),
          Text(
            'Te acostaste a las ${horaAmPm(minutoLima(noche.acostado!))} y '
            'usaste el teléfono hasta las '
            '${horaAmPm(minutoLima(soltoElTelefono(est)))}. '
            '¿Te dormiste como a las ${horaAmPm(minutoLima(est))}?',
            style: estilo,
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              FilledButton(
                onPressed: () =>
                    confirmar(est, 'Listo. Así tus horas salen reales.'),
                child: const Text('Sí'),
              ),
              OutlinedButton(
                onPressed: otraHora,
                child: const Text('Otra hora'),
              ),
              TextButton(
                onPressed: () =>
                    confirmar(null, 'Listo, te dormiste apenas te acostaste.'),
                child: const Text('Apenas me acosté'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Plan de ajuste gradual: la meta de esta noche y cuánto lleva avanzado.
/// Sin noches suficientes con hora de dormir no ocupa lugar.
class _AjusteCard extends ConsumerWidget {
  const _AjusteCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final a = ref.watch(ajusteSuenoProvider).valueOrNull;
    if (a == null) return const SizedBox.shrink();
    return _Tarjeta(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const _Titulo('TU PLAN PARA DORMIR MÁS TEMPRANO'),
          Text(textoAjuste(a)),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              value: a.avance,
              minHeight: 8,
              backgroundColor: MatixColors.purple.withValues(alpha: 0.15),
              color: MatixColors.purple,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            a.enMeta
                ? 'Llegaste a tu hora.'
                : 'Llevas ${(a.avance * 100).round()}% del camino. La meta '
                      'baja 15 o 30 min cuando la cumples unas noches.',
            style: TextStyle(color: MatixColors.muted, fontSize: 12),
          ),
        ],
      ),
    );
  }
}

/// Noches viejas con hora de levantarse y sin la de dormir: se completan
/// una por una, un toque cada una. Nada se cambia sin que él elija.
class _CompletarCard extends StatelessWidget {
  const _CompletarCard({
    required this.horario,
    required this.noches,
    required this.faltan,
  });

  final HorarioSueno horario;
  final List<NocheSueno> noches;

  /// La más nueva primero.
  final List<NocheSueno> faltan;

  @override
  Widget build(BuildContext context) {
    final n = faltan.first;
    return _Tarjeta(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _Titulo(
            faltan.length == 1
                ? 'TE FALTA 1 NOCHE POR COMPLETAR'
                : 'TE FALTAN ${faltan.length} NOCHES POR COMPLETAR',
          ),
          PreguntaHoraDormir(
            key: ValueKey(n.noche),
            noche: n,
            horario: horario,
            noches: noches,
            conNombre: true,
          ),
        ],
      ),
    );
  }
}

/// Android: estimar la hora en que te dormiste con el último uso del
/// teléfono (permiso de Acceso al uso, se da a mano en Ajustes).
class _EstimarCard extends ConsumerWidget {
  const _EstimarCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final prefs =
        ref.watch(prefsSuenoProvider).valueOrNull ?? const PrefsSueno();
    final permiso = ref.watch(usoPermisoSuenoProvider).valueOrNull ?? false;
    final nativo = ref.read(suenoRapidoProvider);

    Future<void> activar(bool v) async {
      await ref
          .read(prefsSuenoProvider.notifier)
          .guardar(prefs.copyWith(estimar: v));
      if (v && !permiso) await nativo.abrirPermisoUso();
    }

    final String detalle;
    if (prefs.estimar && !permiso) {
      detalle =
          'Falta el permiso: en Ajustes, Acceso al uso, activa Matix. '
          'Solo miro a qué hora usaste el teléfono, nunca qué apps.';
    } else {
      detalle =
          'Tocar Me voy a dormir marca cuándo te acuestas. Si sigues '
          'con el teléfono, en la mañana te pregunto a qué hora te dormiste '
          'para que tus horas sean reales.';
    }

    return _Tarjeta(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const _Titulo('HORA REAL EN QUE TE DORMISTE'),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Estimarla con el uso del teléfono'),
            subtitle: Text(detalle),
            value: prefs.estimar,
            onChanged: activar,
          ),
          if (prefs.estimar && !permiso)
            FilledButton.tonal(
              onPressed: () async {
                await nativo.abrirPermisoUso();
                ref.invalidate(usoPermisoSuenoProvider);
              },
              child: const Text('Dar permiso'),
            ),
        ],
      ),
    );
  }
}

/// Cómo marcar sin abrir Matix: panel rápido, atajos del ícono y widget en
/// Android; Siri, Atajos y el botón de Acción en el iPhone.
class _RapidoCard extends StatefulWidget {
  const _RapidoCard();

  @override
  State<_RapidoCard> createState() => _RapidoCardState();
}

class _RapidoCardState extends State<_RapidoCard> {
  static const _nativo = SuenoRapidoNativo();
  bool _puedePedir = false;

  @override
  void initState() {
    super.initState();
    _nativo.puedePedirFicha().then((v) {
      if (mounted) setState(() => _puedePedir = v);
    });
  }

  Future<void> _pedir() async {
    final r = await _nativo.pedirFicha();
    if (!mounted) return;
    final texto = switch (r) {
      FichaPanel.agregada => 'Listo. Baja la cortina y toca Dormir.',
      FichaPanel.yaEstaba => 'Ya lo tienes en el panel rápido.',
      FichaPanel.no => 'No se agregó. Puedes hacerlo cuando quieras.',
      _ =>
        'No pude ofrecerlo. Edita el panel rápido y arrastra Dormir de Matix.',
    };
    if (r == FichaPanel.agregada) Tacto.exito();
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(texto)));
  }

  @override
  Widget build(BuildContext context) {
    final ios = defaultTargetPlatform == TargetPlatform.iOS;
    final estilo = Theme.of(context).textTheme.bodyMedium;
    final lineas = ios
        ? const [
            'Dile a Siri: "Me voy a dormir en Matix" o "Ya estoy despierto '
                'en Matix".',
            'Ponlo en el botón de Acción o en Tocar atrás: en Ajustes busca '
                'el atajo Me voy a dormir de Matix.',
            'Para que se marque solo: en la app Atajos, Automatización, '
                'Nueva, "Modo Dormir: al activarse", ejecutar Me voy a '
                'dormir de Matix y desactivar "Preguntar antes". Repite con '
                '"al desactivarse" y Ya estoy despierto.',
          ]
        : const [
            'Baja la cortina y toca Dormir en el panel rápido. Funciona con '
                'el teléfono bloqueado.',
            'Mantén presionado el ícono de Matix: Dormir y Desperté.',
            'O pon el widget Sueño en tu pantalla de inicio.',
          ];
    return _Tarjeta(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const _Titulo('MARCA EN UN TOQUE'),
          const SizedBox(height: 4),
          for (final l in lineas)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Text(l, style: estilo),
            ),
          if (_puedePedir)
            FilledButton.tonalIcon(
              onPressed: _pedir,
              icon: const Icon(Icons.bedtime_outlined),
              label: const Text('Agregar Dormir al panel rápido'),
            ),
        ],
      ),
    );
  }
}

/// El horario por día: tocar un día lo edita.
class _HorarioCard extends ConsumerWidget {
  const _HorarioCard({required this.horario});
  final HorarioSueno horario;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cortos = horario.diasCortos();
    return _Tarjeta(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const _Titulo('TU HORARIO'),
          for (var d = 1; d <= 7; d++)
            InkWell(
              onTap: () => editarDiaSueno(context, ref, horario, d),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Row(
                  children: [
                    SizedBox(width: 44, child: Text(_diasCortos[d - 1])),
                    Expanded(
                      child: Text(
                        'Me duermo ${horaAmPm(horario.dia(d).dormir)} · '
                        'me levanto ${horaAmPm(horario.dia(d % 7 + 1).despertar)}',
                      ),
                    ),
                    Text(
                      duracionTexto(horario.horasNoche(d)),
                      style: TextStyle(
                        color: cortos.contains(d)
                            ? MatixColors.amber
                            : MatixColors.muted,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    if (!horario.dia(d % 7 + 1).alarma) ...[
                      const SizedBox(width: 6),
                      Icon(Icons.alarm_off, size: 16, color: MatixColors.muted),
                    ],
                  ],
                ),
              ),
            ),
          if (cortos.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              'Ojo: ${cortos.map((d) => 'el ${_diasLargos[d - 1]}').join(', ')} '
              'te quedan menos de 7 horas.',
              style: TextStyle(color: MatixColors.amber),
            ),
          ],
        ],
      ),
    );
  }
}

Future<TimeOfDay?> _elegir(BuildContext context, MinutoDia m, String ayuda) =>
    showTimePicker(
      context: context,
      helpText: ayuda,
      initialTime: TimeOfDay(hour: m ~/ 60, minute: m % 60),
    );

/// Edita la noche que empieza el día [d]: hora de dormir de ese día, hora de
/// levantarse y alarma de la mañana siguiente.
Future<void> editarDiaSueno(
  BuildContext context,
  WidgetRef ref,
  HorarioSueno h,
  int d,
) async {
  final sig = d % 7 + 1;
  var dormir = h.dia(d).dormir;
  var despertar = h.dia(sig).despertar;
  var alarma = h.dia(sig).alarma;
  var todos = false;
  final ok = await showModalBottomSheet<bool>(
    context: context,
    showDragHandle: true,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, set) {
        final mins = (despertar - dormir) % (24 * 60);
        final corto = Duration(minutes: mins) < kSuenoMinimo;
        final fueraRango =
            despertar < kDespertarMasTemprano || despertar > kDespertarMasTarde;
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Noche del ${_diasLargos[d - 1]}',
                  style: Theme.of(ctx).textTheme.titleLarge,
                ),
                const SizedBox(height: 8),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.bedtime_outlined),
                  title: const Text('Me duermo'),
                  trailing: Text(horaAmPm(dormir)),
                  onTap: () async {
                    final t = await _elegir(ctx, dormir, 'Hora de dormir');
                    if (t != null) set(() => dormir = t.hour * 60 + t.minute);
                  },
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.wb_sunny_outlined),
                  title: Text('Me despierto (${_diasLargos[sig - 1]})'),
                  trailing: Text(horaAmPm(despertar)),
                  onTap: () async {
                    final t = await _elegir(
                      ctx,
                      despertar,
                      'Hora de levantarte',
                    );
                    if (t != null) {
                      set(() => despertar = t.hour * 60 + t.minute);
                    }
                  },
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Alarma esa mañana'),
                  value: alarma,
                  onChanged: (v) => set(() => alarma = v),
                ),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Usar este horario todos los días'),
                  value: todos,
                  onChanged: (v) => set(() => todos = v ?? false),
                ),
                Text(
                  'Salen ${duracionTexto(Duration(minutes: mins))}.'
                  '${corto ? ' Son menos de 7 horas: intenta acostarte antes.' : ''}'
                  '${fueraRango ? ' Tu meta es levantarte entre las 5 y las 7 am.' : ''}',
                  style: TextStyle(
                    color: corto || fueraRango
                        ? MatixColors.amber
                        : MatixColors.muted,
                  ),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: () => Navigator.pop(ctx, true),
                    child: const Text('Guardar'),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    ),
  );
  if (ok != true) return;
  var nuevo = h;
  if (todos) {
    nuevo = HorarioSueno.igual(
      DiaSueno(dormir: dormir, despertar: despertar, alarma: alarma),
    );
  } else {
    nuevo = nuevo
        .conDia(d, nuevo.dia(d).copyWith(dormir: dormir))
        .conDia(
          sig,
          nuevo.dia(sig).copyWith(despertar: despertar, alarma: alarma),
        );
  }
  try {
    await ref.read(accionesSuenoProvider).guardarHorario(nuevo);
  } catch (_) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('No pude guardar el horario.')),
    );
  }
}

/// Las últimas noches, con corrección a mano.
class _UltimasNoches extends ConsumerWidget {
  const _UltimasNoches({required this.horario, required this.noches});
  final HorarioSueno horario;
  final List<NocheSueno> noches;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = ahoraLima();
    final ayer = DateTime.utc(
      p.year,
      p.month,
      p.day,
    ).subtract(const Duration(days: 1));
    final lista = noches.take(14).toList();
    return _Tarjeta(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(child: _Titulo('TUS NOCHES')),
              TextButton(
                onPressed: () => editarNocheSueno(
                  context,
                  ref,
                  horario,
                  noches.where((n) => n.noche == ayer).firstOrNull ??
                      NocheSueno(noche: ayer, fuente: FuenteSueno.manual),
                ),
                child: const Text('Anotar anoche'),
              ),
            ],
          ),
          if (lista.isEmpty)
            const EstadoVacio(
              gesto: GestoMatix.duerme,
              texto: 'Todavía no hay noches.',
              ejemplo:
                  'Toca "Me voy a dormir" al acostarte y "Ya estoy '
                  'despierto" al levantarte, o anótala a mano.',
            ),
          for (final n in lista)
            ListTile(
              contentPadding: EdgeInsets.zero,
              onTap: () => editarNocheSueno(context, ref, horario, n),
              leading: Icon(
                nocheCumplida(n, horario)
                    ? Icons.check_circle
                    : Icons.radio_button_unchecked,
                color: nocheCumplida(n, horario)
                    ? MatixColors.green
                    : MatixColors.muted,
              ),
              title: Text(
                '${_diasLargos[n.noche.weekday - 1]} ${n.noche.day}'
                '${n.dormido == null ? '' : ' · ${duracionTexto(n.dormido!)}'}',
              ),
              subtitle: Text(
                '${n.acostado == null ? 'sin hora de dormir' : horaAmPm(minutoLima(n.acostado!))}'
                ' a '
                '${n.despertado == null ? 'sin hora de despertar' : horaAmPm(minutoLima(n.despertado!))}'
                '${n.pospuso > 0 ? ' · pospuso ${n.pospuso}' : ''}',
              ),
            ),
        ],
      ),
    );
  }
}

/// Corrige a mano una noche (acostado y despertado).
Future<void> editarNocheSueno(
  BuildContext context,
  WidgetRef ref,
  HorarioSueno h,
  NocheSueno n,
) async {
  final prog = h.nocheDe(n.noche);
  var acostado = n.acostado == null
      ? minutoLima(prog.inicio)
      : minutoLima(n.acostado!);
  var despertado = n.despertado == null
      ? minutoLima(prog.fin)
      : minutoLima(n.despertado!);
  final r = await showModalBottomSheet<String>(
    context: context,
    showDragHandle: true,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, set) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Noche del ${_diasLargos[n.noche.weekday - 1]} ${n.noche.day}',
                style: Theme.of(ctx).textTheme.titleLarge,
              ),
              ListTile(
                leading: const Icon(Icons.bedtime_outlined),
                title: const Text('Me acosté'),
                trailing: Text(horaAmPm(acostado)),
                onTap: () async {
                  final t = await _elegir(ctx, acostado, 'Me acosté');
                  if (t != null) set(() => acostado = t.hour * 60 + t.minute);
                },
              ),
              ListTile(
                leading: const Icon(Icons.wb_sunny_outlined),
                title: const Text('Me levanté'),
                trailing: Text(horaAmPm(despertado)),
                onTap: () async {
                  final t = await _elegir(ctx, despertado, 'Me levanté');
                  if (t != null) {
                    set(() => despertado = t.hour * 60 + t.minute);
                  }
                },
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  if (n.id != null)
                    TextButton(
                      onPressed: () => Navigator.pop(ctx, 'borrar'),
                      child: const Text('Borrar'),
                    ),
                  const Spacer(),
                  FilledButton(
                    onPressed: () => Navigator.pop(ctx, 'guardar'),
                    child: const Text('Guardar'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    ),
  );
  if (r == null) return;
  final acc = ref.read(accionesSuenoProvider);
  try {
    if (r == 'borrar') {
      await acc.borrarNoche(n.noche);
      return;
    }
    final sig = n.noche.add(const Duration(days: 1));
    // Acostarse antes del mediodía es de madrugada (ya el día siguiente).
    final enA = instanteLima(acostado < 12 * 60 ? sig : n.noche, acostado);
    final enD = instanteLima(sig, despertado);
    await acc.guardarNoche(
      n.copyWith(acostado: enA, despertado: enD, fuente: FuenteSueno.manual),
    );
  } catch (_) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('No pude guardar la noche.')));
  }
}
