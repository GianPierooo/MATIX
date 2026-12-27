/// Una semana inventada de Gian (sin datos reales) para simular sus avisos:
/// oficina de martes a jueves de 9 a 1, dormir de 10 pm a 6 am, iglesia el
/// domingo en la tarde, tareas, pagos, una deuda, agua, comidas, entreno y
/// metas. La usan las pruebas de la semana y el reporte de la línea de
/// tiempo. Pura.
library;

import 'package:matix/core/comandos/fechas_es.dart';
import 'package:matix/core/notificaciones/plan_avisos.dart';
import 'package:matix/core/notificaciones/preferencias_notif.dart';
import 'package:matix/features/avisos/application/sincronizador_avisos.dart';
import 'package:matix/features/avisos/domain/racha_vencidas.dart';
import 'package:matix/features/finanzas/domain/pagos.dart' show AvisoPago;
import 'package:matix/features/metas/domain/avisos_metas.dart';
import 'package:matix/features/nutricion/application/recordatorios_nutricion.dart';
import 'package:matix/features/nutricion/domain/perfil.dart';
import 'package:matix/features/sueno/domain/horario_sueno.dart';

/// Lunes de la semana simulada (Lima).
final kLunes = DateTime.utc(2027, 1, 4);

DateTime lima(DateTime dia, int h, [int m = 0]) =>
    limaAInstante(DateTime.utc(dia.year, dia.month, dia.day, h, m));

DateTime diaN(int n) => kLunes.add(Duration(days: n));

const kDias = ['Lun', 'Mar', 'Mié', 'Jue', 'Vie', 'Sáb', 'Dom'];

/// Horario de sueño por defecto: 10 pm a 6 am todos los días.
final horarioSemana = HorarioSueno(const {});

List<FranjaSueno> franjasSemana() => [
  for (var i = -1; i < 9; i++)
    () {
      final n = horarioSemana.nocheDe(diaN(i));
      return (inicio: n.inicio, fin: n.fin);
    }(),
];

/// Oficina: martes a jueves de 9 a 1.
List<({DateTime inicio, DateTime fin})> oficinaSemana() => [
  for (final i in [1, 2, 3]) (inicio: lima(diaN(i), 9), fin: lima(diaN(i), 13)),
];

List<TareaAviso> tareasSemana() => [
  TareaAviso(
    id: '11111111-0000-4000-8000-000000000001',
    titulo: 'Enviar informe',
    prioridad: 'alta',
    venceEn: lima(diaN(1), 12),
    recordarEn: lima(diaN(1), 10),
  ),
  TareaAviso(
    id: '22222222-0000-4000-8000-000000000002',
    titulo: 'Comprar pilas',
    prioridad: 'baja',
    venceEn: lima(diaN(0), 23, 59),
  ),
  TareaAviso(
    id: '33333333-0000-4000-8000-000000000003',
    titulo: 'Llamar al banco',
    prioridad: 'media',
    venceEn: lima(diaN(3), 23, 59),
    recordarEn: lima(diaN(2), 23),
  ),
  TareaAviso(
    id: '44444444-0000-4000-8000-000000000004',
    titulo: 'Leer capítulo 3',
    prioridad: 'media',
    venceEn: lima(diaN(3), 23, 59),
  ),
  TareaAviso(
    id: '55555555-0000-4000-8000-000000000005',
    titulo: 'Renovar DNI',
    prioridad: 'alta',
    venceEn: lima(diaN(-3), 23, 59),
  ),
  TareaAviso(
    id: '66666666-0000-4000-8000-000000000006',
    titulo: 'Pagar matrícula',
    prioridad: 'alta',
    venceEn: lima(diaN(4), 18),
    recordarEn: lima(diaN(4), 9),
  ),
  TareaAviso(
    id: '77777777-0000-4000-8000-000000000007',
    titulo: 'Revisar correo',
    prioridad: 'baja',
    venceEn: lima(diaN(0), 23, 59),
    recordarEn: lima(diaN(0), 14),
  ),
  TareaAviso(
    id: '88888888-0000-4000-8000-000000000008',
    titulo: 'Responder a Ana',
    prioridad: 'media',
    venceEn: lima(diaN(0), 23, 59),
    recordarEn: lima(diaN(0), 14),
  ),
];

/// [feriados]: días (0 = lunes) sin oficina.
List<OcurrenciaAviso> eventosSemana({Set<int> feriados = const {}}) {
  final fuera = <OcurrenciaAviso>[];
  for (var i = 0; i < 14; i++) {
    final d = diaN(i);
    final wd = d.weekday;
    if (wd >= DateTime.tuesday &&
        wd <= DateTime.thursday &&
        !feriados.contains(i)) {
      fuera.add(
        OcurrenciaAviso(
          eventoId: 'e-oficina',
          titulo: 'Oficina',
          inicio: lima(d, 9),
          notifId: 1000 + i,
          recordarEn: lima(d, 8, 45),
          repetido: true,
          fin: lima(d, 13),
        ),
      );
    }
    if (wd == DateTime.sunday) {
      fuera.add(
        OcurrenciaAviso(
          eventoId: 'e-iglesia',
          titulo: 'Iglesia',
          inicio: lima(d, 16),
          notifId: 2000 + i,
          recordarEn: lima(d, 15, 30),
          repetido: true,
          fin: lima(d, 18),
        ),
      );
    }
    // Como el de Google de Gian: "A DORMIR" a las 10 pm, aviso a la hora.
    fuera.add(
      OcurrenciaAviso(
        eventoId: 'e-dormir',
        titulo: 'A DORMIR 😴',
        inicio: lima(d, 22),
        notifId: 3000 + i,
        recordarEn: lima(d, 22),
        repetido: true,
      ),
    );
  }
  fuera.add(
    OcurrenciaAviso(
      eventoId: 'e-dentista',
      titulo: 'Dentista',
      inicio: lima(diaN(4), 16),
      notifId: 4000,
      recordarEn: lima(diaN(4), 15),
      ubicacion: 'Av. Ejemplo 123',
    ),
  );
  fuera.add(
    OcurrenciaAviso(
      eventoId: 'e-cumple',
      titulo: 'Cumpleaños de Rosa',
      inicio: lima(diaN(5), 0),
      notifId: 4001,
      todoElDia: true,
    ),
  );
  return fuera;
}

List<PagoAviso> pagosSemana() => [
  PagoAviso(
    id: 'p-luz',
    nombre: 'Luz',
    monto: 120,
    fecha: diaN(2),
    avisarDiasAntes: 1,
  ),
  PagoAviso(
    id: 'p-internet',
    nombre: 'Internet',
    monto: 99,
    fecha: diaN(5),
    avisarDiasAntes: 2,
  ),
  PagoAviso(
    id: 'p-sueldo',
    nombre: 'Sueldo',
    monto: 2500,
    fecha: diaN(4),
    esIngreso: true,
    avisarDiasAntes: 0,
  ),
];

/// Deuda con Carlos que vence el jueves (texto como lo arma Finanzas).
List<AvisoPago> deudasSemana() => [
  AvisoPago(
    clave: 'fin-deuda-d1-2027-01-07-antes',
    titulo: 'Mañana vence lo de Carlos',
    cuerpo: 'S/ 200.00. Cuando le pagues, márcalo en Plata, Pagos por hacer.',
    cuando: DateTime.utc(2027, 1, 6, 9),
  ),
  AvisoPago(
    clave: 'fin-deuda-d1-2027-01-07-dia',
    titulo: 'Hoy vence lo de Carlos',
    cuerpo: 'S/ 200.00. Cuando le pagues, márcalo en Plata, Pagos por hacer.',
    cuando: DateTime.utc(2027, 1, 7, 9),
  ),
];

/// Lo que Metas pide para el día [i] (lun, mié, vie el hábito; jueves la
/// meta en riesgo).
List<AvisoMetaGeneral> metasDelDia(int i) => [
  if (i == 0 || i == 2 || i == 4)
    AvisoMetaGeneral(
      clave: 'meta:m-leer:${diaN(i).toIso8601String()}:habito',
      metaId: 'm-leer',
      titulo: 'Hoy toca: Leer 20 min',
      cuerpo: 'Llevas ${i ~/ 2} de 3 esta semana.',
      hora: kHoraAvisoHabito,
    ),
  if (i == 3)
    AvisoMetaGeneral(
      clave: 'meta:m-ahorro:${diaN(i).toIso8601String()}:riesgo',
      metaId: 'm-ahorro',
      titulo: 'Ahorrar S/ 500 va en riesgo',
      cuerpo: 'Te faltan S/ 300 y quedan 3 días.',
      hora: kHoraAvisoRiesgo,
    ),
];

/// "Hoy toca Fuerza" (Entreno) lunes, miércoles y viernes a las 6 pm.
List<SolicitudAviso> entrenoSemana() => [
  for (final i in [0, 2, 4])
    SolicitudAviso(
      id: 5000 + i,
      canal: CanalNotif.ejercicio,
      titulo: 'Hoy toca Fuerza',
      cuerpo: 'Son las 6:00 pm: unos 45 min y listo.',
      cuando: lima(diaN(i), 18),
      payload: 'ejercicio',
    ),
];

/// Rutina de la noche (Sueño): 9 pm y 9:45 pm.
List<SolicitudAviso> rutinaSemana() => [
  for (var i = 0; i < 7; i++)
    for (final a in rutinaNoche(
      horarioSemana.nocheDe(diaN(i)),
      lima(diaN(i), 0),
    ))
      SolicitudAviso(
        id: 6000 + i * 2 + (a.conBoton ? 1 : 0),
        canal: CanalNotif.sueno,
        titulo: a.titulo,
        cuerpo: a.cuerpo,
        cuando: a.cuando,
        payload: 'sueno',
        acciones: a.conBoton ? AccionesAviso.dormir : AccionesAviso.ninguna,
      ),
];

/// Agua y comidas (diarios) y pesarte (lunes), como los programa Nutrición.
List<SolicitudAviso> nutricionSemana() {
  final perfil = PerfilNutricion.fromJson(const {
    'recordatorio_comidas': true,
    'recordatorio_agua': true,
  });
  final desde = lima(kLunes, 0, 1);
  return [
    for (final r in planRecordatoriosNutricion(perfil))
      if (r.activo)
        SolicitudAviso(
          id: r.id,
          canal: CanalNotif.nutricion,
          titulo: r.titulo,
          cuerpo: r.cuerpo,
          cuando: proximasHoras(desde, HoraDia(r.hora, r.minuto), 1).first,
          repite: RepiteAviso.diaria,
          payload: r.clave == claveAgua ? 'nutricion:agua' : 'nutricion',
          exacto: false,
          clave: r.clave,
        ),
    SolicitudAviso(
      id: idRecordatorioPeso,
      canal: CanalNotif.nutricion,
      titulo: 'Hoy toca pesarte',
      cuerpo:
          'En ayunas, antes del desayuno. Anótalo en Nutrición y ajusto tu meta.',
      cuando: lima(kLunes, 7, 30),
      repite: RepiteAviso.semanal,
      payload: 'nutricion:peso',
      exacto: false,
      clave: clavePeso,
    ),
  ];
}

const prefsSemana = PreferenciasNotif(pesarte: true);

/// Todo lo que el teléfono tendría registrado si abre la app en [ahora].
List<SolicitudAviso> registroSemana(
  DateTime ahora, {
  RachaVencidas? racha,
  Set<int> feriados = const {},
  bool vacio = false,
}) {
  if (vacio) {
    return [
      ...planSincronizado(
        tareas: const [],
        eventos: const [],
        prefs: prefsSemana,
        ahora: ahora,
      ),
      ...rutinaSemana(),
      ...nutricionSemana(),
    ];
  }
  final i = ahoraLima(ahora).difference(kLunes).inDays;
  return [
    ...planSincronizado(
      tareas: tareasSemana(),
      eventos: eventosSemana(feriados: feriados),
      prefs: prefsSemana,
      ahora: ahora,
      pagos: pagosSemana(),
      rachaVencidas: racha,
    ),
    for (final a in metasDelDia(i)) solicitudMeta(a, ahora),
    for (final a in deudasSemana())
      if (limaAInstante(a.cuando).isAfter(ahora)) solicitudDeuda(a),
    ...entrenoSemana(),
    ...rutinaSemana(),
    ...nutricionSemana(),
  ];
}

/// Un disparo concreto de la línea de tiempo.
typedef Disparo = ({DateTime cuando, SolicitudAviso s});

/// Hora a la que se abre la app cada día en la simulación.
const kAbre = HoraDia(7, 15);

/// Todo lo que suena en la semana si la app se abre cada día a las 7:15 (lo
/// de la madrugada sale de lo programado la víspera). [ajustar] cambia la
/// lista materializada (para probar reglas nuevas).
List<Disparo> semanaCompleta({
  List<SolicitudAviso> Function(List<SolicitudAviso>, DateTime)? ajustar,
  Set<int> diasSinAbrir = const {},
  Set<int> feriados = const {},
  bool vacio = false,
  List<SolicitudAviso> extra = const [],
  Map<String, AjusteAprendido> aprendido = const {},
}) {
  final fuera = <Disparo>[];
  final abre = [
    for (var i = -1; i < 7; i++) lima(diaN(i), kAbre.hora, kAbre.minuto),
  ];
  var ultima = abre.first;
  for (var k = 0; k < abre.length; k++) {
    final i = k - 1;
    if (diasSinAbrir.contains(i)) continue;
    final ahora = abre[k];
    ultima = ahora;
    // Hasta la próxima vez que abre (o el fin de la semana).
    var hasta = lima(diaN(7), 0);
    for (var m = k + 1; m < abre.length; m++) {
      if (!diasSinAbrir.contains(m - 1)) {
        hasta = abre[m];
        break;
      }
    }
    final pasados = [for (final d in fuera) d.s.copyWith(cuando: d.cuando)];
    var lista = materializar(
      // La lista de pasadas, como la lleva el sincronizador (sin tocarla).
      [
        ...registroSemana(
          ahora,
          racha: rachaConEntregados(null, pasados, const [], ahora),
          feriados: feriados,
          vacio: vacio,
        ),
        ...extra,
      ],
      prefsSemana,
      ahora,
      sueno: franjasSemana(),
      ocupado: vacio
          ? const []
          : franjasOcupado(eventosSemana(feriados: feriados)),
      // Lo que ya sonó hoy (de la pasada anterior) cuenta para el tope.
      pasados: pasados,
      aprendido: aprendido,
    );
    if (ajustar != null) lista = ajustar(lista, ahora);
    for (final s in lista) {
      if (s.repite == RepiteAviso.ninguna) {
        if (!s.cuando.isBefore(ahora) && s.cuando.isBefore(hasta)) {
          fuera.add((cuando: s.cuando, s: s));
        }
        continue;
      }
      final base = ahoraLima(s.cuando);
      for (var d = ahoraLima(ahora); ; d = d.add(const Duration(days: 1))) {
        final t = lima(
          DateTime.utc(d.year, d.month, d.day),
          base.hour,
          base.minute,
        );
        if (!t.isBefore(hasta)) break;
        if (t.isBefore(ahora)) continue;
        if (s.repite == RepiteAviso.semanal &&
            ahoraLima(t).weekday != base.weekday) {
          continue;
        }
        fuera.add((cuando: t, s: s));
      }
    }
  }
  assert(ultima.isAfter(DateTime.utc(2000)));
  final semana = [
    for (final d in fuera)
      if (!d.cuando.isBefore(lima(diaN(0), 0)) &&
          d.cuando.isBefore(lima(diaN(7), 0)))
        d,
  ]..sort((a, b) => a.cuando.compareTo(b.cuando));
  return semana;
}

/// Lo que suena el día [i] (0 = lunes).
List<Disparo> lineaDelDia(int i, [List<Disparo>? semana]) {
  final desde = lima(diaN(i), 0);
  final hasta = lima(diaN(i + 1), 0);
  return [
    for (final d in semana ?? semanaCompleta())
      if (!d.cuando.isBefore(desde) && d.cuando.isBefore(hasta)) d,
  ];
}

String origen(SolicitudAviso s) {
  final p = s.payload ?? '';
  if (p.startsWith('tarea:')) return 'tarea';
  if (p.startsWith('evento:')) return 'evento';
  if (p.startsWith('pago:')) return 'pago';
  return switch (s.canal) {
    CanalNotif.resumen => p == 'manana' ? 'resumen' : p,
    CanalNotif.vencidas => 'tarde+atrasadas',
    CanalNotif.nutricion => p.contains('agua') ? 'agua' : 'comida/peso',
    CanalNotif.pagos => p == 'pagos' ? 'deuda' : 'pago',
    _ => '${s.canal.name}${p.isEmpty ? '' : ':$p'}',
  };
}

String lineaTexto(Disparo d) {
  final p = ahoraLima(d.cuando);
  final hh =
      '${p.hour.toString().padLeft(2, '0')}:'
      '${p.minute.toString().padLeft(2, '0')}';
  final modo = d.s.callado ? 'callado' : 'suena  ';
  return '$hh  $modo  ${d.s.nivel.etiqueta.padRight(10)}  '
      '${origen(d.s).padRight(16)}  ${sinEmojis(d.s.titulo)} | '
      '${sinEmojis(d.s.cuerpo)}';
}

/// Cuántos suenan (de esos, cuántos automáticos: sin contar lo que él puso)
/// y cuántos entran callados.
({int suenan, int automaticos, int callados}) cuentaDia(List<Disparo> l) => (
  suenan: l.where((d) => !d.s.callado).length,
  automaticos: l.where((d) => !d.s.callado && !esDeUsuario(d.s)).length,
  callados: l.where((d) => d.s.callado).length,
);
