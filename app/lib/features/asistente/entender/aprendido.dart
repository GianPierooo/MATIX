import '../../../core/comandos/fechas_es.dart' show ahoraLima, normFecha;
import '../aprendizaje/aprendizaje_repository.dart';
import '../aprendizaje/palabras.dart';
import '../conversar/asunto.dart';
import 'cosa.dart';
import 'plata_y_metas.dart' show conTipo;
import 'hora_dudosa.dart';
import 'ruido.dart' show NombresPropios;

/// Lo que Matix aprende de cómo Gian corrige las tarjetas, sin IA:
/// - "a las 5" es de la mañana para él;
/// - "recarga del celular" va como gasto aunque no diga "gasté".

/// La frase sin números ni horas: lo que se repite otro día.
String claveDeCosa(Cosa c) => normFecha(c.titulo)
    .replaceAll(RegExp(r'\d+(?:[.,:]\d+)?'), ' ')
    .replaceAll(
      RegExp(r'\b(?:soles|sol|gaste|pague|por|en|de|del|el|la)\b'),
      ' ',
    )
    .replaceAll(RegExp(r'[^a-zñ ]'), ' ')
    .replaceAll(RegExp(r'\s+'), ' ')
    .trim();

/// Aplica lo aprendido a lo recién leído.
List<Cosa> segunLoAprendido(List<Cosa> cosas, AprendizajeRepository? repo) {
  if (repo == null) return cosas;
  return [for (final c in cosas) _una(c, repo)];
}

Cosa _una(Cosa c, AprendizajeRepository repo) {
  var r = c;
  final alt = c.alternativa;
  if (alt != null && c.conHora) {
    // Lo que contestó para ese tipo de asunto manda sobre la hora suelta.
    final a = repo.yaAprendido(
      TipoAlias.hora,
      claveMitad(c.inicio!, asuntoDeCosa(c)),
    );
    final pref =
        a?.valor ?? repo.aliasYa(TipoAlias.hora, claveHora(c.inicio!.hour));
    if (pref == mitadDe(alt)) r = r.conLaOtra();
    // Dos veces lo mismo: ya no pregunta (y la otra sigue a un toque).
    if (c.dudaHora) r = r.copyWith(dudaHora: (a?.usos ?? 0) < 2);
  }
  final k = claveDeCosa(c);
  // Una sola palabra corta diría poco: se arriesgaría a cambiar de más.
  if (k.length >= 4) {
    final v = repo.aliasYa(TipoAlias.empate, k);
    if (v != null && v.startsWith('tipo:')) {
      final t = TipoCosa.values.asNameMap()[v.substring(5)];
      if (t != null && t != r.tipo) {
        r = conTipo(r, t, ahoraLima()).copyWith(segura: true);
      }
    }
  }
  return r;
}

/// "A las 7" en este tipo de asunto era de la mañana o de la noche.
void aprenderMitad(Asunto a, DateTime hora, AprendizajeRepository repo) => repo
    .aprender(TipoAlias.hora, claveMitad(hora, a), mitadDe(hora))
    .catchError((_) {});

/// Lo que cambió a mano en una tarjeta: el nombre de la cosa o de la persona.
void aprenderPalabrasDe(
  Cosa antes,
  Cosa despues,
  AprendizajeRepository repo, {
  NombresPropios suyos = const NombresPropios(),
}) {
  final quien = antes.orden()?.persona, ahora = despues.orden()?.persona;
  aprenderPalabras([
    ...palabrasCorregidas(antes.titulo, despues.titulo, suyos: suyos),
    if (quien != null && ahora != null)
      ...palabrasCorregidas(quien, ahora, suyos: suyos),
  ], repo);
}

/// Recuerda la corrección de [antes] a [despues] (lo que al final guardó).
void aprenderDe(Cosa antes, Cosa despues, AprendizajeRepository repo) {
  final alt = antes.alternativa;
  final h = despues.inicio;
  // Solo si eligió justo la otra lectura; otra hora es un cambio de planes.
  if (alt != null &&
      h != null &&
      despues.conHora &&
      h.hour == alt.hour &&
      h.minute == alt.minute) {
    repo
        .aprender(TipoAlias.hora, claveHora(h.hour), h.hour < 12 ? 'am' : 'pm')
        .catchError((_) {});
    aprenderMitad(asuntoDeCosa(antes), h, repo);
  }
  final k = claveDeCosa(antes);
  if (antes.tipo != despues.tipo && k.length >= 4) {
    repo
        .aprender(TipoAlias.empate, k, 'tipo:${despues.tipo.name}')
        .catchError((_) {});
  }
}
