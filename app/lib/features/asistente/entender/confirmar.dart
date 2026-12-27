/// Qué se muestra en una tarjeta ANTES de guardar y cómo se lee. Un pago, una
/// deuda o una meta mal entendidos cuestan plata: se ven primero.
library;

import '../../../core/comandos/fechas_es.dart' show normFecha;
import '../../../core/comandos/plazo_dicho.dart' show plazoDicho;
import '../../finanzas/domain/deudas.dart';
import '../../finanzas/domain/planificacion.dart' show Frecuencia;
import '../../finanzas/presentation/formato_finanzas.dart' show montoMoneda, montoSoles;
import '../../finanzas/domain/moneda.dart' show Moneda;
import 'compartida.dart' show esNegocio;
import 'cosa.dart';
import 'guardar_cosas.dart';
import 'plata_dicha.dart' show todaviaNo;
import 'plata_y_metas.dart';

final _reDeuda = RegExp(
  r'\b(?:deb[oe]n?|debia[ns]?|debiendo|deudas?|adeud\w+|prest[aeo]\w*|fiad\w+|fio|devolv\w+|devuelv\w+|me\s+l[oa]s?\s+(?:paga|pagan|pagara|da|dan)|a\s+cuenta\s+de)\b',
);
final _rePorVenir = RegExp(
  r'\b(?:por\s+pagar|pagare|pagara|cobrare|falta\s+(?:pagar|cobrar)|cuando\s+(?:cobre|me\s+paguen)|vence[n]?|que\s+viene|proxim[oa])\b|(?<!\b(?:la|esta)\s)\bmanana\b',
);

/// ¿Un gasto o ingreso que suena a deuda, préstamo o algo por pagar?
bool suenaADeudaOFuturo(String dicho, DateTime ahora) {
  final n = normFecha(dicho);
  if (_reDeuda.hasMatch(n) || _rePorVenir.hasMatch(n) || todaviaNo(n)) {
    return true;
  }
  final hoy = DateTime.utc(ahora.year, ahora.month, ahora.day);
  final p = plazoDicho(dicho, hoy);
  if (p == null || !p.dia.isAfter(hoy)) return false;
  // El plazo es el día que va con "para": "el lunes gasté 90 en zapatillas
  // para mi hijo" ya pasó.
  return RegExp(r'\b(?:para|hasta|antes\s+de)\s+(?:(?:el|la|los|las|este|esta|fin\s+de)\s+)*$')
          .hasMatch(normFecha(dicho.substring(0, p.ini))) ||
      RegExp(r'^\s*(?:para|hasta|antes\s+de)\b')
          .hasMatch(normFecha(dicho.substring(p.ini)));
}

/// ¿Hay que verla en la tarjeta antes de guardarla?
bool pideTarjeta(Cosa c, LecturaCosa l, DateTime ahora) => switch (c.tipo) {
  // Ya lo tiene igual: no se guarda nada.
  TipoCosa.pago => l.fijo == null || l.cambiaMonto || l.cambiaFecha,
  TipoCosa.meta => true,
  TipoCosa.deuda => c.orden()?.accion != AccionDeuda.consulta,
  TipoCosa.gasto ||
  TipoCosa.ingreso ||
  TipoCosa.transferencia => l.abono || suenaADeudaOFuturo(c.texto, ahora),
  _ => false,
};

/// La cosa tal como se guardará si la confirma, con los días ya resueltos: la
/// tarjeta puede esperar hasta mañana.
Cosa paraTarjeta(Cosa dicha, LectorCosas lector, DatosAreas d) {
  final ahora = lector.ahora;
  final hoy = DateTime.utc(ahora.year, ahora.month, ahora.day);
  var c = lector.segunTusDeudas(dicha, d);
  if (!c.segura && c.inicio == null) {
    c = conTipo(c, TipoCosa.tarea, ahora).copyWith(segura: true);
  }
  if (c.reparto != null) return c;
  if (c.tipo == TipoCosa.deuda || lector.leer(c, d).abono) {
    final o = c.orden(d.tipoCambio);
    if (o == null || o.direccion == null || o.accion == AccionDeuda.consulta) {
      return c;
    }
    return c.copyWith(
      tipo: TipoCosa.deuda,
      deuda: o.corregida(
        direccion: o.direccion!,
        persona: o.persona,
        monto: o.monto,
        vence: o.vence(hoy),
        desde: o.fecha(hoy),
      ),
    );
  }
  return c.tipo.esPlata && c.inicio == null ? c.copyWith(inicio: hoy) : c;
}

/// Lo que se ve de una cosa en la tarjeta.
class LineaConfirmar {
  const LineaConfirmar(
    this.que, {
    this.monto,
    this.cuando,
    this.extra,
    this.falta,
  });

  /// "Tú le debes a Luis", "Internet".
  final String que;
  final String? monto;

  /// "para mañana, viernes 18 de diciembre", "sin día para pagar".
  final String? cuando;

  /// "el taxi", "cada mes".
  final String? extra;

  /// Lo que le falta para poder guardarse.
  final String? falta;

  /// Dicha de corrido, para leerla en voz alta.
  String get dicha => [
    for (final s in [que, monto, extra, cuando, falta])
      if (s != null && s.isNotEmpty) s,
  ].join(', ');
}

const _dias = [
  'lunes', 'martes', 'miércoles', 'jueves', 'viernes', 'sábado', 'domingo', //
];
const _meses = [
  'enero', 'febrero', 'marzo', 'abril', 'mayo', 'junio', 'julio', //
  'agosto', 'setiembre', 'octubre', 'noviembre', 'diciembre',
];

/// "mañana, viernes 18 de diciembre": con el día y la fecha se nota el error.
String fechaClara(DateTime f, DateTime hoy) {
  final dif = DateTime.utc(
    f.year,
    f.month,
    f.day,
  ).difference(DateTime.utc(hoy.year, hoy.month, hoy.day)).inDays;
  return '${switch (dif) {
        0 => 'hoy, ',
        1 => 'mañana, ',
        -1 => 'ayer, ',
        _ => 'el ',
      }}${_dias[f.weekday - 1]} ${f.day} de ${_meses[f.month - 1]}'
      '${f.year == hoy.year ? '' : ' de ${f.year}'}';
}

String _suelto(String s) =>
    RegExp(r'^(?:Mi|Mis|La|Las|Los|El)\s').hasMatch(s) ? _min(s) : s;

String _min(String s) =>
    s.isEmpty ? s : '${s[0].toLowerCase()}${s.substring(1)}';

/// Quién le debe a quién, sin que haya que pensarlo.
String sentidoDicho(OrdenDeuda o) {
  final debo = o.direccion == DireccionDeuda.debo;
  final varios =
      !esNegocio(o.persona) &&
      RegExp(
        r'^(?:los|las|mis|unos)\s|\sy\s',
      ).hasMatch(normFecha(o.persona));
  final quien = o.persona.isEmpty ? null : o.persona;
  final a = quien == null
      ? 'alguien'
      : RegExp(r'^(?:Mi|Mis|La|Las|Los|El)\s').hasMatch(quien)
      ? _min(quien)
      : quien;
  if (o.accion == AccionDeuda.abono) {
    return debo
        ? 'Tú le pagaste a $a lo que le debías'
        : '${quien ?? 'Alguien'} te ${varios ? 'pagaron' : 'pagó'} lo que te ${varios ? 'debían' : 'debía'}';
  }
  return debo
      ? 'Tú ${varios ? 'les' : 'le'} debes a $a'.replaceFirst(' a el ', ' al ')
      : '${quien ?? 'Alguien'} te ${varios ? 'deben' : 'debe'}';
}

LineaConfirmar lineaDe(Cosa c, LecturaCosa l, DateTime ahora) {
  final hoy = DateTime.utc(ahora.year, ahora.month, ahora.day);
  final titulo = c.titulo.trim().isEmpty ? c.texto.trim() : c.titulo.trim();
  switch (c.tipo) {
    case TipoCosa.deuda:
      final r = c.reparto;
      if (r != null) {
        final n = r.entre;
        return LineaConfirmar(
          r.pagado
              ? 'Pagaste ${r.nota.isEmpty ? 'la cuenta' : r.nota}${n == null ? '' : ' de $n personas'}'
              : r.conmigo
              ? '${r.personas.isEmpty ? 'Entre ${n ?? 'varios'}' : '${r.personas.join(', ')} y tú'} le deben a ${r.acreedor.isEmpty ? 'alguien' : _suelto(r.acreedor)}'.replaceFirst(' a el ', ' al ')
              : sentidoDicho(c.orden()!),
          monto: r.dinero(r.total),
          extra: r.pagado || r.nota.isEmpty ? null : r.nota,
          falta: l.falta,
        );
      }
      final o = c.orden();
      if (o == null || o.direccion == null) {
        return LineaConfirmar(c.texto, falta: l.falta);
      }
      final v = o.vence(hoy), f = o.fecha(hoy);
      final antes = f.isBefore(DateTime(hoy.year, hoy.month, hoy.day));
      return LineaConfirmar(
        sentidoDicho(o),
        monto: o.monto == null
            ? (o.todo ? 'Todo' : null)
            : montoSoles(o.monto!),
        extra: o.nota.isEmpty ? null : o.nota,
        cuando: o.accion == AccionDeuda.abono
            ? fechaClara(f, hoy)
            : [
                if (antes) 'desde ${fechaClara(f, hoy)}',
                v == null ? 'sin día para pagar' : 'para ${fechaClara(v, hoy)}',
              ].join(', '),
        falta: l.falta,
      );
    case TipoCosa.pago:
      if (l.fijo != null) {
        final p = l.fijo!;
        return LineaConfirmar(
          titulo,
          monto: montoSoles(
            l.cambiaMonto && !(c.pago?.dolares ?? false) ? c.monto! : p.monto,
          ),
          extra: 'ya lo tienes, lo cambio',
          cuando: fechaClara(l.cambiaFecha ? c.dia! : p.proximaFecha, hoy),
        );
      }
      final dolares = c.pago?.dolares ?? false;
      final m = c.monto;
      return LineaConfirmar(
        titulo,
        monto: m == null
            ? null
            : dolares
            ? 'US\$ ${montoSoles(m).replaceFirst('S/ ', '')}'
            : montoSoles(m),
        // Lo que falta ya dice cada cuánto es.
        extra: l.falta == null ? c.pago?.repite?.dicho : null,
        cuando: c.dia == null ? null : fechaClara(c.dia!, hoy),
        falta: l.falta,
      );
    case TipoCosa.meta:
      final ahorro = c.meta?.clase == ClaseMeta.ahorro;
      return LineaConfirmar(
        titulo,
        monto: ahorro && c.monto != null
            ? c.meta!.dolares
                  ? 'US\$ ${montoSoles(c.monto!).replaceFirst('S/ ', '')}'
                  : montoSoles(c.monto!)
            : null,
        extra: ahorro || l.falta != null
            ? null
            : l.detalle.split(RegExp(', hasta |^hasta |^sin fecha')).first,
        cuando: c.dia == null
            ? 'sin fecha límite'
            : 'hasta ${fechaClara(c.dia!, hoy)}',
        falta: l.falta,
      );
    case TipoCosa.gasto || TipoCosa.ingreso:
      return LineaConfirmar(
        titulo,
        monto: c.monto == null
            ? null
            : RegExp(r'\d\s*(?:dolar(?:es)?|usd)(?![a-z])').hasMatch(normFecha(c.texto))
            ? montoMoneda(c.monto!, Moneda.usd)
            : montoSoles(c.monto!),
        cuando: fechaClara(c.dia ?? hoy, hoy),
        falta: l.falta,
      );
    default:
      return LineaConfirmar(titulo, cuando: l.detalle, falta: l.falta);
  }
}

/// El pago sigue a su día nuevo: "cada 5" movido al 8 es "cada 8".
Cosa conDia(Cosa c, DateTime dia) {
  final r = c.pago?.repite;
  final m = c.moverA(dia, conHora: c.conHora);
  if (r == null || r.frecuencia == Frecuencia.anual) return m;
  final p = c.pago!;
  return m.copyWith(
    pago: PagoDicho(
      nombre: p.nombre,
      monto: p.monto,
      dolares: p.dolares,
      fecha: dia,
      aPersona: p.aPersona,
      repite: RepitePago(
        r.frecuencia,
        cada: r.cada,
        dia: r.dia == null ? null : dia.day,
        semana: r.semana == null ? null : dia.weekday,
      ),
    ),
  );
}

/// Otro tipo elegido a mano, sin perder el monto ni el día.
Cosa cambiarTipo(Cosa c, TipoCosa t, DateTime ahora) {
  if (t == c.tipo) return c;
  final hoy = DateTime.utc(ahora.year, ahora.month, ahora.day);
  if (t == TipoCosa.deuda) {
    final o = c.orden();
    return conTipo(c, t, ahora).copyWith(
      deuda:
          (o ??
                  OrdenDeuda(
                    AccionDeuda.prestamo,
                    DireccionDeuda.debo,
                    '',
                    c.monto,
                  ))
              .corregida(
                direccion: o?.direccion ?? DireccionDeuda.debo,
                persona: o?.persona ?? '',
                monto: o?.monto ?? c.monto,
                vence:
                    o?.vence(hoy) ??
                    (c.dia?.isAfter(hoy) ?? false ? c.dia : null),
              ),
    );
  }
  if (c.tipo == TipoCosa.deuda) {
    final o = c.orden();
    final v = o?.vence(hoy);
    final d = c.copyWith(
      monto: o?.monto,
      inicio: v == null || t.esPasado
          ? null
          : DateTime.utc(v.year, v.month, v.day),
      titulo: t == TipoCosa.pago && (o?.persona ?? '').isNotEmpty
          ? 'Pago a ${o!.persona}'
          : null,
    );
    return conTipo(d, t, ahora);
  }
  return conTipo(c, t, ahora);
}
