// Mide pagos por hacer, deudas con fecha y metas: tipo, monto, día, cada
// cuánto, quién y de qué. Una frase vale solo si TODO calza.
import 'dart:convert';
import 'dart:io';

import 'package:matix/core/comandos/fechas_es.dart' show normFecha;
import 'package:matix/features/asistente/entender/entender.dart';
import 'package:matix/features/asistente/entender/plata_y_metas.dart';
import 'package:matix/features/finanzas/domain/deudas.dart';
import 'package:matix/features/finanzas/domain/planificacion.dart';

final ahoraPlata = DateTime.utc(2026, 12, 17, 10);

String _iso(DateTime? d) =>
    d == null ? 'null' : d.toIso8601String().substring(0, 10);

/// {tipo, monto, fecha, repite, sentido, persona, texto} de una cosa.
Map<String, Object?> leida(Cosa c) {
  var tipo = c.tipo.name;
  String? repite;
  var fecha = _iso(c.dia);
  String? sentido;
  var persona = '';
  var monto = c.monto;
  if (c.tipo == TipoCosa.meta) {
    tipo = c.meta?.clase == ClaseMeta.ahorro ? 'meta_ahorro' : 'meta';
  } else if (c.tipo == TipoCosa.pago) {
    final r = c.pago?.repite;
    repite = switch (r?.frecuencia) {
      null || Frecuencia.unica => null,
      Frecuencia.semanal => r!.cada == 2 ? 'quincenal' : 'semanal',
      Frecuencia.mensual => 'mensual',
      Frecuencia.anual => 'anual',
    };
  } else if (c.tipo == TipoCosa.deuda) {
    final o = detectarDeuda(c.texto);
    fecha = _iso(o?.vence(ahoraPlata));
    sentido = o?.direccion?.api;
    persona = o?.persona ?? '';
    monto = o?.dolares ?? o?.monto;
  }
  return {
    'tipo': tipo,
    'monto': monto,
    'fecha': fecha,
    'repite': repite,
    'sentido': sentido,
    'persona': persona,
    'texto': normFecha('${c.titulo} ${c.texto}'),
  };
}

List<String> _malos(Map<String, dynamic> e, Map<String, Object?> o) {
  final tipo = e['tipo'] as String;
  final malos = <String>[];
  void mira(String que, Object? espero, Object? hay) {
    if ('$espero' != '$hay') malos.add('$que: $hay en vez de $espero');
  }

  mira('tipo', tipo, o['tipo']);
  if (malos.isNotEmpty) return malos;
  if (tipo != 'pregunta' && tipo != 'tarea' && tipo != 'evento') {
    // "leer 20 páginas al día": el 20 va en el nombre del hábito.
    final n = (e['monto'] as num?)?.toDouble();
    if (!(tipo == 'meta' &&
        n != null &&
        (o['texto']! as String).contains(RegExp('\\b${n.round()}\\b')))) {
      mira('monto', n, o['monto']);
    }
  }
  // El banco solo anota el día de los pagos, las deudas y las metas.
  if ({'pago', 'deuda', 'meta', 'meta_ahorro'}.contains(tipo)) {
    mira('fecha', e['fecha'], o['fecha']);
  }
  if (tipo == 'pago') mira('repite', e['repite'], o['repite']);
  if (tipo == 'deuda') {
    mira('sentido', e['sentido'], o['sentido']);
    // "la señora Norma" es Norma.
    final p = clavePersona(e['persona'] as String);
    if (!clavePersona(o['persona']! as String).contains(p)) {
      malos.add('persona: ${o['persona']} en vez de $p');
    }
  }
  final clave = e['clave'] as String?;
  if (clave != null && !(o['texto']! as String).contains(normFecha(clave))) {
    malos.add('falta «$clave»');
  }
  return malos;
}

({double pct, String resumen, List<String> fallas}) medirPlata(String ruta) {
  final crudo = jsonDecode(File(ruta).readAsStringSync());
  final fs = (crudo is List ? crudo : crudo['frases'] as List)
      .cast<Map<String, dynamic>>();
  final fallas = <String>[];
  final por = <String, (int, int)>{};
  var bien = 0, dudas = 0;
  for (final f in fs) {
    final cs = entender(f['frase'] as String, ahoraPlata);
    if (cs.any((c) => c.meta?.duda ?? false)) dudas++;
    // `tambien`: otros tipos que también valen para esa frase.
    final valen = ((f['tambien'] as List?) ?? const []).cast<String>();
    final malos = <String>[];
    if (cs.length != 1) {
      malos.add('${cs.length} cosas: $cs');
    } else {
      final l = leida(cs.single);
      malos.addAll(_malos({...f, if (valen.contains(l['tipo'])) 'tipo': l['tipo']}, l));
    }
    final ok = malos.isEmpty;
    if (ok) {
      bien++;
    } else {
      fallas.add('${f['frase']} -> ${malos.join('; ')}');
    }
    final (a, b) = por[f['tipo']] ?? (0, 0);
    por[f['tipo'] as String] = (a + (ok ? 1 : 0), b + 1);
  }
  return (
    pct: 100 * bien / fs.length,
    resumen:
        '${(100 * bien / fs.length).toStringAsFixed(1)} % ($bien de ${fs.length}), '
        '$dudas preguntan meta o tarea. '
        '${por.entries.map((e) => '${e.key} ${e.value.$1}/${e.value.$2}').join(', ')}',
    fallas: fallas,
  );
}
