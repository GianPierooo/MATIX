/// La conversación por turnos del Modo cama.
///
/// Un toque empieza: escucha, Matix responde en voz alta y en letras grandes,
/// y vuelve a abrir el micrófono solo unos segundos por si sigue. Se corta con
/// silencio, "gracias", "eso es todo" o un toque. NUNCA escucha mientras Matix
/// habla: escuchar y hablar van uno detrás del otro, nunca a la vez.
///
/// Todo lo de afuera (micrófono, voz, asistente, sueño, cierre, aprender) entra
/// por interfaces, para probarlo sin teléfono.
library;

import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../core/comandos/fechas_es.dart' show ahoraLima;
import '../../asistente/entender/cosa.dart' show Cosa;
import '../domain/aprendizaje_cama.dart' show aprendible;
import '../domain/frases_cama.dart';
import '../domain/ruta_cama.dart';
import '../domain/sueno_cama.dart';

/// Lo que devolvió el micrófono.
sealed class Oido {
  const Oido();
}

class OidoTexto extends Oido {
  const OidoTexto(this.texto);

  /// '' = silencio.
  final String texto;
}

/// Falta el permiso del micrófono.
class OidoSinPermiso extends Oido {
  const OidoSinPermiso();
}

/// El reconocedor falló por algo que no sabemos.
class OidoError extends Oido {
  const OidoError();
}

/// No hay reconocimiento de voz ahora: sin internet y sin el español
/// descargado en el teléfono, o el teléfono no tiene dictado.
class OidoSinReconocedor extends Oido {
  const OidoSinReconocedor();
}

/// Otra app o una llamada tiene el micrófono.
class OidoOcupado extends Oido {
  const OidoOcupado();
}

abstract class OidoCama {
  Future<Oido> escuchar(Duration limite);

  /// Corta ya, sin devolver nada.
  Future<void> cancelar();
}

abstract class VozCama {
  /// Habla y vuelve cuando terminó.
  Future<void> decir(String texto);
  Future<void> detener();

  /// "más bajo", "más alto", "más despacio" (solo mientras está abierto).
  Future<void> masBajo();
  Future<void> masAlto();
  Future<void> masDespacio();
}

/// Vibración distinta al abrir y al cerrar el micrófono (sin sonido).
enum Vibra { escucha, deja }

/// Lo que quedó guardado con "acuérdame de ...".
class RecordadoCama {
  const RecordadoCama(this.corto, {this.deshacer, this.enReloj = false});

  /// "Comprar pan, mañana".
  final String corto;
  final Future<void> Function()? deshacer;

  /// Una alarma que quedó en el Reloj del teléfono (si no, es un aviso).
  final bool enReloj;
}

/// Lo que respondió el asistente de siempre.
@immutable
class RespuestaCama {
  const RespuestaCama(
    this.texto, {
    this.esperaRespuesta = false,
    this.sinRed = false,
    this.error = false,
  });

  final String texto;

  /// Hizo una pregunta (por ejemplo "¿lo guardo?"): se escucha la respuesta.
  final bool esperaRespuesta;
  final bool sinRed;
  final bool error;
}

/// Las piezas que el Modo cama usa y no son suyas.
class PuertosCama {
  const PuertosCama({
    required this.oido,
    required this.voz,
    required this.preguntar,
    required this.meVoyADormir,
    required this.guardarCierre,
    required this.anotar,
    this.recordar,
    this.sueno,
    this.vibrar,
    this.bajarAmbiente,
    this.reloj,
  });

  final OidoCama oido;
  final VozCama voz;

  /// El asistente de siempre (con su confirmación antes de guardar).
  final Future<RespuestaCama> Function(String dicho) preguntar;

  /// El flujo de Sueño de siempre.
  final Future<void> Function() meVoyADormir;
  final Future<void> Function(List<String> cosas, String? nota) guardarCierre;

  /// Para "Lo que aprendí de ti" (puede no hacer nada si está apagado).
  final Future<void> Function(String dicho) anotar;

  /// Guarda una tarea, evento o apunte dicho ("acuérdame de ..."). null = lo
  /// hace el asistente.
  final Future<RecordadoCama> Function(Cosa cosa)? recordar;

  /// La hora de dormir de esta noche y la alarma de mañana.
  final Future<SuenoCama> Function()? sueno;
  final void Function(Vibra v)? vibrar;

  /// Al irse a dormir, el sonido de fondo baja poco a poco.
  final Future<void> Function()? bajarAmbiente;

  /// El instante de ahora (se cambia en las pruebas).
  final DateTime Function()? reloj;
}

enum FaseCama { reposo, escuchando, pensando, hablando }

@immutable
class EstadoCama {
  const EstadoCama({
    this.fase = FaseCama.reposo,
    this.dijiste = '',
    this.matix = '',
    this.oscuro = false,
  });

  final FaseCama fase;

  /// Lo último que oyó.
  final String dijiste;

  /// Lo último que dijo Matix (o la ayuda de "toca para hablar").
  final String matix;

  /// Ya se fue a dormir: la pantalla casi negra.
  final bool oscuro;

  bool get activa => fase != FaseCama.reposo;

  EstadoCama copyWith({
    FaseCama? fase,
    String? dijiste,
    String? matix,
    bool? oscuro,
  }) => EstadoCama(
    fase: fase ?? this.fase,
    dijiste: dijiste ?? this.dijiste,
    matix: matix ?? this.matix,
    oscuro: oscuro ?? this.oscuro,
  );
}

/// La primera escucha, larga; las siguientes, solo unos segundos.
const Duration kEscuchaPrimera = Duration(seconds: 20);
const Duration kEscuchaSigue = Duration(seconds: 7);

/// Respiro entre que Matix termina de hablar y se abre el micrófono, para que
/// no se oiga a sí mismo.
const Duration kRespiro = Duration(milliseconds: 400);

/// Como mucho estas vueltas seguidas sin un toque.
const int kMaxVueltas = 8;

const kAyudaCama = 'Toca la pantalla para hablar conmigo.';
const kNoOi = 'No te oí. Toca y háblame cuando diga Te escucho.';
const kSinPermiso =
    'Necesito el permiso del micrófono. Dámelo en Ajustes del teléfono y '
    'vuelve a tocar.';

/// Sin internet y sin dictado en el teléfono: qué hacer, según el teléfono.
String avisoSinReconocedor([TargetPlatform? plataforma]) =>
    (plataforma ?? defaultTargetPlatform) == TargetPlatform.iOS
    ? 'Sin internet no te oigo. Conéctate y toca otra vez.'
    : 'Sin internet no te oigo. Baja el español en Dictado de Google.';

String get kSinReconocedor => avisoSinReconocedor();
const kOcupado =
    'El micrófono lo está usando otra app o una llamada. Prueba en un rato.';
const kErrorVoz = 'No te pude escuchar bien. Toca otra vez para intentarlo.';
const kSinRed =
    'Parece que no hay internet. Lo que está en tu teléfono sí lo veo; lo '
    'demás, en un rato.';
const kErrorMatix = 'Algo me falló al responder. Toca otra vez y lo intento.';

class ConversacionCama {
  ConversacionCama(this._p, {Duration respiro = kRespiro}) : _respiro = respiro;

  final PuertosCama _p;
  final Duration _respiro;

  final ValueNotifier<EstadoCama> estado = ValueNotifier(
    const EstadoCama(matix: kAyudaCama),
  );

  /// Cada conversación tiene su número; un toque lo cambia y lo que siga de
  /// la anterior se descarta.
  int _turno = 0;
  bool _cerrado = false;

  /// La última respuesta de Matix fue una pregunta: lo que venga es respuesta
  /// ("sí", "mañana") y no se aprende como pedido.
  bool _esperaba = false;

  /// Los avisos de error se dicen en voz una sola vez por noche; después,
  /// solo en pantalla.
  final _avisados = <String>{};

  /// Lo último que respondió, para "repite".
  String _ultima = '';

  /// Lo que falta decir de una respuesta larga ("¿sigo?").
  List<String> _pendientes = const [];

  /// Cómo deshacer lo recién guardado ("di borra").
  Future<void> Function()? _deshacer;

  /// Lo último se acaba de guardar: también vale "no" o "eso no".
  bool _deshacerFresco = false;

  SuenoCama? _sueno;
  bool _ofrecioDormir = false;

  EstadoCama get _e => estado.value;
  void _poner(EstadoCama e) {
    if (!_cerrado) estado.value = e;
  }

  DateTime get _ahora => (_p.reloj ?? DateTime.now)();

  /// Un toque: si está en reposo empieza; si está escuchando o hablando, corta.
  Future<void> tocar() async {
    if (_e.activa) return cortar();
    final yo = ++_turno;
    _poner(_e.copyWith(oscuro: false));
    await _conversar(yo, null);
  }

  /// Empieza con una frase ya dicha (una sugerencia tocada).
  Future<void> pedir(String frase) async {
    if (_e.activa) await cortar();
    final yo = ++_turno;
    _poner(_e.copyWith(oscuro: false));
    await _conversar(yo, frase);
  }

  /// Prende la pantalla otra vez tras "me voy a dormir", sin escuchar.
  void despertar() {
    if (_e.oscuro) _poner(_e.copyWith(oscuro: false, matix: kAyudaCama));
  }

  /// Corta lo que esté pasando y queda en reposo.
  Future<void> cortar() async {
    _turno++;
    _pendientes = const [];
    _deshacer = null;
    _deshacerFresco = false;
    await _p.oido.cancelar();
    await _p.voz.detener();
    _poner(_e.copyWith(fase: FaseCama.reposo));
  }

  /// Al salir del Modo cama.
  Future<void> cerrar() async {
    await cortar();
    _cerrado = true;
  }

  bool _vigente(int yo) => yo == _turno && !_cerrado;

  Future<void> _conversar(int yo, String? primera) async {
    _esperaba = false;
    // "borra" vale solo dentro de una misma charla.
    _deshacer = null;
    _deshacerFresco = false;
    var limite = kEscuchaPrimera;
    var dicho = primera;
    for (var vuelta = 0; vuelta < kMaxVueltas && _vigente(yo); vuelta++) {
      if (dicho == null) {
        final o = await _escuchar(yo, limite);
        if (!_vigente(yo)) return;
        final aviso = switch (o) {
          OidoSinPermiso() => kSinPermiso,
          OidoSinReconocedor() => kSinReconocedor,
          OidoOcupado() => kOcupado,
          OidoError() => kErrorVoz,
          OidoTexto() => null,
        };
        if (aviso != null) {
          await _avisar(yo, aviso);
          return _reposo(yo);
        }
        dicho = (o as OidoTexto).texto.trim();
        // Silencio: se acaba sin hablar (callarse es la forma de cortar).
        if (dicho.isEmpty) {
          _pendientes = const [];
          _deshacer = null;
          _deshacerFresco = false;
          return _reposo(yo, ayuda: vuelta == 0 ? kNoOi : null);
        }
      }
      _poner(_e.copyWith(dijiste: dicho));
      final sigue = await _atender(yo, dicho);
      if (!_vigente(yo) || !sigue) return _reposo(yo);
      dicho = null;
      limite = kEscuchaSigue;
    }
    _reposo(yo);
  }

  /// Atiende una frase. true = abrir el micrófono otra vez por si sigue.
  Future<bool> _atender(int yo, String dicho) async {
    final pendientes = _pendientes;
    final deshacer = _deshacer;
    final fresco = _deshacerFresco;
    _pendientes = const [];
    _deshacerFresco = false;
    // "borra" quita solo lo último que dictó en esta charla. "no" o "eso no"
    // valen solo justo después de guardarlo.
    if (deshacer != null &&
        (esBorrarClaro(dicho) || (fresco && esBorrar(dicho)))) {
      _deshacer = null;
      return _borrar(yo, deshacer);
    }
    final r = rutaCama(dicho, ahoraLima(_ahora));
    if (pendientes.isNotEmpty) {
      final si = siONoCama(dicho);
      if (r.tipo == RutaCama.seguir || si == true) {
        return _decirPartes(yo, pendientes);
      }
      if (si == false) {
        await _decir(yo, 'Va.');
        return false;
      }
    }
    switch (r.tipo) {
      case RutaCama.cerrar:
        await _decir(yo, 'Listo. Aquí estoy si me necesitas.');
        return false;
      case RutaCama.parar:
        await _p.voz.detener();
        _poner(_e.copyWith(matix: kAyudaCama));
        return false;
      case RutaCama.repetir:
        await _decir(
          yo,
          _ultima.isEmpty ? 'Todavía no te dije nada.' : _ultima,
          guardar: false,
        );
        return true;
      case RutaCama.bajar:
        await _ajustar(_p.voz.masBajo);
        await _decir(yo, 'Así, más bajito.', guardar: false);
        return true;
      case RutaCama.subir:
        await _ajustar(_p.voz.masAlto);
        await _decir(yo, 'Así, un poco más fuerte.', guardar: false);
        return true;
      case RutaCama.despacio:
        await _ajustar(_p.voz.masDespacio);
        await _decir(yo, 'Así, más despacio.', guardar: false);
        return true;
      case RutaCama.seguir:
        await _decir(yo, 'Eso era todo.', guardar: false);
        return false;
      case RutaCama.dormir:
        await _dormir(yo);
        return false;
      case RutaCama.cierre:
        await _cierre(yo);
        return false;
      case RutaCama.consultaAlarma:
        if (!_esperaba && aprendible(dicho)) unawaited(_anotar(dicho));
        _poner(_e.copyWith(fase: FaseCama.pensando));
        final s = await _suenoActual();
        if (!_vigente(yo)) return false;
        return _responder(yo, textoAlarma(s));
      case RutaCama.recordar:
        final guardar = _p.recordar;
        if (guardar != null) return _recordar(yo, guardar, r.cosa!);
        return _asistente(yo, dicho, r.frase);
      case RutaCama.alarma:
        final guardar = _p.recordar;
        if (guardar != null) return _alarma(yo, guardar, r.cosa!);
        return _asistente(yo, dicho, r.frase);
      case RutaCama.borrarOtra:
        await _decir(
          yo,
          deshacer == null
              ? 'Aquí solo borro lo último que me dictes. Lo demás, mañana '
                    'en la app.'
              : 'Solo puedo borrar lo último que me dictaste: dime borra.',
        );
        _deshacer = deshacer;
        return deshacer != null;
      case RutaCama.asistente:
        return _asistente(yo, dicho, r.frase);
    }
  }

  Future<bool> _asistente(int yo, String dicho, String frase) async {
    if (!_esperaba && aprendible(dicho)) unawaited(_anotar(dicho));
    final esperaba = _esperaba;
    _esperaba = false;
    _poner(_e.copyWith(fase: FaseCama.pensando));
    RespuestaCama r;
    try {
      r = await _p.preguntar(frase);
    } catch (_) {
      r = const RespuestaCama('', error: true);
    }
    if (!_vigente(yo)) return false;
    if (r.sinRed) {
      await _avisar(yo, kSinRed);
      return false;
    }
    if (r.error || r.texto.trim().isEmpty) {
      await _avisar(yo, kErrorMatix);
      return false;
    }
    _esperaba = r.esperaRespuesta;
    // Una pregunta del asistente se contesta aunque ya sea tarde.
    return _responder(yo, r.texto, pregunta: r.esperaRespuesta || esperaba);
  }

  /// Dice una respuesta de noche: corta, por partes si es larga, y pasada la
  /// hora de dormir sin abrir otro tema.
  Future<bool> _responder(int yo, String texto, {bool pregunta = false}) async {
    final partes = pregunta ? [texto.trim()] : partirRespuesta(texto);
    final s = await _suenoActual();
    if (!_vigente(yo)) return false;
    if (partes.length > 1) return _decirPartes(yo, partes);
    if (pregunta) {
      await _decir(yo, partes.single);
      return true;
    }
    if (s.pasada(_ahora)) {
      if (_ofrecioDormir) {
        await _decir(yo, partes.single);
        return false;
      }
      _ofrecioDormir = true;
      await _decir(yo, '${partes.single} $kYaEsHora');
      return true;
    }
    await _decir(yo, partes.single);
    return true;
  }

  /// Lo primero de una respuesta larga y "¿sigo?".
  Future<bool> _decirPartes(int yo, List<String> partes) async {
    final quedan = partes.length - 1;
    _ultima = partes.first;
    await _decir(
      yo,
      quedan > 0 ? '${partes.first}${colaSigo(quedan)}' : partes.first,
      guardar: false,
    );
    if (!_vigente(yo)) return false;
    _pendientes = partes.sublist(1);
    return quedan > 0 || !(_sueno?.pasada(_ahora) ?? false);
  }

  Future<bool> _recordar(
    int yo,
    Future<RecordadoCama> Function(Cosa) guardar,
    Cosa cosa,
  ) async {
    _poner(_e.copyWith(fase: FaseCama.pensando));
    RecordadoCama g;
    try {
      g = await guardar(cosa);
    } catch (_) {
      if (!_vigente(yo)) return false;
      await _decir(yo, 'No pude guardarlo. Dímelo otra vez en un rato.');
      return false;
    }
    if (!_vigente(yo)) return false;
    final des = g.deshacer;
    await _decir(
      yo,
      'Anotado: ${g.corto}.${des == null ? '' : ' Si no era, di borra.'}',
    );
    if (!_vigente(yo)) return false;
    _deshacer = des;
    _deshacerFresco = des != null;
    return true;
  }

  /// Pone la alarma y repite día y hora con su parte del día: una hora mal
  /// entendida es el peor error, así se nota al oírla.
  Future<bool> _alarma(
    int yo,
    Future<RecordadoCama> Function(Cosa) guardar,
    Cosa cosa,
  ) async {
    _poner(_e.copyWith(fase: FaseCama.pensando));
    final cuando = cuandoAlarma(cosa.inicio!, ahoraLima(_ahora));
    RecordadoCama g;
    try {
      g = await guardar(cosa);
    } catch (_) {
      if (!_vigente(yo)) return false;
      await _decir(
        yo,
        'No pude poner la alarma de $cuando. Ponla en el Reloj, por si acaso.',
      );
      return false;
    }
    if (!_vigente(yo)) return false;
    final des = g.deshacer;
    final texto = g.enReloj
        ? 'Te abrí el Reloj con la alarma para $cuando. Mira que quede '
              'encendida.'
        : 'Te aviso $cuando con una notificación. No suena fuerte: para eso '
              'usa la alarma de Sueño.';
    await _decir(
      yo,
      '$texto${des == null ? '' : ' Si no era esa hora, di borra.'}',
    );
    if (!_vigente(yo)) return false;
    _deshacer = des;
    _deshacerFresco = des != null;
    return true;
  }

  Future<bool> _borrar(int yo, Future<void> Function() deshacer) async {
    try {
      await deshacer();
      await _decir(yo, 'Listo, lo borré.');
    } catch (_) {
      await _decir(yo, 'No pude borrarlo. Míralo en Tareas mañana.');
    }
    return false;
  }

  Future<void> _dormir(int yo) async {
    _poner(_e.copyWith(fase: FaseCama.pensando));
    try {
      await _p.meVoyADormir();
    } catch (_) {
      await _decir(
        yo,
        'No pude anotar tu hora de dormir. Anótala en Sueño cuando puedas.',
      );
      return;
    }
    final s = await _suenoActual();
    try {
      await _p.bajarAmbiente?.call();
    } catch (_) {}
    if (!_vigente(yo)) return;
    await _decir(yo, textoBuenasNoches(s));
    if (_vigente(yo)) _poner(_e.copyWith(oscuro: true, matix: ''));
  }

  Future<SuenoCama> _suenoActual() async {
    final s = _sueno;
    if (s != null) return s;
    var nuevo = const SuenoCama();
    try {
      nuevo = await (_p.sueno?.call() ?? Future.value(nuevo));
    } catch (_) {}
    return _sueno = nuevo;
  }

  Future<void> _ajustar(Future<void> Function() f) async {
    try {
      await f();
    } catch (_) {}
  }

  Future<void> _anotar(String dicho) async {
    try {
      await _p.anotar(dicho);
    } catch (_) {
      // Aprender es un extra: nunca corta la conversación.
    }
  }

  /// Un aviso de error: en voz la primera vez de la noche; después solo en
  /// pantalla, para no repetirlo cada turno.
  Future<void> _avisar(int yo, String texto) async {
    if (_avisados.add(texto)) {
      await _decir(yo, texto, guardar: false);
    } else {
      _poner(_e.copyWith(fase: FaseCama.reposo, matix: texto));
    }
  }

  /// El cierre del día hablado: 3 cosas que sí hiciste, la descarga mental y
  /// "¿lo guardo?". Si no quedó claro, no se guarda.
  Future<void> _cierre(int yo) async {
    await _decir(yo, 'Va. Dime hasta tres cosas que sí hiciste hoy.');
    final cosas = cosasDelCierre(await _texto(yo, kEscuchaPrimera) ?? '');
    if (!_vigente(yo)) return;
    if (cosas.isEmpty) {
      await _decir(yo, 'No te escuché. Lo dejamos para otro rato.');
      return;
    }
    await _decir(
      yo,
      '¿Algo que quieras sacar de la cabeza antes de dormir? '
      'Si no, di nada.',
    );
    final descarga = await _texto(yo, kEscuchaPrimera) ?? '';
    if (!_vigente(yo)) return;
    final nota =
        intencionCama(descarga) == IntencionCama.cerrar ||
            RegExp(r'^(?:no|nada|no nada)$').hasMatch(planoCama(descarga))
        ? null
        : descarga.trim();
    final lista = cosas.join(', ');
    bool? si;
    for (var i = 0; i < 2 && si == null && _vigente(yo); i++) {
      await _decir(
        yo,
        i == 0
            ? 'Hiciste: $lista.${nota == null ? '' : ' Y te quitas de la '
                        'cabeza: $nota.'} ¿Lo guardo?'
            : 'No te entendí. ¿Lo guardo? Di sí o no.',
      );
      si = siONoCama(await _texto(yo, kEscuchaSigue) ?? '');
    }
    if (!_vigente(yo)) return;
    if (si != true) {
      await _decir(
        yo,
        si == false
            ? 'Ok, no lo guardo.'
            : 'No quedó claro, '
                  'así que no lo guardé.',
      );
      return;
    }
    try {
      await _p.guardarCierre(cosas, nota);
      await _decir(yo, 'Guardado. Buen día el de hoy.');
    } catch (_) {
      await _decir(
        yo,
        'No pude guardarlo ahora. Puedes hacerlo en Cierre '
        'del día.',
      );
    }
  }

  /// Escucha y da el texto (null si no hubo permiso, error o se cortó).
  Future<String?> _texto(int yo, Duration limite) async {
    final o = await _escuchar(yo, limite);
    if (!_vigente(yo)) return null;
    return switch (o) {
      OidoTexto(:final texto) => texto,
      _ => null,
    };
  }

  Future<Oido> _escuchar(int yo, Duration limite) async {
    // Nunca a la vez que habla: aquí ya terminó y se espera un respiro.
    if (_respiro > Duration.zero) await Future<void>.delayed(_respiro);
    if (!_vigente(yo)) return const OidoTexto('');
    _poner(_e.copyWith(fase: FaseCama.escuchando));
    _vibrar(Vibra.escucha);
    try {
      return await _p.oido.escuchar(limite);
    } catch (_) {
      return const OidoError();
    } finally {
      _vibrar(Vibra.deja);
    }
  }

  void _vibrar(Vibra v) {
    try {
      _p.vibrar?.call(v);
    } catch (_) {}
  }

  Future<void> _decir(int yo, String texto, {bool guardar = true}) async {
    if (!_vigente(yo)) return;
    if (guardar) _ultima = texto;
    _poner(_e.copyWith(fase: FaseCama.hablando, matix: texto));
    try {
      await _p.voz.decir(texto);
    } catch (_) {
      // Sin voz, igual queda en letras grandes.
    }
  }

  void _reposo(int yo, {String? ayuda}) {
    if (!_vigente(yo)) return;
    _poner(_e.copyWith(fase: FaseCama.reposo, matix: ayuda ?? _e.matix));
  }
}
