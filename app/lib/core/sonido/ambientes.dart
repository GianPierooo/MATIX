/// Ambientes en bucle (lluvia, mar, fondo suave): solo suenan cuando Gian
/// los inicia desde Ajustes > Sonidos > Ambientes (docs/Sonidos.md).
///
/// El bucle no depende de que el códec repita el archivo sin hueco (AAC
/// mete relleno al inicio y al final, y audioplayers en iOS deja un corte
/// al repetir): se cruzan dos reproductores. Unos segundos antes de que
/// termine uno, el otro arranca desde cero y se funden en potencia
/// constante. El archivo ya fue hecho para empalmar (fundido de 3 s en la
/// síntesis), así que el cruce queda tapado.
library;

import 'dart:async';
import 'dart:math' as math;

import 'package:audioplayers/audioplayers.dart';

/// Los ambientes que hay (`assets/sonido/ambientes/clave.m4a`).
enum AmbienteMatix {
  lluvia('lluvia', 'Lluvia', 'Lluvia suave sobre el techo'),
  mar('mar', 'Mar', 'Olas lentas a lo lejos'),
  fondo('pad', 'Fondo suave', 'Un acorde tranquilo para concentrarte');

  const AmbienteMatix(this.clave, this.titulo, this.detalle);
  final String clave;
  final String titulo;
  final String detalle;

  String get ruta => 'assets/sonido/ambientes/$clave.m4a';
}

/// Un reproductor de un archivo, lo justo para el bucle cruzado. En las
/// pruebas se cambia por uno de mentira.
abstract interface class PistaAmbiente {
  Future<void> cargar(String ruta);
  Future<void> volumen(double v);
  Future<void> desdeElInicio();
  Future<void> parar();
  Future<void> soltar();
}

/// Sesión de los ambientes: reproducción (suena con el modo silencio
/// puesto, porque Gian lo pidió) que se mezcla con la música de otras apps.
final AudioContext contextoAmbiente = AudioContext(
  android: const AudioContextAndroid(
    contentType: AndroidContentType.music,
    usageType: AndroidUsageType.media,
    audioFocus: AndroidAudioFocus.none,
  ),
  iOS: AudioContextIOS(
    category: AVAudioSessionCategory.playback,
    options: const {AVAudioSessionOptions.mixWithOthers},
  ),
);

class PistaAudioplayers implements PistaAmbiente {
  PistaAudioplayers(String id) : _j = AudioPlayer(playerId: id);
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
  Future<void> desdeElInicio() async {
    await _j.seek(Duration.zero);
    await _j.resume();
  }

  @override
  Future<void> parar() => _j.stop();

  @override
  Future<void> soltar() => _j.dispose();
}

/// Bucle cruzado de dos pistas.
class BucleAmbiente {
  BucleAmbiente({
    required PistaAmbiente Function(int) crearPista,
    this.largo = const Duration(seconds: 30),
    this.cruce = const Duration(milliseconds: 2500),
    this.pasos = 25,
  }) : _pistas = [crearPista(0), crearPista(1)];

  /// Lo que dura cada archivo (todos se sintetizan de 30 s).
  final Duration largo;

  /// Lo que dura el cruce entre una vuelta y la siguiente.
  final Duration cruce;
  final int pasos;

  final List<PistaAmbiente> _pistas;
  AmbienteMatix? _actual;
  int _activa = 0;
  double _volumen = 0.5;
  Timer? _proximaVuelta;
  Timer? _fundido;

  AmbienteMatix? get actual => _actual;
  bool get sonando => _actual != null;

  /// Inicia [a] (si ya sonaba otro, lo cambia) con un fundido de entrada.
  Future<void> iniciar(AmbienteMatix a, double volumen) async {
    await detener();
    _volumen = volumen;
    _actual = a;
    for (final p in _pistas) {
      await p.cargar(a.ruta);
    }
    _activa = 0;
    await _pistas[0].desdeElInicio();
    _fundir(entra: _pistas[0], sale: null);
    _programarVuelta();
  }

  Future<void> cambiarVolumen(double v) async {
    _volumen = v.clamp(0.0, 1.0);
    if (_fundido == null && sonando) await _pistas[_activa].volumen(_volumen);
  }

  void _programarVuelta() {
    _proximaVuelta?.cancel();
    _proximaVuelta = Timer(largo - cruce, () async {
      if (!sonando) return;
      final sale = _pistas[_activa];
      _activa = 1 - _activa;
      final entra = _pistas[_activa];
      await entra.desdeElInicio();
      _fundir(entra: entra, sale: sale);
      _programarVuelta();
    });
  }

  /// Fundido en potencia constante (seno y coseno): el volumen total no
  /// baja a la mitad del cruce.
  void _fundir({required PistaAmbiente entra, PistaAmbiente? sale}) {
    _fundido?.cancel();
    var paso = 0;
    _fundido = Timer.periodic(cruce ~/ pasos, (t) {
      paso++;
      final x = (paso / pasos).clamp(0.0, 1.0);
      entra.volumen(_volumen * math.sin(x * math.pi / 2));
      sale?.volumen(_volumen * math.cos(x * math.pi / 2));
      if (paso >= pasos) {
        t.cancel();
        _fundido = null;
        sale?.parar();
      }
    });
  }

  Future<void> detener() async {
    _proximaVuelta?.cancel();
    _fundido?.cancel();
    _fundido = null;
    _actual = null;
    for (final p in _pistas) {
      await p.parar();
    }
  }

  Future<void> soltar() async {
    await detener();
    for (final p in _pistas) {
      await p.soltar();
    }
  }
}
