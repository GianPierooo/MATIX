/// Una [Cosa] entendida, para guardarla en el teléfono mientras espera que la
/// confirmes. Las fechas van ya resueltas: "mañana" sigue siendo ese día
/// aunque se abra después.
library;

import '../../../core/comandos/fechas_ampliadas.dart';
import '../../finanzas/domain/deudas.dart' show OrdenDeuda;
import '../../finanzas/domain/planificacion.dart' show Frecuencia;
import 'cosa.dart';
import 'momentos.dart';
import 'plata_y_metas.dart';

DateTime? _fecha(Object? s) => s == null ? null : DateTime.parse(s as String);
double? _num(Object? n) => (n as num?)?.toDouble();

Map<String, dynamic> cosaAJson(Cosa c) {
  final p = c.pago, m = c.meta, r = c.recurrencia, mo = c.momento;
  return {
    'tipo': c.tipo.name,
    'texto': c.texto,
    'titulo': c.titulo,
    'inicio': c.inicio?.toIso8601String(),
    'conHora': c.conHora,
    'fin': c.fin?.toIso8601String(),
    'alternativa': c.alternativa?.toIso8601String(),
    'monto': c.monto,
    'heredado': c.heredado,
    'segura': c.segura,
    'anual': c.anual,
    'noVa': c.noVa,
    'franja': c.franja,
    'noAntes': c.noAntes?.toIso8601String(),
    'dudaHora': c.dudaHora,
    if (mo != null)
      'momento': {
        'patron': mo.momento.patron,
        'dicho': mo.dicho,
        'sinDia': mo.sinDia,
      },
    if (r != null)
      'recurrencia': {
        'frecuencia': r.frecuencia.name,
        'intervalo': r.intervalo,
        'dias': r.diasSemana.toList(),
        'diaMes': r.diaMes,
        'quincena': r.quincena,
      },
    if (p != null)
      'pago': {
        'nombre': p.nombre,
        'monto': p.monto,
        'dolares': p.dolares,
        'fecha': p.fecha?.toIso8601String(),
        'aPersona': p.aPersona,
        if (p.repite case final x?)
          'repite': {
            'frecuencia': x.frecuencia.name,
            'cada': x.cada,
            'dia': x.dia,
            'semana': x.semana,
          },
      },
    if (m != null)
      'meta': {
        'clase': m.clase.name,
        'titulo': m.titulo,
        'cantidad': m.cantidad,
        'unidad': m.unidad,
        'dolares': m.dolares,
        'limite': m.limite?.toIso8601String(),
        'veces': m.vecesSemana,
        'dias': m.dias,
        'duda': m.duda,
      },
    'deuda': c.deuda?.toJson(),
    if (c.reparto case final r?)
      'reparto': {
        'total': r.total,
        'personas': r.personas,
        'debo': r.debo,
        'conmigo': r.conmigo,
        'pagado': r.pagado,
        'entero': r.entero,
        'abono': r.abono,
        'cadaCual': r.cadaCual,
        'dolares': r.dolares,
        'acreedor': r.acreedor,
        'entre': r.entre,
        'gasto': r.gasto == null ? null : cosaAJson(r.gasto!),
        'nota': r.nota,
        'dia': r.dia,
        'plazo': r.plazo,
      },
  };
}

Cosa cosaDeJson(Map<String, dynamic> j) {
  final p = j['pago'] as Map<String, dynamic>?;
  final m = j['meta'] as Map<String, dynamic>?;
  final r = j['recurrencia'] as Map<String, dynamic>?;
  final mo = j['momento'] as Map<String, dynamic>?;
  final rp = p?['repite'] as Map<String, dynamic>?;
  final d = j['deuda'] as Map<String, dynamic>?;
  final momento = mo == null
      ? null
      : momentos.where((x) => x.patron == mo['patron']).firstOrNull;
  return Cosa(
    tipo: TipoCosa.values.byName(j['tipo'] as String),
    texto: j['texto'] as String,
    titulo: j['titulo'] as String,
    inicio: _fecha(j['inicio']),
    conHora: j['conHora'] == true,
    fin: _fecha(j['fin']),
    alternativa: _fecha(j['alternativa']),
    monto: _num(j['monto']),
    heredado: j['heredado'] == true,
    segura: j['segura'] != false,
    anual: j['anual'] == true,
    noVa: j['noVa'] as String?,
    franja: j['franja'] as String?,
    noAntes: _fecha(j['noAntes']),
    dudaHora: j['dudaHora'] == true,
    momento: momento == null
        ? null
        : MomentoDicho(
            momento,
            mo!['dicho'] as String,
            sinDia: mo['sinDia'] == true,
          ),
    recurrencia: r == null
        ? null
        : RecurrenciaLeida(
            FrecuenciaLeida.values.byName(r['frecuencia'] as String),
            intervalo: r['intervalo'] as int,
            diasSemana: (r['dias'] as List).cast<int>().toSet(),
            diaMes: r['diaMes'] as int?,
            quincena: r['quincena'] == true,
          ),
    pago: p == null
        ? null
        : PagoDicho(
            nombre: p['nombre'] as String,
            monto: _num(p['monto']),
            dolares: p['dolares'] == true,
            fecha: _fecha(p['fecha']),
            aPersona: p['aPersona'] == true,
            repite: rp == null
                ? null
                : RepitePago(
                    Frecuencia.values.byName(rp['frecuencia'] as String),
                    cada: rp['cada'] as int,
                    dia: rp['dia'] as int?,
                    semana: rp['semana'] as int?,
                  ),
          ),
    meta: m == null
        ? null
        : MetaDicha(
            clase: ClaseMeta.values.byName(m['clase'] as String),
            titulo: m['titulo'] as String,
            cantidad: _num(m['cantidad']),
            unidad: m['unidad'] as String?,
            dolares: m['dolares'] == true,
            limite: _fecha(m['limite']),
            vecesSemana: m['veces'] as int?,
            dias: (m['dias'] as List).cast<int>(),
            duda: m['duda'] == true,
          ),
    deuda: d == null ? null : OrdenDeuda.fromJson(d),
    reparto: switch (j['reparto']) {
      final Map<String, dynamic> r => Reparto(
        total: _num(r['total'])!,
        personas: (r['personas'] as List).cast<String>(),
        debo: r['debo'] == true,
        conmigo: r['conmigo'] == true,
        pagado: r['pagado'] == true,
        entero: r['entero'] == true,
        abono: r['abono'] == true,
        cadaCual: r['cadaCual'] == true,
        dolares: r['dolares'] == true,
        acreedor: r['acreedor'] as String,
        entre: r['entre'] as int?,
        gasto: r['gasto'] == null
            ? null
            : cosaDeJson(r['gasto'] as Map<String, dynamic>),
        nota: r['nota'] as String,
        dia: r['dia'] as String?,
        plazo: r['plazo'] as String?,
      ),
      _ => null,
    },
  );
}
