/// Guarda cada [Cosa] entendida en su área y devuelve cómo deshacerla. Lo
/// comparten la hoja de anotar y el chat: así lo mismo dicho en los dos
/// lados queda igual.
///
/// Regla de oro: si a una cosa le falta algo (el monto, las dos cuentas) no
/// se inventa ni se descarta: [GuardadorCosas.leer] lo dice en `falta` y la
/// pantalla lo pide o la ofrece como tarea.
library;

import '../../../core/comandos/fechas_ampliadas.dart';
import '../../../core/comandos/fechas_es.dart' as fechas;
import '../../../core/formatos.dart';
import '../../ejercicio/data/ejercicio_repository.dart';
import '../../ejercicio/domain/sesion.dart';
import '../../eventos/data/eventos_repository.dart';
import '../../eventos/domain/borrador_evento.dart';
import '../../finanzas/application/pagar_fijo.dart' show pagoFijoDeTexto;
import '../../finanzas/application/registro_rapido.dart';
import '../../finanzas/data/movimientos_repository.dart';
import '../../finanzas/data/planificacion_repository.dart';
import '../../finanzas/domain/captura_rapida.dart';
import '../../finanzas/domain/catalogo_finanzas.dart';
import '../../finanzas/domain/deudas.dart';
import '../../finanzas/domain/movimiento.dart';
import '../../finanzas/domain/pagos.dart';
import '../../finanzas/domain/planificacion.dart';
import '../../finanzas/presentation/formato_finanzas.dart';
import '../../matix/data/matix_chat_repository.dart' show ChatTurno;
import '../../nutricion/data/nutricion_repository.dart';
import '../../nutricion/domain/alimento.dart';
import '../../nutricion/domain/comandos_nutricion.dart';
import '../../nutricion/domain/registro.dart';
import '../../sueno/data/sueno_repository.dart';
import '../../sueno/domain/completar_noche.dart' show horaDormirValida;
import '../../sueno/domain/registro_sueno.dart';
import '../../tareas/data/tareas_repository.dart';
import '../../tareas/domain/ordenes_tareas.dart' show fraseFecha;
import '../../tareas/domain/tarea.dart';
import 'cosa.dart';
import 'tiempo.dart' show tiemposDe;
import 'vocabulario.dart' show reEjercicio;

/// Lo que se sabe de las áreas para leer una cosa sin esperar a la red.
class DatosAreas {
  const DatosAreas({
    this.arbol,
    this.cuentas = const [],
    this.movimientos = const [],
    this.programados = const [],
    this.alimentos = const [],
    this.vasoMl = 250,
    this.tipoCambio,
    this.noches = const [],
    this.deudas = const [],
  });

  /// Para saber si "Luis me pagó 50" es de lo que te debía.
  final List<Deuda> deudas;

  /// Para completar una noche a la que le falta la hora de dormir.
  final List<NocheSueno> noches;
  final ArbolCategorias? arbol;
  final List<Cuenta> cuentas;
  final List<Movimiento> movimientos;
  final List<Programado> programados;
  final List<Alimento> alimentos;
  final int vasoMl;
  final double? tipoCambio;
}

/// Una cosa lista para mostrar en su tarjeta.
class LecturaCosa {
  const LecturaCosa(
    this.detalle, {
    this.falta,
    this.movimiento,
    this.items,
    this.comida,
    this.elegirComida = false,
    this.sinCatalogo = const [],
    this.fijo,
    this.abono = false,
  });

  /// Es parte de una deuda ya anotada: baja esa deuda, no es otro movimiento.
  final bool abono;

  /// El pago fijo que se está pagando ("pagué la luz"): al guardar queda
  /// hecho y pasa a su próxima fecha.
  final Programado? fijo;

  /// "mañana a las 5:00 p. m.", "S/ 15.00 en Comida, hoy".
  final String detalle;

  /// Lo que hay que decir o tocar antes de poder guardarla.
  final String? falta;
  final MovimientoListo? movimiento;
  final List<ItemResuelto>? items;
  final Comida? comida;

  /// La comida no está clara en el catálogo: se elige en Registrar.
  final bool elegirComida;

  /// Lo dicho que no está en el catálogo: lo demás se anota igual.
  final List<String> sinCatalogo;
}

/// Lo que quedó guardado.
class CosaGuardada {
  const CosaGuardada(
    this.mensaje, {
    required this.tablas,
    required this.herramienta,
    this.deshacer,
    this.id,
    this.inicio,
    this.otrasHoras = const [],
  });

  /// La hora de Lima que le puse yo ("en la tarde") y las otras que ofrezco.
  final DateTime? inicio;
  final List<DateTime> otrasHoras;
  final String mensaje;
  final List<String> tablas;

  /// Nombre de la acción, para la etiqueta del chat.
  final String herramienta;
  final Future<void> Function()? deshacer;
  final String? id;
}

class FaltaDato implements Exception {
  const FaltaDato(this.que);
  final String que;
}

/// Horas para "mañana en la tarde" o "saliendo del trabajo", la mejor primero.
/// Vacía si no hay de dónde sacarla.
typedef ProponerHoras = Future<List<DateTime>> Function(Cosa c);

typedef CrearApunteConDeshacer =
    Future<(String, Future<void> Function())> Function(String titulo);

/// Lee una cosa para mostrarla, sin tocar ningún repositorio: sirve mientras
/// se habla o se escribe.
class LectorCosas {
  LectorCosas({DateTime Function()? reloj})
    : _reloj = reloj ?? fechas.ahoraLima;

  final DateTime Function() _reloj;

  DateTime get ahora => _reloj();
  DateTime get _hoy => DateTime.utc(ahora.year, ahora.month, ahora.day);

  // ── Leer ────────────────────────────────────────────────────────────────

  LecturaCosa leer(Cosa c, DatosAreas d) {
    switch (c.tipo) {
      case TipoCosa.tarea:
        return LecturaCosa(_cuando(c) ?? 'sin fecha');
      case TipoCosa.evento:
        final q = c.inicio == null ? null : _cuando(c);
        return q == null
            ? const LecturaCosa('', falta: 'Ponle día para agendarlo')
            : LecturaCosa(q);
      case TipoCosa.gasto || TipoCosa.ingreso || TipoCosa.transferencia:
        return _leerAbono(c, d) ?? _leerPlata(c, d);
      case TipoCosa.deuda:
        final o = detectarDeuda(c.texto);
        if (o == null) {
          return const LecturaCosa('', falta: 'Dímelo así: le presté 50 a Ana');
        }
        final debo = o.direccion == DireccionDeuda.debo;
        if (o.accion != AccionDeuda.prestamo) {
          return _leerAbono(c, d) ??
              LecturaCosa('', falta: 'No tengo una deuda con ${o.persona}');
        }
        if (o.persona.isEmpty) {
          return LecturaCosa('', falta: debo ? 'Dime a quién le debes' : 'Dime quién te debe');
        }
        if (o.monto == null) return const LecturaCosa('', falta: 'Dime cuánto es');
        final f = o.fecha(DateTime(_hoy.year, _hoy.month, _hoy.day));
        return LecturaCosa(
          '${debo ? 'le debes ${montoSoles(o.monto!)} a ${o.persona}' : '${o.persona} te debe ${montoSoles(o.monto!)}'}'
          '${o.nota.isEmpty ? '' : ' (${o.nota})'}'
          '${o.dia == null || o.dia == 'hoy' ? '' : ', ${diaRelativo(f, DateTime(_hoy.year, _hoy.month, _hoy.day))}'}',
        );
      case TipoCosa.comida:
        return _leerComida(c, d);
      case TipoCosa.agua:
        final ml = _ml(c, d);
        return ml <= 0 || ml > 5000
            ? const LecturaCosa('', falta: 'Dímelo en vasos o en ml')
            : LecturaCosa('$ml ml');
      case TipoCosa.peso:
        final kg = c.monto;
        return kg == null || kg < 20 || kg > 350
            ? const LecturaCosa('', falta: 'Dime cuántos kilos')
            : LecturaCosa('${_num(kg)} kg, ${_dia(c)}');
      case TipoCosa.sueno:
        if (c.texto.toLowerCase().contains('siesta')) {
          return const LecturaCosa(
            '',
            falta: 'Sueño solo guarda noches. Puedes pasarla a apunte',
          );
        }
        if (c.conHora && c.fin == null) {
          final n = nocheSinDormir(c, d.noches);
          return n == null
              ? const LecturaCosa('', falta: 'Dime a qué hora te despertaste')
              : LecturaCosa(
                  'de ${hora12(c.inicio!)} a ${hora12(fechas.ahoraLima(n.despertado!))}, '
                  '${duracionMatix(n.despertado!.difference(fechas.limaAInstante(c.inicio!)))}',
                );
        }
        if (!c.conHora) {
          return const LecturaCosa(
            '',
            falta: 'Dime de qué hora a qué hora dormiste',
          );
        }
        return LecturaCosa(
          'de ${hora12(c.inicio!)} a ${hora12(c.fin!)}, ${duracionMatix(c.fin!.difference(c.inicio!))}',
        );
      case TipoCosa.entreno:
        final min = _minutos(c.texto);
        return LecturaCosa('${min == null ? '' : '$min min, '}${_dia(c)}');
      case TipoCosa.apunte:
        return const LecturaCosa('en tus apuntes');
      case TipoCosa.alarma:
        final q = _cuando(c);
        return q == null || !c.conHora
            ? const LecturaCosa('', falta: 'Dime a qué hora')
            : LecturaCosa(q);
      case TipoCosa.pregunta || TipoCosa.orden || TipoCosa.charla:
        return LecturaCosa(c.texto);
    }
  }

  String _num(double v) =>
      numeroMatix(v, hastaDecimales: 2);

  String _dia(Cosa c) {
    final d = c.dia ?? _hoy;
    return diaRelativo(
      DateTime(d.year, d.month, d.day),
      DateTime(_hoy.year, _hoy.month, _hoy.day),
    );
  }

  static String hora12(DateTime p) => horaMatix(p);

  /// "me acosté a las 11": la noche que ya tiene la hora de levantarse y le
  /// falta esa. null si no hay o si la hora no cabe.
  static NocheSueno? nocheSinDormir(Cosa c, Iterable<NocheSueno> noches) {
    final en = fechas.limaAInstante(c.inicio!);
    final noche = nocheDeAcostarse(en);
    for (final n in noches) {
      if (n.noche == noche && n.acostado == null && horaDormirValida(n, en)) {
        return n;
      }
    }
    return null;
  }

  /// "Luis me pagó 50" cuando Luis debía: baja su deuda.
  LecturaCosa? _leerAbono(Cosa c, DatosAreas d) {
    if (d.deudas.isEmpty) return null;
    final o = detectarDeuda(c.texto);
    if (o == null || o.accion != AccionDeuda.abono) return null;
    final x = deudaAbiertaDe(d.deudas, o.persona, o.direccion!);
    if (x == null) return null;
    final quien = o.direccion == DireccionDeuda.meDeben
        ? '${o.persona} te debe'
        : 'le debes a ${o.persona}';
    if (o.todo) return LecturaCosa('todo lo que $quien', abono: true);
    return o.monto == null
        ? LecturaCosa('', falta: o.direccion == DireccionDeuda.meDeben
                ? 'Dime cuánto te pagó ${o.persona}'
                : 'Dime cuánto le pagaste a ${o.persona}', abono: true)
        : LecturaCosa(
            '${montoSoles(o.monto!)} de lo que $quien',
            abono: true,
          );
  }

  /// "pagué la luz", "pagué 85 de internet": el pago fijo del que se habla.
  /// Con un monto muy distinto del suyo no se asume que sea ese.
  Programado? _pagoFijo(String texto, double? monto, DatosAreas d, DateTime hoy) {
    if (!RegExp(
      r'\b(?:pague|pagamos|cancele|cancelamos|abone)\b',
    ).hasMatch(normalizarTexto(texto))) {
      return null;
    }
    final p = pagoFijoDeTexto(
      texto,
      pagosPrevistos(
        programados: d.programados,
        deudas: const [],
        desde: DateTime(hoy.year, hoy.month, 1),
        hasta: hoy.add(const Duration(days: 35)),
        hoy: hoy,
      ),
    )?.programado;
    if (p == null || p.monto <= 0) return null;
    // "la luz y el agua 120": el monto no es solo de ese recibo.
    if (monto != null && RegExp(r'\sy\s|,\s').hasMatch(texto)) return null;
    return monto == null || monto >= p.monto / 2 && monto <= p.monto * 2
        ? p
        : null;
  }

  /// "mañana a las 5:00 p. m., cada lunes".
  String? _cuando(Cosa c) {
    final i = c.inicio;
    if (i == null) {
      return c.noAntes == null ? null : 'no antes del ${diaCorto(c.noAntes!)}';
    }
    final m = c.momento;
    if (m != null && m.sinDia && !c.conHora) return m.dicho;
    final base = c.conHora
        ? fraseFecha(i, ahora)
        // Sin hora se dice solo el día.
        : fraseFecha(
            DateTime.utc(i.year, i.month, i.day),
            ahora,
          ).split(' a las ').first +
              (m != null
                  ? ', ${m.dicho}'
                  : c.franja == null
                  ? ''
                  : ' en la ${c.franja}');
    var fin = c.fin == null
        ? ''
        : c.conHora
        ? ' hasta las ${hora12(c.fin!)}'
        // Un viaje de varios días.
        : ' al ${fraseFecha(DateTime.utc(c.fin!.year, c.fin!.month, c.fin!.day), ahora).split(' a las ').first.replaceFirst(RegExp('^el '), '')}';
    final rep = c.recurrencia == null ? '' : ', ${c.recurrencia!.describir()}';
    // "del lunes 28 al domingo 3".
    var desde = base;
    if (c.fin != null && !c.conHora) {
      final anio = RegExp(r' de \d{4}$').firstMatch(fin)?[0];
      if (anio != null) desde = desde.replaceFirst(anio, '');
      desde = desde.startsWith('el ')
          ? 'del ${desde.substring(3)}'
          : 'de $desde';
    }
    return '$desde$fin$rep';
  }

  /// Plata quita de la nota lo que ya dice la categoría ("35 en la cena" →
  /// Comida); aquí se conserva la palabra que dijo.
  String _nota(String? leida, Cosa c) {
    if (leida == null) return c.titulo;
    if (leida.trim().isNotEmpty) return leida;
    final n = fechas.normFecha(c.titulo);
    if (n.length != c.titulo.length) return '';
    final m =
        RegExp(
              r'\b(?:en|por|del?|para)\s+(?:(?:el|la|los|las|mi|un|una)\s+)?([a-z]{3,})\b',
            )
            .allMatches(n)
            .where(
              (m) => !RegExp(
                r'^(?:soles|hoy|ayer|yape|plin|efectivo)$',
              ).hasMatch(m[1]!),
            )
            .firstOrNull;
    if (m == null) {
      // "menú 12", "la quincena mil seiscientos": la palabra que queda.
      final x = RegExp(
        r'\b(?!(?:soles|sol|hoy|ayer|anoche|anteayer|lunes|martes|miercoles|jueves|viernes|sabado|domingo|pasado|pagaron|yapearon|yapeo|depositaron|dieron|cobre|recibi|yape|plin|efectivo|con|los|las|una|llego|cayo|entro|gaste|pague|pagaron|pago|como|unos|ya)\b)[a-z]{3,}\b',
      ).firstMatch(n);
      if (x == null) return '';
      final w = c.titulo.substring(x.start, x.end);
      return w[0].toUpperCase() + w.substring(1);
    }
    final p = c.titulo.substring(m.end - m[1]!.length, m.end);
    return p[0].toUpperCase() + p.substring(1);
  }

  LecturaCosa _leerPlata(Cosa c, DatosAreas d) {
    final arbol = d.arbol ?? ArbolCategorias(const []);
    final hoy = DateTime(_hoy.year, _hoy.month, _hoy.day);
    final leido = parsearMovimiento(
      c.texto,
      arbol: arbol,
      cuentas: d.cuentas,
      hoy: hoy,
      historial: d.movimientos,
    );
    final tipo = switch (c.tipo) {
      TipoCosa.ingreso => TipoMovimiento.ingreso,
      TipoCosa.transferencia => TipoMovimiento.transferencia,
      _ => TipoMovimiento.gasto,
    };
    final dia = c.dia;
    var b = BorradorMovimiento(
      tipo: tipo,
      monto: c.monto ?? leido?.monto,
      fecha: dia == null ? hoy : DateTime(dia.year, dia.month, dia.day),
      categoriaId: leido?.tipo == tipo ? leido?.categoriaId : null,
      cuentaId: leido?.cuentaId,
      cuentaDestinoId: leido?.cuentaDestinoId,
      nota: _nota(leido?.nota, c),
      etiquetas: leido?.etiquetas ?? const [],
      moneda: leido?.moneda,
    );
    var pie = '';
    final fijo = tipo.esGasto ? _pagoFijo(c.texto, b.monto, d, hoy) : null;
    if (fijo != null) {
      pie = b.monto == null
          ? ' (el monto de tu pago fijo)'
          : ' (tu pago fijo ${fijo.nombre})';
      b = b.copyWith(
        monto: b.monto ?? fijo.monto,
        categoriaId: b.categoriaId ?? fijo.categoriaId,
        cuentaId: b.cuentaId ?? fijo.cuentaId,
      );
    }
    if (b.monto == null && !tipo.esTransferencia) {
      // "pagué la luz": si es un pago fijo, ya se sabe cuánto es.
      final p = programadoDe('${b.nota} ${c.texto}', d.programados, tipo);
      if (p != null) {
        b = b.copyWith(
          monto: p.monto,
          categoriaId: b.categoriaId ?? p.categoriaId,
          cuentaId: b.cuentaId ?? p.cuentaId,
        );
        pie = ' (el monto de tu pago fijo)';
      }
    }
    if (tipo.esTransferencia &&
        (b.cuentaId == null || b.cuentaDestinoId == null)) {
      final par = cuentasDeTransferencia(c.texto, d.cuentas);
      b = b.copyWith(cuentaId: par.$1, cuentaDestinoId: par.$2);
    }
    if (b.monto == null) return LecturaCosa(b.nota, falta: 'Dime cuánto fue');
    final l = completarBorrador(b, arbol: arbol, historial: d.movimientos);
    if (l == null) {
      return LecturaCosa(
        montoSoles(b.monto!),
        falta: 'Dime de qué cuenta a cuál',
      );
    }
    final t = describirListo(
      l,
      arbol: arbol,
      cuentas: d.cuentas,
      hoy: hoy,
      soles: montoSoles,
    );
    return LecturaCosa(
      '${t.replaceFirst(RegExp(r'^una? (?:gasto|ingreso|transferencia) de '), '')}$pie',
      movimiento: l,
      fijo: fijo,
    );
  }

  LecturaCosa _leerComida(Cosa c, DatosAreas d) {
    final comida =
        comidaDicha(c.texto) ?? comidaPorHora(c.conHora ? c.inicio! : ahora);
    final texto = alimentoDicho(c.texto);
    final o = detectarNutricion('comí $texto');
    List<ItemDicho> dichos;
    if (o is OrdenComer && !o.mismoQueAyer) {
      dichos = o.items;
    } else {
      final i = itemDeTexto(texto);
      dichos = i == null ? const [] : [i];
    }
    final items = <ItemResuelto>[];
    final faltan = <String>[];
    for (final x in dichos) {
      final r = resolverItem(x, d.alimentos);
      if (r is Resuelto) {
        items.addAll(r.items);
      } else {
        faltan.add(x.consulta);
      }
    }
    if (items.isEmpty) {
      return LecturaCosa(
        '${comida.etiqueta}, lo eliges en Registrar',
        comida: comida,
        elegirComida: true,
      );
    }
    final kcal = items
        .fold<double>(
          0,
          (a, i) =>
              a + i.alimento.macrosPara(i.porcion.gramos * i.cantidad).kcal,
        )
        .round();
    final dia = c.dia == null || c.dia == _hoy ? '' : ', ${_dia(c)}';
    final aparte = faltan.isEmpty ? '' : '. Falta elegir ${faltan.join(' y ')}';
    return LecturaCosa(
      '${comida.etiqueta}$dia, $kcal kcal$aparte',
      items: items,
      comida: comida,
      sinCatalogo: faltan,
    );
  }

  int _ml(Cosa c, DatosAreas d) {
    final o = detectarNutricion(c.texto);
    if (o is OrdenAgua) return o.ml ?? ((o.vasos ?? 1) * d.vasoMl).round();
    final m = c.monto;
    // El lector cuenta el vaso en 250 ml; aquí manda el vaso de Gian.
    if (m == null) return d.vasoMl;
    return RegExp(r'vaso|taza', caseSensitive: false).hasMatch(c.texto)
        ? (m / 250 * d.vasoMl).round()
        : m.round();
  }

  static int? _minutos(String t) {
    final n = fechas.normFecha(t);
    final m = RegExp(r'(\d{1,3})\s*(?:minutos?|min)\b').firstMatch(n);
    if (m != null) return int.parse(m[1]!);
    if (RegExp(r'\bmedia\s+hora\b').hasMatch(n)) return 30;
    final h = RegExp(r'\b(una|\d)?\s*horas?(\s+y\s+media)?\b').firstMatch(n);
    if (h == null) return null;
    return (int.tryParse(h[1] ?? '') ?? 1) * 60 + (h[2] == null ? 0 : 30);
  }
}

class GuardadorCosas extends LectorCosas {
  GuardadorCosas({
    required this.tareas,
    required this.eventos,
    required this.movimientos,
    required this.nutricion,
    this.crearApunte,
    this.sueno,
    this.ejercicio,
    this.ponerAlarma,
    this.deudaPorFrase,
    this.planificacion,
    this.proponer,
    super.reloj,
  });

  /// Qué hora ponerle a lo que dice una parte del día y ninguna hora.
  final ProponerHoras? proponer;

  final TareasRepository tareas;
  final EventosRepository eventos;
  final MovimientosRepository movimientos;
  final NutricionRepository nutricion;
  final CrearApunteConDeshacer? crearApunte;
  final SuenoRepository? sueno;

  /// Para dar por hecho el pago fijo que se pagó.
  final PlanificacionRepository? planificacion;
  final EjercicioRepository? ejercicio;

  /// Pone la alarma en el Reloj del teléfono. false = no se pudo (iPhone).
  final Future<bool> Function(int hora, int minuto)? ponerAlarma;

  /// Préstamos y devoluciones los lleva Plata con su propia lógica.
  final Future<ChatTurno?> Function(String frase)? deudaPorFrase;

  /// Enlaza el gasto con su pago fijo para que no cuente dos veces. Si no se
  /// puede, el gasto ya quedó y Plata pregunta después si era ese pago.
  Future<bool> _darPorPagado(Programado? p, String movId, DatosAreas d) async {
    final plan = planificacion;
    if (p == null || plan == null) return false;
    try {
      return await plan.enlazarProgramado(
        p,
        movId,
        categoriaTexto: textoCategoriaPrincipal(
          p.categoriaId,
          d.arbol ?? ArbolCategorias(const []),
          porDefecto: 'Otros',
        ),
      );
    } catch (_) {
      return false;
    }
  }

  /// "mañana no hay clase": cómo pedir que se quite la clase de ese día, si
  /// está en el calendario. null si no hay ninguna.
  Future<String?> ordenCancelar(Cosa c) async {
    final d = c.dia;
    if (c.noVa == null || d == null) return null;
    final faltan = d.difference(DateTime.utc(ahora.year, ahora.month, ahora.day)).inDays;
    if (faltan < 0 || faltan > 6) return null;
    final dicho = fechas.normFecha(c.titulo).split(' ');
    final delDia = [
      for (final e in await eventos.listar())
        if (e.ocurreEn(DateTime(d.year, d.month, d.day)) &&
            fechas.normFecha(e.titulo).contains(c.noVa!))
          e,
    ];
    if (delDia.isEmpty) return null;
    int comunes(String t) =>
        fechas.normFecha(t).split(' ').where(dicho.contains).length;
    delDia.sort((a, b) => comunes(b.titulo).compareTo(comunes(a.titulo)));
    final cual = switch (faltan) {
      0 => 'de hoy',
      1 => 'de mañana',
      _ => 'del ${const ['lunes', 'martes', 'miércoles', 'jueves', 'viernes', 'sábado', 'domingo'][d.weekday - 1]}',
    };
    return 'cancela ${delDia.first.titulo} $cual';
  }

  // ── Guardar ─────────────────────────────────────────────────────────────

  /// Guarda [c]. Lanza [FaltaDato] si aún no se puede. [avisoMin] es cuánto
  /// antes avisar (null = sin aviso) en tareas y eventos con hora.
  ///
  /// "mañana en la tarde" no puede avisar: se le pone una hora y se ofrecen
  /// otras ([CosaGuardada.otrasHoras]). Si apagó el aviso, queda como lo dijo.
  Future<CosaGuardada> guardar(Cosa c, DatosAreas d, {int? avisoMin}) async {
    if (!c.pideHora) return _guardarYa(c, d, avisoMin: avisoMin);
    var horas = const <DateTime>[];
    if (avisoMin != null) {
      try {
        horas = await proponer?.call(c) ?? const [];
      } catch (_) {
        // Sin poder calcularla, queda con su día.
      }
    }
    if (horas.isEmpty) return _guardarYa(sinResolver(c), d, avisoMin: avisoMin);
    final g = await _guardarYa(
      c.copyWith(inicio: horas.first, conHora: true),
      d,
      avisoMin: avisoMin,
    );
    return CosaGuardada(
      '${g.mensaje}${c.recurrencia == null ? ' por ahora' : ''}. '
      'Te aviso $avisoMin minutos antes',
      tablas: g.tablas,
      herramienta: g.herramienta,
      deshacer: g.deshacer,
      id: g.id,
      inicio: horas.first,
      otrasHoras: horas.skip(1).toList(),
    );
  }

  /// "saliendo del trabajo" sin nada de trabajo en la agenda: no se inventa la
  /// hora. Si tampoco dijo el día, queda en el título y sin fecha.
  static Cosa sinResolver(Cosa c) {
    final m = c.momento;
    if (m == null || !m.sinDia) return c;
    return c.copyWith(
      titulo: '${c.titulo} ${m.dicho}',
      sinFecha: true,
      sinMomento: true,
    );
  }

  Future<CosaGuardada> _guardarYa(
    Cosa c,
    DatosAreas d, {
    int? avisoMin,
  }) async {
    final l = leer(c, d);
    if (l.falta != null && c.tipo != TipoCosa.deuda && !l.abono) {
      throw FaltaDato(l.falta!);
    }
    switch (l.abono ? TipoCosa.deuda : c.tipo) {
      case TipoCosa.tarea:
        return _tarea(c, avisoMin);
      case TipoCosa.evento:
        final i = c.inicio!;
        final rec = c.recurrencia;
        final e = await eventos.crear(
          titulo: c.titulo,
          descripcion: notaDe(c),
          iniciaEn: fechas.limaAInstante(c.conHora ? i : c.dia!),
          terminaEn: !c.conHora
              ? (c.fin == null ? null : fechas.limaAInstante(c.fin!))
              : fechas.limaAInstante(c.fin ?? i.add(const Duration(hours: 1))),
          todoElDia: !c.conHora,
          recordatorioOffsetMin: c.conHora ? avisoMin : null,
          regla: rec == null ? null : reglaDesdeLeida(rec),
        );
        return CosaGuardada(
          'Agendé «${c.titulo}», ${l.detalle}',
          tablas: const ['eventos'],
          herramienta: 'crear_evento',
          id: e.id,
          deshacer: () => eventos.borrar(e.id),
        );
      case TipoCosa.gasto || TipoCosa.ingreso || TipoCosa.transferencia:
        final m = await guardarListo(
          movimientos,
          l.movimiento!,
          cuentas: d.cuentas,
          tipoCambio: d.tipoCambio,
        );
        final que = switch (c.tipo) {
          TipoCosa.ingreso => 'Ingreso',
          TipoCosa.transferencia => 'Transferencia',
          _ => 'Gasto',
        };
        final hecho = await _darPorPagado(l.fijo, m.id, d);
        return CosaGuardada(
          '$que anotado: ${l.detalle}${hecho ? '. Ya no sale en Pagos por hacer' : ''}',
          tablas: const ['movimientos'],
          herramienta: 'crear_movimiento',
          id: m.id,
          deshacer: () async {
            await movimientos.borrar(m.id);
            if (hecho) {
              // El pago vuelve a su fecha, pendiente.
              await planificacion!.guardarProgramado({
                'proxima_fecha': l.fijo!.proximaFecha
                    .toIso8601String()
                    .substring(0, 10),
                'activo': true,
              }, id: l.fijo!.id);
            }
          },
        );
      case TipoCosa.deuda:
        final t = await deudaPorFrase?.call(c.texto);
        if (t == null) throw const FaltaDato('Dímelo así: le presté 50 a Ana');
        // Preguntó algo (¿cuál Ana?): todavía no guardó nada.
        if (t.tablasCambiadas.isEmpty) throw FaltaDato(t.respuesta);
        return CosaGuardada(
          t.respuesta,
          tablas: t.tablasCambiadas,
          herramienta: 'registrar_deuda',
          deshacer: t.deshacer == null
              ? null
              : () async => t.deshacer!.ejecutar(),
        );
      case TipoCosa.comida:
        if (l.elegirComida)
          throw const FaltaDato('Elige la comida en Registrar');
        final dia = c.dia ?? _hoy;
        final en = c.conHora
            ? fechas.limaAInstante(c.inicio!)
            : instanteParaRegistro(l.comida!, dia, fechas.limaAInstante(ahora));
        final rs = await nutricion.insertarRegistros([
          for (final i in l.items!)
            filaRegistroDesdeAlimento(
              alimento: i.alimento,
              porcion: i.porcion,
              cantidad: i.cantidad,
              comida: l.comida!,
              comidoEn: en,
            ),
        ]);
        return CosaGuardada(
          'Anotado en ${l.comida!.etiqueta.toLowerCase()}: ${l.items!.map((i) => i.alimento.nombre).join(', ')}'
          '${l.sinCatalogo.isEmpty ? '' : '. No encontré ${l.sinCatalogo.map((x) => '«$x»').join(' ni ')}: búscalo en Registrar'}',
          tablas: const ['nutri_registros'],
          herramienta: 'registrar_comida',
          deshacer: () => nutricion.borrarRegistros([for (final r in rs) r.id]),
        );
      case TipoCosa.agua:
        final ml = _ml(c, d);
        final a = await nutricion.agregarAgua(
          ml,
          instanteParaRegistro(
            Comida.snack,
            c.dia ?? _hoy,
            fechas.limaAInstante(ahora),
          ),
        );
        return CosaGuardada(
          'Sumé $ml ml de agua',
          tablas: const ['nutri_agua'],
          herramienta: 'registrar_agua',
          deshacer: () => nutricion.borrarAgua(a.id),
        );
      case TipoCosa.peso:
        final dia = c.dia ?? _hoy;
        // Un peso por día: si ya había uno, Deshacer lo devuelve.
        double? previo;
        for (final p in await nutricion.pesos()) {
          if (p.fecha.year == dia.year &&
              p.fecha.month == dia.month &&
              p.fecha.day == dia.day)
            previo = p.kg;
        }
        await nutricion.guardarPeso(dia, c.monto!);
        return CosaGuardada(
          'Anoté tu peso: ${l.detalle}',
          tablas: const ['nutri_peso'],
          herramienta: 'registrar_peso',
          deshacer: () => previo == null
              ? nutricion.borrarPeso(dia)
              : nutricion.guardarPeso(dia, previo),
        );
      case TipoCosa.sueno:
        final repo = sueno;
        if (repo == null) throw const FaltaDato('Anótalo en Sueño');
        if (c.fin == null) {
          // Se lee de nuevo por si cambió (otro teléfono, el widget).
          final ya = await repo.noche(
            nocheDeAcostarse(fechas.limaAInstante(c.inicio!)),
          );
          final n = LectorCosas.nocheSinDormir(c, [?ya]);
          if (n == null) {
            throw const FaltaDato('Dime a qué hora te despertaste');
          }
          await repo.guardar(
            n.copyWith(acostado: fechas.limaAInstante(c.inicio!)),
          );
          return CosaGuardada(
            'Completé tu noche: ${l.detalle}',
            tablas: const ['sueno'],
            herramienta: 'registrar_sueno',
            deshacer: () => repo.guardar(n),
          );
        }
        final desp = c.fin!;
        final noche = DateTime.utc(
          desp.year,
          desp.month,
          desp.day,
        ).subtract(const Duration(days: 1));
        final previa = await repo.noche(noche);
        await repo.guardar(
          (previa ?? NocheSueno(noche: noche)).copyWith(
            acostado: fechas.limaAInstante(c.inicio!),
            despertado: fechas.limaAInstante(desp),
            fuente: FuenteSueno.manual,
          ),
        );
        return CosaGuardada(
          'Anoté tu sueño: ${l.detalle}${previa != null && previa.completa ? ' (cambié lo que había)' : ''}',
          tablas: const ['sueno'],
          herramienta: 'registrar_sueno',
          deshacer: () =>
              previa == null ? repo.borrar(noche) : repo.guardar(previa),
        );
      case TipoCosa.entreno:
        final repo = ejercicio;
        if (repo == null) throw const FaltaDato('Anótalo en Entreno');
        final s = await repo.guardarSesion(
          Sesion(
            titulo: tituloEntreno(c.texto),
            dia: c.dia ?? _hoy,
            minutos: LectorCosas._minutos(c.texto),
            notas: c.texto,
          ),
        );
        final id = s.id;
        return CosaGuardada(
          'Entreno anotado: ${s.titulo}',
          tablas: const ['entrenos'],
          herramienta: 'registrar_entreno',
          deshacer: id == null ? null : () => repo.borrarSesion(id),
        );
      case TipoCosa.apunte:
        final crear = crearApunte;
        if (crear == null) throw const FaltaDato('Anótalo en Apuntes');
        final (id, borrar) = await crear(c.titulo);
        return CosaGuardada(
          'Apunte guardado: ${c.titulo}',
          tablas: const ['apuntes'],
          herramienta: 'crear_apunte',
          id: id,
          deshacer: borrar,
        );
      case TipoCosa.alarma:
        return _alarma(c, l);
      case TipoCosa.pregunta || TipoCosa.orden || TipoCosa.charla:
        throw const FaltaDato('Eso lo responde Matix');
    }
  }

  Future<CosaGuardada> _tarea(Cosa c, int? avisoMin) async {
    final i = c.inicio;
    // Una tarea solo se repite una vez al día, a la semana o al mes. "lunes,
    // miércoles y viernes" sí cabe en el calendario.
    if (i != null &&
        c.recurrencia != null &&
        repeticionDe(c.recurrencia) == null) {
      final g = await _guardarYa(
        c.copyWith(tipo: TipoCosa.evento),
        const DatosAreas(),
        avisoMin: avisoMin,
      );
      return CosaGuardada(
        '${g.mensaje}${g.mensaje.endsWith('.') ? '' : '.'} Va en tu calendario porque una tarea no se repite así',
        tablas: g.tablas,
        herramienta: g.herramienta,
        id: g.id,
        deshacer: g.deshacer,
      );
    }
    // "Sin hora" se guarda al final del día, como en el resto de Tareas.
    final plazo = i == null || c.conHora
        ? i
        : DateTime.utc(i.year, i.month, i.day, 23, 59);
    final vence = plazo == null ? null : fechas.limaAInstante(plazo);
    final t = await tareas.crear(
      titulo: c.titulo,
      nota: notaDe(c),
      venceEn: vence,
      repeticion: repeticionDe(c.recurrencia),
      repeticionDia: c.recurrencia?.diaMes,
      recordarEn: vence == null || !c.conHora || avisoMin == null
          ? null
          : vence.subtract(Duration(minutes: avisoMin)),
    );
    final q = _cuando(c);
    return CosaGuardada(
      'Anoté «${c.titulo}»${q == null ? '' : ', $q'}',
      tablas: const ['tareas'],
      herramienta: 'crear_tarea',
      id: t.id,
      deshacer: () => tareas.borrar(t.id),
    );
  }

  /// El Reloj del teléfono solo pone la próxima vez que den esas horas. Si es
  /// para otro día (o el teléfono no deja), queda una tarea que avisa a esa
  /// hora exacta: no es una alarma, y se dice.
  Future<CosaGuardada> _alarma(Cosa c, LecturaCosa l) async {
    final i = c.inicio!;
    final pronto =
        i.difference(ahora) <= const Duration(hours: 24) &&
        c.recurrencia == null;
    if (pronto && ponerAlarma != null && await ponerAlarma!(i.hour, i.minute)) {
      return CosaGuardada(
        'Te abrí el Reloj con la alarma, ${l.detalle}${l.detalle.endsWith('.') ? '' : '.'} Mira que haya quedado encendida',
        tablas: const [],
        herramienta: 'poner_alarma',
      );
    }
    final g = await _tarea(
      c.copyWith(tipo: TipoCosa.tarea, titulo: 'Levantarme'),
      0,
    );
    return CosaGuardada(
      'Te aviso con una notificación, ${l.detalle}${l.detalle.endsWith('.') ? '' : '.'} No es una alarma que suene fuerte: esa ponla en Sueño o en el Reloj',
      tablas: g.tablas,
      herramienta: g.herramienta,
      id: g.id,
      deshacer: g.deshacer,
    );
  }
}

/// Qué comida fue, según lo dicho; null si no lo dice.
Comida? comidaDicha(String texto) {
  final n = fechas.normFecha(texto);
  if (RegExp(r'desayun|desallun').hasMatch(n)) return Comida.desayuno;
  if (RegExp(r'almor|almuer|mediodia').hasMatch(n)) return Comida.almuerzo;
  if (RegExp(
    r'\b(?:cen[aeo]\w*|sene|anoche|de\s+la\s+noche|en\s+la\s+noche)\b',
  ).hasMatch(n))
    return Comida.cena;
  if (RegExp(r'lonch|merend|piqu|media\s+(?:manana|tarde)').hasMatch(n))
    return Comida.snack;
  return null;
}

/// Solo la comida: "me metí un ceviche con chicharrón a las 9" → "un ceviche
/// con chicharrón". Es lo que se busca en el catálogo.
String alimentoDicho(String texto) {
  var s = texto;
  var n = fechas.normFecha(s);
  if (n.length != s.length) return s;
  void corta(int ini, int fin) {
    s = '${s.substring(0, ini)} ${s.substring(fin)}';
    n = '${n.substring(0, ini)} ${n.substring(fin)}';
  }

  for (final t in tiemposDe(n).reversed) {
    corta(t.ini, t.fin);
  }
  for (final re in [
    RegExp(
      r'\b(?:de|en\s+el|en\s+la|para\s+el|al|como)\s+(?:desayuno|almuerzo|lonche|cena|mediodia)\b',
    ),
    RegExp(r'\b(?:a|al)\s+(?:media\s+(?:manana|tarde|noche)|mediodia)\b'),
    RegExp(
      r'\b(?:yo\s+sol[oa]|jaja+|no\s*mas|nomas|riquisim[oa]|bien\s+ric[oa]|(?:del|de\s+la|en\s+el|en\s+la)\s+(?:mercado|esquina|calle|paradero|trabajo|casa|universidad))\b',
    ),
  ]) {
    for (var m = re.firstMatch(n); m != null; m = re.firstMatch(n)) {
      corta(m.start, m.end);
    }
  }
  final delante = RegExp(
    r'^[\s,]*(?:(?:hoy|ya|solo|recien|anoche|ayer|tambien|despues|luego|y|yo|anota(?:me)?|apunta(?:me)?)\s+)*'
    r'(?:(?:mi\s+)?(?:comida|desayuno|almuerzo|cena|lonche)(?:\s+de\s+hoy)?(?:\s+(?:fue|consistio\s+en))?\s+|acabo\s+de\s+[a-z]+\s+|'
    r'(?:me\s+)?(?:comi|comimos|desayune|desallune|almorce|almorse|cene|sene|lonche|lonchee|merende|bebi|tome|probe|pique|piquee|jame|jamee|devore|manye|trague|baje|bajee|sople|meti|zampe|empuje|clave|mande|avente|eche|toco)\s+)*(?:solo\s+)?',
  ).firstMatch(n);
  if (delante != null && delante.end < n.length) corta(0, delante.end);
  s = s
      .replaceAll(RegExp(r'\s+'), ' ')
      .replaceAll(RegExp(r'^[\s,.y]*\s|[\s,.]+$'), '')
      .trim();
  return s.isEmpty ? texto : s;
}

/// Lo que dijo y no cabe en la fecha: "En la tarde", "No antes del lunes 21".
/// Con [momento] false, sin "Saliendo del trabajo" (eso no lo cambia una
/// respuesta).
String? notaDe(Cosa c, {bool momento = true}) {
  final d = c.noAntes;
  final m = c.momento;
  final l = [
    if (m != null && momento)
      m.dicho[0].toUpperCase() + m.dicho.substring(1)
    else if (m == null && c.franja != null)
      'En la ${c.franja}',
    if (d != null) 'No antes del ${diaCorto(d)}',
  ];
  return l.isEmpty ? null : l.join('. ');
}

/// "lunes 21 de diciembre".
String diaCorto(DateTime d) =>
    '${const ['lunes', 'martes', 'miércoles', 'jueves', 'viernes', 'sábado', 'domingo'][d.weekday - 1]} '
    '${d.day} de ${const ['enero', 'febrero', 'marzo', 'abril', 'mayo', 'junio', 'julio', 'agosto', 'septiembre', 'octubre', 'noviembre', 'diciembre'][d.month - 1]}';

/// La repetición de tareas es simple; lo que no entra devuelve null.
Repeticion? repeticionDe(RecurrenciaLeida? r) {
  if (r == null || r.intervalo != 1) return null;
  return switch (r.frecuencia) {
    FrecuenciaLeida.diaria => Repeticion.diaria,
    FrecuenciaLeida.semanal =>
      r.diasSemana.length <= 1 ? Repeticion.semanal : null,
    FrecuenciaLeida.mensual => Repeticion.mensual,
  };
}

/// "hoy hice 40 minutos de bicicleta" → "Bicicleta"; "corrí 5 km" → "Correr".
String tituloEntreno(String texto) {
  final n = fechas.normFecha(texto);
  final m = reEjercicio
      .allMatches(n)
      .where(
        (x) =>
            !RegExp(r'^(?:gym|gimnasio|ejercicios?|rutina)$').hasMatch(x[0]!),
      )
      .firstOrNull;
  if (m != null && texto.length == n.length) {
    final t = texto.substring(m.start, m.end);
    return t[0].toUpperCase() + t.substring(1);
  }
  for (final (re, t) in [
    (r'corri|correr|trot', 'Correr'),
    (r'camin', 'Caminar'),
    (r'nad[eao]|piscina', 'Natación'),
    (r'pichanga|futbol|fulbito|partido', 'Fútbol'),
    (r'voley', 'Vóley'),
    (r'basket|basquet', 'Básquet'),
    (r'tenis|padel|fronton', 'Raqueta'),
    (r'bici|pedal', 'Bicicleta'),
    (r'box', 'Box'),
  ]) {
    if (RegExp(re).hasMatch(n)) return t;
  }
  return 'Entreno';
}

/// El pago fijo del que se habla ("la luz" → Luz), o null si no hay uno solo.
Programado? programadoDe(
  String texto,
  List<Programado> ps,
  TipoMovimiento tipo,
) {
  final palabras = normalizarTexto(texto).split(RegExp(r'[^a-z0-9]+')).toSet();
  final ok = [
    for (final p in ps)
      if (p.activo &&
          p.tipo == tipo &&
          p.monto > 0 &&
          normalizarTexto(p.nombre)
              .split(RegExp(r'[^a-z0-9]+'))
              .where(
                (w) =>
                    w.length > 2 &&
                    !const {'pago', 'del', 'recibo', 'cuota'}.contains(w),
              )
              .any(palabras.contains))
        p,
  ];
  return ok.length == 1 ? ok.single : null;
}

/// "desde mi cuenta de ..." es origen; "a mi cuenta de ..." no.
final _tramoDe = RegExp(
  r'\b(?:de|desde|del)(?:\s+(?:mi|la|el))?(?:\s+cuenta(?:\s+(?:de|del))?)?\s*$(?<!\b(?:a|al|en|para)(?:\s+(?:mi|la|el))?\s+cuenta\s+(?:de|del)\s*)',
);

/// "saqué 100 del cajero", "pasé 80 de sueldo a ahorros": las dos cuentas si
/// quedan claras; si falta una, null en su lugar.
(String?, String?) cuentasDeTransferencia(String texto, List<Cuenta> cuentas) {
  final n = normalizarTexto(texto);
  final vivas = cuentas.where((c) => !c.archivada).toList();
  final hallo = <(int, Cuenta)>[];
  for (final c in vivas) {
    // "al ahorro" es la cuenta Ahorros.
    final nombre = normalizarTexto(
      c.nombre,
    ).replaceFirst(RegExp(r'(?<=[aeiou])s$'), '');
    final i = n.indexOf(RegExp('\\b${RegExp.escape(nombre)}s?\\b'));
    if (i >= 0) hallo.add((i, c));
  }
  hallo.sort((a, b) => a.$1.compareTo(b.$1));
  Cuenta? unica(TipoCuenta t) {
    final x = vivas.where((c) => c.tipo == t).toList();
    return x.length == 1 ? x.single : null;
  }

  if (RegExp(r'\b(?:saque|retire)\b|\bcajero\b').hasMatch(n)) {
    final de =
        hallo
            .map((x) => x.$2)
            .where((c) => c.tipo != TipoCuenta.efectivo)
            .firstOrNull ??
        unica(TipoCuenta.banco);
    return (de?.id, unica(TipoCuenta.efectivo)?.id);
  }
  if (hallo.length != 2) {
    if (hallo.length != 1) return (null, null);
    final antes = n.substring(0, hallo.single.$1);
    final esOrigen = _tramoDe.hasMatch(antes);
    return esOrigen ? (hallo.single.$2.id, null) : (null, hallo.single.$2.id);
  }
  // "metí 500 a ahorros desde sueldo": el origen va tras "de" o "desde".
  bool origen(int i) => _tramoDe.hasMatch(n.substring(0, i));
  final (a, b) = (hallo[0], hallo[1]);
  return origen(b.$1) && !origen(a.$1)
      ? (b.$2.id, a.$2.id)
      : (a.$2.id, b.$2.id);
}

/// ¿Es un préstamo o una devolución (la lleva Deudas)?
bool esDeuda(String texto) {
  final o = detectarDeuda(texto);
  return o != null && o.accion == AccionDeuda.prestamo;
}
