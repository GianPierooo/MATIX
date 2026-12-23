/// Preguntas sobre los datos de Gian, sin IA (docs/Asistente_Sin_IA.md,
/// fase 4): agenda completa (eventos y tareas), "¿cuándo es X?", "¿estoy
/// libre el jueves a las 4?", sueño, entreno y metas. La plata ya la contesta
/// `FinanzasChat`.
///
/// Todo es de solo lectura (riesgo seguro). Las respuestas salen de
/// plantillas en tú peruano, sin markdown ni emojis, y rotan entre variantes
/// para no sonar a disco rayado. Las fuentes llegan como funciones para que
/// los tests no toquen Supabase; si una fuente es null, esa pregunta no se
/// reconoce (y otra parte del chat contesta).
library;

import '../../../core/comandos/fechas_ampliadas.dart';
import '../../../core/comandos/fechas_es.dart' as fechas;
import '../../agenda/application/comandos_agenda.dart' show ocurrenciasPara;
import '../../ejercicio/domain/sesion.dart';
import '../../eventos/domain/evento.dart';
import '../../matix/data/matix_chat_repository.dart';
import '../../matix/domain/respuesta_asistente.dart';
import '../../matix/providers/navegacion_matix_provider.dart';
import '../../metas/domain/resumen_meta.dart';
import '../../nutricion/domain/registro.dart';
import '../../sueno/domain/registro_sueno.dart';
import '../../tareas/domain/ordenes_tareas.dart' show fraseFecha, unirEs;
import '../../tareas/domain/tarea.dart';
import '../nlu/difuso.dart';
import '../registro/comando_matix.dart';

class ConsultasDatos {
  ConsultasDatos({
    required Future<List<Tarea>> Function() tareas,
    Future<List<Evento>> Function()? eventos,
    Future<List<NocheSueno>> Function(DateTime desde)? noches,
    Future<List<Sesion>> Function(DateTime desde, DateTime hasta)? sesiones,
    Future<List<ResumenMeta>> Function()? metas,
    Future<List<RegistroComida>> Function(DateTime desde, DateTime hasta)?
    comidas,
  }) : _tareas = tareas,
       _eventos = eventos,
       _noches = noches,
       _sesiones = sesiones,
       _metas = metas,
       _comidas = comidas;

  final Future<List<Tarea>> Function() _tareas;
  final Future<List<Evento>> Function()? _eventos;
  final Future<List<NocheSueno>> Function(DateTime desde)? _noches;
  final Future<List<Sesion>> Function(DateTime desde, DateTime hasta)?
  _sesiones;
  final Future<List<ResumenMeta>> Function()? _metas;

  /// Lo comido entre dos instantes (UTC).
  final Future<List<RegistroComida>> Function(DateTime desde, DateTime hasta)?
  _comidas;

  /// Por encima de la Agenda (500): estas frases son preguntas, nunca
  /// órdenes, y la Agenda no las toma.
  static const prioridad = 600;

  int _giro = 0;

  /// Una variante distinta cada vez (determinista: rota en orden).
  String _una(List<String> variantes) => variantes[_giro++ % variantes.length];

  List<ComandoMatix> comandos() => [
    _cmd(
      'consultar_agenda',
      'Lo que tienes un día o una semana: eventos y tareas.',
      _reconocerAgenda,
      (r, c) => _agenda(r.dato! as _Periodo, c.ahora),
      ejemplos: const ['qué tengo mañana', 'cómo viene mi semana'],
    ),
    _cmd(
      'cuando_es',
      'Cuándo es un evento o vence una tarea.',
      _reconocerCuando,
      (r, c) => _cuando(r.dato! as String, c.ahora),
      ejemplos: const ['cuándo es la reunión con Ana'],
    ),
    if (_eventos != null)
      _cmd(
        'estoy_libre',
        'Si tienes algo agendado a una hora o un día.',
        _reconocerLibre,
        (r, c) => _libre(r.dato! as _Libre, c.ahora),
        ejemplos: const ['¿estoy libre el jueves a las 4?'],
      ),
    if (_eventos != null)
      _cmd(
        'consultar_siguiente',
        'Lo próximo que tienes, evento o tarea con hora.',
        (m, a) => _reSigue.hasMatch(_norm(m))
            ? const Reconocimiento('consultar_siguiente')
            : null,
        (r, c) => _sigue(c.ahora),
        ejemplos: const ['qué sigue'],
      ),
    _cmd(
      'consultar_vencidas',
      'Las tareas que se te pasaron.',
      (m, a) => _reVencidas.hasMatch(_norm(m))
          ? const Reconocimiento('consultar_vencidas')
          : null,
      (r, c) => _vencidas(c.ahora),
      ejemplos: const ['qué tareas tengo vencidas'],
    ),
    if (_comidas != null)
      _cmd(
        'consultar_comida_dia',
        'Qué comiste un día o en una comida.',
        _reconocerComido,
        (r, c) => _comido(r.dato! as (Comida?, _Periodo), c.ahora),
        ejemplos: const ['qué almorcé ayer'],
      ),
    if (_noches != null)
      _cmd(
        'consultar_sueno_dia',
        'Cómo dormiste una noche.',
        _reconocerNoche,
        (r, c) => _nocheDe(r.dato! as _Periodo, c.ahora),
        ejemplos: const ['a qué hora me acosté el martes'],
      ),
    if (_noches != null)
      _cmd(
        'consultar_sueno',
        'Cuánto dormiste anoche y en la semana.',
        (m, a) => _reSueno.hasMatch(_norm(m))
            ? const Reconocimiento('consultar_sueno')
            : null,
        (r, c) => _sueno(c.ahora),
        ejemplos: const ['cuánto dormí anoche'],
      ),
    if (_sesiones != null)
      _cmd(
        'consultar_entreno',
        'Cuánto entrenaste esta semana y el último entreno.',
        (m, a) => _reEntreno.hasMatch(_norm(m))
            ? const Reconocimiento('consultar_entreno')
            : null,
        (r, c) => _entreno(
          c.ahora,
          soloHoy: _reEntrenoHoy.hasMatch(_norm(c.mensaje)),
          delMes: _norm(c.mensaje).contains('mes'),
        ),
        ejemplos: const ['cuánto entrené esta semana'],
      ),
    if (_metas != null)
      _cmd(
        'consultar_metas',
        'Cómo vas con tus metas.',
        _reconocerMetas,
        (r, c) => _metasTurno(r.dato as String?),
        ejemplos: const ['cómo voy con mis metas'],
      ),
  ];

  ComandoMatix _cmd(
    String nombre,
    String descripcion,
    Reconocedor reconocer,
    Future<ChatTurno?> Function(Reconocimiento, ContextoComando) handler, {
    List<String> ejemplos = const [],
  }) => ComandoMatix(
    nombre: nombre,
    dominio: 'consultas',
    descripcion: descripcion,
    riesgo: Riesgo.segura,
    reconocer: reconocer,
    handler: handler,
    verbos: const ['que', 'cuando', 'como', 'cuanto'],
    entidades: const ['periodo'],
    ejemplos: ejemplos,
    prioridad: prioridad,
  );

  // ── Reconocer ──────────────────────────────────────────────────────────

  static String _norm(String m) => fechas
      .normFecha(m)
      .replaceAll(RegExp(r'[¿?¡!.,;]'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();

  static final RegExp _reAgenda = RegExp(
    r'^(?:y\s+)?(?:que|q)\s+(?:tengo\s+agendado|'
    r'tengo(?:\s+que\s+hacer|\s+pendiente)?|hay|hago|me\s+toca)(?:\s+(?:para|en))?\s*(.*)$'
    r'|^(?:mi|la)\s+agenda(?:\s+(?:del|de|para))?\s*(.*)$'
    r'|^agenda\s+(?:del|de|para)\s+(.*)$'
    r'|^(?:como|que\s+tal)\s+(?:esta|viene|se\s+ve|pinta)\s+(?:mi|el)\s+'
    r'(dia|semana|finde|fin\s+de\s+semana)(?:\s+de\s+)?\s*(.*)$'
    // "y el sábado qué tengo": el día primero.
    r'|^(?:y\s+)?(.+?)\s+(?:que|q)\s+(?:tengo|hay|hago|me\s+toca)$',
  );

  Reconocimiento? _reconocerAgenda(String m, DateTime ahora) {
    final n = _norm(m);
    final x = _reAgenda.firstMatch(n);
    if (x == null) return null;
    String resto;
    if (x.group(4) != null) {
      final que = x.group(4)!;
      resto = que == 'dia' ? (x.group(5) ?? '') : 'esta semana';
      if (que.startsWith('fin')) resto = 'el finde';
    } else {
      resto = (x.group(1) ?? x.group(2) ?? x.group(3) ?? x.group(6) ?? '')
          .trim();
    }
    final p = _periodo(resto, ahora);
    if (p == null) return null;
    return Reconocimiento(
      'consultar_agenda',
      entidades: {'periodo': p.nombre},
      dato: p,
    );
  }

  static final RegExp _reCuando = RegExp(
    r'^(?:y\s+)?(?:cuando|a\s+que\s+hora|que\s+dia|para\s+cuando)\s+'
    r'(?:es|era|sera|seria|vence|vencia|toca|tengo|hay|fue|empieza|queda)\s+'
    r'(.+)$',
  );

  Reconocimiento? _reconocerCuando(String m, DateTime ahora) {
    final x = _reCuando.firstMatch(_norm(m));
    if (x == null) return null;
    final que = x
        .group(1)!
        .replaceFirst(
          RegExp(
            r'^(?:(?:la|el)\s+(?:tarea|evento|cita|reunion)\s+(?:de\s+)?|'
            r'el\s+|la\s+|los\s+|las\s+|mi\s+|mis\s+|lo\s+de\s+)',
          ),
          '',
        )
        .trim();
    // "cuándo fue mi último entreno" lo contesta Entreno.
    if (RegExp(
          r'^(?:ultim[oa]\s+)?(?:entreno|entrenamiento|gym|vez)',
        ).hasMatch(que) &&
        RegExp(r'\bfue\b').hasMatch(_norm(m))) {
      return null;
    }
    // "qué día cae el 25" es una cuenta de calendario, no una búsqueda.
    if (que.isEmpty || fechas.parsear(que, ahora) != null) return null;
    if (palabrasClave(que).isEmpty) return null;
    return Reconocimiento('cuando_es', entidades: {'busca': que}, dato: que);
  }

  static final RegExp _reLibre = RegExp(
    r'^(?:y\s+)?(?:estoy|estare|voy\s+a\s+estar)\s+(libre|desocupad[oa]|'
    r'ocupad[oa])\s*(.*)$'
    r'|^(?:y\s+)?(?:tengo|hay)\s+(algo|tiempo|espacio|hueco)\s*(.*)$',
  );

  Reconocimiento? _reconocerLibre(String m, DateTime ahora) {
    final x = _reLibre.firstMatch(_norm(m));
    if (x == null) return null;
    final ocupado =
        (x.group(1)?.startsWith('ocupad') ?? false) || x.group(3) == 'algo';
    final resto = (x.group(2) ?? x.group(4) ?? '').trim();
    // "tengo algo que hacer" no es una pregunta de agenda.
    if (resto.startsWith('que ') || resto.startsWith('de ')) return null;
    final l = _Libre.leer(resto, ahora, preguntaOcupado: ocupado);
    if (l == null) return null;
    return Reconocimiento('estoy_libre', dato: l);
  }

  static final RegExp _reSueno = RegExp(
    r'\b(?:como|cuanto|cuantas\s+horas)\s+(?:dormi|he\s+dormido|duermo|'
    r'vengo\s+durmiendo|estoy\s+durmiendo)\b'
    r'|^(?:y\s+)?(?:mi\s+sueno|como\s+va\s+mi\s+sueno|que\s+tal\s+dormi)\b',
  );
  static final RegExp _reEntreno = RegExp(
    r'\b(?:cuanto|cuantas\s+veces|cuando)\s+(?:entrene|he\s+entrenado|'
    r'fui\s+al\s+gym|hice\s+ejercicio|fue\s+mi\s+ultimo\s+entreno)\b'
    r'|^(?:y\s+)?(?:ya\s+)?entrene\s+(?:hoy|esta\s+semana)\b'
    r'|\bmi\s+ultimo\s+entreno\b'
    r'|^(?:y\s+)?como\s+voy\s+con\s+(?:el\s+)?(?:entreno|ejercicio|gym)\b',
  );
  static final RegExp _reEntrenoHoy = RegExp(r'\bentrene\s+hoy\b');

  static final RegExp _reMetas = RegExp(
    r'^(?:y\s+)?(?:como\s+(?:voy|van|va)\s+(?:con\s+)?)?'
    r'(?:mis\s+metas|las\s+metas|que\s+metas\s+tengo)$'
    r'|^(?:y\s+)?como\s+(?:voy|va)\s+(?:con\s+)?(?:mi|la)\s+meta\s+(?:de\s+)?(.+)$',
  );

  Reconocimiento? _reconocerMetas(String m, DateTime ahora) {
    final x = _reMetas.firstMatch(_norm(m));
    if (x == null) return null;
    return Reconocimiento('consultar_metas', dato: x.group(1)?.trim());
  }

  static final RegExp _reSigue = RegExp(
    r'^(?:y\s+)?(?:que\s+(?:me\s+)?sigue|que\s+(?:me\s+)?viene\s+(?:ahora|despues|luego)|'
    r'(?:que|cual)\s+es\s+(?:mi|lo|el|la)\s+(?:siguiente|proxim[oa])(?:\s+(?:evento|cita|reunion|compromiso|cosa|clase|que\s+tengo))?|'
    r'que\s+es\s+lo\s+que\s+sigue|mi\s+(?:siguiente|proxim[oa])\s+(?:evento|cita|reunion|compromiso|clase))$',
  );

  static final RegExp _reComido = RegExp(
    r'^(?:y\s+)?(?:que|q)\s+(?:es\s+lo\s+que\s+)?(?:he\s+)?'
    r'(comi|comido|almorce|desayune|cene|lonche)(?:\s+(.+))?$',
  );

  Reconocimiento? _reconocerComido(String m, DateTime ahora) {
    final x = _reComido.firstMatch(_norm(m));
    if (x == null) return null;
    final c = switch (x[1]) {
      'almorce' => Comida.almuerzo,
      'desayune' => Comida.desayuno,
      'cene' => Comida.cena,
      'lonche' => Comida.snack,
      _ => null,
    };
    final p = _diaPasado(x[2] ?? '', ahora);
    // "qué comí hoy" ya lo contesta Comida, con lo que falta.
    if (p == null || c == null && p.esHoy(ahora)) return null;
    return Reconocimiento('consultar_comida_dia', dato: (c, p));
  }

  static final RegExp _reNoche = RegExp(
    r'^(?:y\s+)?(?:a\s+que\s+hora|como|cuanto|cuantas\s+horas)\s+(?:me\s+)?'
    r'(?:dormi|acoste|desperte|levante|fui\s+a\s+dormir)\s+(.+)$',
  );

  Reconocimiento? _reconocerNoche(String m, DateTime ahora) {
    final x = _reNoche.firstMatch(_norm(m));
    if (x == null || RegExp(r'^(?:anoche|hoy|ayer)$').hasMatch(x[1]!)) {
      return null;
    }
    final p = _diaPasado(x[1]!, ahora);
    return p == null
        ? null
        : Reconocimiento('consultar_sueno_dia', dato: p);
  }

  /// "ayer", "anteayer", "el martes": hacia atrás.
  static _Periodo? _diaPasado(String s, DateTime ahora) {
    final r = s
        .trim()
        .replaceFirst(RegExp(r'^(?:el|este)\s+(?=[a-z])'), '')
        .replaceFirst(RegExp(r'\s+pasado$'), '');
    final hoy = _diaDe(ahora);
    int? atras;
    if (r.isEmpty || r == 'hoy') atras = 0;
    if (r == 'ayer' || r == 'anoche') atras = 1;
    if (RegExp(r'^(?:anteayer|antes\s+de\s+ayer|antier)$').hasMatch(r)) {
      atras = 2;
    }
    final i = const [
      'lunes', 'martes', 'miercoles', 'jueves', 'viernes', 'sabado', //
      'domingo',
    ].indexOf(r);
    if (i >= 0) {
      atras = (hoy.weekday - 1 - i) % 7;
      if (atras == 0) atras = 7;
    }
    if (atras == null) return null;
    final d = hoy.subtract(Duration(days: atras));
    return _Periodo(d, d.add(const Duration(days: 1)), _dia(d, ahora));
  }

  static final RegExp _reVencidas = RegExp(
    r'^(?:y\s+)?(?:(?:que|cuales|cuantas)\s+)?(?:son\s+)?(?:mis\s+)?(?:tareas|pendientes)\s+(?:tengo\s+)?(?:vencid|atrasad)[oa]s$',
  );

  Future<ChatTurno> _vencidas(DateTime ahora) async {
    final hoy = _diaDe(ahora);
    final ts = [
      for (final t in await _tareas())
        if (!t.completada &&
            t.venceEn != null &&
            _diaDe(fechas.ahoraLima(t.venceEn!)).isBefore(hoy))
          t,
    ]..sort((a, b) => a.venceEn!.compareTo(b.venceEn!));
    if (ts.isEmpty) return _turno('No tienes tareas vencidas. Vas al día.');
    return _turno(
      'Se te pasaron ${_cuenta(ts.length, 'tarea', 'tareas')}: '
      '${_corta([for (final t in ts) t.titulo])}.',
      tarjetas: [
        TarjetaLista(
          titulo: 'Vencidas',
          items: [
            for (final t in ts.take(8))
              ItemTarjeta(
                texto: t.titulo,
                detalle: _dia(fechas.ahoraLima(t.venceEn!), ahora),
                atrasado: true,
              ),
          ],
          total: ts.length > 8 ? ts.length : null,
          destino: SeccionMatix.tareas,
        ),
      ],
    );
  }

  Future<ChatTurno> _sigue(DateTime ahora) async {
    final e = (await _ocurrencias(ahora))
        .where((e) => !e.todoElDia && !fechas.ahoraLima(e.iniciaEn).isBefore(ahora))
        .firstOrNull;
    final t =
        (await _tareas())
            .where(
              (t) =>
                  !t.completada &&
                  t.venceEn != null &&
                  !fechas.ahoraLima(t.venceEn!).isBefore(ahora),
            )
            .toList()
          ..sort((a, b) => a.venceEn!.compareTo(b.venceEn!));
    if (e == null && t.isEmpty) {
      return _turno('No tienes nada próximo: ni eventos ni tareas con fecha.');
    }
    final partes = [
      if (e != null)
        'Lo próximo es «${e.titulo}», ${fraseFecha(fechas.ahoraLima(e.iniciaEn), ahora)}.',
      if (t.isNotEmpty)
        '${e == null ? 'Lo próximo es la tarea' : 'Y la tarea que vence antes es'} «${t.first.titulo}», ${_dia(fechas.ahoraLima(t.first.venceEn!), ahora)}.',
    ];
    return _turno(
      partes.join(' '),
      tarjetas: [if (e != null) _tarjetaEvento(e)],
    );
  }

  Future<ChatTurno> _comido((Comida?, _Periodo) q, DateTime ahora) async {
    final (comida, p) = q;
    final rs = [
      for (final r in await _comidas!(
        fechas.limaAInstante(p.desde),
        fechas.limaAInstante(p.hasta),
      ))
        if (comida == null || r.comida == comida) r,
    ];
    final que = comida == null ? '' : ' de ${comida.etiqueta.toLowerCase()}';
    if (rs.isEmpty) {
      return _turno('No tengo nada anotado$que ${p.nombre}.');
    }
    final kcal = rs.fold<double>(0, (s, r) => s + r.macros.kcal).round();
    return _turno(
      '${_mayuscula(p.nombre)}$que comiste '
      '${_corta([for (final r in rs) r.nombre])}: $kcal kcal.',
    );
  }

  Future<ChatTurno> _nocheDe(_Periodo p, DateTime ahora) async {
    final n = (await _noches!(p.desde))
        .where((n) => _mismoDia(n.noche, p.desde))
        .firstOrNull;
    if (n == null || n.acostado == null && n.despertado == null) {
      return _turno('No tengo registrada la noche del ${p.nombre.replaceFirst('el ', '')}.');
    }
    String h(DateTime d) => horaCorta(fechas.ahoraLima(d));
    final partes = [
      if (n.acostado != null) 'te acostaste a las ${h(n.acostado!)}',
      if (n.despertado != null) 'te despertaste a las ${h(n.despertado!)}',
      if (n.dormido != null) 'dormiste ${_duracion(n.dormido!.inMinutes)}',
    ];
    return _turno('${_mayuscula(p.nombre)} ${unirEs(partes)}.');
  }

  // ── Agenda ─────────────────────────────────────────────────────────────

  Future<List<Evento>> _ocurrencias(DateTime ahora) async {
    final f = _eventos;
    if (f == null) return const [];
    final occ = ocurrenciasPara(await f(), ahora)
      ..sort((a, b) => a.iniciaEn.compareTo(b.iniciaEn));
    return occ;
  }

  Future<ChatTurno> _agenda(_Periodo p, DateTime ahora) async {
    final eventos = [
      for (final e in await _ocurrencias(ahora))
        if (p.contiene(fechas.ahoraLima(e.iniciaEn))) e,
    ];
    final todas = await _tareas();
    final tareas = [
      for (final t in todas)
        if (!t.completada &&
            t.venceEn != null &&
            p.contiene(fechas.ahoraLima(t.venceEn!)))
          t,
    ]..sort((a, b) => a.venceEn!.compareTo(b.venceEn!));
    final hoy = _diaDe(ahora);
    final vencidas = p.esHoy(ahora)
        ? todas
              .where(
                (t) =>
                    !t.completada &&
                    t.venceEn != null &&
                    _diaDe(fechas.ahoraLima(t.venceEn!)).isBefore(hoy),
              )
              .length
        : 0;

    final cuando = _mayuscula(p.nombre);
    final items = <ItemTarjeta>[
      for (final e in eventos)
        ItemTarjeta(texto: e.titulo, detalle: _detalleEvento(e, p, ahora)),
      for (final t in tareas)
        ItemTarjeta(texto: t.titulo, detalle: _detalleTarea(t, p, ahora)),
    ];
    String texto;
    if (eventos.isEmpty && tareas.isEmpty) {
      texto = _una([
        '$cuando lo tienes libre: ni eventos ni tareas.',
        '$cuando no tienes nada agendado ni tareas que venzan.',
        'Nada para ${p.nombre}: ni eventos ni tareas.',
      ]);
    } else {
      final partes = <String>[];
      if (eventos.isNotEmpty) {
        final lista = _corta([
          for (final e in eventos) _fraseEvento(e, p, ahora),
        ]);
        partes.add('${_cuenta(eventos.length, 'evento', 'eventos')}: $lista');
      }
      if (tareas.isNotEmpty) {
        final lista = _corta([
          for (final t in tareas) _fraseTarea(t, p, ahora),
        ]);
        partes.add('${_cuenta(tareas.length, 'tarea', 'tareas')}: $lista');
      }
      final inicio = _una([
        '$cuando tienes',
        '$cuando te toca',
        'Para ${p.nombre} tienes',
      ]);
      texto = partes.length == 1
          ? '$inicio ${partes.single}.'
          : '$inicio ${partes[0]}. Y ${partes[1]}.';
    }
    if (vencidas > 0) {
      texto +=
          ' Ojo: arrastras ${_cuenta(vencidas, 'tarea vencida', 'tareas vencidas')}.';
    }
    return _turno(
      texto,
      tarjetas: [
        TarjetaLista(
          titulo: cuando,
          items: items.take(8).toList(),
          total: items.length > 8 ? items.length : null,
          vacio: 'Libre.',
          destino: eventos.isEmpty
              ? SeccionMatix.tareas
              : SeccionMatix.calendario,
        ),
      ],
    );
  }

  String _fraseEvento(Evento e, _Periodo p, DateTime ahora) {
    final ini = fechas.ahoraLima(e.iniciaEn);
    if (e.todoElDia) {
      return p.unDia
          ? '${e.titulo} (todo el día)'
          : '${e.titulo} (${_dia(ini, ahora)})';
    }
    return p.unDia
        ? '${e.titulo} a las ${horaCorta(ini)}'
        : '${e.titulo} (${fraseFecha(ini, ahora)})';
  }

  String _detalleEvento(Evento e, _Periodo p, DateTime ahora) {
    final ini = fechas.ahoraLima(e.iniciaEn);
    if (e.todoElDia) return p.unDia ? 'todo el día' : _dia(ini, ahora);
    return p.unDia ? horaCorta(ini) : fraseFecha(ini, ahora);
  }

  String _fraseTarea(Tarea t, _Periodo p, DateTime ahora) {
    final v = fechas.ahoraLima(t.venceEn!);
    return p.unDia
        ? '${t.titulo} (${horaCorta(v)})'
        : '${t.titulo} (${_dia(v, ahora)})';
  }

  String _detalleTarea(Tarea t, _Periodo p, DateTime ahora) {
    final v = fechas.ahoraLima(t.venceEn!);
    return p.unDia ? horaCorta(v) : _dia(v, ahora);
  }

  // ── Cuándo es ──────────────────────────────────────────────────────────

  Future<ChatTurno> _cuando(String que, DateTime ahora) async {
    final occ = await _ocurrencias(ahora);
    final tareas = (await _tareas()).where((t) => !t.completada).toList();
    final claves = palabrasClave(que);
    bool calza(String titulo) {
      final t = palabrasClave(titulo);
      return claves.every(
        (c) => t.any((w) => w.startsWith(c) || c.startsWith(w)),
      );
    }

    var eventos = occ.where((e) => calza(e.titulo)).toList();
    var ts = tareas.where((t) => calza(t.titulo)).toList();
    if (eventos.isEmpty && ts.isEmpty) {
      eventos = buscarDifuso(occ, que, (e) => e.titulo);
      ts = buscarDifuso(tareas, que, (t) => t.titulo);
    }
    // De un evento que se repite basta la próxima vez.
    final futuras = eventos
        .where(
          (e) => !(e.terminaEn ?? e.iniciaEn).isBefore(
            fechas.limaAInstante(ahora),
          ),
        )
        .toList();
    final vistos = <String>{};
    final proximos = [
      for (final e in (futuras.isNotEmpty ? futuras : eventos))
        if (vistos.add(e.id)) e,
    ];

    if (proximos.isEmpty && ts.isEmpty) {
      return _turno(
        _una([
          'No encuentro «$que» en tu agenda ni en tus tareas.',
          'No tengo nada que se llame «$que», ni evento ni tarea.',
        ]),
      );
    }
    final frases = <String>[];
    for (final e in proximos.take(2)) {
      final ini = fechas.ahoraLima(e.iniciaEn);
      final paso = ini.isBefore(ahora) && !_mismoDia(ini, ahora);
      final cuando = e.todoElDia
          ? '${_dia(ini, ahora)}, todo el día'
          : fraseFecha(ini, ahora);
      final serie = e.regla != null || e.serie != null
          ? ' (la próxima de la serie)'
          : '';
      frases.add(
        paso
            ? '«${e.titulo}» fue ${_conPunto(cuando)}'
            : '«${e.titulo}» es ${_conPunto('$cuando$serie')}',
      );
    }
    for (final t in ts.take(proximos.isEmpty ? 3 : 1)) {
      if (t.venceEn == null) {
        frases.add('«${t.titulo}» no tiene fecha.');
        continue;
      }
      final v = fechas.ahoraLima(t.venceEn!);
      frases.add(
        v.isBefore(ahora)
            ? '«${t.titulo}» venció ${fraseFecha(v, ahora)}, está atrasada.'
            : '«${t.titulo}» vence ${_conPunto(fraseFecha(v, ahora))}',
      );
    }
    final tareasDichas = ts.take(proximos.isEmpty ? 3 : 1).toList();
    return _turno(
      frases.join(' '),
      tarjetas: [
        for (final e in proximos.take(2)) _tarjetaEvento(e),
        if (tareasDichas.isNotEmpty)
          TarjetaLista(
            titulo: 'Tareas',
            items: [
              for (final t in tareasDichas)
                ItemTarjeta(
                  texto: t.titulo,
                  detalle: t.venceEn == null
                      ? 'sin fecha'
                      : fraseFecha(fechas.ahoraLima(t.venceEn!), ahora),
                  atrasado:
                      t.venceEn != null &&
                      fechas.ahoraLima(t.venceEn!).isBefore(ahora),
                ),
            ],
            destino: SeccionMatix.tareas,
          ),
      ],
    );
  }

  /// La tarjeta tocable del evento (hora de pared de Lima), igual que la
  /// que deja Agenda al crearlo.
  TarjetaEvento _tarjetaEvento(Evento e) => TarjetaEvento(
    id: e.serie?.id ?? e.id,
    titulo: e.titulo,
    inicio: fechas.ahoraLima(e.iniciaEn),
    fin: e.terminaEn == null ? null : fechas.ahoraLima(e.terminaEn!),
    todoElDia: e.todoElDia,
    lugar: e.ubicacion,
    enGoogle: e.estaSincronizado,
  );

  // ── Estoy libre ────────────────────────────────────────────────────────

  Future<ChatTurno> _libre(_Libre q, DateTime ahora) async {
    final occ = await _ocurrencias(ahora);
    final choques = <Evento>[];
    final todoElDia = <Evento>[];
    for (final e in occ) {
      final ini = fechas.ahoraLima(e.iniciaEn);
      if (e.todoElDia) {
        if (!_diaDe(ini).isAfter(_diaDe(q.desde)) &&
            !_diaDe(ini).isBefore(_diaDe(q.desde))) {
          todoElDia.add(e);
        }
        continue;
      }
      final fin = e.terminaEn == null
          ? ini.add(const Duration(hours: 1))
          : fechas.ahoraLima(e.terminaEn!);
      if (ini.isBefore(q.hasta) && fin.isAfter(q.desde)) choques.add(e);
    }
    final cuando = q.nombre;
    if (choques.isEmpty) {
      final si = q.preguntaOcupado ? 'No,' : 'Sí,';
      var texto = q.diaEntero
          ? '$si $cuando no tienes nada agendado.'
          : '$si $cuando estás libre.';
      if (todoElDia.isNotEmpty) {
        texto += ' Solo tienes «${todoElDia.first.titulo}» todo el día.';
      }
      return _turno(_mayuscula(texto));
    }
    final no = q.preguntaOcupado ? 'Sí,' : 'No,';
    final lista = unirEs([for (final e in choques.take(3)) _conRango(e)]);
    final texto = q.diaEntero
        ? '${_mayuscula(cuando)} tienes $lista.'
        : '$no $cuando tienes $lista.';
    return _turno(
      _mayuscula(texto),
      tarjetas: [for (final e in choques.take(3)) _tarjetaEvento(e)],
    );
  }

  String _conRango(Evento e) {
    final ini = fechas.ahoraLima(e.iniciaEn);
    if (e.terminaEn == null) return '«${e.titulo}» a las ${horaCorta(ini)}';
    final fin = fechas.ahoraLima(e.terminaEn!);
    return '«${e.titulo}» de ${horaCorta(ini)} a ${horaCorta(fin)}';
  }

  // ── Sueño, entreno y metas ─────────────────────────────────────────────

  Future<ChatTurno> _sueno(DateTime ahora) async {
    final hoy = _diaDe(ahora);
    final desde = hoy.subtract(const Duration(days: 7));
    final noches = [
      for (final n in await _noches!(desde))
        if (n.dormido != null) n,
    ]..sort((a, b) => a.noche.compareTo(b.noche));
    if (noches.isEmpty) {
      return _turno(
        'No tengo noches registradas esta semana. Regístralas en Sueño y te '
        'digo cómo vas.',
      );
    }
    final anoche = noches.where(
      (n) => _mismoDia(n.noche, hoy.subtract(const Duration(days: 1))),
    );
    final total = noches.fold<int>(0, (s, n) => s + n.dormido!.inMinutes);
    final prom = total ~/ noches.length;
    final partes = <String>[];
    if (anoche.isNotEmpty) {
      partes.add(
        'Anoche dormiste ${_duracion(anoche.first.dormido!.inMinutes)}.',
      );
    } else {
      partes.add('Lo de anoche no está registrado.');
    }
    partes.add(
      'En la última semana, en promedio ${_duracion(prom)} '
      '(${_cuenta(noches.length, 'noche registrada', 'noches registradas')}).',
    );
    if (prom < 7 * 60) {
      partes.add(
        _una([
          'Te está faltando sueño; hoy acuéstate un toque antes.',
          'Estás por debajo de 7 horas; date chance de dormir más.',
        ]),
      );
    }
    return _turno(partes.join(' '));
  }

  Future<ChatTurno> _entreno(
    DateTime ahora, {
    bool soloHoy = false,
    bool delMes = false,
  }) async {
    final hoy = _diaDe(ahora);
    final desde = delMes
        ? DateTime.utc(hoy.year, hoy.month)
        : hoy.subtract(const Duration(days: 6));
    final lapso = delMes ? 'Este mes' : 'En los últimos 7 días';
    final sesiones = (await _sesiones!(desde, hoy.add(const Duration(days: 1))))
      ..sort((a, b) => a.dia.compareTo(b.dia));
    final deHoy = sesiones.where((s) => _mismoDia(s.dia, hoy)).toList();
    if (soloHoy) {
      return _turno(
        deHoy.isEmpty
            ? _una([
                'Hoy todavía no entrenas.',
                'Hoy aún no registras entreno.',
              ])
            : 'Sí, hoy hiciste ${unirEs([for (final s in deHoy) _sesion(s)])}.',
      );
    }
    if (sesiones.isEmpty) {
      return _turno(
        _una([
          '$lapso no registras entrenos. ¿Le damos hoy?',
          '$lapso todavía no hay entrenos registrados.',
        ]),
      );
    }
    final minutos = sesiones.fold<int>(0, (s, x) => s + (x.duracionMin ?? 0));
    final ultimo = sesiones.last;
    final cuando = _mismoDia(ultimo.dia, hoy)
        ? 'hoy'
        : _mismoDia(ultimo.dia, hoy.subtract(const Duration(days: 1)))
        ? 'ayer'
        : 'el ${_nombreDia[ultimo.dia.weekday - 1]}';
    final tiempo = minutos > 0 ? ', ${_duracion(minutos)} en total' : '';
    return _turno(
      '$lapso entrenaste '
      '${_cuenta(sesiones.length, 'vez', 'veces')}$tiempo. El último fue '
      '$cuando: ${_sesion(ultimo)}.',
    );
  }

  String _sesion(Sesion s) {
    final m = s.duracionMin;
    return m == null || m <= 0 ? s.titulo : '${s.titulo} (${_duracion(m)})';
  }

  Future<ChatTurno> _metasTurno(String? cual) async {
    final todas = (await _metas!())
        .where(
          (m) =>
              m.estado != EstadoAvanceMeta.cumplida &&
              m.estado != EstadoAvanceMeta.pausada,
        )
        .toList();
    if (todas.isEmpty) {
      return _turno(
        'No tienes metas activas. Créalas en Mis metas y te voy contando.',
      );
    }
    if (cual != null && cual.isNotEmpty) {
      final m = buscarDifuso(todas, cual, (x) => x.titulo, umbral: 0.5);
      if (m.isEmpty) {
        return _turno('No encuentro una meta que se parezca a «$cual».');
      }
      final x = m.first;
      final paso = x.siguientePaso == null
          ? ''
          : ' Lo que sigue: ${x.siguientePaso}.';
      return _turno(
        '«${x.titulo}»: vas en ${_pct(x.progreso)}, ${_estado(x.estado)}. '
        '${_conPunto(x.detalle)}$paso',
      );
    }
    todas.sort((a, b) => a.estado.index.compareTo(b.estado.index));
    final lista = unirEs([
      for (final m in todas.take(4))
        '${m.titulo} (${_pct(m.progreso)}, ${_estado(m.estado)})',
    ]);
    final apurada = todas.first;
    final empuje =
        apurada.estado == EstadoAvanceMeta.enRiesgo ||
            apurada.estado == EstadoAvanceMeta.atrasada
        ? ' La que más necesita un empujón es «${apurada.titulo}»: '
              '${_conPunto(apurada.detalle)}'
        : ' Vas bien con todas.';
    return _turno(
      'Tienes ${_cuenta(todas.length, 'meta activa', 'metas activas')}: '
      '$lista.$empuje',
    );
  }

  // ── Utilidades ─────────────────────────────────────────────────────────

  static ChatTurno _turno(
    String respuesta, {
    List<TarjetaAsistente> tarjetas = const [],
  }) => ChatTurno(
    respuesta: respuesta,
    toolsUsadas: const [],
    tablasCambiadas: const [],
    tarjetas: tarjetas,
  );

  static String _estado(EstadoAvanceMeta e) => switch (e) {
    EstadoAvanceMeta.enRiesgo => 'en riesgo',
    EstadoAvanceMeta.atrasada => 'algo atrasada',
    EstadoAvanceMeta.enCamino => 'al día',
    EstadoAvanceMeta.sinRitmo => 'sin fecha',
    EstadoAvanceMeta.adelantada => 'adelantada',
    EstadoAvanceMeta.cumplida => 'cumplida',
    EstadoAvanceMeta.pausada => 'en pausa',
  };

  static String _pct(double p) => '${(p.clamp(0, 1) * 100).round()} %';

  static String _conPunto(String s) {
    final t = s.trim();
    return t.isEmpty || t.endsWith('.') ? t : '$t.';
  }
}

// ── Periodos ────────────────────────────────────────────────────────────

class _Periodo {
  const _Periodo(this.desde, this.hasta, this.nombre);

  /// [desde] incluido, [hasta] excluido; días de pared de Lima.
  final DateTime desde;
  final DateTime hasta;
  final String nombre;

  bool get unDia => hasta.difference(desde).inDays == 1;
  bool contiene(DateTime pared) =>
      !pared.isBefore(desde) && pared.isBefore(hasta);
  bool esHoy(DateTime ahora) => unDia && _mismoDia(desde, ahora);
}

_Periodo? _periodo(String resto, DateTime ahora) {
  // "el 24" se queda con su "el": el parser lo necesita para leer el día.
  final r = resto
      .replaceFirst(RegExp(r'^(?:para|en|de|del)\s+'), '')
      .replaceFirst(RegExp(r'^el\s+(?!\d)'), '')
      .trim();
  final hoy = _diaDe(ahora);
  _Periodo dia(DateTime d, String nombre) =>
      _Periodo(d, d.add(const Duration(days: 1)), nombre);
  if (r.isEmpty || r == 'hoy' || r == 'hoy dia' || r == 'ahora') {
    return dia(hoy, 'hoy');
  }
  if (RegExp(r'^(?:esta\s+|la\s+)?semana$').hasMatch(r)) {
    return _Periodo(
      hoy,
      hoy.add(Duration(days: 8 - hoy.weekday)),
      'esta semana',
    );
  }
  if (RegExp(
    r'^(?:la\s+)?(?:proxima\s+semana|semana\s+que\s+viene|siguiente\s+semana)$',
  ).hasMatch(r)) {
    final lunes = hoy.add(Duration(days: 8 - hoy.weekday));
    return _Periodo(
      lunes,
      lunes.add(const Duration(days: 7)),
      'la próxima semana',
    );
  }
  if (RegExp(r'^(?:este\s+)?(?:finde|fin\s+de\s+semana)$').hasMatch(r)) {
    var sab = hoy.add(Duration(days: (6 - hoy.weekday) % 7));
    if (hoy.weekday == 7) sab = hoy.subtract(const Duration(days: 1));
    final desde = sab.isBefore(hoy) ? hoy : sab;
    return _Periodo(desde, sab.add(const Duration(days: 2)), 'el finde');
  }
  // Un día suelto: "mañana", "el viernes", "el 15", "15 de enero".
  final p = fechas.parsear(r, hoy);
  if (p == null || p.textoLimpio.isNotEmpty) return null;
  final d = _diaDe(p.fecha);
  return dia(d, _dia(d, ahora));
}

/// "¿Estoy libre …?": la ventana por la que se pregunta.
class _Libre {
  const _Libre(
    this.desde,
    this.hasta,
    this.nombre, {
    required this.diaEntero,
    required this.preguntaOcupado,
  });

  final DateTime desde;
  final DateTime hasta;
  final String nombre;
  final bool diaEntero;
  final bool preguntaOcupado;

  static const Map<String, (int, int)> _franjas = {
    'manana': (6, 12),
    'tarde': (12, 19),
    'noche': (19, 24),
  };

  static _Libre? leer(
    String resto,
    DateTime ahora, {
    required bool preguntaOcupado,
  }) {
    final r = resto.trim();
    if (r.isEmpty || r == 'ahora' || r == 'ahorita') {
      return _Libre(
        ahora,
        ahora.add(const Duration(hours: 1)),
        'ahora',
        diaEntero: false,
        preguntaOcupado: preguntaOcupado,
      );
    }
    // Franja sin hora: "mañana en la tarde", "el viernes en la noche".
    final fr = RegExp(
      r'\b(?:en|por)\s+la\s+(manana|tarde|noche)$',
    ).firstMatch(r);
    if (fr != null && !RegExp(r'\d').hasMatch(r)) {
      final antes = r.substring(0, fr.start).trim();
      final p = _periodo(antes, ahora);
      if (p == null || !p.unDia) return null;
      final (a, b) = _franjas[fr.group(1)]!;
      final franja = switch (fr.group(1)) {
        'manana' => 'en la mañana',
        'tarde' => 'en la tarde',
        _ => 'en la noche',
      };
      return _Libre(
        p.desde.add(Duration(hours: a)),
        p.desde.add(Duration(hours: b)),
        '${p.nombre} $franja',
        diaEntero: false,
        preguntaOcupado: preguntaOcupado,
      );
    }
    if (RegExp(r'\d|mediodia').hasMatch(r)) {
      final l = interpretarFecha(r, ahora);
      if (l == null || l.recurrencia != null) return null;
      final fin = l.fin ?? l.inicio.add(const Duration(hours: 1));
      return _Libre(
        l.inicio,
        fin,
        fraseFecha(l.inicio, ahora),
        diaEntero: false,
        preguntaOcupado: preguntaOcupado,
      );
    }
    final p = _periodo(r, ahora);
    if (p == null || !p.unDia) return null;
    return _Libre(
      p.desde,
      p.hasta,
      p.nombre,
      diaEntero: true,
      preguntaOcupado: preguntaOcupado,
    );
  }
}

// ── Frases comunes ──────────────────────────────────────────────────────

const List<String> _nombreDia = [
  'lunes',
  'martes',
  'miércoles',
  'jueves',
  'viernes',
  'sábado',
  'domingo',
];
const List<String> _nombreMes = [
  'enero',
  'febrero',
  'marzo',
  'abril',
  'mayo',
  'junio',
  'julio',
  'agosto',
  'septiembre',
  'octubre',
  'noviembre',
  'diciembre',
];

DateTime _diaDe(DateTime d) => DateTime.utc(d.year, d.month, d.day);

bool _mismoDia(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

/// "hoy", "mañana", "el viernes 3", "el lunes 4 de enero".
String _dia(DateTime d, DateTime ahora) {
  final dif = _diaDe(d).difference(_diaDe(ahora)).inDays;
  if (dif == 0) return 'hoy';
  if (dif == 1) return 'mañana';
  if (dif == -1) return 'ayer';
  final mes = d.month == ahora.month && dif > 0 && dif < 28
      ? ''
      : ' de ${_nombreMes[d.month - 1]}';
  return 'el ${_nombreDia[d.weekday - 1]} ${d.day}$mes';
}

String _mayuscula(String s) =>
    s.isEmpty ? s : '${s[0].toUpperCase()}${s.substring(1)}';

String _cuenta(int n, String uno, String varios) =>
    n == 1 ? '1 $uno' : '$n $varios';

/// Los primeros 5 y "y N más".
String _corta(List<String> xs) => xs.length <= 5
    ? unirEs(xs)
    : '${xs.take(5).join(', ')} y ${xs.length - 5} más';

/// "7 h 10 min", "45 min", "2 h".
String _duracion(int min) {
  final h = min ~/ 60;
  final m = min % 60;
  if (h == 0) return '$m min';
  return m == 0 ? '$h h' : '$h h $m min';
}
