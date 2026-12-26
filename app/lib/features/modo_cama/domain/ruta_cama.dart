/// Qué hace el Modo cama con lo que se dijo de noche: lo atiende solo
/// (cerrar, buenas noches, repite, más bajo, para, acuérdame, la alarma) o
/// se lo pasa al asistente de siempre. Puro.
library;

import '../../asistente/entender/entender.dart';
import 'frases_cama.dart';

enum RutaCama {
  cerrar,
  dormir,
  cierre,
  repetir,
  bajar,
  subir,
  despacio,
  parar,
  seguir,

  /// "acuérdame de ...": se guarda ya, con un "di borra" para deshacerlo.
  recordar,

  /// "¿a qué hora suena mi alarma?": la contesta el Modo cama.
  consultaAlarma,

  /// "despiértame a las 6": se pone ya y se confirma repitiendo día y hora.
  alarma,

  /// "borra la tarea de...": en el Modo cama solo se borra lo último dictado.
  borrarOtra,
  asistente,
}

/// La ruta y, para el asistente, la frase que se le pasa (a veces dicha de
/// otra forma: "me despierto a las 7" va como "despiértame mañana a las 7").
typedef Ruta = ({RutaCama tipo, String frase, Cosa? cosa});

/// Muletillas de noche que no cambian la orden: "oye ya", "pe", "causa",
/// "porfa", "nomás". Y palabras repetidas ("para para").
String sinMuletillas(String n) {
  var t = n.replaceAllMapped(RegExp(r'\b(\w+)(?: \1\b)+'), (m) => m[1]!);
  final ini = RegExp(r'^(?:oye|oe|ya|a ver|ay|uy|bueno|ok|listo|mira) ');
  final fin = RegExp(
    r' (?:pe|pues|causa|bro|compa|porfa|por favor|nomas|ya|ya esta|eso|matix|oye)$',
  );
  for (var i = 0; i < 4; i++) {
    final antes = t;
    t = t.replaceFirst(ini, '').replaceFirst(fin, '').trim();
    if (t == antes) break;
  }
  return t;
}

/// Una orden con su porqué: "baja la voz que mi vieja está durmiendo".
String sinPorque(String n) =>
    n.replaceFirst(RegExp(r' (?:que|porque) .+$'), '');

final _reCerrarCama = RegExp(r'^(?:cierra|cierrate|cierralo|sal|salte|salir)$');

final _reParar = RegExp(
  r'^(?:ya )?(?:para|parale|paralo|basta|ya basta|callate|silencio|stop|detente|no sigas)(?: matix| ya| por favor| nomas)?$',
);
final _reRepetir = RegExp(
  r'^(?:repite|repitelo|repitemelo|repiteme|que dijiste|como dijiste|que me dijiste|otra vez|de nuevo|no te (?:oi|escuche|entendi)|dilo otra vez)(?: por favor| matix)?$',
);
final _reBajar = RegExp(
  r'^(?:(?:habla|hablame) )?(?:un poco |un poquito )?(?:mas )?(?:bajo|bajito|suave|suavecito)(?: por favor)?$|^baja (?:la voz|el volumen|un poco)(?: por favor)?$',
);
final _reSubir = RegExp(
  r'^(?:(?:habla|hablame) )?(?:un poco )?mas (?:alto|fuerte)(?: por favor)?$|^sube (?:la voz|el volumen|un poco)(?: por favor)?$|^no te escucho$',
);
final _reDespacio = RegExp(
  r'^(?:(?:habla|hablame) )?(?:un poco )?(?:mas )?(?:despacio|despacito|lento|lentito)(?: por favor)?$',
);
final _reSeguir = RegExp(
  r'^(?:sigue|sigue nomas|continua|que mas|y que mas|y luego|dime mas|sigue por favor)$',
);

/// "¿tengo alarma?", "¿a qué hora suena mi alarma?".
final _reConsultaAlarma = RegExp(
  r'^(?:(?:y )?a que hora (?:suena|es|sonara|esta) (?:mi |la )?alarma|(?:tengo|hay) (?:alguna )?alarma|(?:cual|como) (?:es|esta) mi alarma|mi alarma|suena mi alarma|esta puesta (?:mi |la )?alarma)(?: (?:para )?manana)?(?: temprano)?$',
);

/// "me despierto a las 7", "mañana me levanto a las cinco y media".
final _reDespierto = RegExp(
  r'^(?:manana )?me (?:despierto|levanto|tengo que levantar|tengo que despertar)(?: manana)? a ((?:la|las) .+)$',
);

/// "cambia la alarma pa las siete": se pide como alarma nueva y se confirma
/// repitiendo día y hora.
final _reMoverAlarma = RegExp(
  r'^(?:cambia|cambiame|mueve|pasa|pon|ponme) (?:la |mi )?alarma (?:pa |para |a )?(?:manana )?(?:a )?((?:la|las) .+)$',
);

/// Lo que empieza pidiendo que se guarde.
final _reRecordar = RegExp(
  r'^(?:acuerdame|recuerdame|anota|anotame|apunta|apuntame|no me dejes olvidar|no te olvides de recordarme|avisame)\b',
);

bool _guardable(Cosa c) =>
    c.monto == null &&
    (c.tipo == TipoCosa.tarea ||
        c.tipo == TipoCosa.evento ||
        c.tipo == TipoCosa.apunte);

/// Plata o metas: van con su tarjeta y su "sí", nunca directo.
final _rePlata = RegExp(
  r'\b(?:plata|platita|juntar|junto|sol|soles|lucas|dolares|s|gaste|gastado|pague|pagado|cobre|debo|deuda|presto|preste|ahorr\w*|meta|metas|presupuesto|transferi|yape\w*|plin\w*)\b|\d+(?:[.,]\d+)? ?(?:soles|lucas|dolares)',
);

/// [ahora]: hora de pared de Lima.
Ruta rutaCama(String dicho, DateTime ahora) {
  final n = sinLlamadoCama(planoCama(dicho));
  Ruta solo(RutaCama t) => (tipo: t, frase: dicho, cosa: null);
  if (n.isEmpty) return solo(RutaCama.cerrar);
  final m = sinMuletillas(n);
  // El porqué se quita para bajar, subir, despacio o cerrar, no para "para"
  // ("para que me despiertes..." no es callarse).
  final mp = sinMuletillas(sinPorque(m));
  bool es(RegExp re, {bool porque = false}) =>
      re.hasMatch(n) || re.hasMatch(m) || (porque && re.hasMatch(mp));
  if (es(_reParar)) return solo(RutaCama.parar);
  if (es(_reRepetir)) return solo(RutaCama.repetir);
  if (es(_reBajar, porque: true)) return solo(RutaCama.bajar);
  if (es(_reSubir, porque: true)) return solo(RutaCama.subir);
  if (es(_reDespacio, porque: true)) return solo(RutaCama.despacio);
  if (es(_reSeguir)) return solo(RutaCama.seguir);
  if (es(_reCerrarCama, porque: true)) return solo(RutaCama.cerrar);
  final intencion = intencionCama(dicho);
  switch (intencion == IntencionCama.asistente ? intencionCama(m) : intencion) {
    case IntencionCama.cerrar:
      return solo(RutaCama.cerrar);
    case IntencionCama.meVoyADormir:
      return solo(RutaCama.dormir);
    case IntencionCama.cierreDelDia:
      return solo(RutaCama.cierre);
    case IntencionCama.asistente:
      break;
  }
  if (_reConsultaAlarma.hasMatch(n)) return solo(RutaCama.consultaAlarma);
  if (_reBorrarOtra.hasMatch(n)) return solo(RutaCama.borrarOtra);
  final d = _reDespierto.firstMatch(m) ?? _reMoverAlarma.firstMatch(m);
  final frase = d == null ? dicho : 'despiértame mañana a ${d[1]}';
  final cs = entender(frase, ahora);
  // Alarma con hora: la pone el Modo cama y repite día y hora. Sin hora, el
  // asistente la pregunta.
  if (cs.length == 1 &&
      cs.single.tipo == TipoCosa.alarma &&
      cs.single.conHora &&
      cs.single.inicio != null) {
    return (tipo: RutaCama.alarma, frase: frase, cosa: cs.single);
  }
  if (d != null) return (tipo: RutaCama.asistente, frase: frase, cosa: null);
  final pide = _reRecordar.hasMatch(n) || _reRecordar.hasMatch(m);
  if (cs.length == 1 &&
      _guardable(cs.single) &&
      !_rePlata.hasMatch(n) &&
      (pide || cs.single.segura)) {
    return (tipo: RutaCama.recordar, frase: dicho, cosa: cs.single);
  }
  return solo(RutaCama.asistente);
}

/// Pedir borrar algo (no lo recién dictado): en el Modo cama no se hace.
final _reBorrarOtra = RegExp(
  r'^(?:borra|borrame|borrar|elimina|eliminame|quita|quitame|cancela|cancelame|deshaz|anula)\b',
);

/// "borra", "bórralo", "deshazlo": borrar lo último dictado, en cualquier
/// momento de la charla. Sin el "no" suelto, que puede contestar otra cosa.
bool esBorrarClaro(String dicho) => RegExp(
  r'^(?:no )?(?:borra|borralo|borrala|quitalo|quitala|cancelalo|cancelala|deshazlo|deshaz|no lo guardes)(?: eso)?(?: por favor| matix)?$',
).hasMatch(sinMuletillas(sinLlamadoCama(planoCama(dicho))));

/// "borra", "no era eso": deshace lo que se acaba de guardar.
bool esBorrar(String dicho) => RegExp(
  r'^(?:no )?(?:borra|borralo|borrala|quitalo|quitala|cancela|cancelalo|no era(?: eso)?|eso no|deshazlo|no lo guardes|no)(?: por favor| matix)?$',
).hasMatch(sinLlamadoCama(planoCama(dicho)));

/// Una respuesta larga de noche se dice por partes: lo primero y "¿sigo?".
/// Devuelve los trozos en orden; uno solo si es corta.
List<String> partirRespuesta(String texto, {int largo = 150}) {
  final t = texto.trim();
  if (t.length <= largo) return [t];
  final lineas = t
      .split('\n')
      .map((l) => l.trim())
      .where((l) => l.isNotEmpty)
      .toList();
  final piezas = <String>[];
  if (lineas.length >= 3) {
    // Una lista: el encabezado va con lo primero.
    var i = 0;
    var primero = lineas[i++];
    if (primero.endsWith(':') && i < lineas.length) {
      primero = '$primero ${lineas[i++]}';
    }
    piezas.add(primero);
    piezas.addAll(lineas.skip(i));
  } else {
    piezas.addAll(
      t
          .replaceAll('\n', ' ')
          .split(RegExp(r'(?<=[.!?])\s+'))
          .where((s) => s.trim().isNotEmpty),
    );
  }
  // Se juntan piezas cortas hasta el largo.
  final out = <String>[];
  var actual = '';
  for (final p in piezas) {
    if (actual.isEmpty) {
      actual = p;
    } else if (actual.length + p.length + 1 <= largo) {
      actual = '$actual $p';
    } else {
      out.add(actual);
      actual = p;
    }
  }
  if (actual.isNotEmpty) out.add(actual);
  return out;
}

/// "¿Sigo?" con cuántas partes faltan.
String colaSigo(int quedan) =>
    quedan == 1 ? ' Y una cosa más. ¿Sigo?' : ' Y $quedan cosas más. ¿Sigo?';
