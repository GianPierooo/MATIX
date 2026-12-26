/// La capa de sonido de Matix: junta las reglas, los ajustes y el motor.
/// Las pantallas no llaman al motor; llaman a `SonidoMatix.tocar` (y, al
/// integrar, lo hará `Tacto.exito`/`fuerte` y `celebrar()`, nunca
/// `Tacto.ligero`, que se queda solo en vibración).
///
/// Si el motor falla, la app sigue igual, en silencio: tres fallas seguidas
/// y se da por caído hasta reiniciar.
library;

import 'dart:async';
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
    this.volumenAmbiente = volumenAmbienteInicial,
  });

  static const volumenInicial = 0.35;

  /// Interruptor general (efectos y ambientes).
  final bool activo;
  final bool efectos;

  /// Volumen propio de Matix, de 0 a 1 (sobre el del teléfono).
  final double volumen;

  /// Mixto por defecto (Cálido el día a día, Cristal lo especial).
  final EstiloSonido estilo;

  /// Volumen de los ambientes, aparte del de los efectos.
  final double volumenAmbiente;
  static const volumenAmbienteInicial = 0.6;

  bool get suenanEfectos => activo && efectos && volumen > 0;

  AjustesSonido copyWith({
    bool? activo,
    bool? efectos,
    double? volumen,
    EstiloSonido? estilo,
    double? volumenAmbiente,
  }) => AjustesSonido(
    activo: activo ?? this.activo,
    efectos: efectos ?? this.efectos,
    volumen: (volumen ?? this.volumen).clamp(0.0, 1.0),
    estilo: estilo ?? this.estilo,
    volumenAmbiente: (volumenAmbiente ?? this.volumenAmbiente).clamp(0.0, 1.0),
  );
}

const kSonidoActivo = 'matix.sonido.activo';
const kSonidoEfectos = 'matix.sonido.efectos';
const kSonidoVolumen = 'matix.sonido.volumen';
const kSonidoEstilo = 'matix.sonido.estilo';
const kSonidoVolumenAmbiente = 'matix.sonido.volumen_ambiente';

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
        volumenAmbiente:
            (p.getDouble(kSonidoVolumenAmbiente) ??
                    AjustesSonido.volumenAmbienteInicial)
                .clamp(0.0, 1.0),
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
      await p.setDouble(kSonidoVolumenAmbiente, a.volumenAmbiente);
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
  Future<void> desde(Duration posicion) async {}
  @override
  Future<void> pausar() async {}
  @override
  Future<void> reanudar() async {}
  @override
  Future<void> parar() async {}
  @override
  Future<void> soltar() async {}
}

class SesionMuda implements SesionAmbiente {
  const SesionMuda();
  @override
  Future<void> activar() async {}
  @override
  Future<void> soltar() async {}
  @override
  Stream<bool> get interrupciones => const Stream.empty();
  @override
  Stream<void> get audifonosFuera => const Stream.empty();
}

/// Lo que se ve del ambiente en la app.
class EstadoAmbiente {
  const EstadoAmbiente({
    this.ambiente,
    this.temporizador = Temporizador.min30,
    this.enPausa = false,
    this.paraDormir = false,
  });
  final AmbienteMatix? ambiente;
  final Temporizador temporizador;
  final bool enPausa;

  /// Versión para dormir: en la primera media hora se vuelve más oscuro y
  /// más bajo, poco a poco.
  final bool paraDormir;
  bool get sonando => ambiente != null;

  EstadoAmbiente copyWith({
    AmbienteMatix? ambiente,
    bool sinAmbiente = false,
    Temporizador? temporizador,
    bool? enPausa,
    bool? paraDormir,
  }) => EstadoAmbiente(
    ambiente: sinAmbiente ? null : (ambiente ?? this.ambiente),
    temporizador: temporizador ?? this.temporizador,
    enPausa: enPausa ?? this.enPausa,
    paraDormir: paraDormir ?? this.paraDormir,
  );
}

final sesionAmbienteProvider = Provider<SesionAmbiente>((ref) {
  return ref.watch(motorSonidoProvider) is MotorAudioplayers
      ? SesionAudioSession()
      : const SesionMuda();
});

/// El servicio de Android mientras suena (las pruebas lo cambian).
final servicioAmbienteProvider = Provider<ServicioAmbiente>((ref) {
  final real = ref.watch(motorSonidoProvider) is MotorAudioplayers;
  return real && Platform.isAndroid
      ? ServicioAmbienteAndroid()
      : const ServicioAmbienteMudo();
});

/// Fábrica del motor de ambientes (las pruebas la cambian).
final reproductorAmbienteProvider = Provider<ReproductorAmbiente>((ref) {
  final real = ref.watch(motorSonidoProvider) is MotorAudioplayers;
  final r = ReproductorAmbiente(
    crearPista: real ? PistaAudioplayers.new : (_) => const PistaMuda(),
  );
  ref.onDispose(r.soltar);
  return r;
});

/// El ambiente que suena. Solo cambia cuando Gian (o SUEÑO por él) lo pide.
///
/// Interfaz para otras pantallas (por ejemplo el modo cama de SUEÑO):
/// - `iniciar(AmbienteMatix.lluvia, temporizador: Temporizador.min30,
///   paraDormir: true)`
/// - `atenuar(0.4, en: Duration(seconds: 10))`: 0 a 1 sobre el volumen de
///   Gian; `atenuar(1, ...)` lo devuelve.
/// - `detener(fundido: Duration(seconds: 20))`
/// - `ref.watch(ambienteProvider)` da [EstadoAmbiente].
class AmbienteNotifier extends Notifier<EstadoAmbiente> {
  late ReproductorAmbiente _r;
  late SesionAmbiente _sesion;
  late ServicioAmbiente _servicio;
  final List<StreamSubscription<Object?>> _subs = [];
  bool _pausadoPorVoz = false;
  bool _pausadoPorSistema = false;
  bool _pausadoPorUsuario = false;

  bool get _algunaPausa =>
      _pausadoPorVoz || _pausadoPorSistema || _pausadoPorUsuario;

  @override
  EstadoAmbiente build() {
    _r = ref.watch(reproductorAmbienteProvider);
    _sesion = ref.watch(sesionAmbienteProvider);
    _servicio = ref.watch(servicioAmbienteProvider);
    _r.alTerminar = () => _alTerminar();
    final sonido = ref.watch(sonidoMatixProvider);
    sonido.alCambiarVoz = _alCambiarVoz;
    _subs
      ..add(_sesion.interrupciones.listen(_alInterrumpir))
      ..add(_sesion.audifonosFuera.listen((_) => detener()))
      ..add(_servicio.ordenes.listen(_alOrden));
    ref.listen<AjustesSonido>(ajustesSonidoProvider, (_, a) {
      _r.usuario = a.activo ? a.volumenAmbiente : 0;
    });
    _r.usuario = ref.read(ajustesSonidoProvider).volumenAmbiente;
    ref.onDispose(() {
      sonido.alCambiarVoz = null;
      for (final s in _subs) {
        s.cancel();
      }
    });
    return const EstadoAmbiente();
  }

  MotorAudioplayers? get _motor {
    final m = ref.read(motorSonidoProvider);
    return m is MotorAudioplayers ? m : null;
  }

  Future<void> iniciar(
    AmbienteMatix a, {
    Temporizador? temporizador,
    bool? paraDormir,
  }) async {
    final t = temporizador ?? state.temporizador;
    final dormir = paraDormir ?? state.paraDormir;
    try {
      _motor?.ambienteSonando = true;
      await _sesion.activar();
      final aj = ref.read(ajustesSonidoProvider);
      _r.usuario = aj.activo ? aj.volumenAmbiente : 0;
      await _r.iniciar(a, temporizador: t, paraDormir: dormir);
      state = EstadoAmbiente(ambiente: a, temporizador: t, paraDormir: dormir);
      _pausadoPorUsuario = false;
      await _avisarServicio();
    } catch (_) {
      await _soltarTodo();
    }
  }

  /// Cambia el temporizador del que suena (cuenta desde ahora).
  Future<void> cambiarTemporizador(Temporizador t) async {
    final a = state.ambiente;
    state = state.copyWith(temporizador: t);
    if (a != null) await iniciar(a, temporizador: t);
  }

  /// Prende o apaga la versión para dormir (si suena, vuelve a empezar).
  Future<void> cambiarParaDormir(bool v) async {
    final a = state.ambiente;
    state = state.copyWith(paraDormir: v);
    if (a != null) await iniciar(a, paraDormir: v);
  }

  void atenuar(double nivel, {Duration en = const Duration(seconds: 2)}) =>
      _r.atenuar(nivel, en);

  /// Pausa de Gian (botón o notificación). Solo él la levanta.
  Future<void> pausar() async {
    if (!state.sonando || _pausadoPorUsuario) return;
    _pausadoPorUsuario = true;
    await _r.pausar();
    state = state.copyWith(enPausa: true);
    await _avisarServicio();
  }

  Future<void> seguir() async {
    if (!_pausadoPorUsuario) return;
    _pausadoPorUsuario = false;
    if (!_algunaPausa) {
      await _r.reanudar();
      state = state.copyWith(enPausa: false);
    }
    await _avisarServicio();
  }

  Future<void> _avisarServicio() async {
    final a = state.ambiente;
    if (a == null) return;
    final falta = _r.falta;
    await _servicio.mostrar(
      a.titulo,
      fin: falta == null ? null : DateTime.now().add(falta),
      enPausa: state.enPausa,
    );
  }

  Future<void> _alOrden(String orden) async {
    switch (orden) {
      case 'pausar':
        await pausar();
      case 'seguir':
        await seguir();
      case 'apagar':
        await detener(fundido: const Duration(seconds: 2));
      case 'alarma':
        // La alarma gana: el ambiente se calla en un segundo y no vuelve.
        await detener(fundido: const Duration(seconds: 1));
    }
  }

  Future<void> detener({Duration fundido = Duration.zero}) async {
    if (fundido > Duration.zero && state.sonando) {
      await _r.detener(fundido: fundido);
      return; // alTerminar cierra la sesión al final del fundido.
    }
    await _soltarTodo();
  }

  Future<void> _soltarTodo() async {
    _pausadoPorVoz = false;
    _pausadoPorSistema = false;
    _pausadoPorUsuario = false;
    try {
      await _servicio.ocultar();
    } catch (_) {}
    try {
      await _r.detener();
    } catch (_) {}
    state = state.copyWith(sinAmbiente: true, enPausa: false);
    try {
      await _sesion.soltar();
    } catch (_) {}
    final m = _motor;
    if (m != null) {
      m.ambienteSonando = false;
      try {
        await m.reafirmarSesion();
      } catch (_) {}
    }
  }

  void _alTerminar() => _soltarTodo();

  Future<void> _alInterrumpir(bool empieza) async {
    if (!state.sonando) return;
    if (empieza) {
      _pausadoPorSistema = true;
      await _r.pausar();
      state = state.copyWith(enPausa: true);
    } else if (_pausadoPorSistema) {
      _pausadoPorSistema = false;
      if (_algunaPausa) return;
      await _r.reanudar();
      state = state.copyWith(enPausa: false);
    }
  }

  /// Dictando: se pausa (el micrófono lo oiría). Matix hablando: baja a un
  /// tercio para que su voz se entienda. Libre: vuelve como estaba.
  Future<void> _alCambiarVoz(EstadoVoz v) async {
    if (!state.sonando) return;
    switch (v) {
      case EstadoVoz.dictando:
        _pausadoPorVoz = true;
        await _r.pausar();
      case EstadoVoz.hablando:
        _r.atenuar(0.35, const Duration(milliseconds: 300));
      case EstadoVoz.libre:
        _r.atenuar(1, const Duration(milliseconds: 600));
        if (_pausadoPorVoz) {
          _pausadoPorVoz = false;
          if (!_algunaPausa) await _r.reanudar();
        }
    }
  }
}

final ambienteProvider = NotifierProvider<AmbienteNotifier, EstadoAmbiente>(
  AmbienteNotifier.new,
);
