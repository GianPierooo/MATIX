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

import '../domain/aprendizaje_cama.dart' show aprendible;
import '../domain/frases_cama.dart';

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

/// El reconocedor falló o no hay en este teléfono.
class OidoError extends Oido {
  const OidoError();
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
const kSinPermiso =
    'Necesito el permiso del micrófono. Dámelo en Ajustes del teléfono y '
    'vuelve a tocar.';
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

  EstadoCama get _e => estado.value;
  void _poner(EstadoCama e) {
    if (!_cerrado) estado.value = e;
  }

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
    var limite = kEscuchaPrimera;
    var dicho = primera;
    for (var vuelta = 0; vuelta < kMaxVueltas && _vigente(yo); vuelta++) {
      if (dicho == null) {
        final o = await _escuchar(yo, limite);
        if (!_vigente(yo)) return;
        switch (o) {
          case OidoSinPermiso():
            await _decir(yo, kSinPermiso);
            return _reposo(yo);
          case OidoError():
            await _decir(yo, kErrorVoz);
            return _reposo(yo);
          case OidoTexto(:final texto):
            dicho = texto.trim();
        }
        // Silencio: se acaba sin decir nada (callarse es la forma de cortar).
        if (dicho.isEmpty) {
          return _reposo(yo, ayuda: vuelta == 0 ? kAyudaCama : null);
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
    switch (intencionCama(dicho)) {
      case IntencionCama.cerrar:
        await _decir(yo, 'Listo. Aquí estoy si me necesitas.');
        return false;
      case IntencionCama.meVoyADormir:
        _poner(_e.copyWith(fase: FaseCama.pensando));
        try {
          await _p.meVoyADormir();
        } catch (_) {
          await _decir(
            yo,
            'No pude anotar tu hora de dormir. Anótala en '
            'Sueño cuando puedas.',
          );
          return false;
        }
        await _decir(yo, 'Anotado. Que descanses.');
        if (_vigente(yo)) _poner(_e.copyWith(oscuro: true, matix: ''));
        return false;
      case IntencionCama.cierreDelDia:
        await _cierre(yo);
        return false;
      case IntencionCama.asistente:
        if (!_esperaba && aprendible(dicho)) unawaited(_anotar(dicho));
        _esperaba = false;
        _poner(_e.copyWith(fase: FaseCama.pensando));
        RespuestaCama r;
        try {
          r = await _p.preguntar(dicho);
        } catch (_) {
          r = const RespuestaCama('', error: true);
        }
        if (!_vigente(yo)) return false;
        if (r.sinRed) {
          await _decir(yo, kSinRed);
          return false;
        }
        if (r.error || r.texto.trim().isEmpty) {
          await _decir(yo, kErrorMatix);
          return false;
        }
        _esperaba = r.esperaRespuesta;
        await _decir(yo, r.texto);
        return true;
    }
  }

  Future<void> _anotar(String dicho) async {
    try {
      await _p.anotar(dicho);
    } catch (_) {
      // Aprender es un extra: nunca corta la conversación.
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
    try {
      return await _p.oido.escuchar(limite);
    } catch (_) {
      return const OidoError();
    }
  }

  Future<void> _decir(int yo, String texto) async {
    if (!_vigente(yo)) return;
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
