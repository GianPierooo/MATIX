/// La capa de sonido de Matix: junta las reglas, los ajustes y el motor.
/// Las pantallas no llaman al motor; llaman a `SonidoMatix.tocar` (y, al
/// integrar, lo hará `Tacto.exito`/`fuerte` y `celebrar()`, nunca
/// `Tacto.ligero`, que se queda solo en vibración).
///
/// Si el motor falla, la app sigue igual, en silencio: tres fallas seguidas
/// y se da por caído hasta reiniciar.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'efectos.dart';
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
  });

  static const volumenInicial = 0.35;

  /// Interruptor general (efectos y ambientes).
  final bool activo;
  final bool efectos;

  /// Volumen propio de Matix, de 0 a 1 (sobre el del teléfono).
  final double volumen;

  bool get suenanEfectos => activo && efectos && volumen > 0;

  AjustesSonido copyWith({bool? activo, bool? efectos, double? volumen}) =>
      AjustesSonido(
        activo: activo ?? this.activo,
        efectos: efectos ?? this.efectos,
        volumen: (volumen ?? this.volumen).clamp(0.0, 1.0),
      );
}

const kSonidoActivo = 'matix.sonido.activo';
const kSonidoEfectos = 'matix.sonido.efectos';
const kSonidoVolumen = 'matix.sonido.volumen';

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
  SonidoMatix(
    this._motor, {
    this.estilo = 'cristal',
    DateTime Function()? reloj,
    ReglasSonido? reglas,
  }) : _reloj = reloj ?? DateTime.now,
       _reglas = reglas ?? ReglasSonido();

  final MotorSonido _motor;
  final DateTime Function() _reloj;
  final ReglasSonido _reglas;

  /// Carpeta del estilo que eligió Gian ("cristal" o "calido").
  final String estilo;

  AjustesSonido ajustes = const AjustesSonido();
  EstadoVoz _voz = EstadoVoz.libre;
  int _fallas = 0;

  static const maxFallas = 3;

  bool get caido => _fallas >= maxFallas;
  EstadoVoz get voz => _voz;

  /// La voz avisa aquí (dictado y voz de Matix). Al empezar a dictar o a
  /// hablar, se corta cualquier efecto: la voz manda.
  Future<void> cambiarVoz(EstadoVoz v) async {
    if (v == _voz) return;
    _voz = v;
    if (v != EstadoVoz.libre) {
      _reglas.olvidarLoQueSuena();
      await _seguro(_motor.detener);
    }
  }

  /// Todas las rutas del estilo, para precargar.
  List<String> get rutas => [
    for (final e in EfectoMatix.values)
      for (var v = 0; v < e.variantes; v++) rutaEfecto(estilo, e, v),
  ];

  Future<void> preparar() => _seguro(() => _motor.preparar(rutas));

  /// Un efecto según las reglas. Devuelve null si sonó, o por qué calló.
  Future<MotivoSilencio?> tocar(EfectoMatix e) async {
    if (caido) return MotivoSilencio.apagado;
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
    if (caido || _voz != EstadoVoz.libre || ajustes.volumen <= 0) return false;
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

/// La capa, con el motor mudo hasta integrar el elegido (etapa C).
final sonidoMatixProvider = Provider<SonidoMatix>((ref) {
  final s = SonidoMatix(const MotorMudo());
  s.ajustes = ref.read(ajustesSonidoProvider);
  ref.listen<AjustesSonido>(
    ajustesSonidoProvider,
    (_, a) => s.ajustes = a,
  );
  return s;
});
