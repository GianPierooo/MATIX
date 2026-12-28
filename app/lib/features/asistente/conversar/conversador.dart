/// Lleva la conversación: pregunta lo que falta (tres veces como mucho, de una
/// en una), aplica cada respuesta apenas llega y cierra cuando él quiera. La
/// cosa ya está guardada desde antes: si cierra la app a mitad, no se pierde.
library;

import 'dart:convert';

import '../../../core/comandos/fechas_es.dart' as fechas;
import '../../../core/comandos/fechas_ampliadas.dart' show horaCorta;
import '../../atajos/data/atajos_repository.dart'
    show AtajosAlmacen, AtajosAlmacenPrefs;
import '../../cursos/domain/sesion_clase.dart';
import '../../eventos/data/eventos_repository.dart';
import '../../eventos/domain/evento.dart';
import '../../finanzas/presentation/formato_finanzas.dart' show montoSoles;
import '../../matix/data/matix_chat_repository.dart'
    show BloqueOpciones, ChatTurno;
import '../../matix/domain/respuesta_asistente.dart';
import '../../planificador/domain/disponibilidad.dart';
import '../../tareas/data/tareas_repository.dart';
import '../../tareas/domain/siguiente_hueco.dart';
import '../../tareas/domain/tarea.dart';
import '../../../widgets/captura_linea.dart' show kAvisoMinutos;
import '../../eventos/domain/borrador_evento.dart'
    show recordatorioPorDefectoMin;
import '../../eventos/domain/recordatorio_evento.dart';
import '../aprendizaje/aprendizaje_repository.dart';
import '../entender/aprendido.dart' show aprenderMitad;
import '../entender/cosa.dart';
import '../entender/entender.dart' show diceDia, reTemprano;
import '../entender/momentos.dart';
import '../entender/tiempo.dart' show tiemposDe;
import '../entender/hora_dudosa.dart';
import '../entender/guardar_cosas.dart' show diaCorto, notaDe;
import '../nlu/memoria.dart';
import 'asunto.dart';
import 'charla.dart';
import 'habitos.dart';
import 'habitos_repository.dart';
import 'pasos.dart';
import 'respuestas.dart';

/// Lo que hay en la agenda para buscar ratos libres de verdad.
class AgendaLibre {
  const AgendaLibre({
    required this.disponibilidad,
    this.eventos = const [],
    this.sesiones = const [],
    this.tareas = const [],
  });
  final DisponibilidadSemanal disponibilidad;
  final List<Evento> eventos;
  final List<SesionClase> sesiones;
  final List<Tarea> tareas;
}

/// La disponibilidad recortada a la mañana, la tarde o la noche.
DisponibilidadSemanal enFranja(DisponibilidadSemanal d, String? franja) {
  if (franja == null) return d;
  final (a, b) = switch (franja) {
    'mañana' => (6, 12),
    'tarde' => (14, 19),
    _ => (19, 24),
  };
  return DisponibilidadSemanal({
    for (final e in d.porDia.entries)
      e.key: e.value.copyWith(
        inicio: franja == 'noche'
            ? 19
            : (e.value.inicio > a ? e.value.inicio : a),
        fin: e.value.fin < b ? e.value.fin : b,
      ),
  });
}

/// Hasta dos ratos libres de [min] minutos, en días distintos, desde
/// [noAntes] y sin pasar de [plazo]. Hora de pared de Lima.
List<DateTime> ratosLibres(
  AgendaLibre a,
  DateTime ahora, {
  required int min,
  DateTime? noAntes,
  DateTime? plazo,
  String? franja,
  String? excluirTareaId,
}) {
  final hoy = DateTime.utc(ahora.year, ahora.month, ahora.day);
  var desde = noAntes != null && noAntes.isAfter(hoy) ? noAntes : ahora;
  final out = <DateTime>[];
  for (var i = 0; i < 2; i++) {
    final dia = DateTime.utc(desde.year, desde.month, desde.day);
    final tope = plazo == null ? 7 : plazo.difference(dia).inDays.clamp(-1, 7);
    if (tope < 0) break;
    HuecoLibre? buscar(String? f) => siguienteHueco(
      ahora: fechas.limaAInstante(desde),
      disponibilidad: enFranja(a.disponibilidad, f),
      eventos: a.eventos,
      sesiones: a.sesiones,
      tareas: a.tareas,
      excluirTareaId: excluirTareaId,
      durMin: min,
      horizonte: tope,
    );
    final h = (franja == null ? null : buscar(franja)) ?? buscar(null);
    if (h == null) break;
    out.add(h.inicio);
    desde = DateTime.utc(h.inicio.year, h.inicio.month, h.inicio.day + 1);
  }
  return out;
}

/// Qué hizo la conversación con un mensaje.
class PasoCharla {
  const PasoCharla(this.turno) : otraCosa = false;
  const PasoCharla.otraCosa() : turno = null, otraCosa = true;
  final ChatTurno? turno;

  /// Es algo distinto: que el chat lo anote y luego se vuelve a preguntar.
  final bool otraCosa;
}

class Conversador {
  Conversador({
    required this.tareas,
    required this.eventos,
    required this.agenda,
    this.habitos,
    this.categorias,
    this.encendida,
    this.aprendizaje,
    AtajosAlmacen? almacen,
  }) : _almacen = almacen ?? AtajosAlmacenPrefs();

  final TareasRepository tareas;
  final EventosRepository eventos;
  final Future<AgendaLibre> Function() agenda;
  final HabitosRepository? habitos;

  /// id → nombre.
  final Future<Map<String, String>> Function()? categorias;

  /// El interruptor "Matix me pregunta lo que falta"; null = encendido.
  final Future<bool> Function()? encendida;

  /// Donde se recuerda si "a las 7" era de la mañana o de la noche.
  final AprendizajeRepository? aprendizaje;
  final AtajosAlmacen _almacen;
  static const _kCharla = 'charla_abierta_v1';

  static const asiEstaBien = 'Así está bien';
  static const noSe = 'No sé';

  Charla? _c;
  bool _leida = false;

  /// Otra área hizo una pregunta ("¿cuánto fue?"): la respuesta es suya.
  bool _cede = false;

  bool get abierta => _c?.abierta ?? false;
  Charla? get charla => _c;

  // ── Empezar ──────────────────────────────────────────────────────────────

  /// Tras guardar [cosa]: el mismo turno con la primera pregunta pegada, o
  /// [base] tal cual si no hay nada útil que preguntar.
  Future<ChatTurno> empezar(
    Cosa cosa, {
    required bool esEvento,
    required String id,
    required ChatTurno base,
    required DateTime ahora,
    bool aviso = true,
  }) async {
    try {
      if (!(await encendida?.call() ?? true)) return base;
      final c = Charla(
        esEvento: esEvento,
        id: id,
        titulo: cosa.titulo.trim(),
        asunto: asuntoDe(
          cosa.titulo,
          tipo: cosa.tipo,
          conHora: cosa.conHora,
          dicho: cosa.texto,
        ),
        tocada: ahora,
        inicio: cosa.inicio,
        conHora: cosa.conHora,
        franja: cosa.franja,
        noAntes: cosa.noAntes,
        aviso: aviso,
        temprano:
            !cosa.conHora &&
            cosa.franja == 'mañana' &&
            reTemprano.hasMatch(fechas.normFecha(cosa.texto)),
      );
      // Al guardar pudo quedar con una hora puesta por mí, o sin fecha.
      void segunQuedo(DateTime? i, bool conHora) {
        if (!cosa.pideHora) return;
        c
          ..inicio = i
          ..conHora = conHora
          ..franja = conHora || i == null || cosa.momento != null
              ? null
              : cosa.franja
          ..propuesta = conHora ? cosa.franja : null
          ..deMomento = cosa.momento != null;
      }

      if (esEvento) {
        final e = (await eventos.listar()).where((x) => x.id == id).firstOrNull;
        if (e != null) segunQuedo(fechas.ahoraLima(e.iniciaEn), !e.todoElDia);
        final u = e?.ubicacion?.trim() ?? '';
        if (u.isNotEmpty) c.lugar = u;
        c.nota = _otraNota(e?.descripcion, cosa);
      } else {
        final t = await tareas.obtener(id);
        final v = t.venceEn == null ? null : fechas.ahoraLima(t.venceEn!);
        segunQuedo(v, v != null && !(v.hour == 23 && v.minute == 59));
        c.nota = _otraNota(t.nota, cosa);
      }
      final h = await _habitos(ahora);
      c.cola = planPreguntas(c, h, recurrente: cosa.recurrencia != null);
      // Una hora sin aclarar va primero: de eso depende que el aviso suene
      // cuando toca.
      if (cosa.dudaHora) {
        c.cola = [
          Pregunta.mitad,
          ...c.cola.where((p) => p != Pregunta.mitad),
        ].take(Charla.maxPreguntas).toList();
        base = _sinCorregirHora(base, cosa.alternativa);
      }
      _c = c;
      _leida = true;
      _cede = false;
      final u = base.deshacer;
      if (u != null) {
        // Deshacer lo primero quita también lo que se le sumó después.
        base = ChatTurno(
          respuesta: base.respuesta,
          toolsUsadas: base.toolsUsadas,
          tablasCambiadas: base.tablasCambiadas,
          opciones: base.opciones,
          guardado: base.guardado,
          tarjetas: base.tarjetas,
          correcciones: base.correcciones,
          noEntendido: base.noEntendido,
          deshacer: DeshacerAccion(
            etiqueta: u.etiqueta,
            ejecutar: () async {
              final r = await u.ejecutar();
              if (c.id != id) await eventos.borrar(c.id);
              if (identical(_c, c)) await cerrar();
              return r;
            },
          ),
        );
      }
      if (c.cola.isEmpty) {
        await _guardar();
        return base;
      }
      final q = await _siguiente(ahora, h);
      return _con(base, q.respuesta, q.opciones, correcciones: q.correcciones);
    } catch (_) {
      // Preguntar es un extra: si algo falla, lo guardado ya está.
      _c = null;
      return base;
    }
  }

  /// Con la pregunta de mañana o noche abierta, el botón de la otra hora
  /// diría lo mismo dos veces.
  static ChatTurno _sinCorregirHora(ChatTurno t, DateTime? alt) => alt == null
      ? t
      : ChatTurno(
          respuesta: t.respuesta,
          toolsUsadas: t.toolsUsadas,
          tablasCambiadas: t.tablasCambiadas,
          opciones: t.opciones,
          guardado: t.guardado,
          tarjetas: t.tarjetas,
          correcciones: [
            for (final x in t.correcciones)
              if (!x.etiqueta.endsWith(horaCorta(alt))) x,
          ],
          noEntendido: t.noEntendido,
          deshacer: t.deshacer,
        );

  // ── Responder ────────────────────────────────────────────────────────────

  /// null si no hay conversación abierta (y no es una corrección de la que se
  /// acaba de cerrar).
  Future<PasoCharla?> responder(
    String texto,
    DateTime ahora, {
    MemoriaConversacion? memoria,
  }) async {
    if (!_leida) await _cargar(ahora, maximo: const Duration(minutes: 10));
    final c = _c;
    if (c == null) return null;
    if (_cede) {
      _cede = false;
      return const PasoCharla.otraCosa();
    }
    final reciente = ahora.difference(c.tocada).inMinutes.abs() <= 10;
    final cat = RegExp(
      r'^ponla en la categoria (.+)$',
    ).firstMatch(fechas.normFecha(texto).trim());
    if (cat != null && reciente && !c.esEvento) {
      return PasoCharla(await _categoria(c, cat[1]!));
    }
    if (reciente &&
        c.lugar != null &&
        RegExp(
          r'^quita(?:r|le)? el lugar$',
        ).hasMatch(fechas.normFecha(texto).trim())) {
      return PasoCharla(await _quitarLugar(c, ahora));
    }
    if (!c.abierta) {
      if (!reciente) return null;
      if (fechas.normFecha(texto).trim() == 'asi esta bien') {
        return PasoCharla(_turno('Dale, «${c.titulo}» quedó guardado.'));
      }
      final t = await _corregir(c, texto, ahora, memoria);
      return t == null ? null : PasoCharla(t);
    }
    // Una pregunta vieja no se come lo que diga hoy: solo si la retomó.
    if (ahora.difference(c.tocada) > const Duration(hours: 24)) {
      await cerrar();
      return null;
    }
    c.tocada = ahora;
    if (c.borrando) return PasoCharla(await _confirmarBorrar(c, texto, ahora));

    final p = c.actual!;
    final n = fechas.normFecha(texto).trim();
    final op = c.opciones
        .where((o) => fechas.normFecha(o.texto).trim() == n)
        .firstOrNull;
    final cuando = op?.inicio;
    if (op != null && cuando != null) {
      return PasoCharla(
        await _dato(
          c,
          p,
          Respuesta(
            Que.dato,
            dia: DateTime.utc(cuando.year, cuando.month, cuando.day),
            inicio: op.conHora ? cuando : null,
          ),
          ahora,
          memoria,
          hueco: op.minutos,
        ),
      );
    }
    if (p == Pregunta.pasos) {
      final editados = editarPasos(c.pasos, texto);
      if (editados != null) {
        c.pasos = editados;
        if (editados.isEmpty)
          return PasoCharla(await _saltar(c, 'salto', ahora));
        return PasoCharla(await _repreguntar(c, 'Cambiado.', ahora));
      }
    }
    final mom = p.esFecha && p != Pregunta.hueco ? sacarMomentos(texto) : null;
    final r = leerRespuesta(
      p,
      mom?.texto ?? texto,
      ahora,
      diaYa: _dia(c),
      horaYa: c.conHora ? c.inicio : null,
    );
    switch (r.que) {
      case Que.dato:
        if (r.franja != null) c.temprano = reTemprano.hasMatch(n);
        return PasoCharla(
          await _dato(
            c,
            p,
            r,
            ahora,
            memoria,
            momento: _momentoDe(mom, r, ahora, _dia(c)),
          ),
        );
      case Que.otraCosa:
        return const PasoCharla.otraCosa();
      case Que.cancelar:
        c.borrando = true;
        await _guardar();
        return PasoCharla(
          _turno(
            '¿Borro «${c.titulo}»?',
            opciones: const ['Sí, bórralo', 'No, déjalo'],
          ),
        );
      case Que.corte:
        await _anotar(c, p, 'corte');
        return PasoCharla(await _fin(c, '', ahora));
      case Que.salto:
        return PasoCharla(await _saltar(c, 'salto', ahora));
      case Que.noSe:
        return PasoCharla(await _saltar(c, 'no_se', ahora));
      case Que.noEntendi:
        final t = await _corregir(c, texto, ahora, memoria);
        if (t != null) return PasoCharla(await _seguirTras(c, t, ahora));
        c.raras++;
        if (c.raras >= 2) {
          await _anotar(c, p, 'no_entendi');
          return PasoCharla(
            await _fin(c, 'No te sigo, y no quiero marearte.', ahora),
          );
        }
        return PasoCharla(await _repreguntar(c, 'Eso no lo entendí.', ahora));
    }
  }

  Future<ChatTurno> _saltar(Charla c, String como, DateTime ahora) async {
    final p = c.actual!;
    await _anotar(c, p, como);
    if (p == Pregunta.pasos) c.pasos = [];
    final h = await _habitos(ahora);
    return _seguir(
      c,
      p == Pregunta.mitad || p == Pregunta.hora && c.conHora
          ? 'Lo dejo ${_cuando(c, ahora)}.'
          : como == 'no_se'
          ? (p.esFecha && p != Pregunta.hueco && c.inicio == null
                ? 'Normal, lo dejo sin fecha.'
                : 'No pasa nada, lo vemos después.')
          : 'Dale.',
      ahora,
      h,
    );
  }

  /// Vuelve a la pregunta después de anotar otra cosa.
  Future<ChatTurno> volver(ChatTurno otro, DateTime ahora) async {
    final c = _c;
    if (c == null || !c.abierta) return otro;
    c.tocada = ahora;
    if (otro.opciones != null || otro.respuesta.contains('¿')) {
      _cede = true;
      return otro;
    }
    if (!await _refrescar(c)) {
      await cerrar();
      return otro;
    }
    await _guardar();
    return _con(
      otro,
      'Volviendo a «${c.titulo}»: ${await _textoPregunta(c, ahora)}',
      c.opciones.map((o) => o.texto).toList(),
    );
  }

  /// Al abrir el chat: lo que quedó a medias hace menos de un día, o null.
  Future<ChatTurno?> pendiente(DateTime ahora) async {
    await _cargar(ahora, maximo: const Duration(hours: 24));
    final c = _c;
    if (c == null || !c.abierta) return null;
    if (ahora.difference(c.tocada) > const Duration(hours: 24) ||
        !await _existe(c)) {
      await cerrar();
      return null;
    }
    c.tocada = ahora;
    await _armarOpciones(c, ahora, await _habitos(ahora));
    await _guardar();
    return _turno(
      'Quedó pendiente «${c.titulo}». ${await _textoPregunta(c, ahora)}',
      opciones: [for (final o in c.opciones) o.texto],
    );
  }

  /// Pudo moverlo o borrarlo por otro lado: se vuelve a leer. false: ya no
  /// existe.
  Future<bool> _refrescar(Charla c) async {
    try {
      if (c.esEvento) {
        final e = (await eventos.listar())
            .where((x) => x.id == c.id)
            .firstOrNull;
        if (e == null) return false;
        c
          ..inicio = fechas.ahoraLima(e.iniciaEn)
          ..conHora = !e.todoElDia;
        return true;
      }
      final t = (await tareas.listar()).where((x) => x.id == c.id).firstOrNull;
      if (t == null || t.completada) return false;
      final v = t.venceEn == null ? null : fechas.ahoraLima(t.venceEn!);
      c
        ..inicio = v
        ..conHora = v != null && !(v.hour == 23 && v.minute == 59);
      return true;
    } catch (_) {
      return true;
    }
  }

  Future<void> _cargar(DateTime ahora, {required Duration maximo}) async {
    if (_leida) return;
    try {
      final s = await _almacen.leer(_kCharla);
      if (s == null || s.isEmpty) {
        _leida = true;
        return;
      }
      final c = Charla.fromJson(jsonDecode(s) as Map<String, dynamic>);
      if (ahora.difference(c.tocada) > maximo) return;
      _leida = true;
      _c = c;
    } catch (_) {
      _leida = true;
    }
  }

  Future<bool> _existe(Charla c) async {
    try {
      return c.esEvento
          ? (await eventos.listar()).any((e) => e.id == c.id)
          : (await tareas.listar()).any((t) => t.id == c.id && !t.completada);
    } catch (_) {
      return true;
    }
  }

  /// Deja la conversación (lo guardado se queda).
  Future<void> cerrar() async {
    _c = null;
    await _guardar();
  }

  // ── Aplicar un dato ──────────────────────────────────────────────────────

  Future<ChatTurno> _dato(
    Charla c,
    Pregunta p,
    Respuesta r,
    DateTime ahora,
    MemoriaConversacion? memoria, {
    int? hueco,
    MomentoDicho? momento,
  }) async {
    if (r.que != Que.dato) return _repreguntar(c, 'Eso no lo entendí.', ahora);
    if (r.noAntes != null) {
      // "esta semana no puedo": se respeta y se ofrecen días desde ahí.
      c.noAntes = r.noAntes;
      c.inicio = null;
      await _notas(c);
      return _repreguntar(
        c,
        'Entonces desde el ${diaCorto(r.noAntes!)}.',
        ahora,
      );
    }
    r = _segunLoQueEs(c, p, r);
    // Lo que dijo se cuenta; la hora que pongo yo, no.
    final dicha = r;
    _Propuesta? x;
    final f = r.franja;
    if (r.inicio == null && r.dia != null && p.esFecha && p != Pregunta.hueco) {
      if (f != null) {
        final l = momento == null
            ? const <DateTime>[]
            : await _horasMomento(
                c,
                momento,
                momento.sinDia ? null : r.dia,
                ahora,
              );
        x = l.isNotEmpty
            ? (horas: l, segura: true)
            : await _proponer(c, r.dia!, f, ahora, await _habitos(ahora));
        if (x != null) r = _con0(x.horas.first);
      } else if (c.conHora) {
        // "mejor el viernes" no pierde la hora que ya tenía.
        r = _con0(_aLas(r.dia!, c.inicio!));
      }
    }
    _Hecho h;
    try {
      h = await _aplicar(c, p, r, ahora, memoria, hueco: hueco);
    } catch (_) {
      return _repreguntar(
        c,
        'No pude guardar ese dato (¿sin internet?). «${c.titulo}» sigue anotado.',
        ahora,
      );
    }
    c.raras = 0;
    await _contar(c, p, dicha, ahora, hueco: hueco);
    var chips = const <ChipCorreccion>[];
    if (x != null) {
      c.propuesta = f;
      final pregunta = !x.segura && c.hechas < Charla.maxPreguntas;
      if (pregunta) {
        c.cola
          ..remove(Pregunta.hora)
          ..insert(0, Pregunta.hora);
      } else {
        chips = _otrasHoras(x.horas);
      }
      h = _Hecho(
        _porAhora(h.dicho, x.segura && momento == null),
        tablas: h.tablas,
        deshacer: h.deshacer,
      );
    }
    if (p == Pregunta.lugar && r.dudoso) {
      chips = const [
        ChipCorreccion(etiqueta: 'Quitar lugar', mensaje: _quitaLugar),
      ];
    }
    if (r.alternativa != null && c.conHora) c.cola.insert(0, Pregunta.mitad);
    final t = await _seguir(c, h.dicho, ahora, await _habitos(ahora));
    return ChatTurno(
      respuesta: t.respuesta,
      toolsUsadas: t.toolsUsadas,
      tablasCambiadas: h.tablas,
      opciones: t.opciones,
      correcciones: [...chips, ...t.correcciones],
      deshacer: h.deshacer == null
          ? null
          : DeshacerAccion(
              ejecutar: () async {
                await h.deshacer!();
                _c = null;
                await _guardar();
                return 'Listo, quité ese dato de «${c.titulo}».';
              },
            ),
    );
  }

  /// "a las 7" como respuesta: si ya se sabe cuál es (lo que va a hacer, "en
  /// la mañana", lo que contestó antes) se usa; si no, `alternativa` queda
  /// puesta y se pregunta.
  Respuesta _segunLoQueEs(Charla c, Pregunta p, Respuesta r) {
    final i = r.inicio, alt = r.alternativa;
    if (i == null || alt == null || p == Pregunta.mitad) return r;
    Respuesta con(DateTime d, {DateTime? otra}) => Respuesta(
      r.que,
      dia: r.dia,
      inicio: d,
      alternativa: otra,
      noAntes: r.noAntes,
    );
    final f = c.franja ?? c.propuesta;
    if (f != null) return con((f == 'mañana') == (i.hour < 12) ? i : alt);
    var x = resolverMitad(
      Cosa(
        tipo: c.esEvento ? TipoCosa.evento : TipoCosa.tarea,
        texto: c.titulo,
        titulo: c.titulo,
        inicio: i,
        conHora: true,
        alternativa: alt,
      ),
    );
    final a = aprendizaje?.yaAprendido(
      TipoAlias.hora,
      claveMitad(i, c.asunto),
    );
    if (a != null && x.dudaHora && a.valor != mitadDe(x.inicio!)) {
      x = x.conLaOtra().copyWith(dudaHora: true);
    }
    final pregunta = x.dudaHora && (a?.usos ?? 0) < 2;
    return con(x.inicio!, otra: pregunta ? x.alternativa : null);
  }

  static MomentoDicho? _momentoDe(
    ({String texto, List<MomentoDicho> dichos, List<int> en})? m,
    Respuesta r,
    DateTime ahora,
    DateTime? diaYa,
  ) => m == null || m.dichos.length != 1 || r.franja == null
      ? null
      : MomentoDicho(
          m.dichos.single.momento,
          m.dichos.single.dicho,
          sinDia:
              diaYa == null &&
              !tiemposDe(fechas.normFecha(m.texto)).any((t) => t.dia),
        );

  // ── La hora que propongo ─────────────────────────────────────────────────

  static const _quitaLugar = 'quita el lugar';

  /// Botones de un toque para arreglar lo que puse yo.
  static bool esAjuste(String mensaje) =>
      mensaje == _quitaLugar || mensaje.startsWith('mejor a las ');

  /// Lo que quedó, si cierra con una hora puesta por mí sin confirmar.
  String? resumenPropuesta(DateTime ahora) {
    final c = _c;
    return c == null || c.propuesta == null || !c.conHora
        ? null
        : 'Quedó así: ${c.titulo}, ${_cuando(c, ahora)}.';
  }

  static Respuesta _con0(DateTime d) => Respuesta(
    Que.dato,
    dia: DateTime.utc(d.year, d.month, d.day),
    inicio: d,
  );

  static DateTime _aLas(DateTime dia, DateTime hora) => DateTime.utc(
    dia.year,
    dia.month,
    dia.day,
    hora.hour,
    hora.minute,
  );

  static String _porAhora(String dicho, bool segura) => dicho.replaceFirst(
    ', anotado.',
    segura ? ', como siempre.' : ' por ahora.',
  );

  static List<ChipCorreccion> _otrasHoras(List<DateTime> l) =>
      chipsHoras(l.skip(1).toList());

  static List<ChipCorreccion> chipsHoras(List<DateTime> l) => [
    for (final d in l)
      ChipCorreccion(
        etiqueta: _may(horaCorta(d)),
        mensaje: 'mejor a las ${horaCorta(d)}',
      ),
  ];

  /// "mañana en la tarde" no puede avisar: qué hora ponerle. `segura` si es
  /// la que repite para ese asunto; si no, se pone igual y se pregunta.
  Future<_Propuesta?> _proponer(
    Charla c,
    DateTime dia,
    String franja,
    DateTime ahora,
    Habitos h,
  ) async {
    final l = await _horas(c, dia, franja, ahora, h);
    if (l.isEmpty) return null;
    final fija = c.temprano ? h.tempranoFijo : h.horaFija(c.asunto, franja);
    return (
      horas: l,
      segura: fija != null && (l.first.hour, l.first.minute) == fija,
    );
  }

  /// La hora para algo recién dicho, antes de guardarlo: "mañana en la tarde",
  /// "saliendo del trabajo". Vacía si no hay de dónde sacarla.
  Future<List<DateTime>> horasPara(Cosa cosa, DateTime ahora) async {
    final dia = cosa.dia;
    if (dia == null) return const [];
    final c = Charla(
      esEvento: cosa.tipo == TipoCosa.evento,
      id: '',
      titulo: cosa.titulo,
      asunto: asuntoDe(cosa.titulo, tipo: cosa.tipo, dicho: cosa.texto),
      tocada: ahora,
      temprano:
          cosa.franja == 'mañana' &&
          reTemprano.hasMatch(fechas.normFecha(cosa.texto)),
    );
    final m = cosa.momento;
    if (m != null) return _horasMomento(c, m, m.sinDia ? null : dia, ahora);
    final f = cosa.franja!;
    final h = await _habitos(ahora);
    final l = await _horas(c, dia, f, ahora, h);
    // "en la tarde" dicho de noche, sin decir el día: la de mañana.
    if (!diceDia(cosa) && (l.isEmpty || franjaDe(l.first) != f)) {
      return _horas(c, dia.add(const Duration(days: 1)), f, ahora, h);
    }
    return l;
  }

  /// "saliendo del trabajo": cuando acaba lo que haya de trabajo ese día (o el
  /// próximo que haya, si no dijo cuál). Las comidas tienen su hora de siempre.
  Future<List<DateTime>> _horasMomento(
    Charla c,
    MomentoDicho d,
    DateTime? dia,
    DateTime ahora,
  ) async {
    final m = d.momento;
    final hoy = DateTime.utc(ahora.year, ahora.month, ahora.day);
    AgendaLibre? a;
    try {
      a = await _agendaPronto();
    } catch (_) {}
    final re = m.bloque == null ? null : RegExp(m.bloque!);
    final desde = ahora.add(const Duration(minutes: kAvisoMinutos));
    final paso = m.antes ? -30 : 30;
    if (m.enRato) {
      // "Mañana más tarde" ya no es dentro de un rato: en la tarde.
      if (dia != null && dia.isAfter(hoy)) {
        return [for (final h in const [15, 17, 19]) dia.add(Duration(hours: h))];
      }
      final min = ahora.hour * 60 + ahora.minute + 120;
      final base = hoy.add(Duration(minutes: (min / 30).ceil() * 30));
      final l = [
        for (var i = 0; i < 3; i++) base.add(Duration(hours: i)),
      ].where((h) => h.day == hoy.day && h.hour < 23).toList();
      if (l.isNotEmpty) return l;
      // Casi medianoche: lo primero de mañana.
      final manana = hoy.add(const Duration(days: 1));
      return [for (final h in const [9, 10, 11]) manana.add(Duration(hours: h))];
    }
    for (var k = 0; k < (dia == null ? 8 : 1); k++) {
      final x = dia ?? hoy.add(Duration(days: k));
      int? base = m.hora;
      if (re != null) {
        if (a == null) return const [];
        final suyos = ocupadosDelDia(
          x,
          eventos: [
            for (final e in a.eventos)
              if (re.hasMatch(fechas.normFecha(e.titulo))) e,
          ],
          sesiones: m.esClase ? a.sesiones : const [],
        );
        if (suyos.isEmpty) continue;
        base = m.antes
            ? suyos.map((f) => f.ini).reduce((p, q) => p < q ? p : q) - 30
            : suyos.map((f) => f.fin).reduce((p, q) => p > q ? p : q);
      }
      final l = [
        for (var i = 0; i < 3; i++) x.add(Duration(minutes: base! + paso * i)),
      ].where((h) => h.day == x.day && h.isAfter(desde)).toList();
      if (l.isNotEmpty) return l;
    }
    return const [];
  }

  /// La agenda sin hacer esperar el guardado si no hay internet.
  Future<AgendaLibre> _agendaPronto() =>
      agenda().timeout(const Duration(milliseconds: 1500));

  /// Hasta tres horas de esa parte del día: primero la suya, sin las que ya
  /// pasaron (ni las que no dan tiempo de avisar) ni las ocupadas.
  Future<List<DateTime>> _horas(
    Charla c,
    DateTime dia,
    String franja,
    DateTime ahora,
    Habitos h,
  ) async {
    final suya = c.temprano ? h.temprano : h.hora(c.asunto, franja);
    final (ini, fin) = switch (franja) {
      'mañana' => c.temprano ? (7, 12) : (9, 12),
      'tarde' => (15, 19),
      _ => (19, 23),
    };
    DateTime a(int min) => dia.add(Duration(minutes: min));
    final desde = ahora.add(const Duration(minutes: kAvisoMinutos));
    bool sirve(DateTime d) => d.isAfter(desde);
    var l = <DateTime>{
      if (suya != null) a(suya.$1 * 60 + suya.$2),
      for (var k = ini; k < fin; k++) a(k * 60),
    }.where(sirve).toList();
    if (l.isEmpty) {
      // Esa parte de hoy ya pasó: lo que queda del día.
      l = [for (var k = ini; k < 24; k++) a(k * 60)].where(sirve).toList();
    }
    try {
      final ag = await _agendaPronto();
      final ocupado = ocupadosDelDia(
        dia,
        eventos: ag.eventos.where((e) => e.id != c.id).toList(),
        sesiones: ag.sesiones,
        tareas: ag.tareas,
        excluirTareaId: c.id,
      );
      final min = _porDefecto(c);
      final libres = l.where((d) {
        final m = d.hour * 60 + d.minute;
        return !ocupado.any((f) => f.ini < m + min && f.fin > m);
      }).toList();
      if (libres.isNotEmpty) l = libres;
      // Queda poco de esa parte del día: las que siguen, para poder elegir.
      for (var k = fin; k < 22 && l.length < 3; k++) {
        final d = a(k * 60);
        final m = k * 60;
        if (l.isEmpty || !sirve(d) || l.contains(d)) continue;
        if (!ocupado.any((f) => f.ini < m + min && f.fin > m)) l.add(d);
      }
    } catch (_) {}
    // La que ya está puesta va primero, para confirmarla con un toque.
    final ya = c.inicio;
    if (c.propuesta != null && c.conHora && ya != null && l.contains(ya)) {
      l = [ya, ...l.where((d) => d != ya)];
    }
    return l.take(3).toList();
  }

  Future<ChatTurno> _quitarLugar(Charla c, DateTime ahora) async {
    final antes = c.lugar;
    c.lugar = null;
    final _Hecho h;
    try {
      if (c.esEvento) {
        await eventos.actualizar(c.id, {'ubicacion': null});
        h = _Hecho(
          '',
          tablas: const ['eventos'],
          deshacer: () => eventos.actualizar(c.id, {'ubicacion': antes}),
        );
      } else {
        h = await _tarea(c, {'nota': _nota(c)}, '');
      }
    } catch (_) {
      c.lugar = antes;
      return _turno('No pude quitarlo (¿sin internet?).');
    }
    final t = c.abierta
        ? await _repreguntar(c, 'Listo, sin lugar.', ahora)
        : _turno('Listo, «${c.titulo}» quedó sin lugar.');
    return ChatTurno(
      respuesta: t.respuesta,
      toolsUsadas: const [],
      tablasCambiadas: h.tablas,
      opciones: t.opciones,
      deshacer: DeshacerAccion(
        ejecutar: () async {
          await h.deshacer!();
          c.lugar = antes;
          return 'Listo, volvió el lugar.';
        },
      ),
    );
  }

  Future<_Hecho> _aplicar(
    Charla c,
    Pregunta p,
    Respuesta r,
    DateTime ahora,
    MemoriaConversacion? memoria, {
    int? hueco,
  }) async {
    switch (p) {
      case Pregunta.mitad:
        final repo = aprendizaje;
        if (repo != null) aprenderMitad(c.asunto, r.inicio!, repo);
        return _ponerFecha(c, r, ahora, memoria);
      case Pregunta.cuando || Pregunta.limite || Pregunta.cita || Pregunta.hora:
        return _ponerFecha(c, r, ahora, memoria, minutos: hueco);
      case Pregunta.hueco:
        final i = r.inicio;
        if (i == null) {
          // Dijo solo el día: el primer rato libre de ese día.
          final h = await _primerHueco(c, r.dia!, r.franja, ahora);
          if (h == null) {
            throw StateError('sin hueco');
          }
          return _separar(c, h, ahora);
        }
        return _separar(c, i, ahora, revisar: hueco == null);
      case Pregunta.papeles:
        if (r.si == true) return const _Hecho('Buenazo, ya tienes todo.');
        final que = r.texto == null
            ? 'Juntar lo que piden'
            : 'Conseguir ${_min(r.texto!)}';
        return _subtareas(c, [que], 'Te puse un paso antes: ${_min(que)}.');
      case Pregunta.duracion:
        c.minutos = r.minutos;
        return _Hecho('${_may(duracionDicha(r.minutos!))}, anotado.');
      case Pregunta.pasos || Pregunta.paso:
        if (r.si == false) {
          c.pasos = [];
          return const _Hecho('Sin pasos, entonces.');
        }
        final l = r.texto == null
            ? c.pasos
            : [r.texto!, ...c.pasos.where((x) => !mismaPalabra(x, r.texto!))];
        return _subtareas(
          c,
          l,
          'Guardé ${l.length} pasos. Empiezas por: ${_min(l.first)}.',
        );
      case Pregunta.lugar:
        final antes = c.lugar;
        c.lugar = r.texto;
        final dicho = r.dudoso
            ? '«${r.texto}» no me suena, lo puse como lugar.'
            : '${r.texto}, anotado.';
        if (c.esEvento) {
          await eventos.actualizar(c.id, {'ubicacion': r.texto});
          final id = c.id;
          return _Hecho(
            dicho,
            tablas: const ['eventos'],
            deshacer: () => eventos.actualizar(id, {'ubicacion': antes}),
          );
        }
        return _conNota(c, dicho);
      case Pregunta.tope:
        c.tope = r.monto;
        return _conNota(c, 'Hasta ${montoSoles(r.monto!)}, anotado.');
      case Pregunta.repite:
        if (r.si != true) return const _Hecho('Solo esta vez, entonces.');
        c.mensual = true;
        final dia = c.inicio?.day;
        if (c.esEvento || dia == null) {
          return const _Hecho(
            'Cuando sepas el día le pongo que se repite cada mes.',
          );
        }
        return _tarea(c, {
          'repeticion': Repeticion.mensual.name,
          'repeticion_dia': dia,
        }, 'Cada mes, listo.');
      case Pregunta.lista:
        if (r.si != true) return const _Hecho('Sin lista, entonces.');
        if (!c.esEvento) {
          return _subtareas(
            c,
            listaDeViaje,
            'Te armé la lista: ${listaDeViaje.length} cosas para alistar.',
          );
        }
        final dia = c.inicio?.subtract(const Duration(days: 1));
        final t = await tareas.crear(
          titulo: 'Alistar: ${c.titulo}',
          venceEn: dia == null
              ? null
              : fechas.limaAInstante(
                  DateTime.utc(dia.year, dia.month, dia.day, 23, 59),
                ),
        );
        for (final (i, s) in listaDeViaje.indexed) {
          await tareas.crearSubtarea(tareaId: t.id, titulo: s, orden: i);
        }
        return _Hecho(
          'Te dejé la tarea «Alistar: ${c.titulo}» con ${listaDeViaje.length} cosas.',
          tablas: const ['tareas'],
          deshacer: () => tareas.borrar(t.id),
        );
    }
  }

  Future<_Hecho> _ponerFecha(
    Charla c,
    Respuesta r,
    DateTime ahora,
    MemoriaConversacion? memoria, {
    int? minutos,
  }) async {
    final conHora = r.inicio != null;
    final pared = r.inicio ?? r.dia!;
    final previo = (c.inicio, c.conHora, c.franja, c.separado, c.propuesta);
    c
      ..inicio = pared
      ..conHora = conHora
      ..franja = conHora ? null : r.franja ?? c.franja
      ..propuesta = null
      ..noAntes = null;
    var dicho = '${_may(_cuando(c, ahora))}, anotado.';
    // El mismo aviso que si hubiera dicho la hora desde el inicio.
    String avisa(int min) => ' Te aviso $min minutos antes.';
    void atras() {
      c
        ..inicio = previo.$1
        ..conHora = previo.$2
        ..franja = previo.$3
        ..separado = previo.$4
        ..propuesta = previo.$5;
    }

    try {
      final _Hecho h;
      if (c.esEvento) {
        final e = (await eventos.listar()).firstWhere((x) => x.id == c.id);
        final fin = conHora
            ? pared.add(
                e.todoElDia || e.terminaEn == null
                    ? const Duration(hours: 1)
                    : e.terminaEn!.difference(e.iniciaEn),
              )
            : null;
        // Si ya tenía hora manda el aviso que tenía (o que apagó).
        final offset = !conHora
            ? null
            : !e.todoElDia
            ? e.recordatorioOffsetMin
            : c.aviso
            ? recordatorioPorDefectoMin
            : null;
        if (offset != null && e.todoElDia) dicho += avisa(offset);
        await eventos.actualizar(c.id, {
          'inicia_en': _iso(pared),
          'termina_en': fin == null ? null : _iso(fin),
          'todo_el_dia': !conHora,
          'recordatorio_offset_min': offset,
          'recordar_en': momentoRecordatorio(
            fechas.limaAInstante(pared),
            offset,
          )?.toUtc().toIso8601String(),
        });
        h = _Hecho(
          dicho,
          tablas: const ['eventos'],
          deshacer: () => eventos.actualizar(e.id, {
            'inicia_en': e.iniciaEn.toUtc().toIso8601String(),
            'termina_en': e.terminaEn?.toUtc().toIso8601String(),
            'todo_el_dia': e.todoElDia,
            'recordatorio_offset_min': e.recordatorioOffsetMin,
            'recordar_en': e.recordarEn?.toUtc().toIso8601String(),
          }),
        );
      } else if (conHora &&
          c.asunto == Asunto.reunion &&
          (c.actual == Pregunta.cita || c.actual == Pregunta.hora)) {
        h = await _hacerEvento(c, pared, dicho);
      } else {
        // Sin hora vale hasta el final del día, como en Tareas.
        final plazo = conHora
            ? pared
            : DateTime.utc(pared.year, pared.month, pared.day, 23, 59);
        final fin = minutos == null
            ? null
            : pared.add(Duration(minutes: minutos));
        if (fin != null) c.separado = pared;
        final t = await tareas.obtener(c.id);
        final antes = !conHora
            ? null
            : previo.$2 && t.venceEn != null
            ? (t.recordarEn == null
                  ? null
                  : t.venceEn!.difference(t.recordarEn!))
            : c.aviso
            ? const Duration(minutes: kAvisoMinutos)
            : null;
        if (antes != null && !previo.$2) dicho += avisa(antes.inMinutes);
        h = await _tarea(c, {
          'vence_en': _iso(plazo),
          'recordar_en': antes == null ? null : _iso(pared.subtract(antes)),
          if (fin != null) 'bloque_inicio': _iso(pared),
          if (fin != null) 'bloque_fin': _iso(fin),
          'nota': _nota(c),
        }, dicho);
      }
      memoria?.recordar(
        Referente(
          tipo: c.esEvento ? 'evento' : 'tarea',
          id: c.id,
          titulo: c.titulo,
          cuando: ahora,
          fecha: pared,
        ),
      );
      return h;
    } catch (_) {
      atras();
      rethrow;
    }
  }

  /// Una reunión con hora vive en el calendario, no en Tareas.
  Future<_Hecho> _hacerEvento(Charla c, DateTime pared, String dicho) async {
    final viejo = c.id;
    final e = await eventos.crear(
      titulo: c.titulo,
      iniciaEn: fechas.limaAInstante(pared),
      terminaEn: fechas.limaAInstante(pared.add(const Duration(hours: 1))),
      ubicacion: c.lugar,
      descripcion: _nota(c),
      recordatorioOffsetMin: c.aviso ? recordatorioPorDefectoMin : null,
    );
    await tareas.borrar(viejo);
    c
      ..esEvento = true
      ..id = e.id;
    return _Hecho(
      '$dicho Ya está en tu calendario${c.aviso ? ' y te aviso $recordatorioPorDefectoMin minutos antes' : ''}.',
      tablas: const ['tareas', 'eventos'],
      deshacer: () async {
        await tareas.restaurar(viejo);
        await eventos.borrar(e.id);
      },
    );
  }

  Future<_Hecho> _tarea(
    Charla c,
    Map<String, dynamic> cambios,
    String dicho,
  ) async {
    final t = await tareas.obtener(c.id);
    await tareas.actualizar(c.id, cambios);
    final todo = <String, dynamic>{
      'vence_en': t.venceEn?.toUtc().toIso8601String(),
      'recordar_en': t.recordarEn?.toUtc().toIso8601String(),
      'bloque_inicio': t.bloqueInicio?.toUtc().toIso8601String(),
      'bloque_fin': t.bloqueFin?.toUtc().toIso8601String(),
      'nota': t.nota,
      'repeticion': t.repeticion?.name,
      'repeticion_dia': t.repeticionDia,
    };
    return _Hecho(
      dicho,
      tablas: const ['tareas'],
      deshacer: () =>
          tareas.actualizar(t.id, {for (final k in cambios.keys) k: todo[k]}),
    );
  }

  Future<_Hecho> _conNota(Charla c, String dicho) async {
    if (!c.esEvento) return _tarea(c, {'nota': _nota(c)}, dicho);
    await eventos.actualizar(c.id, {'descripcion': _nota(c)});
    return _Hecho(dicho, tablas: const ['eventos']);
  }

  Future<void> _notas(Charla c) async {
    try {
      await _conNota(c, '');
    } catch (_) {}
  }

  /// La nota sin lo que ya se lleva aparte ("En la tarde").
  static String? _otraNota(String? nota, Cosa cosa) {
    final t = (nota ?? '').replaceFirst(notaDe(cosa, momento: false) ?? '', '').trim();
    return t.isEmpty ? null : t;
  }

  static String? _nota(Charla c) {
    final l = [
      ?c.nota,
      if (c.franja != null) 'En la ${c.franja}',
      if (c.noAntes != null) 'No antes del ${diaCorto(c.noAntes!)}',
      if (c.lugar != null && !c.esEvento) 'Lugar: ${c.lugar}',
      if (c.tope != null) 'Gastar hasta ${montoSoles(c.tope!)}',
    ];
    return l.isEmpty ? null : l.join('. ');
  }

  Future<_Hecho> _subtareas(Charla c, List<String> l, String dicho) async {
    final ids = <String>[];
    for (final (i, s) in l.indexed) {
      ids.add(
        (await tareas.crearSubtarea(
          tareaId: c.id,
          titulo: s,
          orden: c.nPasos + i,
        )).id,
      );
    }
    c.nPasos += l.length;
    c.pasos = [];
    return _Hecho(
      dicho,
      tablas: const ['tareas'],
      deshacer: () async {
        for (final id in ids) {
          await tareas.borrarSubtarea(id);
        }
      },
    );
  }

  // ── Ratos libres ─────────────────────────────────────────────────────────

  /// Separa [pared] en la agenda. El plazo de la tarea no se toca.
  Future<_Hecho> _separar(
    Charla c,
    DateTime pared,
    DateTime ahora, {
    bool revisar = false,
  }) async {
    final min = c.minutos ?? _porDefecto(c);
    final fin = pared.add(Duration(minutes: min));
    var ojo = '';
    if (revisar) {
      try {
        final a = await agenda();
        final ini = pared.hour * 60 + pared.minute;
        final choca = ocupadosDelDia(
          DateTime.utc(pared.year, pared.month, pared.day),
          eventos: a.eventos,
          sesiones: a.sesiones,
          tareas: a.tareas,
          excluirTareaId: c.esEvento ? null : c.id,
        ).any((f) => f.ini < ini + min && f.fin > ini);
        if (choca) ojo = ' Ojo: a esa hora ya tienes algo.';
      } catch (_) {}
    }
    c.separado = pared;
    final dicho =
        'Separado: ${_momento(pared, ahora)}, ${duracionDicha(min)}.'
        '${c.aviso ? ' Te aviso $kAvisoMinutos minutos antes.' : ''}$ojo';
    final avisar = c.aviso
        ? _iso(pared.subtract(const Duration(minutes: kAvisoMinutos)))
        : null;
    if (!c.esEvento) {
      return _tarea(c, {
        // Si el plazo ya tenía su aviso, ese no se toca.
        if (!c.conHora) 'recordar_en': avisar,
        'bloque_inicio': _iso(pared),
        'bloque_fin': _iso(fin),
      }, dicho);
    }
    // El examen es el evento; el rato para prepararlo es una tarea aparte.
    final t = await tareas.crear(
      titulo: 'Preparar: ${c.titulo}',
      venceEn: fechas.limaAInstante(fin),
    );
    await tareas.actualizar(t.id, {
      'recordar_en': avisar,
      'bloque_inicio': _iso(pared),
      'bloque_fin': _iso(fin),
    });
    return _Hecho(
      '$dicho Quedó como tarea aparte.',
      tablas: const ['tareas'],
      deshacer: () => tareas.borrar(t.id),
    );
  }

  static int _porDefecto(Charla c) => switch (c.asunto) {
    Asunto.grande || Asunto.entrega || Asunto.tramite || Asunto.compra => 60,
    Asunto.llamada || Asunto.pago => 15,
    _ => 30,
  };

  Future<DateTime?> _primerHueco(
    Charla c,
    DateTime dia,
    String? franja,
    DateTime ahora,
  ) async {
    final a = await agenda();
    final hoy = DateTime.utc(ahora.year, ahora.month, ahora.day);
    return siguienteHueco(
      ahora: fechas.limaAInstante(dia == hoy ? ahora : dia),
      disponibilidad: enFranja(a.disponibilidad, franja),
      eventos: a.eventos,
      sesiones: a.sesiones,
      tareas: a.tareas,
      excluirTareaId: c.esEvento ? null : c.id,
      durMin: c.minutos ?? _porDefecto(c),
      horizonte: 0,
    )?.inicio;
  }

  /// Dos ratos libres de verdad, en días distintos y antes del plazo. Si
  /// suele hacerlo en la tarde, primero se buscan ahí.
  Future<List<Opcion>> _huecos(Charla c, DateTime ahora, Habitos h) async {
    final AgendaLibre a;
    try {
      a = await agenda();
    } catch (_) {
      return const []; // sin ver la agenda no se ofrece una hora a ciegas
    }
    final min = c.minutos ?? h.duracion(c.asunto) ?? _porDefecto(c);
    return [
      for (final r in ratosLibres(
        a,
        ahora,
        min: min,
        noAntes: c.noAntes,
        plazo: c.actual == Pregunta.hueco ? _dia(c) : null,
        franja: c.franja ?? h.franja(c.asunto),
        excluirTareaId: c.esEvento ? null : c.id,
      ))
        Opcion(
          _may(_momento(r, ahora)),
          inicio: r,
          conHora: true,
          minutos: min,
        ),
    ];
  }

  // ── Preguntar ────────────────────────────────────────────────────────────

  Future<ChatTurno> _seguir(
    Charla c,
    String dicho,
    DateTime ahora,
    Habitos h,
  ) async {
    final p = c.actual;
    // Dijo el día de la reunión y falta la hora.
    if (p == Pregunta.cita &&
        c.inicio != null &&
        !c.conHora &&
        !c.cola.contains(Pregunta.hora)) {
      c.cola.insert(0, Pregunta.hora);
    }
    final t = await _siguiente(ahora, h);
    return ChatTurno(
      respuesta: '$dicho ${t.respuesta}'.trim(),
      toolsUsadas: const [],
      tablasCambiadas: const [],
      opciones: t.opciones == null ? null : _bloque(t.respuesta, t.opciones!),
      correcciones: t.correcciones,
    );
  }

  Future<ChatTurno> _seguirTras(Charla c, ChatTurno t, DateTime ahora) async {
    return ChatTurno(
      respuesta: '${t.respuesta} ${await _textoPregunta(c, ahora)}',
      toolsUsadas: t.toolsUsadas,
      tablasCambiadas: t.tablasCambiadas,
      deshacer: t.deshacer,
      opciones: _bloque('', [for (final o in c.opciones) o.texto]),
    );
  }

  Future<
    ({
      String respuesta,
      List<String>? opciones,
      List<ChipCorreccion> correcciones,
    })
  >
  _siguiente(DateTime ahora, Habitos h) async {
    final c = _c!;
    c.raras = 0;
    while (c.cola.isNotEmpty && c.hechas < Charla.maxPreguntas) {
      c.actual = c.cola.removeAt(0);
      if (c.actual == Pregunta.pasos && c.pasos.isEmpty) {
        c.pasos = pasosPara(c.titulo).take(3).toList();
      }
      await _armarOpciones(c, ahora, h);
      // Sin ratos libres (o sin poder ver la agenda) no hay nada que ofrecer.
      if (c.actual == Pregunta.hueco && c.opciones.first.inicio == null) {
        continue;
      }
      c.hechas++;
      await _guardar();
      return (
        respuesta: await _textoPregunta(c, ahora),
        opciones: [for (final o in c.opciones) o.texto],
        correcciones: const <ChipCorreccion>[],
      );
    }
    final f = await _fin(c, '', ahora);
    return (
      respuesta: f.respuesta,
      opciones: null,
      correcciones: f.correcciones,
    );
  }

  Future<ChatTurno> _repreguntar(Charla c, String dicho, DateTime ahora) async {
    await _armarOpciones(c, ahora, await _habitos(ahora));
    await _guardar();
    return _turno(
      '$dicho ${await _textoPregunta(c, ahora)}',
      opciones: [for (final o in c.opciones) o.texto],
    );
  }

  Future<String> _textoPregunta(Charla c, DateTime ahora) async {
    final huecos = c.opciones.any((o) => o.minutos != null);
    return switch (c.actual) {
      Pregunta.cuando when c.asunto == Asunto.viaje => '¿Cuándo sales?',
      Pregunta.cuando when huecos => '¿Cuándo lo haces? Tienes libre:',
      Pregunta.cuando => '¿Cuándo lo haces?',
      Pregunta.limite when c.asunto == Asunto.pago => '¿Cuándo vence?',
      Pregunta.limite when c.asunto == Asunto.grande =>
        '¿Para cuándo lo quieres listo?',
      Pregunta.limite => '¿Para cuándo es?',
      Pregunta.cita => '¿Qué día y a qué hora?',
      Pregunta.mitad =>
        '¿${horaConMitad(_deDia(c.inicio!))} o ${_deOtra(c.inicio!)}?',
      Pregunta.hora when c.temprano => 'Temprano, ¿a qué hora?',
      Pregunta.hora when c.propuesta != null =>
        '¿A qué hora de la ${c.propuesta}?',
      Pregunta.hora => '¿A qué hora?',
      Pregunta.papeles => '¿Ya tienes todo lo que piden?',
      Pregunta.duracion => '¿Cuánto crees que te toma?',
      Pregunta.hueco when c.minutos != null =>
        'Te separo ${duracionDicha(c.minutos!)} en tu agenda. ¿Cuál rato te acomoda?',
      Pregunta.hueco => 'Te separo un rato para empezar. ¿Cuál te acomoda?',
      Pregunta.pasos || Pregunta.paso =>
        'Lo partiría así:\n${[for (final (i, p) in c.pasos.indexed) '${i + 1}. $p'].join('\n')}\n'
            '¿Lo dejo así? Puedes decirme «quita el 2», «agrega» algo o por dónde quieres empezar.',
      Pregunta.lugar => '¿Dónde es?',
      Pregunta.tope => '¿Hasta cuánto quieres gastar?',
      Pregunta.repite => '¿Toca cada mes?',
      Pregunta.lista => '¿Te armo la lista de lo que llevas?',
      null => '',
    };
  }

  static DateTime _deDia(DateTime d) =>
      d.hour < 12 ? d : d.subtract(const Duration(hours: 12));
  static String _deOtra(DateTime d) => horaConMitad(
    d.hour < 12 ? d.add(const Duration(hours: 12)) : d,
  ).replaceFirst(RegExp(r'^\S+ '), '');

  Future<void> _armarOpciones(Charla c, DateTime ahora, Habitos h) async {
    final hoy = DateTime.utc(ahora.year, ahora.month, ahora.day);
    final base = c.noAntes != null && c.noAntes!.isAfter(hoy)
        ? c.noAntes!
        : hoy.add(const Duration(days: 1));
    Opcion dia(DateTime d) => Opcion(_may(_diaDicho(d, ahora)), inicio: d);
    DateTime laborable(DateTime d) {
      var x = d;
      while (x.weekday > 5) {
        x = x.add(const Duration(days: 1));
      }
      return x;
    }

    final finDeMes = DateTime.utc(
      hoy.year,
      hoy.month + (hoy.day > 27 ? 2 : 1),
      0,
    );
    Opcion enMeses(int k, String t) {
      final d = DateTime.utc(hoy.year, hoy.month + k + 1, 0);
      return Opcion(t, inicio: d);
    }

    List<Opcion> l;
    switch (c.actual!) {
      case Pregunta.cuando:
        l = c.asunto == Asunto.viaje ? const [] : await _huecos(c, ahora, h);
        if (l.isEmpty) {
          l = [dia(base), dia(base.add(const Duration(days: 1)))];
        }
      case Pregunta.hueco:
        l = await _huecos(c, ahora, h);
      case Pregunta.limite:
        if (c.asunto == Asunto.grande) {
          l = [
            enMeses(1, 'En un mes'),
            enMeses(3, 'En tres meses'),
            enMeses(6, 'En seis meses'),
          ];
        } else {
          final a = laborable(base);
          final b = laborable(a.add(const Duration(days: 2)));
          l = [
            dia(a),
            dia(b),
            if (!finDeMes.isBefore(b)) Opcion('Fin de mes', inicio: finDeMes),
          ];
        }
      case Pregunta.cita:
        final a = laborable(base);
        l = [
          dia(base),
          if (a != base) dia(a) else dia(base.add(const Duration(days: 1))),
        ];
      case Pregunta.mitad:
        final i = c.inicio!;
        final otra = i.add(Duration(hours: i.hour < 12 ? 12 : -12));
        l = [
          for (final d in [i, otra])
            Opcion(_may(horaConMitad(d)), inicio: d, conHora: true),
        ];
      case Pregunta.hora when c.propuesta != null:
        l = [
          for (final d in await _horas(c, _dia(c)!, c.propuesta!, ahora, h))
            Opcion(horaCorta(d), inicio: d, conHora: true),
        ];
      case Pregunta.hora:
        final f = c.franja ?? h.franja(c.asunto);
        final comida = RegExp(
          r'\b(?:(desayun)|(almuerzo|almorzar)|(cena))',
        ).firstMatch(fechas.normFecha(c.titulo));
        l = [
          for (final k in switch (f) {
            _ when comida?[1] != null => [8, 9, 10],
            _ when comida?[2] != null => [13, 14, 12],
            _ when comida?[3] != null => [19, 20, 21],
            'mañana' => [9, 10, 11],
            'tarde' => [3 + 12, 4 + 12, 5 + 12],
            'noche' => [19, 20, 21],
            _ => [10, 16, 19],
          })
            Opcion(
              horaCorta(DateTime.utc(2000, 1, 1, k)),
              inicio: _dia(c)?.add(Duration(hours: k)),
              conHora: true,
            ),
        ];
      case Pregunta.papeles:
        l = const [Opcion('Sí, todo'), Opcion('Me falta algo')];
      case Pregunta.duracion:
        l = c.asunto == Asunto.entrega
            ? const [Opcion('1 hora'), Opcion('2 horas'), Opcion('4 horas')]
            : const [Opcion('30 minutos'), Opcion('1 hora'), Opcion('2 horas')];
      case Pregunta.pasos || Pregunta.paso:
        l = const [Opcion('Sí, guárdalos'), Opcion('Sin pasos')];
      case Pregunta.lugar:
        l = const [Opcion('Virtual')];
      case Pregunta.tope:
        l = const [
          Opcion('50 soles'),
          Opcion('100 soles'),
          Opcion('200 soles'),
          Opcion('Sin tope'),
        ];
      case Pregunta.repite:
        l = const [Opcion('Sí, cada mes'), Opcion('Solo esta vez')];
      case Pregunta.lista:
        l = const [Opcion('Sí, ármala'), Opcion('No')];
    }
    c.opciones = [
      ...l,
      if (c.actual!.esFecha &&
              c.actual != Pregunta.hueco &&
              c.actual != Pregunta.mitad ||
          c.actual == Pregunta.duracion)
        const Opcion(noSe),
      const Opcion(asiEstaBien),
    ];
  }

  Future<ChatTurno> _fin(Charla c, String dicho, DateTime ahora) async {
    c
      ..actual = null
      ..borrando = false
      ..cola = []
      ..opciones = [];
    await _guardar();
    final sep =
        c.separado == null ||
            c.separado == c.inicio ||
            dicho.startsWith('Separado')
        ? ''
        : ' Tienes separado ${_momento(c.separado!, ahora)}.';
    final pasos = c.nPasos == 0
        ? ''
        : c.nPasos == 1
        ? ' Con un paso.'
        : ' Con ${c.nPasos} pasos.';
    final cuando = _cuando(c, ahora);
    final resumen =
        'Quedó así: ${c.titulo}${cuando.isEmpty ? '' : ', $cuando'}'
        '${c.mensual ? ', cada mes' : ''}'
        '${c.lugar == null
            ? ''
            : c.lugar!.startsWith('Donde ')
            ? ', ${_min(c.lugar!)}'
            : ', en ${_lugar(c.lugar!)}'}.$pasos$sep';
    return ChatTurno(
      respuesta: '$dicho $resumen'.trim(),
      toolsUsadas: const [],
      tablasCambiadas: const [],
      correcciones: await _ofrecerCategoria(c, ahora),
    );
  }

  Future<List<ChipCorreccion>> _ofrecerCategoria(
    Charla c,
    DateTime ahora,
  ) async {
    final leer = categorias;
    if (c.esEvento || leer == null) return const [];
    try {
      final k = (await _habitos(ahora, conTareas: true)).categoria(c.asunto);
      final nombre = k == null ? null : (await leer())[k.id];
      if (nombre == null || (await tareas.obtener(c.id)).categoriaId != null) {
        return const [];
      }
      return [
        ChipCorreccion(
          etiqueta: 'Ponerla en $nombre',
          mensaje: 'ponla en la categoría $nombre',
        ),
      ];
    } catch (_) {
      return const [];
    }
  }

  Future<ChatTurno> _categoria(Charla c, String nombre) async {
    final cats = await categorias?.call() ?? const <String, String>{};
    for (final e in cats.entries) {
      if (!mismaPalabra(e.value, nombre)) continue;
      await tareas.actualizar(c.id, {'categoria_id': e.key});
      return ChatTurno(
        respuesta: 'Listo, «${c.titulo}» está en ${e.value}.',
        toolsUsadas: const [],
        tablasCambiadas: const ['tareas'],
        deshacer: DeshacerAccion(
          ejecutar: () async {
            await tareas.actualizar(c.id, {'categoria_id': null});
            return 'Listo, la dejé sin categoría.';
          },
        ),
      );
    }
    return _turno('No encontré la categoría «$nombre».');
  }

  // ── Corregir y borrar ────────────────────────────────────────────────────

  static final _reCorrige = RegExp(
    r'^(?:(?:no|ay|uy|perdon|espera|digo|miento)[,\s]+)*(?:mejor|en\s+realidad|que\s+sea|digo|perdon|cambial[oa](?:\s+(?:a|para))?|pasal[oa](?:\s+(?:a|para))?|ponl[oa](?:\s+(?:a|para))?|muevel[oa](?:\s+(?:a|para))?|no)[,\s]+(?=\S)',
  );

  Future<ChatTurno?> _corregir(
    Charla c,
    String texto,
    DateTime ahora,
    MemoriaConversacion? memoria,
  ) async {
    final n = fechas.normFecha(texto).trim();
    final m = _reCorrige.firstMatch(n);
    final t = texto.trim();
    if (m == null || n.length != t.length) return null;
    final mom = sacarMomentos(t.substring(m.end));
    final r = leerRespuesta(
      Pregunta.cuando,
      mom?.texto ?? t.substring(m.end),
      ahora,
      diaYa: _dia(c),
    );
    if (r.que != Que.dato || r.dia == null) return null;
    // "mejor el viernes" conserva la hora que ya tenía.
    final hora = c.conHora ? c.inicio : null;
    final con = r.inicio == null && r.franja == null && hora != null
        ? Respuesta(
            Que.dato,
            dia: r.dia,
            inicio: r.dia!.add(
              Duration(hours: hora.hour, minutes: hora.minute),
            ),
          )
        : hora != null && r.inicio != null && !_diceMitad.hasMatch(n)
        ? Respuesta(Que.dato, dia: r.dia, inicio: _mismaMitad(r.inicio!, hora))
        : await _conHoraPropuesta(
            c,
            r,
            n,
            ahora,
            _momentoDe(mom, r, ahora, _dia(c)),
          );
    final puesta = c.deMomento ? null : c.propuesta;
    final eraTemprano = c.temprano;
    final _Hecho h;
    try {
      h = await _ponerFecha(c, con, ahora, memoria);
    } catch (_) {
      return _turno('No pude cambiarlo (¿sin internet?).');
    }
    c.tocada = ahora;
    // Cambió la hora que le puse: la próxima vez empiezo por esa.
    final i = con.inicio;
    if (i != null && r.inicio != null && puesta == franjaDe(i)) {
      try {
        await habitos?.anotar(
          c.asunto,
          eraTemprano ? 'temprano' : Habitos.queHora(puesta!),
          'dato',
          valor: '${i.hour}:${i.minute.toString().padLeft(2, '0')}',
        );
      } catch (_) {}
    }
    await _guardar();
    return ChatTurno(
      respuesta: 'Corregido: ${c.titulo}, ${_cuando(c, ahora)}.',
      toolsUsadas: const [],
      tablasCambiadas: h.tablas,
      deshacer: h.deshacer == null
          ? null
          : DeshacerAccion(
              ejecutar: () async {
                await h.deshacer!();
                _c = null;
                await _guardar();
                return 'Listo, «${c.titulo}» volvió a como estaba.';
              },
            ),
    );
  }

  /// "mejor en la noche": con una hora de la noche, no sin ninguna.
  Future<Respuesta> _conHoraPropuesta(
    Charla c,
    Respuesta r,
    String n,
    DateTime ahora,
    MomentoDicho? momento,
  ) async {
    if (r.inicio != null || r.franja == null) return r;
    if (momento != null) {
      final l = await _horasMomento(
        c,
        momento,
        momento.sinDia ? null : r.dia,
        ahora,
      );
      if (l.isNotEmpty) return _con0(l.first);
    }
    c.temprano = reTemprano.hasMatch(n);
    final h = await _habitos(ahora);
    final x = await _proponer(c, r.dia!, r.franja!, ahora, h);
    return x == null ? r : _con0(x.horas.first);
  }

  static final _diceMitad = RegExp(
    r'[ap]\s?\.?m\b|\bde\s+la\s+(?:manana|tarde|noche)|\ben\s+la\s|mediodia',
  );

  /// Era a las 9 am y dice "mejor a las 10": sigue siendo de mañana.
  static DateTime _mismaMitad(DateTime nueva, DateTime antes) {
    final otra = nueva.add(Duration(hours: nueva.hour < 12 ? 12 : -12));
    int lejos(DateTime d) =>
        (d.hour * 60 + d.minute - antes.hour * 60 - antes.minute).abs();
    return lejos(otra) < lejos(nueva) ? otra : nueva;
  }

  Future<ChatTurno> _confirmarBorrar(
    Charla c,
    String texto,
    DateTime ahora,
  ) async {
    c.borrando = false;
    final n = fechas.normFecha(texto).trim();
    if (!RegExp(
      r'^(?:si+\b|dale|borra|claro|ok|ya\b|elimina|confirm)',
    ).hasMatch(n)) {
      return _repreguntar(c, 'Lo dejo, entonces.', ahora);
    }
    final id = c.id, ev = c.esEvento, titulo = c.titulo;
    try {
      ev ? await eventos.borrar(id) : await tareas.borrar(id);
    } catch (_) {
      return _repreguntar(c, 'No pude borrarlo (¿sin internet?).', ahora);
    }
    await cerrar();
    return ChatTurno(
      respuesta: 'Listo, mandé «$titulo» a la papelera.',
      toolsUsadas: const [],
      tablasCambiadas: [ev ? 'eventos' : 'tareas'],
      deshacer: DeshacerAccion(
        ejecutar: () async {
          ev ? await eventos.restaurar(id) : await tareas.restaurar(id);
          return 'Listo, «$titulo» volvió.';
        },
      ),
    );
  }

  // ── Contar ───────────────────────────────────────────────────────────────

  Future<Habitos> _habitos(DateTime ahora, {bool conTareas = false}) async {
    try {
      return Habitos(
        await habitos?.listar() ?? const [],
        fechas.limaAInstante(ahora),
        tareas: conTareas ? await tareas.listar() : const [],
      );
    } catch (_) {
      return Habitos(const [], fechas.limaAInstante(ahora));
    }
  }

  Future<void> _anotar(
    Charla c,
    Pregunta p,
    String como, {
    String? valor,
  }) async {
    try {
      await habitos?.anotar(c.asunto, p.name, como, valor: valor);
    } catch (_) {}
  }

  Future<void> _contar(
    Charla c,
    Pregunta p,
    Respuesta r,
    DateTime ahora, {
    int? hueco,
  }) async {
    await _anotar(
      c,
      p,
      'dato',
      valor: switch (p) {
        Pregunta.duracion => '${r.minutos}',
        Pregunta.papeles ||
        Pregunta.repite ||
        Pregunta.lista ||
        Pregunta.pasos => r.si == null ? null : (r.si! ? 'si' : 'no'),
        _ => null,
      },
    );
    if (p == Pregunta.hora && c.temprano && r.inicio != null) {
      final i = r.inicio!;
      try {
        await habitos?.anotar(
          c.asunto,
          'temprano',
          'dato',
          valor: '${i.hour}:${i.minute.toString().padLeft(2, '0')}',
        );
      } catch (_) {}
    }
    final i = r.inicio;
    if (i != null &&
        !c.temprano &&
        hueco == null &&
        r.alternativa == null &&
        p.esFecha &&
        p != Pregunta.hueco) {
      try {
        await habitos?.anotar(
          c.asunto,
          Habitos.queHora(franjaDe(i)),
          'dato',
          valor: '${i.hour}:${i.minute.toString().padLeft(2, '0')}',
        );
      } catch (_) {}
    }
    final f = r.franja ?? (r.inicio == null ? null : franjaDe(r.inicio!));
    if (f == null || !p.esFecha) return;
    try {
      await habitos?.anotar(c.asunto, 'franja', 'dato', valor: f);
    } catch (_) {}
  }

  // ── Menudencias ──────────────────────────────────────────────────────────

  Future<void> _guardar() async {
    final c = _c;
    try {
      await _almacen.escribir(
        _kCharla,
        c == null || !c.abierta ? '' : jsonEncode(c.toJson()),
      );
    } catch (_) {}
  }

  static DateTime? _dia(Charla c) => c.inicio == null
      ? null
      : DateTime.utc(c.inicio!.year, c.inicio!.month, c.inicio!.day);

  static String _iso(DateTime pared) =>
      fechas.limaAInstante(pared).toIso8601String();
  static String _may(String s) =>
      s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);
  static String _min(String s) => s.length > 1 && s[1] == s[1].toLowerCase()
      ? s[0].toLowerCase() + s.substring(1)
      : s;

  static String _lugar(String s) => s
      .replaceFirst(RegExp(r'^en\s+', caseSensitive: false), '')
      .replaceFirstMapped(
        RegExp(r'^(?:La|El|Los|Las|Mi|Un|Una|Casa)\b'),
        (m) => m[0]!.toLowerCase(),
      );

  /// "mañana", "sábado 19", "domingo 28 de febrero".
  static String _diaDicho(DateTime d, DateTime ahora) {
    final hoy = DateTime.utc(ahora.year, ahora.month, ahora.day);
    final k = DateTime.utc(d.year, d.month, d.day).difference(hoy).inDays;
    if (k == 0) return 'hoy';
    if (k == 1) return 'mañana';
    final t = diaCorto(d);
    return k > 0 && k < 7 ? t.split(' de ').first : t;
  }

  static String _momento(DateTime d, DateTime ahora) => momento(d, ahora);

  /// "mañana, 9 am".
  static String momento(DateTime d, DateTime ahora) =>
      '${_diaDicho(d, ahora)}, ${horaCorta(d)}';

  static String _cuando(Charla c, DateTime ahora) {
    final i = c.inicio;
    if (i == null) {
      return c.noAntes == null ? '' : 'no antes del ${diaCorto(c.noAntes!)}';
    }
    return c.conHora
        ? _momento(i, ahora)
        : '${_diaDicho(i, ahora)}${c.franja == null ? '' : ' en la ${c.franja}'}';
  }

  static BloqueOpciones _bloque(String p, List<String> l) =>
      BloqueOpciones(pregunta: p, opciones: l, tipo: 'seleccion_unica');

  static ChatTurno _turno(String t, {List<String>? opciones}) => ChatTurno(
    respuesta: t,
    toolsUsadas: const [],
    tablasCambiadas: const [],
    opciones: opciones == null ? null : _bloque(t, opciones),
  );

  static ChatTurno _con(
    ChatTurno b,
    String mas,
    List<String>? opciones, {
    List<ChipCorreccion> correcciones = const [],
    List<String> tablas = const [],
  }) => ChatTurno(
    respuesta: [
      mas.isEmpty || RegExp(r'(?:^|[.!?:])$').hasMatch(b.respuesta.trim())
          ? b.respuesta.trim()
          : '${b.respuesta.trim()}.',
      mas,
    ].join(' ').trim(),
    toolsUsadas: b.toolsUsadas,
    navegacion: b.navegacion,
    tablasCambiadas: {...b.tablasCambiadas, ...tablas}.toList(),
    opciones: opciones == null ? b.opciones : _bloque(mas, opciones),
    guardado: b.guardado,
    tarjetas: b.tarjetas,
    correcciones: [...b.correcciones, ...correcciones],
    deshacer: b.deshacer,
    noEntendido: b.noEntendido,
  );
}

typedef _Propuesta = ({List<DateTime> horas, bool segura});

class _Hecho {
  const _Hecho(this.dicho, {this.tablas = const [], this.deshacer});
  final String dicho;
  final List<String> tablas;
  final Future<void> Function()? deshacer;
}
