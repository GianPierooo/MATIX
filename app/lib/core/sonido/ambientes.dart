/// Ambientes de Matix: lluvia, mar, ruido marrón, noche, concentración y
/// fondo suave. Solo suenan cuando Gian los inicia (docs/Sonidos.md,
/// "Ambientes v2").
///
/// Para que en una noche no se note el bucle, cada ambiente se arma con 1 a
/// 3 capas de largos distintos (17 a 47 s, `tools/sonido/ambientes_v2.py`) y
/// cada capa:
/// - arranca cada vuelta en un punto al azar de su archivo (la capa es un
///   ciclo: cualquier punto sirve);
/// - se funde 1.5 s con la vuelta anterior en potencia constante, con dos
///   reproductores (no depende de que el códec repita sin hueco);
/// - mueve su volumen despacio entre -3 y 0 dB.
/// Medido con el mismo programador: en 8 h la mezcla no repite un tramo de
/// 10 s (v1 lo repetía cada 27.5 s).
///
/// El motor ([ReproductorAmbiente]) es lógica pura con reloj, azar y pistas
/// inyectables, para probarlo sin audio.
library;

import 'dart:async';
import 'dart:math' as math;

import 'package:audio_session/audio_session.dart' as sesion;
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/services.dart';

/// Una capa: su archivo, lo que dura y cuánto baja en la versión para
/// dormir (las capas claras bajan más que las oscuras: el ambiente se vuelve
/// más oscuro además de más bajo).
class CapaAmbiente {
  const CapaAmbiente(this.clave, this.segundos, this.dormirDb);
  final String clave;
  final int segundos;
  final double dormirDb;
}

/// La versión para dormir llega a su punto más bajo y oscuro en este tiempo.
const bajadaParaDormir = Duration(minutes: 30);

/// Curva de la bajada para dormir: 0 al empezar, 1 a la media hora, suave en
/// los dos extremos (sin escalones que despierten).
double curvaParaDormir(Duration desdeInicio) {
  final x = (desdeInicio.inMilliseconds / bajadaParaDormir.inMilliseconds)
      .clamp(0.0, 1.0);
  return x * x * (3 - 2 * x);
}

enum AmbienteMatix {
  lluvia('lluvia', 'Lluvia', 'Lluvia fina con gotas cerca y lejos', [
    CapaAmbiente('cortina', 19, -10),
    CapaAmbiente('gotas', 31, -14),
    CapaAmbiente('fondo', 43, -4),
  ]),
  mar('mar', 'Mar', 'Olas que llegan sin apuro', [
    CapaAmbiente('olas', 37, -8),
    CapaAmbiente('resaca', 23, -14),
    CapaAmbiente('fondo', 41, -4),
  ]),
  marron('marron', 'Ruido marrón', 'Grave y parejo, como un ventilador', [
    CapaAmbiente('base', 23, -8),
    CapaAmbiente('hondo', 17, -3),
  ]),
  noche('noche', 'Noche tranquila', 'Grillos y una brisa suave', [
    CapaAmbiente('grillos', 29, -14),
    CapaAmbiente('coro', 37, -12),
    CapaAmbiente('viento', 47, -5),
  ]),
  concentracion(
    'concentracion',
    'Concentración',
    'Notas sueltas que nunca se repiten igual',
    [
      CapaAmbiente('a', 19, -6),
      CapaAmbiente('b', 23, -9),
      CapaAmbiente('c', 29, -12),
    ],
  ),
  fondo('fondo', 'Fondo suave', 'Acordes lentos que respiran', [
    CapaAmbiente('pad', 30, -5),
    CapaAmbiente('voces', 41, -10),
    CapaAmbiente('aire', 17, -14),
  ]);

  const AmbienteMatix(this.clave, this.titulo, this.detalle, this.capas);
  final String clave;
  final String titulo;
  final String detalle;
  final List<CapaAmbiente> capas;

  String ruta(CapaAmbiente c) =>
      'assets/sonido/ambientes/${clave}_${c.clave}.m4a';
}

/// Cuánto tiempo suena. "Toda la noche" se corta igual a las 10 h.
enum Temporizador {
  min15('15 min', Duration(minutes: 15)),
  min30('30 min', Duration(minutes: 30)),
  min60('1 hora', Duration(hours: 1)),
  nochEntera('Toda la noche', Duration(hours: 10));

  const Temporizador(this.titulo, this.dura);
  final String titulo;
  final Duration dura;
}

/// Un reproductor de un archivo. En las pruebas se cambia por uno de mentira.
abstract interface class PistaAmbiente {
  Future<void> cargar(String ruta);
  Future<void> volumen(double v);
  Future<void> desde(Duration posicion);
  Future<void> pausar();
  Future<void> reanudar();
  Future<void> parar();
  Future<void> soltar();
}

/// La sesión de audio del sistema mientras suena un ambiente: pide el foco,
/// avisa de llamadas (interrupciones) y de audífonos que se desconectan.
abstract interface class SesionAmbiente {
  Future<void> activar();
  Future<void> soltar();

  /// true: empieza una interrupción (llamada, otra app); false: terminó y se
  /// puede seguir.
  Stream<bool> get interrupciones;

  /// Se desconectaron los audífonos o el parlante bluetooth.
  Stream<void> get audifonosFuera;
}

/// El servicio del sistema mientras suena un ambiente (Android: servicio en
/// primer plano con notificación; en iPhone no hace falta y es mudo). Desde
/// la notificación llegan órdenes: "pausar", "seguir", "apagar", y "alarma"
/// cuando empieza a sonar la alarma de Sueño (la alarma siempre gana).
abstract interface class ServicioAmbiente {
  Future<void> mostrar(String titulo, {DateTime? fin, bool enPausa = false});
  Future<void> ocultar();
  Stream<String> get ordenes;
}

class ServicioAmbienteAndroid implements ServicioAmbiente {
  ServicioAmbienteAndroid() {
    _canal.setMethodCallHandler((c) async => _ordenes.add(c.method));
  }

  static const _canal = MethodChannel('dev.matix.matix/ambiente');
  final _ordenes = StreamController<String>.broadcast();

  @override
  Stream<String> get ordenes => _ordenes.stream;

  @override
  Future<void> mostrar(
    String titulo, {
    DateTime? fin,
    bool enPausa = false,
  }) async {
    try {
      await _canal.invokeMethod('mostrar', {
        'titulo': titulo,
        'finMs': fin?.millisecondsSinceEpoch ?? 0,
        'enPausa': enPausa,
      });
    } catch (_) {
      // Sin servicio el ambiente suena igual (solo puede cortarse si Android
      // cierra la app con la pantalla apagada mucho rato).
    }
  }

  @override
  Future<void> ocultar() async {
    try {
      await _canal.invokeMethod('ocultar');
    } catch (_) {}
  }
}

class ServicioAmbienteMudo implements ServicioAmbiente {
  const ServicioAmbienteMudo();
  @override
  Future<void> mostrar(
    String titulo, {
    DateTime? fin,
    bool enPausa = false,
  }) async {}
  @override
  Future<void> ocultar() async {}
  @override
  Stream<String> get ordenes => const Stream.empty();
}

// ---------------------------------------------------------------- motor

class _Tramo {
  _Tramo(this.pista, this.inicio, this.largo, {required this.primera});
  final PistaAmbiente pista;
  Duration inicio;
  final Duration largo;
  final bool primera;
  bool siguienteLanzada = false;
  double ultimoVol = -1;
}

class _Capa {
  _Capa(this.capa, this.ruta, this.pistas);
  final CapaAmbiente capa;
  final String ruta;
  final List<PistaAmbiente> pistas;
  final List<_Tramo> tramos = [];
  // Vaivén de volumen (dB): de [desdeDb] a [haciaDb] entre [t0] y [t1].
  double desdeDb = 0, haciaDb = 0;
  Duration t0 = Duration.zero, t1 = Duration.zero;

  PistaAmbiente get libre =>
      pistas.firstWhere((p) => tramos.every((t) => t.pista != p));
}

/// Ganancia lineal de un nivel en dB.
double desdeDb(double db) => math.pow(10, db / 20).toDouble();

class ReproductorAmbiente {
  ReproductorAmbiente({
    required PistaAmbiente Function(String id) crearPista,
    Duration Function()? reloj,
    math.Random? azar,
    this.cruce = const Duration(milliseconds: 1500),
    this.tramoMinimo = const Duration(seconds: 8),
    this.paso = const Duration(milliseconds: 100),
    this.fundidoFinal = const Duration(seconds: 90),
  }) : _crearPista = crearPista,
       _azar = azar ?? math.Random(),
       _reloj = reloj ?? (Stopwatch()..start()).elapsedFunction;

  final PistaAmbiente Function(String id) _crearPista;
  final Duration Function() _reloj;
  final math.Random _azar;
  final Duration cruce;
  final Duration tramoMinimo;
  final Duration paso;

  /// Lo que dura la bajada suave al final del temporizador.
  final Duration fundidoFinal;

  final List<_Capa> _capas = [];
  final Map<String, PistaAmbiente> _pistas = {};
  AmbienteMatix? _actual;
  Timer? _tic;
  Duration? _apagaEn;
  Duration? _pausaDesde;
  Duration? _dormirDesde;
  double usuario = 0.6;

  // Atenuación (0..1) que se mueve de [_atDesde] a [_atHacia].
  double _atDesde = 1, _atHacia = 1;
  Duration _atT0 = Duration.zero, _atT1 = Duration.zero;
  bool _parandoAlFinal = false;

  /// Avisa cuando el ambiente terminó solo (temporizador o fundido).
  void Function()? alTerminar;

  AmbienteMatix? get actual => _actual;
  bool get sonando => _actual != null;
  bool get enPausa => _pausaDesde != null;
  bool get paraDormir => _dormirDesde != null;

  /// Tiempo que falta para el apagado (null si no suena).
  Duration? get falta {
    final a = _apagaEn;
    if (a == null || !sonando) return null;
    final f = a - _ahoraEfectivo;
    return f.isNegative ? Duration.zero : f;
  }

  Duration get _ahoraEfectivo => _pausaDesde ?? _reloj();

  PistaAmbiente _pista(String id) => _pistas[id] ??= _crearPista(id);

  Future<void> iniciar(
    AmbienteMatix a, {
    Temporizador temporizador = Temporizador.nochEntera,
    bool paraDormir = false,
  }) async {
    await detener();
    _actual = a;
    _parandoAlFinal = false;
    _atDesde = _atHacia = 1;
    final ahora = _reloj();
    _dormirDesde = paraDormir ? ahora : null;
    _apagaEn = ahora + temporizador.dura;
    for (var i = 0; i < a.capas.length; i++) {
      final c = a.capas[i];
      final capa = _Capa(c, a.ruta(c), [_pista('c$i-0'), _pista('c$i-1')]);
      for (final p in capa.pistas) {
        await p.cargar(capa.ruta);
      }
      capa
        ..t0 = ahora
        ..t1 = ahora;
      _capas.add(capa);
      await _lanzar(capa, ahora, primera: true);
    }
    _tic = Timer.periodic(paso, (_) => tic());
    await tic();
  }

  Future<void> _lanzar(_Capa c, Duration ahora, {required bool primera}) async {
    final largo = Duration(seconds: c.capa.segundos);
    final maxInicio = largo - cruce - tramoMinimo;
    final p = maxInicio <= Duration.zero
        ? Duration.zero
        : Duration(milliseconds: _azar.nextInt(maxInicio.inMilliseconds + 1));
    final pista = c.libre;
    final t = _Tramo(pista, ahora, largo - p, primera: primera);
    c.tramos.add(t);
    await pista.volumen(0);
    await pista.desde(p);
  }

  /// Un paso del motor: fundidos, vueltas, vaivén y temporizador. Público
  /// para las pruebas.
  Future<void> tic() async {
    if (!sonando || enPausa) return;
    final ahora = _reloj();
    final a = _apagaEn;
    if (a != null && ahora >= a) {
      await detener();
      alTerminar?.call();
      return;
    }
    if (_parandoAlFinal && ahora >= _atT1) {
      await detener();
      alTerminar?.call();
      return;
    }
    // Bajada suave antes del apagado.
    var fin = 1.0;
    if (a != null) {
      final queda = a - ahora;
      if (queda < fundidoFinal) {
        fin = queda.inMilliseconds / fundidoFinal.inMilliseconds;
        fin = math.sin(fin.clamp(0.0, 1.0) * math.pi / 2);
      }
    }
    final aten = _atenuacion(ahora);
    final d = _dormirDesde;
    final dormir = d == null ? 0.0 : curvaParaDormir(ahora - d);
    for (final c in _capas) {
      final vaiven = desdeDb(_vaiven(c, ahora) + c.capa.dormirDb * dormir);
      for (final t in [...c.tramos]) {
        final e = ahora - t.inicio;
        if (e >= t.largo) {
          c.tramos.remove(t);
          await t.pista.parar();
          continue;
        }
        if (!t.siguienteLanzada && e >= t.largo - cruce) {
          t.siguienteLanzada = true;
          await _lanzar(c, ahora, primera: false);
        }
        final x = _cruce(t, e);
        final v = (usuario * aten * fin * vaiven * x).clamp(0.0, 1.0);
        if ((v - t.ultimoVol).abs() > 0.003) {
          t.ultimoVol = v;
          await t.pista.volumen(v);
        }
      }
    }
  }

  double _cruce(_Tramo t, Duration e) {
    final c = cruce.inMilliseconds;
    var g = 1.0;
    // La primera vuelta también entra con fundido (nada arranca de golpe).
    if (e.inMilliseconds < c) g *= math.sin(e.inMilliseconds / c * math.pi / 2);
    final hastaFin = (t.largo - e).inMilliseconds;
    if (hastaFin < c) g *= math.sin(hastaFin / c * math.pi / 2);
    return g;
  }

  double _vaiven(_Capa c, Duration ahora) {
    if (ahora >= c.t1) {
      c.desdeDb = c.haciaDb;
      c.haciaDb = -3 * _azar.nextDouble();
      c.t0 = ahora;
      c.t1 = ahora + Duration(seconds: 15 + _azar.nextInt(26));
    }
    final total = (c.t1 - c.t0).inMilliseconds;
    final x = total == 0 ? 1.0 : (ahora - c.t0).inMilliseconds / total;
    return c.desdeDb + (c.haciaDb - c.desdeDb) * x;
  }

  double _atenuacion(Duration ahora) {
    if (ahora >= _atT1) return _atHacia;
    final total = (_atT1 - _atT0).inMilliseconds;
    final x = total == 0 ? 1.0 : (ahora - _atT0).inMilliseconds / total;
    return _atDesde + (_atHacia - _atDesde) * x;
  }

  /// Lleva el volumen a [nivel] (0 a 1, sobre el que eligió Gian) en [en].
  void atenuar(double nivel, Duration en) {
    final ahora = _reloj();
    _atDesde = _atenuacion(ahora);
    _atHacia = nivel.clamp(0.0, 1.0);
    _atT0 = ahora;
    _atT1 = ahora + en;
  }

  /// Baja en [fundido] y para. Sin fundido, para de inmediato.
  Future<void> detener({Duration fundido = Duration.zero}) async {
    if (fundido > Duration.zero && sonando && !enPausa) {
      atenuar(0, fundido);
      _parandoAlFinal = true;
      return;
    }
    _tic?.cancel();
    _tic = null;
    _actual = null;
    _apagaEn = null;
    _pausaDesde = null;
    _dormirDesde = null;
    _parandoAlFinal = false;
    for (final c in _capas) {
      for (final t in c.tramos) {
        await t.pista.parar();
      }
    }
    _capas.clear();
  }

  /// Llamada, dictado: congela todo (las posiciones y los tiempos).
  Future<void> pausar() async {
    if (!sonando || enPausa) return;
    _pausaDesde = _reloj();
    for (final c in _capas) {
      for (final t in c.tramos) {
        await t.pista.pausar();
      }
    }
  }

  Future<void> reanudar() async {
    final desde = _pausaDesde;
    if (!sonando || desde == null) return;
    final corrido = _reloj() - desde;
    _pausaDesde = null;
    if (_apagaEn != null) _apagaEn = _apagaEn! + corrido;
    if (_dormirDesde != null) _dormirDesde = _dormirDesde! + corrido;
    _atT0 += corrido;
    _atT1 += corrido;
    for (final c in _capas) {
      c.t0 += corrido;
      c.t1 += corrido;
      for (final t in c.tramos) {
        t.inicio += corrido;
        await t.pista.reanudar();
      }
    }
  }

  Future<void> soltar() async {
    await detener();
    for (final p in _pistas.values) {
      await p.soltar();
    }
    _pistas.clear();
  }
}

extension on Stopwatch {
  Duration Function() get elapsedFunction =>
      () => elapsed;
}

// ---------------------------------------------------------------- reales

/// Sesión de los ambientes: reproducción que sigue con la pantalla
/// bloqueada (iOS: categoría playback + UIBackgroundModes audio; Android:
/// la CPU despierta con WAKE_LOCK). En Android, el foco lo pide
/// audio_session (una sola vez para todas las pistas).
final AudioContext contextoAmbiente = AudioContext(
  android: const AudioContextAndroid(
    contentType: AndroidContentType.music,
    usageType: AndroidUsageType.media,
    audioFocus: AndroidAudioFocus.none,
    stayAwake: true,
  ),
  iOS: AudioContextIOS(category: AVAudioSessionCategory.playback),
);

class PistaAudioplayers implements PistaAmbiente {
  PistaAudioplayers(String id) : _j = AudioPlayer(playerId: 'matix-amb-$id');
  final AudioPlayer _j;

  @override
  Future<void> cargar(String ruta) async {
    await _j.setAudioContext(contextoAmbiente);
    await _j.setReleaseMode(ReleaseMode.stop);
    await _j.setVolume(0);
    await _j.setSource(AssetSource(ruta.substring('assets/'.length)));
  }

  @override
  Future<void> volumen(double v) => _j.setVolume(v.clamp(0.0, 1.0));

  @override
  Future<void> desde(Duration posicion) async {
    await _j.seek(posicion);
    await _j.resume();
  }

  @override
  Future<void> pausar() => _j.pause();

  @override
  Future<void> reanudar() => _j.resume();

  @override
  Future<void> parar() => _j.stop();

  @override
  Future<void> soltar() => _j.dispose();
}

class SesionAudioSession implements SesionAmbiente {
  sesion.AudioSession? _s;

  Future<sesion.AudioSession> get _sesion async {
    final s = _s ??= await sesion.AudioSession.instance;
    return s;
  }

  @override
  Future<void> activar() async {
    final s = await _sesion;
    await s.configure(const sesion.AudioSessionConfiguration.music());
    await s.setActive(true);
  }

  @override
  Future<void> soltar() async {
    final s = await _sesion;
    await s.setActive(false);
  }

  @override
  Stream<bool> get interrupciones async* {
    final s = await _sesion;
    yield* s.interruptionEventStream
        // Se pausa con cualquier interrupción que no sea solo bajar el
        // volumen, y se sigue solo cuando el sistema dice que se puede.
        .where((e) => e.type != sesion.AudioInterruptionType.duck)
        .where((e) => e.begin || e.type == sesion.AudioInterruptionType.pause)
        .map((e) => e.begin);
  }

  @override
  Stream<void> get audifonosFuera async* {
    final s = await _sesion;
    yield* s.becomingNoisyEventStream;
  }
}
