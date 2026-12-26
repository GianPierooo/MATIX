import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/comandos/fechas_es.dart' show ahoraLima;
import '../../../core/movimiento.dart';
import '../../../theme/matix_colors.dart';
import '../application/recuperar_sueno.dart';
import '../domain/horario_sueno.dart';
import '../domain/recuperar_sueno.dart';
import '../domain/registro_sueno.dart';
import '../providers/sueno_providers.dart';
import 'hora_dormir.dart';
import 'sueno_screen.dart';

/// Tarjeta para Hoy: recuperar el sueño perdido (siesta en un hueco libre o
/// acostarse antes), completar la noche sin hora de dormir y el aviso de
/// mañana temprano. Una sola sugerencia al día; nada si durmió bien o tocó
/// "Hoy no". Sin datos o con error no ocupa lugar.
class TarjetaRecuperarSueno extends ConsumerStatefulWidget {
  const TarjetaRecuperarSueno({super.key});

  @override
  ConsumerState<TarjetaRecuperarSueno> createState() =>
      _TarjetaRecuperarSuenoState();
}

class _TarjetaRecuperarSuenoState extends ConsumerState<TarjetaRecuperarSueno> {
  bool _ocupado = false;

  void _aviso(String texto) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(texto)));
  }

  Future<void> _correr(Future<void> Function() f) async {
    setState(() => _ocupado = true);
    try {
      await f();
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  Future<void> _agendar(Intervalo s) => _correr(() async {
    final ok = await ref.read(accionesRecuperarProvider).agendar(s);
    Tacto.exito();
    _aviso(
      ok
          ? 'Listo: siesta a las ${_hora(s.inicio)}, te despierto a las '
                '${_hora(s.fin)}.'
          : 'Anoté la siesta, pero no pude programar el aviso para '
                'despertarte. Revisa los permisos de notificaciones.',
    );
  });

  Future<void> _otraHora(Intervalo propuesta) async {
    final m = minutoLima(propuesta.inicio);
    final t = await showTimePicker(
      context: context,
      helpText: '¿A qué hora tu siesta?',
      initialTime: TimeOfDay(hour: m ~/ 60, minute: m % 60),
    );
    if (t == null || !mounted) return;
    final p = ahoraLima();
    final hoy = DateTime.utc(p.year, p.month, p.day);
    final inicio = instanteLima(hoy, t.hour * 60 + t.minute);
    final s = (
      inicio: inicio,
      fin: inicio.add(propuesta.fin.difference(propuesta.inicio)),
    );
    final horario = await ref.read(horarioSuenoProvider.future);
    if (!mounted) return;
    if (!s.inicio.isAfter(DateTime.now()) ||
        s.fin.isAfter(finMaximoSiesta(horario, hoy))) {
      _aviso(
        'Mejor una hora de la tarde que acabe antes de las '
        '${_hora(finMaximoSiesta(horario, hoy))}: más tarde te quita el '
        'sueño de la noche.',
      );
      return;
    }
    await _agendar(s);
  }

  Future<void> _completar(NocheSueno n) async {
    final horario = await ref.read(horarioSuenoProvider.future);
    final noches = await ref.read(nochesSuenoProvider.future);
    if (!mounted) return;
    await mostrarPreguntaHoraDormir(
      context,
      noche: n,
      horario: horario,
      noches: noches,
    );
    ref.invalidate(recuperarSuenoProvider);
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(recuperarSuenoProvider).valueOrNull;
    if (s == null) return const SizedBox.shrink();
    final acc = ref.read(accionesRecuperarProvider);
    final botones = <Widget>[
      ...switch (s.tipo) {
        TipoSugerencia.siesta => [
          if (s.siestaLarga case final larga?) ...[
            FilledButton(
              onPressed: _ocupado ? null : () => _agendar(s.siesta!),
              child: const Text('Corta (20 min)'),
            ),
            FilledButton.tonal(
              onPressed: _ocupado ? null : () => _agendar(larga),
              child: const Text('Larga (1 h 30)'),
            ),
          ] else
            FilledButton(
              onPressed: _ocupado ? null : () => _agendar(s.siesta!),
              child: const Text('Agendar siesta'),
            ),
          OutlinedButton(
            onPressed: _ocupado ? null : () => _otraHora(s.siesta!),
            child: const Text('Otra hora'),
          ),
        ],
        TipoSugerencia.siestaAgendada => [
          OutlinedButton(
            onPressed: _ocupado ? null : () => _correr(acc.quitar),
            child: const Text('Quitar siesta'),
          ),
        ],
        TipoSugerencia.completarNoche => [
          FilledButton(
            onPressed: _ocupado ? null : () => _completar(s.noche!),
            child: const Text('Completar'),
          ),
        ],
        TipoSugerencia.salidaTemprano => [
          FilledButton(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => const SuenoScreen()),
            ),
            child: const Text('Ir a Sueño'),
          ),
        ],
        TipoSugerencia.acostarseAntes ||
        TipoSugerencia.siestaHecha => const <Widget>[],
      },
      if (s.tipo != TipoSugerencia.salidaTemprano &&
          s.tipo != TipoSugerencia.siestaAgendada &&
          s.tipo != TipoSugerencia.siestaHecha)
        TextButton(
          onPressed: _ocupado ? null : () => _correr(acc.hoyNo),
          child: const Text('Hoy no'),
        ),
    ];
    // Misma caja que las demás tarjetas de Hoy (borde fino, sombra suave en
    // claro) y un solo margen: título, texto y botones alineados.
    final morado = MatixColors.purple;
    return Container(
      decoration: BoxDecoration(
        color: MatixColors.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: MatixColors.hairline),
        boxShadow: MatixColors.esOscuro
            ? null
            : [
                BoxShadow(
                  color: MatixColors.shadowSoft,
                  blurRadius: 14,
                  offset: const Offset(0, 4),
                ),
              ],
      ),
      padding: const EdgeInsets.fromLTRB(14, 14, 16, 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: Color.alphaBlend(
                morado.withValues(alpha: 0.14),
                MatixColors.card,
              ),
            ),
            child: Icon(
              s.tipo == TipoSugerencia.salidaTemprano
                  ? Icons.alarm_rounded
                  : Icons.bedtime_rounded,
              color: morado,
              size: 22,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SizedBox(height: 2),
                Text(
                  s.titulo,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: MatixColors.text,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  s.detalle,
                  style: TextStyle(
                    fontSize: 13.5,
                    height: 1.4,
                    color: MatixColors.muted,
                  ),
                ),
                const SizedBox(height: 8),
                if (botones.isNotEmpty)
                  // Los botones de texto sin relleno lateral: su palabra
                  // empieza donde empieza el texto de arriba.
                  TextButtonTheme(
                    data: TextButtonThemeData(
                      style: TextButton.styleFrom(
                        padding: EdgeInsets.zero,
                        minimumSize: const Size(44, 44),
                        foregroundColor: morado,
                      ),
                    ),
                    child: Wrap(
                      spacing: 12,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: botones,
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

String _hora(DateTime t) => horaAmPm(minutoLima(t));
