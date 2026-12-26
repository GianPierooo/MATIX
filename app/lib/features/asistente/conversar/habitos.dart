/// Lo que Matix aprende de tus respuestas, con cuentas simples: cuánto te
/// toma cada tipo de asunto, a qué hora los pones, qué preguntas saltas. No
/// guarda lo que dijiste, solo el dato contado, y todo se puede borrar.
/// Aprender cambia lo que ofrece y lo que pregunta, nunca lo que guarda. Puro.
library;

import '../../../core/comandos/fechas_es.dart' show normFecha;
import '../../tareas/domain/tarea.dart';
import 'asunto.dart';
import 'respuestas.dart';

/// Una respuesta contada. Ver `0124_asistente_habitos.sql`.
class Habito {
  const Habito({
    required this.id,
    required this.asunto,
    required this.que,
    required this.como,
    required this.creado,
    this.valor,
    this.tareaId,
  });

  final String id;
  final Asunto asunto;

  /// La pregunta (`cuando`, `duracion`...), 'dia', 'franja', 'minutos' (lo que
  /// de verdad tomó), 'categoria' o 'seguimiento'.
  final String que;

  /// 'dato', 'no_se', 'salto', 'corte', 'no_entendi'; en seguimiento, cómo le
  /// fue.
  final String como;
  final String? valor;
  final String? tareaId;
  final DateTime creado;

  factory Habito.fromJson(Map<String, dynamic> j) => Habito(
    id: j['id'] as String,
    asunto: Asunto.de(j['asunto'] as String?),
    que: j['que'] as String,
    como: j['como'] as String,
    valor: j['valor'] as String?,
    tareaId: j['tarea_id'] as String?,
    creado: DateTime.parse(j['creado_en'] as String).toUtc(),
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'asunto': asunto.name,
    'que': que,
    'como': como,
    'valor': valor,
    'tarea_id': tareaId,
    'creado_en': creado.toUtc().toIso8601String(),
  };
}

/// Una cosa aprendida, como se cuenta en "Lo que Matix aprendió".
class Aprendido {
  const Aprendido(
    this.texto,
    this.detalle, {
    required this.seguro,
    required this.filas,
    this.olvidarCategoria,
  });
  final String texto;
  final String detalle;

  /// false: todavía está mirando.
  final bool seguro;

  /// Las filas que se borran al tocar Olvidar.
  final List<Habito> filas;

  /// Las categorías se cuentan de tus tareas: olvidar anota desde cuándo.
  final Asunto? olvidarCategoria;
}

class Habitos {
  Habitos(Iterable<Habito> filas, DateTime ahora, {this.tareas = const []})
    : _desde = ahora.toUtc().subtract(ventana),
      filas = [
        for (final f in filas)
          if (f.creado.isAfter(ahora.toUtc().subtract(ventana))) f,
      ]..sort((a, b) => b.creado.compareTo(a.creado));

  static const ventana = Duration(days: 90);
  static const minDuracion = 5;
  static const iguales = 4;
  static const deUltimas = 5;
  static const saltos = 3;
  static const minCategoria = 5;

  final DateTime _desde;

  /// La más nueva primero.
  final List<Habito> filas;
  final List<Tarea> tareas;

  Iterable<Habito> _de(Asunto a, String que) =>
      filas.where((f) => f.asunto == a && f.que == que);

  // ── Cuánto toma ──────────────────────────────────────────────────────────

  List<Habito> _duraciones(Asunto a) => [
    for (final f in filas)
      if (f.asunto == a &&
          (f.que == 'minutos' || f.que == 'duracion') &&
          f.como == 'dato' &&
          int.tryParse(f.valor ?? '') != null)
        f,
  ];

  static int _medio(List<Habito> l) {
    final xs = [for (final f in l) int.parse(f.valor!)]..sort();
    final m = xs.length.isOdd
        ? xs[xs.length ~/ 2]
        : (xs[xs.length ~/ 2 - 1] + xs[xs.length ~/ 2]) ~/ 2;
    return ((m + 2) ~/ 5) * 5;
  }

  /// Los minutos del medio cuando ya hay suficientes, o null.
  int? duracion(Asunto a) {
    final l = _duraciones(a);
    return l.length < minDuracion ? null : _medio(l);
  }

  // ── Lo de siempre ────────────────────────────────────────────────────────

  String? _usual(Asunto a, String que) {
    final l = _de(
      a,
      que,
    ).where((f) => f.como == 'dato').take(deUltimas).toList();
    if (l.length < iguales) return null;
    final n = <String, int>{};
    for (final f in l) {
      if (f.valor != null) n[f.valor!] = (n[f.valor!] ?? 0) + 1;
    }
    for (final e in n.entries) {
      if (e.value >= iguales) return e.key;
    }
    return null;
  }

  /// 'mañana', 'tarde' o 'noche' si casi siempre los pone ahí.
  String? franja(Asunto a) => _usual(a, 'franja');

  /// La última hora que dijo cuando algo era "temprano": (hora, minuto).
  (int, int)? get temprano => _hora(_horasDe('temprano'));

  /// La misma, si las dos últimas veces dijo la misma: ya no hace falta
  /// preguntar.
  (int, int)? get tempranoFijo => _fija(_horasDe('temprano'));

  /// La última hora que dijo para [a] en esa parte del día, y la que repitió.
  (int, int)? hora(Asunto a, String franja) =>
      _hora(_horasDe(queHora(franja), a));
  (int, int)? horaFija(Asunto a, String franja) =>
      _fija(_horasDe(queHora(franja), a));

  static String queHora(String franja) => 'hora_${normFecha(franja)}';

  List<Habito> _horasDe(String que, [Asunto? a]) => [
    for (final f in filas)
      if (f.que == que && (a == null || f.asunto == a) && f.valor != null) f,
  ];

  static (int, int)? _hora(List<Habito> l) {
    final v = l.firstOrNull?.valor?.split(':');
    if (v == null || v.length != 2) return null;
    final h = int.tryParse(v[0]), m = int.tryParse(v[1]);
    return h == null || m == null ? null : (h, m);
  }

  static (int, int)? _fija(List<Habito> l) =>
      l.length >= 2 && l[0].valor == l[1].valor ? _hora(l) : null;

  // ── Preguntas que salta ──────────────────────────────────────────────────

  bool seSalta(Asunto a, Pregunta p) {
    final l = _de(a, p.name).take(saltos).toList();
    return l.length == saltos &&
        l.every((f) => f.como == 'salto' || f.como == 'corte');
  }

  // ── Categoría ────────────────────────────────────────────────────────────

  /// (id de la categoría, cuántas, de cuántas) o null.
  ({String id, int cuantas, int total})? categoria(Asunto a) {
    final olvido = _de(
      a,
      'categoria',
    ).where((f) => f.como == 'olvidado').map((f) => f.creado).firstOrNull;
    final n = <String, int>{};
    var total = 0;
    for (final t in tareas) {
      final c = t.categoriaId;
      if (c == null ||
          t.creadaEn.isBefore(_desde) ||
          olvido != null && t.creadaEn.isBefore(olvido) ||
          asuntoDe(t.titulo) != a) {
        continue;
      }
      n[c] = (n[c] ?? 0) + 1;
      total++;
    }
    if (total < minCategoria) return null;
    final mejor = n.entries.reduce((x, y) => x.value >= y.value ? x : y);
    return mejor.value * 5 < total * 4
        ? null
        : (id: mejor.key, cuantas: mejor.value, total: total);
  }

  // ── Para verlo ───────────────────────────────────────────────────────────

  List<Aprendido> lista({Map<String, String> categorias = const {}}) {
    final out = <Aprendido>[];
    final t = temprano;
    if (t != null) {
      out.add(
        Aprendido(
          'Temprano, para ti, es a las ${t.$1}:${t.$2.toString().padLeft(2, '0')}',
          tempranoFijo == null
              ? 'Te la ofrezco primero cuando dices «temprano»'
              : 'La pongo sola cuando dices «temprano»',
          seguro: true,
          filas: filas.where((f) => f.que == 'temprano').toList(),
        ),
      );
    }
    for (final a in Asunto.values) {
      final d = _duraciones(a);
      if (d.length >= 2) {
        final seguro = d.length >= minDuracion;
        final reales = d.where((f) => f.que == 'minutos').length;
        out.add(
          Aprendido(
            'Tus ${a.plural} te toman más o menos ${duracionDicha(_medio(d))}',
            seguro
                ? reales > 0
                      ? 'Lo saqué de ${d.length} veces, $reales medidas al terminar'
                      : 'Lo saqué de ${d.length} respuestas tuyas'
                : 'Van ${d.length} de $minDuracion para estar seguro',
            seguro: seguro,
            filas: d,
          ),
        );
      }
      final fr = franja(a);
      if (fr != null) {
        out.add(
          Aprendido(
            'Tus ${a.plural} van en la $fr',
            'Casi siempre, en tus últimas $deUltimas respuestas',
            seguro: true,
            filas: _de(a, 'franja').toList(),
          ),
        );
      }
      for (final x in const ['mañana', 'tarde', 'noche']) {
        final k = horaFija(a, x);
        if (k == null) continue;
        out.add(
          Aprendido(
            'En la $x, tus ${a.plural} van a las ${k.$1}:${k.$2.toString().padLeft(2, '0')}',
            'La pongo sola cuando dices «en la $x»',
            seguro: true,
            filas: _de(a, queHora(x)).toList(),
          ),
        );
      }
      for (final p in Pregunta.values) {
        if (!seSalta(a, p)) continue;
        out.add(
          Aprendido(
            'En ${a.plural} ya no te pregunto ${_enPalabras(p)}',
            'La saltaste $saltos veces seguidas. Si lo olvido, vuelvo a preguntar',
            seguro: true,
            filas: _de(a, p.name).toList(),
          ),
        );
      }
      final c = categoria(a);
      final nombre = c == null ? null : categorias[c.id];
      if (c != null && nombre != null) {
        out.add(
          Aprendido(
            'Tus ${a.plural} suelen ir en $nombre',
            '${c.cuantas} de ${c.total} tareas. Te lo ofrezco, no la pongo sola',
            seguro: true,
            filas: const [],
            olvidarCategoria: a,
          ),
        );
      }
    }
    return out..sort((x, y) => (x.seguro ? 0 : 1) - (y.seguro ? 0 : 1));
  }

  static String _enPalabras(Pregunta p) => switch (p) {
    Pregunta.cuando || Pregunta.cita => 'qué día',
    Pregunta.limite => 'para cuándo es',
    Pregunta.hora => 'a qué hora',
    Pregunta.mitad => 'si es de mañana o de noche',
    Pregunta.papeles => 'si tienes todo lo que piden',
    Pregunta.duracion => 'cuánto te toma',
    Pregunta.hueco => 'si te separo un rato',
    Pregunta.pasos || Pregunta.paso => 'por dónde empiezas',
    Pregunta.lugar => 'dónde es',
    Pregunta.tope => 'cuánto quieres gastar',
    Pregunta.repite => 'si toca cada mes',
    Pregunta.lista => 'si te armo la lista',
  };
}

/// "45 minutos", "1 hora", "hora y media", "2 horas".
String duracionDicha(int min) {
  if (min < 60) return '$min minutos';
  if (min == 90) return 'hora y media';
  final h = min ~/ 60, m = min % 60;
  final base = h == 1 ? '1 hora' : '$h horas';
  return m == 0 ? base : '$base y $m minutos';
}

/// La franja de una hora de pared.
String franjaDe(DateTime pared) => pared.hour < 12
    ? 'mañana'
    : pared.hour < 19
    ? 'tarde'
    : 'noche';

/// ¿Son la misma palabra sin importar tildes?
bool mismaPalabra(String a, String b) =>
    normFecha(a).trim() == normFecha(b).trim();
