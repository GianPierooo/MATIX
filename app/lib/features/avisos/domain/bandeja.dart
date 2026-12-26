/// Bandeja de avisos (campana de Hoy): lo que Matix te avisó hoy y ayer, con
/// lo que hiciste con cada uno y su botón todavía tocable. Pura.
library;

import '../../../core/comandos/fechas_es.dart' show ahoraLima, limaAInstante;
import '../../../core/notificaciones/plan_avisos.dart';
import '../../../core/notificaciones/registro_avisos.dart' show AccionBitacora;

/// Qué pasó con un aviso.
enum EstadoBandeja {
  /// Sigue en tus notificaciones, sin tocar.
  sinVer('Sin ver'),

  /// Sonó; no se sabe más (iPhone no dice si sigue en pantalla).
  avisado('Avisado'),

  /// Lo abriste.
  abierto('Lo abriste'),

  /// Lo marcaste hecho o pagado.
  hecho('Listo'),

  /// Lo pospusiste.
  pospuesto('Pospuesto'),

  /// Lo quitaste sin abrirlo.
  descartado('Descartado');

  const EstadoBandeja(this.etiqueta);
  final String etiqueta;
}

class ItemBandeja {
  const ItemBandeja({
    required this.aviso,
    required this.cuando,
    required this.estado,
  });

  final SolicitudAviso aviso;

  NivelAviso get nivel => aviso.nivel;

  /// Ya lo atendiste (abierto, hecho, pospuesto o quitado): va más discreto
  /// y más abajo.
  bool get atendido =>
      estado != EstadoBandeja.sinVer && estado != EstadoBandeja.avisado;

  /// Título y cuerpo para mostrar, sin emojis (el dato no cambia).
  String get titulo => sinEmojis(aviso.titulo);
  String get cuerpo => sinEmojis(aviso.cuerpo);

  /// Cuándo sonó.
  final DateTime cuando;
  final EstadoBandeja estado;

  /// Botón que todavía sirve: (id de acción, etiqueta), o `null`.
  (String, String)? get boton {
    if (estado == EstadoBandeja.hecho) return null;
    return switch (aviso.acciones) {
      AccionesAviso.tarea => (AccionNotif.hecho, AccionNotif.etiquetaHecho),
      AccionesAviso.pago => (AccionNotif.pague, AccionNotif.etiquetaPague),
      AccionesAviso.cobro => (AccionNotif.pague, AccionNotif.etiquetaRecibi),
      AccionesAviso.vencidas => (AccionNotif.moverHoy, 'Mover a hoy'),
      AccionesAviso.dormir => (AccionNotif.dormir, AccionNotif.etiquetaDormir),
      AccionesAviso.posponer || AccionesAviso.ninguna => null,
    };
  }
}

/// La bandeja: hoy y ayer (Lima), lo más reciente primero.
class Bandeja {
  const Bandeja(this.hoy, this.ayer);
  final List<ItemBandeja> hoy;
  final List<ItemBandeja> ayer;
  bool get vacia => hoy.isEmpty && ayer.isEmpty;
  int get sinVer => hoy.where((i) => i.estado == EstadoBandeja.sinVer).length;
}

DateTime _inicioDiaLima(DateTime instante, {int menosDias = 0}) {
  final p = ahoraLima(instante);
  return limaAInstante(
    DateTime.utc(p.year, p.month, p.day).subtract(Duration(days: menosDias)),
  );
}

/// Arma la bandeja con lo [entregados] (lo que se le dio al sistema), lo que
/// hiciste ([bitacora]) y lo que sigue en la barra ([activas]; `null` si no
/// se sabe, como en iPhone). Los repetidos cuentan cada vez que sonaron.
Bandeja armarBandeja({
  required List<SolicitudAviso> entregados,
  required List<AccionBitacora> bitacora,
  required Set<int>? activas,
  required DateTime ahora,
}) {
  final hoy0 = _inicioDiaLima(ahora);
  final ayer0 = _inicioDiaLima(ahora, menosDias: 1);
  final vistos = <String>{};
  final items = <ItemBandeja>[];

  void agregar(SolicitudAviso s, DateTime t) {
    if (t.isBefore(ayer0) || t.isAfter(ahora)) return;
    if (!vistos.add('${s.id}@${t.millisecondsSinceEpoch ~/ 60000}')) return;
    items.add(
      ItemBandeja(
        aviso: s,
        cuando: t,
        estado: _estado(s.id, t, bitacora, activas, ahora),
      ),
    );
  }

  for (final s in entregados) {
    // La insistencia es el mismo aviso otra vez: no sale aparte.
    if (s.grupo == kGrupoInsiste) continue;
    if (s.repite == RepiteAviso.ninguna) {
      agregar(s, s.cuando);
      continue;
    }
    // Cada vez que sonó en la ventana (un repetido no pasa por la app).
    final paso = s.repite == RepiteAviso.diaria
        ? const Duration(days: 1)
        : const Duration(days: 7);
    var t = s.cuando;
    while (t.isAfter(ahora)) {
      t = t.subtract(paso);
    }
    for (var i = 0; i < 3 && !t.isBefore(ayer0); i++) {
      agregar(s, t);
      t = t.subtract(paso);
    }
  }
  items.sort((a, b) => b.cuando.compareTo(a.cuando));
  return Bandeja(
    ordenarPorNivel([
      for (final i in items)
        if (!i.cuando.isBefore(hoy0)) i,
    ]),
    [
      for (final i in items)
        if (i.cuando.isBefore(hoy0)) i,
    ],
  );
}

EstadoBandeja _estado(
  int id,
  DateTime sono,
  List<AccionBitacora> bitacora,
  Set<int>? activas,
  DateTime ahora,
) {
  AccionBitacora? ultima;
  for (final b in bitacora) {
    if (b.id != id || b.en.isBefore(sono)) continue;
    if (ultima == null || b.en.isAfter(ultima.en)) ultima = b;
  }
  if (ultima != null) {
    final a = ultima.accion;
    if (a == AccionNotif.hecho ||
        a == AccionNotif.pague ||
        a == AccionNotif.moverHoy) {
      return EstadoBandeja.hecho;
    }
    if (posposicionDe(a) != null || a == AccionNotif.elegir) {
      return EstadoBandeja.pospuesto;
    }
    return EstadoBandeja.abierto;
  }
  if (activas == null) return EstadoBandeja.avisado;
  return activas.contains(id) ? EstadoBandeja.sinVer : EstadoBandeja.descartado;
}

/// Hoy: lo que falta atender primero; dentro, lo urgente arriba y luego lo
/// más reciente. (Ayer queda por hora: es historial.)
List<ItemBandeja> ordenarPorNivel(List<ItemBandeja> items) {
  final l = [...items];
  l.sort((a, b) {
    if (a.atendido != b.atendido) return a.atendido ? 1 : -1;
    final n = a.nivel.index.compareTo(b.nivel.index);
    if (n != 0) return n;
    return b.cuando.compareTo(a.cuando);
  });
  return l;
}
