// Medidor del banco de frases habladas (docs/fixtures/voz_es.json y su parte
// reservada). Una frase vale solo si TODAS sus cosas salen bien (tipo,
// palabras clave, día, hora, monto) y no sobra ninguna.
import 'dart:convert';
import 'dart:io';

import 'package:matix/core/comandos/fechas_es.dart' show normFecha;
import 'package:matix/features/asistente/entender/entender.dart';

class Esperada {
  Esperada(Map<String, dynamic> j)
    : tipos = (j['tipo'] as String).split('|'),
      clave = switch (j['clave']) {
        final String s => s.split(' '),
        final List l => l.cast<String>(),
        _ => const [],
      },
      dias = (j['dia'] as String?)?.split('|'),
      horas = (j['hora'] as String?)?.split('|'),
      monto = (j['monto'] as num?)?.toDouble(),
      repite = j['repite'] == true;
  final List<String> tipos;
  final List<String> clave;
  final List<String>? dias;
  final List<String>? horas;
  final double? monto;
  final bool repite;
}

class Obtenida {
  const Obtenida(
    this.tipo,
    this.texto, {
    this.inicio,
    this.conHora = false,
    this.monto,
    this.repite = false,
    this.sinGuardar = false,
  });
  final String tipo;
  final String texto;

  /// Se entendió qué es pero falta un dato y se pregunta: no hay día que ver.
  final bool sinGuardar;
  final DateTime? inicio;
  final bool conHora;
  final double? monto;
  final bool repite;

  String? get dia => inicio?.toIso8601String().substring(0, 10);
  String? get hora =>
      conHora ? inicio?.toIso8601String().substring(11, 16) : null;

  @override
  String toString() =>
      '$tipo "$texto" ${dia ?? '-'} ${hora ?? '-'} ${monto ?? '-'}'
      '${repite ? ' repite' : ''}';
}

/// Por qué [o] no es [e]; null = calza.
String? diferencia(Esperada e, Obtenida o) {
  // «Pagar X cada mes» era una tarea; ahora es un pago por hacer de Plata.
  if (!(o.tipo == 'pago' && e.tipos.any(const {'tarea', 'evento'}.contains)) &&
      !e.tipos.contains(o.tipo)) {
    return 'tipo';
  }
  final n = normFecha(o.texto);
  if (e.clave.any((c) => !n.contains(normFecha(c)))) return 'texto';
  if (const {'pregunta', 'orden', 'charla', 'apunte'}.contains(o.tipo)) {
    return null;
  }
  // Un pago al que le falta el monto igual tiene que saber su día, salvo
  // que no lo diga ("cada quincena"): también se pregunta.
  if (o.sinGuardar && (o.tipo != 'pago' || o.dia == null)) return null;
  // Sin día dicho se acepta que quede sin fecha o para hoy.
  if (e.dias == null) {
    if (o.dia != null && o.dia != '2026-12-17') return 'dia de mas';
  } else if (!e.dias!.contains(o.dia ?? 'null')) {
    return 'dia';
  }
  if (e.horas != null && !e.horas!.contains(o.hora ?? 'null')) return 'hora';
  if (e.monto != null &&
      (o.monto == null || (o.monto! - e.monto!).abs() > .005)) {
    return 'monto';
  }
  if (e.repite && !o.repite) return 'repite';
  return null;
}

/// null = la frase salió perfecta; si no, qué falló.
String? evaluar(List<Esperada> es, List<Obtenida> os) {
  // Una palabra amable de más ("Te leo") no guarda nada: no es una falla.
  final charla = es.any((e) => e.tipos.contains('charla'));
  final libres = [
    for (final o in os)
      if (charla || o.tipo != 'charla') o,
  ];
  final faltan = <String>[];
  for (final e in es) {
    final i = libres.indexWhere((o) => diferencia(e, o) == null);
    if (i >= 0) {
      libres.removeAt(i);
    } else {
      final j = libres.indexWhere((o) => e.tipos.contains(o.tipo));
      faltan.add(
        'falta ${e.tipos.join('|')} ${e.clave.join(' ')} '
        '${e.dias?.join('|') ?? '-'} ${e.horas?.join('|') ?? '-'} '
        '${e.monto ?? '-'}'
        '${j < 0 ? '' : ' (${diferencia(e, libres[j])})'}',
      );
    }
  }
  if (faltan.isEmpty && libres.isEmpty) return null;
  return [...faltan, for (final o in libres) 'sobra $o'].join('; ');
}

class FraseBanco {
  FraseBanco(Map<String, dynamic> j)
    : area = j['area'] as String,
      frase = j['frase'] as String,
      cosas = [
        for (final c in j['cosas'] as List) Esperada(c as Map<String, dynamic>),
      ];
  final String area;
  final String frase;
  final List<Esperada> cosas;
}

List<FraseBanco> leerBanco(String nombre) {
  final j =
      jsonDecode(File('../docs/fixtures/$nombre.json').readAsStringSync())
          as Map<String, dynamic>;
  return [
    for (final f in j['frases'] as List) FraseBanco(f as Map<String, dynamic>),
  ];
}

class Medicion {
  final bien = <String, int>{};
  final total = <String, int>{};
  final fallas = <String>[];

  void sumar(FraseBanco f, String? falla, [Object? obtenido]) {
    total[f.area] = (total[f.area] ?? 0) + 1;
    if (falla == null) {
      bien[f.area] = (bien[f.area] ?? 0) + 1;
    } else {
      fallas.add('[${f.area}] ${f.frase}\n     $falla\n     -> $obtenido');
    }
  }

  int get nBien => bien.values.fold(0, (a, b) => a + b);
  int get nTotal => total.values.fold(0, (a, b) => a + b);
  double get pct => 100 * nBien / nTotal;

  String get resumen => [
    'TOTAL $nBien/$nTotal = ${pct.toStringAsFixed(1)} %',
    for (final a in total.keys)
      '  $a: ${bien[a] ?? 0}/${total[a]} = '
          '${(100 * (bien[a] ?? 0) / total[a]!).toStringAsFixed(0)} %',
  ].join('\n');
}

/// Una [Cosa] del motor nuevo, en el idioma del medidor.
Obtenida obtenidaDe(Cosa c) => Obtenida(
  c.tipo.name,
  // En plata y comida la nota sale del trozo entero.
  c.tipo.esPasado || !const {TipoCosa.tarea, TipoCosa.evento}.contains(c.tipo)
      ? c.texto
      : c.titulo,
  inicio: c.inicio,
  conHora: c.conHora,
  monto: c.monto,
  repite: c.recurrencia != null,
);
