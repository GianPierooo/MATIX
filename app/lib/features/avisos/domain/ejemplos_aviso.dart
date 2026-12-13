/// Vista previa de cada tipo de aviso (Más > Notificaciones): cómo se ve la
/// notificación, con su título, texto y botones. Usa las mismas funciones
/// que arman los avisos de verdad, con datos de ejemplo. Pura.
library;

import '../../../core/notificaciones/plan_avisos.dart';

class EjemploAviso {
  const EjemploAviso({
    required this.canal,
    required this.titulo,
    required this.cuerpo,
    this.botones = const [],
    this.lineas,
  });

  final CanalNotif canal;
  final String titulo;
  final String cuerpo;
  final List<String> botones;
  final List<String>? lineas;
}

List<String> botonesDe(AccionesAviso a) => switch (a) {
  AccionesAviso.ninguna => const [],
  AccionesAviso.tarea => const [
    AccionNotif.etiquetaHecho,
    AccionNotif.opcionHora,
    AccionNotif.etiquetaElegir,
  ],
  AccionesAviso.posponer => const [
    AccionNotif.opcionDiez,
    AccionNotif.opcionHora,
    AccionNotif.etiquetaElegir,
  ],
  AccionesAviso.vencidas => const ['Ver y ordenar', 'Mover a hoy'],
  AccionesAviso.pago => const [
    AccionNotif.etiquetaPague,
    AccionNotif.opcionManana,
  ],
  AccionesAviso.dormir => const [AccionNotif.etiquetaDormir],
  AccionesAviso.cobro => const [
    AccionNotif.etiquetaRecibi,
    AccionNotif.opcionManana,
  ],
};

EjemploAviso _de(SolicitudAviso s) => EjemploAviso(
  canal: s.canal,
  titulo: s.titulo,
  cuerpo: s.cuerpo,
  botones: botonesDe(s.acciones),
  lineas: s.lineas,
);

/// Un ejemplo por tipo, en el orden de la pantalla. [ahora] fija las horas.
List<EjemploAviso> ejemplosAviso(DateTime ahora) {
  final en1h = ahora.add(const Duration(hours: 1));
  final tarea = solicitudRecordatorioTarea(
    TareaAviso(
      id: '00000000-ejemplo',
      titulo: 'Mandar el informe de Física',
      venceEn: en1h.add(const Duration(hours: 2)),
      recordarEn: en1h,
    ),
    ahora,
  )!;
  final agrupado = avisoAgrupado([
    tarea,
    SolicitudAviso(
      id: tarea.id + 1,
      canal: CanalNotif.recordatorios,
      titulo: 'Llamar al dentista',
      cuerpo: 'Te lo dejaste para esta hora.',
      cuando: en1h,
    ),
    SolicitudAviso(
      id: tarea.id + 2,
      canal: CanalNotif.recordatorios,
      titulo: 'Comprar pan',
      cuerpo: 'Te lo dejaste para esta hora.',
      cuando: en1h,
    ),
  ]);
  final manana = ahora.add(const Duration(days: 1));
  final pago = solicitudesPago(
    PagoAviso(
      id: 'ejemplo',
      nombre: 'Internet',
      monto: 89.9,
      fecha: DateTime.utc(manana.year, manana.month, manana.day),
    ),
    ahora.subtract(const Duration(days: 1)),
  ).first;
  final metas = [
    MetaAviso(id: 'a', titulo: 'Ahorrar para el viaje', avance: 0.4),
    MetaAviso(id: 'b', titulo: 'Leer 12 libros', avance: 0.75),
  ];
  final vencidas = textoVencidas(const [
    TareaAviso(id: '1', titulo: 'Pagar la luz'),
    TareaAviso(id: '2', titulo: 'Responder a Ana'),
  ])!;
  return [
    _de(tarea),
    _de(agrupado),
    const EjemploAviso(
      canal: CanalNotif.resumen,
      titulo: 'Buenos días',
      cuerpo:
          'Hoy tienes 1 evento y 2 tareas. Lo primero: Clase de Cálculo a '
          'las 8:00. Esta semana pagas Internet (S/ 89.90). Tu meta Ahorrar '
          'para el viaje va al 40%; un pasito hoy la pone al día.',
    ),
    EjemploAviso(
      canal: CanalNotif.vencidas,
      titulo: vencidas.$1,
      cuerpo: vencidas.$2,
      botones: botonesDe(AccionesAviso.vencidas),
    ),
    _de(pago),
    const EjemploAviso(
      canal: CanalNotif.finanzas,
      titulo: 'Vas en 80% de tu tope de Comida',
      cuerpo: 'Te quedan S/ 120.00 para lo que queda del mes.',
    ),
    EjemploAviso(
      canal: CanalNotif.metas,
      titulo: 'Tu semana',
      cuerpo: cuerpoTuSemana(metas),
    ),
    const EjemploAviso(
      canal: CanalNotif.ejercicio,
      titulo: 'Se acabó el descanso',
      cuerpo: 'Serie 3 de 4: flexiones. Tú puedes.',
    ),
    EjemploAviso(
      canal: CanalNotif.sueno,
      titulo: 'Hora de ir a la cama',
      cuerpo: 'Si te acuestas ahora, duermes 7 h 45 min.',
      botones: botonesDe(AccionesAviso.dormir),
    ),
    const EjemploAviso(
      canal: CanalNotif.nutricion,
      titulo: 'Toma un vaso de agua',
      cuerpo: 'Y súmalo en Nutrición tocando la tarjeta de agua.',
    ),
  ];
}
