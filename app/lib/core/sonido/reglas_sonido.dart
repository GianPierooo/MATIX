/// Cuándo suena un efecto y cuándo no (docs/Sonidos.md). Puro: recibe la
/// hora, así que se prueba sin esperar.
///
/// El silencio también se diseña:
/// - Nada suena con el interruptor general o los efectos apagados.
/// - La voz manda: mientras dictas o Matix habla, no suena nada (el
///   micrófono no debe oír a Matix y su voz no se tapa).
/// - Nunca dos encima: mientras uno se oye, otro igual o menos importante
///   se calla; uno más importante corta al anterior. La meta cumplida se
///   come al "completado" que llega con ella (la fiesta va sola).
/// - Tope al repetir: marcar varias tareas seguidas no es una ametralladora;
///   después de [maxRafaga] en [ventanaRafaga], calla hasta que se calme.
/// - Las variantes se turnan para que no canse.
library;

import 'efectos.dart';

/// Qué está haciendo la voz: el dictado y la voz de Matix mandan.
enum EstadoVoz { libre, dictando, hablando }

enum MotivoSilencio { apagado, voz, ocupado, celebracion, rafaga }

class DecisionSonido {
  const DecisionSonido.tocar({required this.variante, this.cortar = false})
    : motivo = null;
  const DecisionSonido.callar(MotivoSilencio this.motivo)
    : variante = 0,
      cortar = false;

  /// null: suena.
  final MotivoSilencio? motivo;
  final int variante;

  /// Detener lo que esté sonando antes (llega algo más importante).
  final bool cortar;

  bool get suena => motivo == null;
}

class ReglasSonido {
  ReglasSonido({
    this.maxRafaga = 4,
    this.ventanaRafaga = const Duration(seconds: 4),
  });

  final int maxRafaga;
  final Duration ventanaRafaga;

  EfectoMatix? _ultimo;
  DateTime? _finUltimo;
  final _conTope = <DateTime>[];
  final _variante = <EfectoMatix, int>{};

  /// Decide y, si suena, lo anota (la próxima decisión lo toma en cuenta).
  DecisionSonido decidir(
    EfectoMatix e,
    DateTime ahora, {
    required bool activo,
    EstadoVoz voz = EstadoVoz.libre,
  }) {
    if (!activo) return const DecisionSonido.callar(MotivoSilencio.apagado);
    if (voz != EstadoVoz.libre) {
      return const DecisionSonido.callar(MotivoSilencio.voz);
    }
    var cortar = false;
    final sonando =
        _ultimo != null && _finUltimo != null && ahora.isBefore(_finUltimo!);
    if (sonando) {
      final previo = _ultimo!;
      if (e.prioridad > previo.prioridad) {
        cortar = true;
      } else {
        return DecisionSonido.callar(
          previo == EfectoMatix.meta
              ? MotivoSilencio.celebracion
              : MotivoSilencio.ocupado,
        );
      }
    }
    if (e.conTope) {
      _conTope.removeWhere((t) => ahora.difference(t) >= ventanaRafaga);
      if (_conTope.length >= maxRafaga) {
        return const DecisionSonido.callar(MotivoSilencio.rafaga);
      }
      _conTope.add(ahora);
    }
    final v = _siguienteVariante(e);
    _ultimo = e;
    _finUltimo = ahora.add(e.ocupa);
    return DecisionSonido.tocar(variante: v, cortar: cortar);
  }

  /// La voz empezó: lo que sonaba se corta, así que ya no ocupa.
  void olvidarLoQueSuena() {
    _ultimo = null;
    _finUltimo = null;
  }

  int _siguienteVariante(EfectoMatix e) {
    if (e.variantes <= 1) return 0;
    final previa = _variante[e];
    final v = previa == null ? 0 : (previa + 1) % e.variantes;
    _variante[e] = v;
    return v;
  }
}
