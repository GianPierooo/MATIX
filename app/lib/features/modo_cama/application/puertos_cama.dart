/// Las piezas de verdad del Modo cama: el dictado del teléfono, su voz, el
/// asistente de siempre, Sueño y el cierre del día. Nada nuevo: se reusan.
library;

import 'package:flutter/services.dart' show HapticFeedback;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:permission_handler/permission_handler.dart';

import '../../../core/comandos/fechas_es.dart' show ahoraLima;
import '../../../core/markdown_plano.dart';
import '../../../core/sonido/sonido_matix.dart';
import '../../asistente/entender/entender_providers.dart';
import '../../asistente/entender/cosa.dart' show Cosa;
import '../../asistente/entender/guardar_cosas.dart';
import '../../asistente/entender/refrescar.dart';
import '../../avisos/domain/sueno_meta.dart' show nocheConMeta;
import '../../cierre/providers/cierres_providers.dart';
import '../../matix/data/dictado_nativo_service.dart';
import '../../matix/data/tts_service.dart';
import '../../matix/data/voz_config.dart';
import '../../matix/domain/mensaje.dart';
import '../../matix/providers/matix_chat_providers.dart';
import '../../sueno/application/acciones_sueno.dart';
import '../../eventos/providers/eventos_providers.dart';
import '../../sueno/application/recuperar_sueno.dart'
    show ajusteSuenoProvider, primeroDe;
import '../../sueno/domain/ajuste_sueno.dart' show AjusteSueno, aLasHora;
import '../../sueno/domain/recuperar_sueno.dart' show PrimeroManana;
import '../../sueno/providers/sueno_providers.dart';
import '../data/lo_aprendido_cama.dart';
import '../domain/sueno_cama.dart';
import 'ambientes_cama.dart';
import 'conversacion_cama.dart';

class OidoDictado implements OidoCama {
  /// De noche se contesta rápido: con 2,5 s callado ya responde.
  OidoDictado([DictadoNativoService? d])
    : _d = d ?? DictadoNativoService(calla: const Duration(milliseconds: 2500));

  final DictadoNativoService _d;

  /// Ya hablando, cuánto puede durar lo que dice.
  static const largo = Duration(seconds: 50);

  Future<bool> _sinPermiso() async {
    try {
      final s = await Permission.microphone.status;
      return s.isPermanentlyDenied || s.isRestricted;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<Oido> escuchar(
    Duration limite, {
    void Function()? alAbrir,
    void Function(String texto)? alOir,
  }) async {
    if (await _sinPermiso()) return const OidoSinPermiso();
    if (!await _d.disponible()) {
      try {
        final s = await Permission.microphone.status;
        if (!s.isGranted) return const OidoSinPermiso();
      } catch (_) {}
      return const OidoSinReconocedor();
    }
    void abre() {
      if (_d.oyendo.value) alAbrir?.call();
    }

    void oye() {
      if (_d.enVivo.value.isNotEmpty) alOir?.call(_d.enVivo.value);
    }

    _d.oyendo.addListener(abre);
    _d.enVivo.addListener(oye);
    try {
      // Cierra solo al callarse; [limite] es para empezar a hablar.
      final t = await _d.escuchar(limite: limite, siHabla: largo);
      if (t.trim().isNotEmpty) return OidoTexto(t);
      return oidoPorFin(_d.fin);
    } finally {
      _d.oyendo.removeListener(abre);
      _d.enVivo.removeListener(oye);
    }
  }

  @override
  Future<void> cancelar() => _d.cancelarSesion();
}

/// Por qué no llegó nada del dictado: silencio, o algo que hay que decir.
Oido oidoPorFin(FinDictado? fin) => switch (fin) {
  FinDictado.sinPermiso => const OidoSinPermiso(),
  FinDictado.sinReconocedor ||
  FinDictado.sinInternet => const OidoSinReconocedor(),
  FinDictado.dictadoApagado => const OidoApagado(),
  FinDictado.interrumpido => const OidoOcupado(),
  _ => const OidoTexto(''),
};

/// Volumen y ritmo de noche: más bajo y más pausado que de día.
const double kVolumenNoche = 0.7;
const double kRitmoNoche = 0.85;

/// La voz del teléfono, de noche. Al salir del Modo cama vuelve a la de
/// siempre ([restaurar]).
class VozTelefono implements VozCama {
  VozTelefono([VozDispositivoFlutterTts? v, VozPrefs? prefs])
    : _v = v ?? VozDispositivoFlutterTts(),
      _prefs = prefs ?? VozPrefs();

  final VozDispositivoFlutterTts _v;
  final VozPrefs _prefs;
  bool _listo = false;
  VozConfig _base = const VozConfig();
  double _volumen = kVolumenNoche;
  double _ritmo = kRitmoNoche;

  Future<void> _preparar() async {
    if (_listo) return;
    _listo = await _v.preparar();
    try {
      _base = await _prefs.cargar();
    } catch (_) {}
    await _aplicar();
  }

  Future<void> _aplicar() async {
    try {
      await _v.aplicar(
        _base.copyWith(
          rate: (_base.rate * _ritmo).clamp(
            VozConfig.rateMin,
            VozConfig.rateMax,
          ),
        ),
      );
      // El motor es uno solo: esto cambia el volumen de la voz de Matix.
      await FlutterTts().setVolume(_volumen);
    } catch (_) {}
  }

  @override
  Future<void> decir(String texto) async {
    await _preparar();
    await _v.hablarYEsperar(limpiarMarkdown(texto));
  }

  @override
  Future<void> detener() => _v.detener();

  @override
  Future<void> masBajo() async {
    _volumen = (_volumen - 0.2).clamp(0.3, 1.0);
    if (_listo) await _aplicar();
  }

  @override
  Future<void> masAlto() async {
    _volumen = (_volumen + 0.2).clamp(0.3, 1.0);
    if (_listo) await _aplicar();
  }

  @override
  Future<void> masDespacio() async {
    _ritmo = (_ritmo - 0.12).clamp(0.6, 1.0);
    if (_listo) await _aplicar();
  }

  /// La voz de siempre, como la dejó Gian en Ajustes.
  Future<void> restaurar() async {
    if (!_listo) return;
    try {
      await _v.aplicar(_base);
      await FlutterTts().setVolume(1.0);
    } catch (_) {}
  }
}

/// La hora de dormir de esta noche (la meta del plan gradual si la hay) y
/// la alarma de mañana (si la alarma está prendida).
Future<SuenoCama> suenoDeVerdad(Ref ref) async {
  final h = await ref.read(horarioSuenoProvider.future);
  final prefs = await ref.read(prefsSuenoProvider.future);
  AjusteSueno? plan;
  try {
    plan = await ref.read(ajusteSuenoProvider.future);
  } catch (_) {}
  final ahora = DateTime.now();
  return SuenoCama(
    horaDormir: nocheConMeta(h.proximaNoche(ahora), plan).inicio,
    alarma: prefs.alarma
        ? alarmaDeManana(h.proximasAlarmas(ahora, n: 2), ahora)
        : null,
  );
}

/// "acuérdame de ...": se guarda con lo mismo que el chat y la hoja de
/// anotar, y se puede deshacer.
Future<RecordadoCama> recordarDeVerdad(Ref ref, Cosa cosa) async {
  final g = await ref
      .read(guardadorCosasProvider)
      .guardar(cosa, const DatosAreas());
  refrescarTablas(ref.invalidate, g.tablas);
  final des = g.deshacer;
  return RecordadoCama(
    g.corto ?? g.mensaje,
    enReloj: g.herramienta == 'poner_alarma',
    deshacer: des == null
        ? null
        : () async {
            await des();
            refrescarTablas(ref.invalidate, g.tablas);
          },
  );
}

/// Al abrir el micrófono, un golpe firme; al cerrarlo, uno suave. Sin sonido.
void vibrarCama(Vibra v) => switch (v) {
  Vibra.escucha => HapticFeedback.mediumImpact(),
  Vibra.deja => HapticFeedback.lightImpact(),
  Vibra.toma => HapticFeedback.selectionClick(),
};

/// Pasa la frase al chat de siempre y trae lo que contestó.
Future<RespuestaCama> preguntarAlChat(Ref ref, String dicho) async {
  final n = ref.read(chatMatixProvider.notifier);
  final antes = ref.read(chatMatixProvider).mensajes.length;
  await n.enviar(dicho);
  final s = ref.read(chatMatixProvider);
  if (s.sinRed) return const RespuestaCama('', sinRed: true);
  if (s.errorUltimoEnvio != null) return const RespuestaCama('', error: true);
  final nuevos = s.mensajes.skip(antes);
  final suyo = nuevos.lastWhere(
    (m) => m.rol == RolMensaje.matix,
    orElse: () => Mensaje(
      rol: RolMensaje.matix,
      contenido: '',
      enviadoEn: DateTime.now(),
    ),
  );
  final texto = limpiarMarkdown(suyo.contenido).trim();
  return RespuestaCama(
    texto,
    esperaRespuesta: s.opcionesUltimoTurno != null || texto.contains('¿'),
  );
}

/// Mientras el micrófono está abierto, el ambiente se calla (lo oiría) y
/// vuelve al cerrarse: se le avisa al motor de sonido de APP.
class OidoQueCallaAmbiente implements OidoCama {
  OidoQueCallaAmbiente(this._oido, this._avisar);

  final OidoCama _oido;
  final Future<void> Function(EstadoVoz) _avisar;

  Future<void> _aviso(EstadoVoz v) async {
    try {
      await _avisar(v);
    } catch (_) {}
  }

  @override
  Future<Oido> escuchar(
    Duration limite, {
    void Function()? alAbrir,
    void Function(String texto)? alOir,
  }) async {
    await _aviso(EstadoVoz.dictando);
    try {
      return await _oido.escuchar(limite, alAbrir: alAbrir, alOir: alOir);
    } finally {
      await _aviso(EstadoVoz.libre);
    }
  }

  @override
  Future<void> cancelar() async {
    await _oido.cancelar();
    await _aviso(EstadoVoz.libre);
  }
}

/// Lo primero con hora: de hoy si ya pasó la medianoche, si no de mañana.
final primeroMananaCamaProvider = FutureProvider.autoDispose<PrimeroManana?>((
  ref,
) async {
  try {
    final eventos = await ref.watch(eventosProvider.future);
    final p = ahoraLima();
    final hoy = p.hour < 12;
    final ahora = DateTime.now();
    final dia = DateTime(p.year, p.month, p.day + (hoy ? 0 : 1));
    return primeroDe([
      for (final e in eventosDelDia(eventos, dia))
        if (!hoy || e.iniciaEn.isAfter(ahora)) e,
    ]);
  } catch (_) {
    return null;
  }
});

/// "Mañana lo primero es Clase, a las 9 am.": con lo que ya está leído.
Future<String?> resumenMananaCama(Ref ref) async {
  final p = await ref.read(primeroMananaCamaProvider.future);
  if (p == null) return null;
  final l = ahoraLima();
  final d = p.inicio.toUtc().subtract(const Duration(hours: 5));
  final cuando = d.day == l.day ? 'Hoy' : 'Mañana';
  return '$cuando lo primero es ${p.titulo}, ${aLasHora(p.inicio)}.';
}

PuertosCama puertosDeVerdad(Ref ref) => PuertosCama(
  oido: OidoQueCallaAmbiente(
    OidoDictado(),
    (v) => ref.read(sonidoMatixProvider).cambiarVoz(v),
  ),
  voz: VozTelefono(),
  preguntar: (d) => preguntarAlChat(ref, d),
  meVoyADormir: () => ref.read(accionesSuenoProvider).meVoyADormir(),
  guardarCierre: (cosas, nota) async {
    final p = ahoraLima();
    await ref
        .read(cierresRepoProvider)
        .guardar(
          fecha: DateTime(p.year, p.month, p.day),
          items: cosas,
          notaExtra: nota,
        );
    ref.invalidate(cierresListProvider);
  },
  anotar: (d) => ref.read(loAprendidoCamaProvider.notifier).anotar(d),
  recordar: (c) => recordarDeVerdad(ref, c),
  sueno: () => suenoDeVerdad(ref),
  vibrar: vibrarCama,
  bajarAmbiente: () => bajarAmbienteCama(ref),
  sonido: (s) => sonidoCama(ref, s),
  turnoRelato: turnoRelatoCama,
  resumenManana: () => resumenMananaCama(ref),
);

/// Se puede cambiar en las pruebas.
final puertosCamaProvider = Provider<PuertosCama>(puertosDeVerdad);

/// Una conversación por cada vez que se abre el Modo cama.
final conversacionCamaProvider = Provider.autoDispose<ConversacionCama>((ref) {
  final p = ref.watch(puertosCamaProvider);
  final c = ConversacionCama(p);
  ref.onDispose(() async {
    await c.cerrar();
    final v = p.voz;
    if (v is VozTelefono) await v.restaurar();
  });
  return c;
});
