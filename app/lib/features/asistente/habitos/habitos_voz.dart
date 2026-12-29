/// Los hábitos diarios de Metas, para marcarlos y moverles la hora desde el
/// chat y la hoja de anotar. Marca como lo hace la pantalla: un avance por día, "Lo mínimo" en la
/// nota. No anota qué tipo de práctica de inglés fue: eso no lo dijo.
library;

import '../../../core/formatos.dart' show horaMatix;
import '../../metas/data/metas_repository.dart';
import '../../metas/domain/meta.dart';
import 'habito_dicho.dart';

/// "hoy", "ayer", "el lunes".
String diaDeHabito(DateTime? d, DateTime ahora) {
  if (d == null) return 'hoy';
  final dif = DateTime.utc(ahora.year, ahora.month, ahora.day).difference(d).inDays;
  return switch (dif) {
    0 => 'hoy',
    1 => 'ayer',
    2 => 'anteayer',
    _ => 'el ${const ['lunes', 'martes', 'miércoles', 'jueves', 'viernes', 'sábado', 'domingo'][d.weekday - 1]}',
  };
}

String horaDeHabito(int m) => horaMatix(DateTime.utc(2026, 1, 1, m ~/ 60, m % 60));

/// Lo que se hizo (o se dejó) con un hábito.
class HechoHabito {
  const HechoHabito(this.dice, {this.deshacer, this.queda, this.abre = false});
  final String dice;

  /// Lo deshace y dice qué hizo. null = no se escribió nada.
  final Future<String> Function()? deshacer;

  /// Lo que se puede corregir después; null = nada.
  final AccionHabito? queda;

  /// Toca abrir la pantalla de Inglés.
  final bool abre;
}

class HabitosVoz {
  HabitosVoz({required this.metas, required this.repo, this.alCambiar});
  final Future<List<MetaCompleta>> Function() metas;
  final MetasGeneralesRepository Function() repo;

  /// Lo que se ve en pantalla se vuelve a leer.
  final void Function()? alCambiar;

  List<MetaCompleta> _hay = const [];

  /// Los que tiene en marcha. Sin plan de inglés viene uno sin id: así se le
  /// puede decir que todavía no lo empieza.
  Future<List<HabitoSuyo>> listar() async {
    try {
      _hay = [
        for (final m in await metas())
          if (m.meta.tipo == TipoMeta.habito && m.meta.activa) m,
      ];
    } catch (_) {
      return const [];
    }
    final hs = [
      for (final m in _hay)
        HabitoSuyo(
          id: m.meta.id,
          titulo: m.meta.titulo,
          clave: m.meta.clave,
          minima: m.meta.versionMinima,
          avisoMinuto: m.meta.avisoMinuto,
        ),
    ];
    return [
      ...hs,
      if (!hs.any((h) => h.esIngles))
        HabitoSuyo(id: '', titulo: 'Inglés', clave: 'ingles'),
    ];
  }

  /// El avance de ese día, o null.
  AvanceMeta? _avance(HabitoSuyo h, DateTime dia) => _hay
      .where((m) => m.meta.id == h.id)
      .expand((m) => m.avances)
      .where((a) => soloDiaMeta(a.fecha) == soloDiaMeta(dia))
      .firstOrNull;
  String? avanceDe(HabitoSuyo h, DateTime dia) => _avance(h, dia)?.id;

  /// ¿Hay que preguntarle algo antes de hacerlo?
  bool falta(AccionHabito a) {
    final h = a.habito;
    if (h == null) return a.que != QueHabito.no;
    if (h.id.isEmpty) return false;
    return a.que == QueHabito.duda ||
        a.que == QueHabito.dudaHora ||
        a.que == QueHabito.no && avanceDe(h, a.dia!) != null;
  }

  /// La pregunta y lo que se ofrece; sin opciones, falta que diga la hora.
  ({String pregunta, List<String> opciones}) preguntaDe(
    AccionHabito a,
    List<HabitoSuyo> suyos,
    DateTime ahora,
  ) {
    final h = a.habito, m = a.minuto, dia = diaDeHabito(a.dia, ahora);
    final hora = a.que == QueHabito.dudaHora;
    if (h == null) {
      return (
        pregunta: hora ? '¿A cuál hábito le cambio la hora?' : '¿Cuál hiciste $dia?',
        opciones: [for (final x in suyos) x.nombre, if (!hora && suyos.length > 1) 'Todos'],
      );
    }
    if (hora && m == null) {
      return (pregunta: '¿A qué hora te aviso de «${h.nombre}»?', opciones: const []);
    }
    return (
      pregunta: hora
          ? '¿Te aviso de «${h.nombre}» todos los días a las ${horaDeHabito(m!)}?'
          : a.que == QueHabito.no
          ? '«${h.nombre}» ya está marcado $dia. ¿Lo quito?'
          : '¿Te marco «${h.nombre}» como hecho $dia?',
      opciones: const ['Sí', 'No'],
    );
  }

  /// Lo que se va a hacer, para verlo antes de guardar.
  String detalleDe(AccionHabito a, DateTime ahora) {
    final h = a.habito, dia = diaDeHabito(a.dia, ahora);
    if (h != null && h.id.isEmpty && a.que == QueHabito.hecho) {
      return 'todavía no empiezas tu plan, te lo abro';
    }
    return switch (a.que) {
      QueHabito.hecho when h != null && avanceDe(h, a.dia!) != null => 'ya estaba marcado $dia',
      QueHabito.hecho => a.minimo ? 'hecho $dia, con lo mínimo' : 'hecho $dia',
      QueHabito.no => 'queda sin marcar $dia',
      QueHabito.quitar => 'quito la marca, $dia',
      QueHabito.hora => 'te aviso todos los días a las ${horaDeHabito(a.minuto!)}',
      QueHabito.abrir => 'te abro la práctica',
      QueHabito.luego => 'para más tarde, todavía no marco nada',
      _ => '',
    };
  }

  /// Lo que queda por hacer cuando contesta que sí a [preguntaDe].
  AccionHabito siDijo(AccionHabito a) => a.con(
    que: switch (a.que) {
      QueHabito.dudaHora => QueHabito.hora,
      QueHabito.no => QueHabito.quitar,
      _ => QueHabito.hecho,
    },
  );

  /// Hace lo que ya está claro (ver [falta]). null = no hay nada que decir.
  Future<HechoHabito?> hacer(AccionHabito a, DateTime ahora) async {
    final h = a.habito, dia = diaDeHabito(a.dia, ahora);
    if (h == null) return HechoHabito('Tranquilo, no pasa nada. No marco nada $dia.');
    if (h.id.isEmpty) {
      if (a.que == QueHabito.no || a.que == QueHabito.luego) return null;
      return HechoHabito(
        a.que == QueHabito.abrir
            ? 'Vamos, te abro Inglés.'
            : 'Todavía no empiezas tu plan de inglés, así que no tengo dónde marcarlo. Te lo abro.',
        abre: true,
      );
    }
    switch (a.que) {
      case QueHabito.hecho:
        if (avanceDe(h, a.dia!) != null) {
          return HechoHabito('«${h.nombre}» ya estaba marcado $dia.', queda: a);
        }
        final id = await marcar(h, a.dia!, nota: a.minimo ? 'Lo mínimo' : null);
        return HechoHabito(
          a.minimo
              ? 'Listo, marqué «${h.nombre}» $dia con lo mínimo. También cuenta.'
              : 'Listo, marqué «${h.nombre}» $dia.',
          queda: a,
          deshacer: () async {
            await quitar(id);
            return 'Quité la marca de «${h.nombre}».';
          },
        );
      case QueHabito.no:
        return HechoHabito('Tranquilo, «${h.nombre}» queda sin marcar $dia.', queda: a);
      case QueHabito.quitar:
        final av = _avance(h, a.dia!);
        if (av != null) await quitar(av.id);
        return HechoHabito(
          'Listo, «${h.nombre}» quedó sin marcar.',
          queda: a.con(que: QueHabito.no),
          deshacer: av == null
              ? null
              : () async {
                  await marcar(h, a.dia!, nota: av.nota, cantidad: av.cantidad);
                  return '«${h.nombre}» volvió a quedar marcado.';
                },
        );
      case QueHabito.hora:
        final previo = h.avisoMinuto;
        await cambiarHora(h, a.minuto);
        return HechoHabito(
          'Listo, te aviso de «${h.nombre}» todos los días a las ${horaDeHabito(a.minuto!)}.',
          queda: a,
          deshacer: () async {
            await cambiarHora(h, previo);
            return 'El aviso de «${h.nombre}» volvió a su hora de antes.';
          },
        );
      case QueHabito.abrir:
        return const HechoHabito('Vamos, te abro Inglés.', abre: true);
      case QueHabito.luego:
        return HechoHabito(
          'Dale. Cuando hagas «${h.nombre}» me dices y lo marco.',
          queda: AccionHabito(QueHabito.no, h, dia: DateTime.utc(ahora.year, ahora.month, ahora.day)),
        );
      case QueHabito.duda || QueHabito.dudaHora:
        return null;
    }
  }

  Future<String> marcar(HabitoSuyo h, DateTime dia, {String? nota, double cantidad = 1}) async {
    final id = await repo().registrarAvance(
      h.id,
      dia: dia,
      nota: nota,
      cantidad: cantidad,
    );
    alCambiar?.call();
    return id;
  }

  Future<void> quitar(String avance) async {
    await repo().borrarAvance(avance);
    alCambiar?.call();
  }

  Future<void> cambiarHora(HabitoSuyo h, int? minuto) async {
    await repo().actualizar(h.id, {'aviso_hora': horaDesdeMinuto(minuto)});
    alCambiar?.call();
  }
}
