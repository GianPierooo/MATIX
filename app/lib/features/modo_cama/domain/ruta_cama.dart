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
  asistente,
}

/// La ruta y, para el asistente, la frase que se le pasa (a veces dicha de
/// otra forma: "me despierto a las 7" va como "despiértame mañana a las 7").
typedef Ruta = ({RutaCama tipo, String frase, Cosa? cosa});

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
  r'^(?:manana )?me (?:despierto|levanto|tengo que levantar|tengo que despertar)(?: manana)? (a (?:la|las) .+)$',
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
  r'\b(?:sol|soles|lucas|dolares|s|gaste|gastado|pague|pagado|cobre|debo|deuda|presto|preste|ahorr\w*|meta|metas|presupuesto|transferi|yape\w*|plin\w*)\b|\d+(?:[.,]\d+)? ?(?:soles|lucas|dolares)',
);

/// [ahora]: hora de pared de Lima.
Ruta rutaCama(String dicho, DateTime ahora) {
  final n = sinLlamadoCama(planoCama(dicho));
  Ruta solo(RutaCama t) => (tipo: t, frase: dicho, cosa: null);
  if (n.isEmpty) return solo(RutaCama.cerrar);
  if (_reParar.hasMatch(n)) return solo(RutaCama.parar);
  if (_reRepetir.hasMatch(n)) return solo(RutaCama.repetir);
  if (_reBajar.hasMatch(n)) return solo(RutaCama.bajar);
  if (_reSubir.hasMatch(n)) return solo(RutaCama.subir);
  if (_reDespacio.hasMatch(n)) return solo(RutaCama.despacio);
  if (_reSeguir.hasMatch(n)) return solo(RutaCama.seguir);
  switch (intencionCama(dicho)) {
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
  final d = _reDespierto.firstMatch(n);
  if (d != null) {
    return (
      tipo: RutaCama.asistente,
      frase: 'despiértame mañana ${d[1]}',
      cosa: null,
    );
  }
  final cs = entender(dicho, ahora);
  final pide = _reRecordar.hasMatch(n);
  if (cs.length == 1 &&
      _guardable(cs.single) &&
      !_rePlata.hasMatch(n) &&
      (pide || cs.single.segura)) {
    return (tipo: RutaCama.recordar, frase: dicho, cosa: cs.single);
  }
  return solo(RutaCama.asistente);
}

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
String colaSigo(int quedan) => quedan == 1
    ? ' Hay una parte más. ¿Sigo?'
    : ' Hay $quedan partes más. ¿Sigo?';
