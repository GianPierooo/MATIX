/// Repaso espaciado con reglas simples, sin IA. PURO: recibe `hoy` (día de
/// Lima en contenedor UTC, como en Metas).
///
/// Cada frase tiene un nivel; el nivel dice en cuántos días vuelve. Si sale,
/// sube; si cuesta, se queda; si no sale, vuelve a empezar. Así lo difícil se
/// ve seguido y lo fácil casi no estorba.
library;

import 'dart:math' as math;

import '../../metas/domain/meta.dart' show diaDesdeIso, diaIso, soloDiaMeta;
import 'frases_ingles.dart';

/// Días hasta el siguiente repaso, por nivel.
const List<int> kEsperaPorNivel = [1, 2, 4, 8, 16, 30, 60];

const int kNuevasPorDia = 5;

/// Tope de repasos por sesión: tras unos días sin entrar no cae todo junto.
const int kMaxRepasos = 20;

/// Con esto el día cuenta (la versión mínima).
const int kMinimoFrases = 5;

const int kDiasPlan = 60;

enum Respuesta {
  noMeSalio('No me salió'),
  meCosto('Me costó'),
  meSalio('Me salió');

  const Respuesta(this.etiqueta);
  final String etiqueta;
}

/// Una frase en repaso (del curso o suya).
class Tarjeta {
  const Tarjeta({
    this.id,
    this.clave,
    required this.es,
    required this.texto,
    this.nivel = 0,
    required this.toca,
    this.repasos = 0,
    this.fallos = 0,
    required this.empezada,
  });

  /// null: todavía no está en la base (frase nueva del curso).
  final String? id;

  /// null: la escribió él.
  final String? clave;
  final String es;
  final String texto;
  final int nivel;
  final DateTime toca;
  final int repasos;
  final int fallos;
  final DateTime empezada;

  bool get esNueva => repasos == 0;
  bool get esSuya => clave == null;

  /// Ya aguantó más de una semana sin verla.
  bool get aprendida => nivel >= 4;

  /// Para no confundirla con otra dentro de la sesión.
  String get llave => clave ?? id ?? '$es|$texto';

  /// null si la fila es de una frase del curso que esta versión no conoce.
  static Tarjeta? desdeFila(Map<String, dynamic> j) {
    final clave = j['clave'] as String?;
    final curso = clave == null ? null : kFrasePorClave[clave];
    if (clave != null && curso == null) return null;
    final empezada = diaDesdeIso(j['empezada']) ?? DateTime.utc(2026);
    return Tarjeta(
      id: j['id'] as String?,
      clave: clave,
      es: curso?.es ?? (j['es'] as String? ?? ''),
      texto: curso?.en ?? (j['texto'] as String? ?? ''),
      nivel: (j['nivel'] as num?)?.toInt() ?? 0,
      toca: diaDesdeIso(j['toca']) ?? empezada,
      repasos: (j['repasos'] as num?)?.toInt() ?? 0,
      fallos: (j['fallos'] as num?)?.toInt() ?? 0,
      empezada: empezada,
    );
  }

  /// Lo que se guarda tras responder.
  Map<String, dynamic> get cambios => {
    'nivel': nivel,
    'toca': diaIso(toca),
    'repasos': repasos,
    'fallos': fallos,
  };
}

/// La frase después de responder.
Tarjeta responder(Tarjeta t, Respuesta r, DateTime hoy) {
  final nivel = switch (r) {
    Respuesta.noMeSalio => 0,
    Respuesta.meCosto => t.nivel,
    Respuesta.meSalio => math.min(t.nivel + 1, kEsperaPorNivel.length - 1),
  };
  return _con(t, nivel, hoy, falla: r == Respuesta.noMeSalio);
}

/// "Ya me la sé": no vuelve hasta dentro de un mes.
Tarjeta yaMeLaSe(Tarjeta t, DateTime hoy) => _con(t, 5, hoy);

Tarjeta _con(Tarjeta t, int nivel, DateTime hoy, {bool falla = false}) {
  final d = soloDiaMeta(hoy);
  return Tarjeta(
    id: t.id,
    clave: t.clave,
    es: t.es,
    texto: t.texto,
    nivel: nivel,
    toca: DateTime.utc(d.year, d.month, d.day + kEsperaPorNivel[nivel]),
    repasos: t.repasos + 1,
    fallos: t.fallos + (falla ? 1 : 0),
    empezada: t.empezada,
  );
}

/// Lo que toca hoy: primero lo que vence (lo más atrasado antes) y luego las
/// nuevas del día. Con muchos repasos pendientes no se agregan nuevas.
List<Tarjeta> sesionDeHoy(
  List<Tarjeta> mias,
  DateTime hoy, {
  int nuevasPorDia = kNuevasPorDia,
}) {
  final dia = soloDiaMeta(hoy);
  final vencen = mias.where((t) => !t.esNueva && !t.toca.isAfter(dia)).toList()
    ..sort((a, b) {
      final c = a.toca.compareTo(b.toca);
      return c != 0 ? c : a.nivel.compareTo(b.nivel);
    });
  final repasos = vencen.take(kMaxRepasos).toList();
  if (vencen.length >= kMaxRepasos) return repasos;
  // Las suyas recién escritas van antes que las del curso y no gastan cupo.
  final suyas = mias.where((t) => t.esNueva).take(10);
  // Las que ya se sabía no gastan el cupo del día.
  final yaHoy = mias
      .where(
        (t) =>
            !t.esSuya &&
            !t.esNueva &&
            t.empezada == dia &&
            !(t.repasos == 1 && t.nivel == 5),
      )
      .length;
  final vistas = {for (final t in mias) ?t.clave};
  final delCurso = kFrasesIngles
      .where((f) => !vistas.contains(f.clave))
      .take(math.max(0, nuevasPorDia - yaHoy))
      .map(
        (f) => Tarjeta(
          clave: f.clave,
          es: f.es,
          texto: f.en,
          toca: dia,
          empezada: dia,
        ),
      );
  return [...repasos, ...suyas, ...delCurso];
}

/// Día del plan contando desde 1.
int diaDelPlan(DateTime inicio, DateTime hoy) =>
    soloDiaMeta(hoy).difference(soloDiaMeta(inicio)).inDays + 1;

/// Minutos que toma, redondeado: medio minuto por frase, más repetirlas.
int minutosDe(int frases) => math.max(1, (frases * 0.6).ceil());

// ── escuchar ──────────────────────────────────────────────────────────────

/// Qué hacer con algo según cuánto entendió.
String consejoEscucha(int? entendi) => switch (entendi) {
  null => 'Escúchalo y marca cuánto entendiste.',
  < 50 =>
    'Todavía es muy difícil. Busca uno más fácil y vuelve en unas semanas.',
  <= 85 =>
    'Es tu nivel. Escúchalo 2 o 3 veces: la historia, las palabras y repitiendo.',
  _ => 'Ya lo dominas. Pasa a algo un poco más difícil.',
};
