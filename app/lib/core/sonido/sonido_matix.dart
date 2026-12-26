/// La capa de sonido de Matix: junta las reglas, los ajustes y el motor.
/// Las pantallas no llaman al motor; llaman a `SonidoMatix.tocar` (y, al
/// integrar, lo hará `Tacto.exito`/`fuerte` y `celebrar()`, nunca
/// `Tacto.ligero`, que se queda solo en vibración).
///
/// Si el motor falla, la app sigue igual, en silencio: tres fallas seguidas
/// y se da por caído hasta reiniciar.
library;

import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show SystemSound, SystemSoundType;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'ambientes.dart';
import 'efectos.dart';
import 'motor_audioplayers.dart';
import 'motor_sonido.dart';
import 'reglas_sonido.dart';

export 'efectos.dart';
export 'reglas_sonido.dart' show EstadoVoz, MotivoSilencio;

/// Ajustes > Sonidos. Por defecto: todo encendido y bajito.
class AjustesSonido {
  const AjustesSonido({
    this.activo = true,
    this.efectos = true,
    this.volumen = volumenInicial,
    this.estilo = EstiloSonido.mixto,
  });

  static const volumenInicial = 0.35;

  /// Interruptor general (efectos y ambientes).
  final bool activo;
  final bool efectos;

  /// Volumen propio de Matix, de 0 a 1 (sobre el del teléfono).
  final double volumen;

  /// Mixto por defecto (Cálido el día a día, Cristal lo especial).
  final EstiloSonido estilo;

  bool get suenanEfectos => activo && efectos && volumen > 0;

  AjustesSonido copyWith({
    bool? activo,
    bool? efectos,
    double? volumen,
    EstiloSonido? estilo,
  }) => AjustesSonido(
    activo: activo ?? this.activo,
    efectos: efectos ?? this.efectos,
    volumen: (volumen ?? this.volumen).clamp(0.0, 1.0),
    estilo: estilo ?? this.estilo,
  );
}

const kSonidoActivo = 'matix.sonido.activo';
const kSonidoEfectos = 'matix.sonido.efectos';
const kSonidoVolumen = 'matix.sonido.volumen';
const kSonidoEstilo = 'matix.sonido.estilo';

class AjustesSonidoNotifier extends Notifier<AjustesSonido> {
  @override
  AjustesSonido build() {
    _cargar();
    return const AjustesSonido();
  }

  Future<void> _cargar() async {
    try {
      final p = await SharedPreferences.getInstance();
      state = AjustesSonido(
        activo: p.getBool(kSonidoActivo) ?? true,
        efectos: p.getBool(kSonidoEfectos) ?? true,
        volumen: (p.getDouble(kSonidoVolumen) ?? AjustesSonido.volumenInicial)
            .clamp(0.0, 1.0),
        estilo: EstiloSonido.desde(p.getString(kSonidoEstilo)),
      );
    } catch (_) {
      // Sin preferencias: valen los de fábrica.
    }
  }

  Future<void> cambiar(AjustesSonido a) async {
    state = a;
    try {
      final p = await SharedPreferences.getInstance();
      await p.setBool(kSonidoActivo, a.activo);
      await p.setBool(kSonidoEfectos, a.efectos);
      await p.setDouble(kSonidoVolumen, a.volumen);
      await p.setString(kSonidoEstilo, a.estilo.name);
    } catch (_) {
      // Si no se puede guardar, vale hasta cerrar la app.
    }
  }
}

final ajustesSonidoProvider =
    NotifierProvider<AjustesSonidoNotifier, AjustesSonido>(
      AjustesSonidoNotifier.new,
    );

class SonidoMatix {
  SonidoMatix(this._motor, {DateTime Function()? reloj, ReglasSonido? reglas})
    : _reloj = reloj ?? DateTime.now,
      _reglas = reglas ?? ReglasSonido();

  final MotorSonido _motor;
  final DateTime Function() _reloj;
  final ReglasSonido _reglas;

  /// La capa de la app, para quien no tiene `ref` (Tacto y celebrar()).
  /// null hasta que arranca la app (y en las pruebas): entonces no suena.
  static SonidoMatix? global;

  AjustesSonido ajustes = const AjustesSonido();
  EstiloSonido get estilo => ajustes.estilo;

  /// Lo avisa la capa de ambientes, que se calla mientras dictas.
  void Function(EstadoVoz)? alCambiarVoz;
  EstadoVoz _voz = EstadoVoz.libre;

  // De dónde viene la voz: el micrófono de la app (DictadoNativoService),
  // la voz de Matix y quien llame a [cambiarVoz] directo (otra pantalla).
  // Gana dictando, luego hablando: un "libre" tardío de uno no pisa al otro.
  bool _microfono = false;
  bool _habla = false;
  EstadoVoz _externo = EstadoVoz.libre;
  DateTime? _libreDesde;

  /// Margen tras soltar el micrófono o la voz antes del primer efecto: la
  /// sesión de audio vuelve a la de los efectos (estimado de VOZ, sin medir).
  static const margenTrasVoz = Duration(milliseconds: 300);
  int _fallas = 0;

  static const maxFallas = 3;

  bool get caido => _fallas >= maxFallas;
  EstadoVoz get voz => _voz;

  /// El micrófono de la app se abrió o se soltó.
  Future<void> marcarMicrofono(bool abierto) {
    _microfono = abierto;
    return _aplicarVoz();
  }

  /// La voz de Matix empezó o terminó de hablar.
  Future<void> marcarHabla(bool hablando) {
    _habla = hablando;
    return _aplicarVoz();
  }

  /// Otra pantalla avisa directo (por ejemplo su propio micrófono).
  Future<void> cambiarVoz(EstadoVoz v) {
    _externo = v;
    return _aplicarVoz();
  }

  /// Al empezar a dictar o a hablar se corta cualquier efecto: la voz manda.
  Future<void> _aplicarVoz() async {
    final v = _microfono || _externo == EstadoVoz.dictando
        ? EstadoVoz.dictando
        : _habla || _externo == EstadoVoz.hablando
        ? EstadoVoz.hablando
        : EstadoVoz.libre;
    if (v == _voz) return;
    _voz = v;
    if (v == EstadoVoz.libre) _libreDesde = _reloj();
    alCambiarVoz?.call(v);
    if (v != EstadoVoz.libre) {
      _reglas.olvidarLoQueSuena();
      await _seguro(_motor.detener);
    } else {
      // El dictado deja la sesión en grabación: los efectos vuelven a la
      // suya recién ahora, con el micrófono ya cerrado.
      await _seguro(_motor.reafirmarSesion);
    }
  }

  /// Todas las rutas del estilo, para precargar.
  List<String> get rutas => [
    for (final e in EfectoMatix.values)
      for (var v = 0; v < e.variantes; v++) rutaEfecto(estilo, e, v),
  ];

  Future<void> preparar() => _seguro(() => _motor.preparar(rutas));

  /// Un efecto según las reglas. Devuelve null si sonó, o por qué calló.
  bool get _enMargenDeVoz {
    final l = _libreDesde;
    return l != null && _reloj().difference(l) < margenTrasVoz;
  }

  Future<MotivoSilencio?> tocar(EfectoMatix e) async {
    if (caido) return MotivoSilencio.apagado;
    if (_voz == EstadoVoz.libre && _enMargenDeVoz) return MotivoSilencio.voz;
    final d = _reglas.decidir(
      e,
      _reloj(),
      activo: ajustes.suenanEfectos,
      voz: _voz,
    );
    if (!d.suena) return d.motivo;
    if (d.cortar) await _seguro(_motor.detener);
    await _seguro(
      () => _motor.tocar(rutaEfecto(estilo, e, d.variante), ajustes.volumen),
    );
    return null;
  }

  /// "Escuchar" en Ajustes: suena aunque los efectos estén apagados (para
  /// elegir), pero no encima de la voz ni con volumen cero.
  Future<bool> escuchar(EfectoMatix e, {int variante = 0}) async {
    if (caido || _voz != EstadoVoz.libre || _enMargenDeVoz) return false;
    if (ajustes.volumen <= 0) return false;
    await _seguro(_motor.detener);
    await _seguro(
      () => _motor.tocar(
        rutaEfecto(estilo, e, variante.clamp(0, e.variantes - 1)),
        ajustes.volumen,
      ),
    );
    return true;
  }

  Future<void> _seguro(Future<void> Function() f) async {
    if (caido) return;
    try {
      await f();
      _fallas = 0;
    } catch (_) {
      _fallas++;
    }
  }
}

/// El motor de verdad en el teléfono; mudo en las pruebas y en la web.
final motorSonidoProvider = Provider<MotorSonido>((ref) {
  if (kIsWeb || Platform.environment.containsKey('FLUTTER_TEST')) {
    return const MotorMudo();
  }
  return MotorAudioplayers();
});

final sonidoMatixProvider = Provider<SonidoMatix>((ref) {
  final s = SonidoMatix(ref.watch(motorSonidoProvider));
  s.ajustes = ref.read(ajustesSonidoProvider);
  ref.listen<AjustesSonido>(ajustesSonidoProvider, (antes, a) {
    s.ajustes = a;
    // Otro estilo: se precargan sus archivos.
    if (antes?.estilo != a.estilo) s.preparar();
  });
  return s;
});

/// Aviso de un temporizador (entreno, box): suena el efecto de Matix y, si
/// la capa no está lista o el motor se cayó, el sonido del sistema de antes,
/// para que el aviso nunca se pierda.
Future<void> avisoSonoro(EfectoMatix e) async {
  final s = SonidoMatix.global;
  if (s == null || s.caido) {
    SystemSound.play(SystemSoundType.alert);
    return;
  }
  try {
    await s.tocar(e);
  } catch (_) {
    SystemSound.play(SystemSoundType.alert);
  }
}

/// Pista que no suena (pruebas y web).
class PistaMuda implements PistaAmbiente {
  const PistaMuda();
  @override
  Future<void> cargar(String ruta) async {}
  @override
  Future<void> volumen(double v) async {}
  @override
  Future<void> desdeElInicio() async {}
  @override
  Future<void> parar() async {}
  @override
  Future<void> soltar() async {}
}

/// El ambiente que suena (null: ninguno). Solo cambia cuando Gian lo pide.
class AmbienteNotifier extends Notifier<AmbienteMatix?> {
  late final BucleAmbiente _bucle;
  bool _pausadoPorVoz = false;

  @override
  AmbienteMatix? build() {
    final motor = ref.watch(motorSonidoProvider);
    _bucle = BucleAmbiente(
      crearPista: motor is MotorAudioplayers
          ? (i) => PistaAudioplayers('matix-ambiente-$i')
          : (_) => const PistaMuda(),
    );
    final sonido = ref.watch(sonidoMatixProvider);
    sonido.alCambiarVoz = _alCambiarVoz;
    ref.onDispose(() {
      sonido.alCambiarVoz = null;
      _bucle.soltar();
    });
    return null;
  }

  MotorAudioplayers? get _motor {
    final m = ref.read(motorSonidoProvider);
    return m is MotorAudioplayers ? m : null;
  }

  double get _volumen {
    final a = ref.read(ajustesSonidoProvider);
    return a.activo ? a.volumen : 0;
  }

  Future<void> iniciar(AmbienteMatix a) async {
    try {
      _motor?.ambienteSonando = true;
      await _bucle.iniciar(a, _volumen);
      state = a;
    } catch (_) {
      await detener();
    }
  }

  Future<void> detener() async {
    _pausadoPorVoz = false;
    try {
      await _bucle.detener();
    } catch (_) {}
    state = null;
    final m = _motor;
    if (m != null) {
      m.ambienteSonando = false;
      try {
        await m.reafirmarSesion();
      } catch (_) {}
    }
  }

  Future<void> cambiarVolumen(double v) => _bucle.cambiarVolumen(v);

  /// Mientras dictas, el ambiente se calla (el micrófono lo oiría) y vuelve
  /// solo al terminar.
  void _alCambiarVoz(EstadoVoz v) {
    final a = state;
    if (v == EstadoVoz.dictando && a != null) {
      _pausadoPorVoz = true;
      _bucle.detener();
    } else if (v == EstadoVoz.libre && _pausadoPorVoz && a != null) {
      _pausadoPorVoz = false;
      _bucle.iniciar(a, _volumen);
    }
  }
}

final ambienteProvider = NotifierProvider<AmbienteNotifier, AmbienteMatix?>(
  AmbienteNotifier.new,
);
