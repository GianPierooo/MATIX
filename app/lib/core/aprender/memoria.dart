/// Lo único que Matix guarda al aprender: tus decisiones (sí, no, corregir,
/// olvidar, pausar) y cuándo te habló por última vez. Vive en el teléfono.
/// Inmutable y puro; quien la guarda es `aprender_providers.dart`.
library;

import 'dart:convert';

import 'motor.dart';

typedef Fijado = ({String valor, DateTime desde});

/// La frase de la semana: la que se mostró, cuándo y si ya respondiste.
typedef FraseVista = ({String clave, DateTime vista, bool respondida});

class Memoria {
  const Memoria({
    this.senales = const [],
    this.olvidados = const {},
    this.fijados = const {},
    this.pausadas = const {},
    this.pausaTotal = false,
    this.olvidoTotal,
    this.frase,
  });

  /// Solo confirmados y deshechos; los hechos salen de cada área.
  final List<Senal> senales;
  final Map<String, DateTime> olvidados;
  final Map<String, Fijado> fijados;
  final Set<AreaAprender> pausadas;
  final bool pausaTotal;
  final DateTime? olvidoTotal;
  final FraseVista? frase;

  static const maxSenales = 300;
  static const maxFijados = 200;
  static const _guarda = Duration(days: 180);

  bool estaPausada(AreaAprender a) => pausaTotal || pausadas.contains(a);

  DateTime? olvidadoDesde(Tema t) {
    final uno = olvidados[t.clave], todo = olvidoTotal;
    if (uno == null) return todo;
    if (todo == null) return uno;
    return uno.isAfter(todo) ? uno : todo;
  }

  Fijado? fijado(Tema t) => fijados[t.clave];

  Memoria _con({
    List<Senal>? senales,
    Map<String, DateTime>? olvidados,
    Map<String, Fijado>? fijados,
    Set<AreaAprender>? pausadas,
    bool? pausaTotal,
    DateTime? olvidoTotal,
    FraseVista? frase,
  }) => Memoria(
    senales: senales ?? this.senales,
    olvidados: olvidados ?? this.olvidados,
    fijados: fijados ?? this.fijados,
    pausadas: pausadas ?? this.pausadas,
    pausaTotal: pausaTotal ?? this.pausaTotal,
    olvidoTotal: olvidoTotal ?? this.olvidoTotal,
    frase: frase ?? this.frase,
  );

  /// Dijiste que sí ([Gesto.confirmado]) o lo cambiaste ([Gesto.deshecho]).
  /// En pausa no anota nada.
  Memoria anotar(Tema t, String valor, Gesto gesto, DateTime ahora) {
    if (gesto == Gesto.hecho || estaPausada(t.area)) return this;
    final l = [
      for (final s in senales)
        if (ahora.difference(s.anotada) < _guarda) s,
      Senal(t, valor, ahora, gesto: gesto),
    ];
    return _con(
      senales: l.length > maxSenales ? l.sublist(l.length - maxSenales) : l,
    );
  }

  /// Vuelve a empezar con [t]: lo anterior a ahora deja de contar.
  Memoria olvidar(Tema t, DateTime ahora) => _con(
    senales: [
      for (final s in senales)
        if (s.tema != t) s,
    ],
    fijados: {...fijados}..remove(t.clave),
    olvidados: {
      // Pasada la ventana, la evidencia vieja ya no cuenta sola.
      for (final e in olvidados.entries)
        if (ahora.difference(e.value) < _guarda) e.key: e.value,
      t.clave: ahora,
    },
  );

  /// Borra todo lo aprendido. Las pausas se quedan: son un ajuste tuyo.
  Memoria olvidarTodo(DateTime ahora) => Memoria(
    pausadas: pausadas,
    pausaTotal: pausaTotal,
    olvidoTotal: ahora,
    frase: frase == null
        ? null
        : (clave: '', vista: frase!.vista, respondida: true),
  );

  Memoria corregir(Tema t, String valor, DateTime ahora) {
    final m = {...fijados}..remove(t.clave);
    while (m.length >= maxFijados) {
      m.remove(m.keys.first);
    }
    return _con(fijados: {...m, t.clave: (valor: valor, desde: ahora)});
  }

  Memoria pausar(AreaAprender a, bool si) =>
      _con(pausadas: si ? {...pausadas, a} : ({...pausadas}..remove(a)));

  Memoria pausarTodo(bool si) => _con(pausaTotal: si);

  Memoria verFrase(String clave, DateTime ahora) =>
      _con(frase: (clave: clave, vista: ahora, respondida: false));

  Memoria responderFrase() => frase == null
      ? this
      : _con(
          frase: (clave: frase!.clave, vista: frase!.vista, respondida: true),
        );

  // ── Guardar ──────────────────────────────────────────────────────────────

  String aTexto() => jsonEncode({
    'senales': [
      for (final s in senales)
        {
          't': s.tema.clave,
          'v': s.valor,
          'g': s.gesto.name,
          'en': s.anotada.toUtc().toIso8601String(),
        },
    ],
    'olvidados': {
      for (final e in olvidados.entries)
        e.key: e.value.toUtc().toIso8601String(),
    },
    'fijados': {
      for (final e in fijados.entries)
        e.key: {
          'v': e.value.valor,
          'en': e.value.desde.toUtc().toIso8601String(),
        },
    },
    'pausadas': [for (final a in pausadas) a.name],
    'pausa': pausaTotal,
    'olvido': olvidoTotal?.toUtc().toIso8601String(),
    if (frase != null)
      'frase': {
        'c': frase!.clave,
        'en': frase!.vista.toUtc().toIso8601String(),
        'r': frase!.respondida,
      },
  });

  /// Si el texto está dañado, empieza de cero: nunca rompe la pantalla.
  static Memoria deTexto(String? s) {
    if (s == null || s.isEmpty) return const Memoria();
    try {
      final j = jsonDecode(s) as Map<String, dynamic>;
      DateTime f(Object? x) => DateTime.parse(x! as String);
      return Memoria(
        senales: [
          for (final x in (j['senales'] as List? ?? const []))
            if (_tema(x['t'] as String) case final t?)
              Senal(
                t,
                x['v'] as String,
                f(x['en']),
                gesto: Gesto.values.byName(x['g'] as String),
              ),
        ],
        olvidados: {
          for (final e in (j['olvidados'] as Map? ?? const {}).entries)
            e.key as String: f(e.value),
        },
        fijados: {
          for (final e in (j['fijados'] as Map? ?? const {}).entries)
            e.key as String: (
              valor: e.value['v'] as String,
              desde: f(e.value['en']),
            ),
        },
        pausadas: {
          for (final n in (j['pausadas'] as List? ?? const []))
            ...AreaAprender.values.where((a) => a.name == n),
        },
        pausaTotal: j['pausa'] as bool? ?? false,
        olvidoTotal: j['olvido'] == null ? null : f(j['olvido']),
        frase: j['frase'] == null
            ? null
            : (
                clave: j['frase']['c'] as String,
                vista: f(j['frase']['en']),
                respondida: j['frase']['r'] as bool? ?? false,
              ),
      );
    } catch (_) {
      return const Memoria();
    }
  }

  static Tema? _tema(String clave) {
    final p = clave.split('|');
    if (p.length < 3) return null;
    final a = AreaAprender.values.where((a) => a.name == p[0]).firstOrNull;
    return a == null ? null : Tema(a, p[1], p.sublist(2).join('|'));
  }
}
