/// La interfaz común de "Mis metas" (Vida) y de la tarjeta "Tus metas" (Hoy).
///
/// Cada área que tenga metas (METAS para las generales, FINANZAS para compras
/// y pagos, NUTRICIÓN para las suyas) expone un provider que devuelve
/// `List<ResumenMeta>`; la pantalla las junta y las ordena con
/// [compararPorAtraso]. Ver `providers/fuentes_metas.dart` para enchufarlo.
library;

import 'package:flutter/widgets.dart';

/// Abre la pantalla de una meta.
typedef WidgetBuilderMeta = WidgetBuilder;

/// De qué área viene la meta.
enum AreaMeta {
  general,

  /// Proyectos (los 3 activos con línea de meta) vistos como metas.
  proyectos,
  finanzas,
  nutricion,
  ejercicio,
  sueno;

  /// Filtro de Mis metas al que pertenece: Plata, Cuerpo o Vida.
  FiltroMetas get filtro => switch (this) {
    AreaMeta.finanzas => FiltroMetas.plata,
    AreaMeta.nutricion ||
    AreaMeta.ejercicio ||
    AreaMeta.sueno => FiltroMetas.cuerpo,
    AreaMeta.general || AreaMeta.proyectos => FiltroMetas.vida,
  };

  String get etiqueta => switch (this) {
    AreaMeta.general => 'Meta',
    AreaMeta.proyectos => 'Proyecto',
    AreaMeta.finanzas => 'Finanzas',
    AreaMeta.nutricion => 'Nutrición',
    AreaMeta.ejercicio => 'Ejercicio',
    AreaMeta.sueno => 'Sueño',
  };
}

/// Los filtros de arriba de Mis metas.
enum FiltroMetas {
  todas,
  plata,
  cuerpo,
  vida;

  String get etiqueta => switch (this) {
    FiltroMetas.todas => 'Todas',
    FiltroMetas.plata => 'Plata',
    FiltroMetas.cuerpo => 'Cuerpo',
    FiltroMetas.vida => 'Vida',
  };

  bool incluye(AreaMeta a) => this == FiltroMetas.todas || a.filtro == this;
}

/// Cómo va la meta respecto a su ritmo esperado.
enum EstadoAvanceMeta {
  /// No llega a tiempo si sigue así, o se pasó la fecha.
  enRiesgo,

  /// Por debajo de lo esperado, pero aún alcanzable.
  atrasada,

  /// Al día.
  enCamino,

  /// Sin fecha ni frecuencia: no hay ritmo con qué comparar.
  sinRitmo,

  /// Por encima de lo esperado (o la semana del hábito ya cumplida).
  adelantada,

  /// Lograda.
  cumplida,

  /// En pausa (no cuenta como atrasada).
  pausada;

  /// Para ordenar: primero lo que más necesita atención.
  int get prioridad => index;

  String get etiqueta => switch (this) {
    EstadoAvanceMeta.enRiesgo => 'En riesgo',
    EstadoAvanceMeta.atrasada => 'Atrasada',
    EstadoAvanceMeta.enCamino => 'Al día',
    EstadoAvanceMeta.sinRitmo => 'Sin fecha',
    EstadoAvanceMeta.adelantada => 'Adelantada',
    EstadoAvanceMeta.cumplida => 'Cumplida',
    EstadoAvanceMeta.pausada => 'En pausa',
  };

  /// Si merece resaltarse (fondo ámbar en la lista, candidata para Hoy).
  /// Si cuenta como "en curso" (ni cumplida ni en pausa).
  bool get enCurso =>
      this != EstadoAvanceMeta.cumplida && this != EstadoAvanceMeta.pausada;

  bool get requiereAtencion =>
      this == EstadoAvanceMeta.enRiesgo || this == EstadoAvanceMeta.atrasada;
}

class ResumenMeta {
  const ResumenMeta({
    required this.id,
    required this.titulo,
    required this.area,
    required this.progreso,
    required this.estado,
    required this.detalle,
    this.siguientePaso,
    this.abrir,
    this.racha = 0,
  });

  /// Único dentro de su área.
  final String id;
  final String titulo;
  final AreaMeta area;

  /// 0 a 1.
  final double progreso;
  final EstadoAvanceMeta estado;

  /// Una línea de ritmo, en tú peruano y sin emojis: "Llevas 1 de 3 esta
  /// semana; te faltan 2", "Te faltan S/ 300 para la bici".
  final String detalle;

  /// El siguiente paso concreto, si lo hay.
  final String? siguientePaso;

  /// Abre la pantalla de la meta (o la del área). `null`: no se puede tocar.
  final WidgetBuilder? abrir;

  /// Semanas seguidas cumpliendo, para los hábitos. 0 si no aplica.
  final int racha;

  /// La misma meta, abriendo otra pantalla.
  ResumenMeta conAbrir(WidgetBuilder abrir) => ResumenMeta(
    id: id,
    titulo: titulo,
    area: area,
    progreso: progreso,
    estado: estado,
    detalle: detalle,
    siguientePaso: siguientePaso,
    abrir: abrir,
    racha: racha,
  );
}

/// Orden de "Mis metas": primero en riesgo, luego atrasadas… y dentro de cada
/// estado, la de menos progreso primero.
int compararPorAtraso(ResumenMeta a, ResumenMeta b) {
  final e = a.estado.prioridad.compareTo(b.estado.prioridad);
  if (e != 0) return e;
  return a.progreso.compareTo(b.progreso);
}

/// La que va más atrasada (para la tarjeta de Hoy). `null` si ninguna está
/// activa.
ResumenMeta? masAtrasada(Iterable<ResumenMeta> metas) {
  final activas =
      metas
          .where(
            (m) =>
                m.estado != EstadoAvanceMeta.cumplida &&
                m.estado != EstadoAvanceMeta.pausada,
          )
          .toList()
        ..sort(compararPorAtraso);
  return activas.isEmpty ? null : activas.first;
}
