import '../../../core/comandos/fechas_es.dart' show normFecha;
import '../aprendizaje/aprendizaje_repository.dart';
import 'cosa.dart';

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
    final pref = repo.aliasYa(TipoAlias.hora, claveHora(c.inicio!.hour));
    if (pref == (alt.hour < 12 ? 'am' : 'pm')) {
      r = r.conLaOtra();
    }
  }
  final k = claveDeCosa(c);
  // Una sola palabra corta diría poco: se arriesgaría a cambiar de más.
  if (k.length >= 4) {
    final v = repo.aliasYa(TipoAlias.empate, k);
    if (v != null && v.startsWith('tipo:')) {
      final t = TipoCosa.values.asNameMap()[v.substring(5)];
      if (t != null && t != r.tipo) r = r.copyWith(tipo: t, segura: true);
    }
  }
  return r;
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
  }
  final k = claveDeCosa(antes);
  if (antes.tipo != despues.tipo && k.length >= 4) {
    repo
        .aprender(TipoAlias.empate, k, 'tipo:${despues.tipo.name}')
        .catchError((_) {});
  }
}
