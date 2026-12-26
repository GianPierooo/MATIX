import 'package:flutter_test/flutter_test.dart';
import 'package:matix/core/notificaciones/plan_avisos.dart';
import 'package:matix/core/notificaciones/preferencias_notif.dart';
import 'package:matix/features/avisos/application/sincronizador_avisos.dart';
import 'package:matix/features/avisos/domain/ejemplos_aviso.dart';
import 'package:matix/features/finanzas/domain/pagos.dart' show AvisoPago;
import 'package:matix/features/metas/domain/avisos_metas.dart';
import 'package:matix/features/metas/domain/resumen_meta.dart';

/// Tercera ronda de avisos: Pagos con "Ya pagué", Metas, tope diario,
/// agrupar, no avisar lo hecho y la vista previa. Puro.

// 10 dic 2026, 8:00 en Lima = 13:00 UTC.
final ahora = DateTime.utc(2026, 12, 10, 13);
const sinSilencio = PreferenciasNotif(silencio: false);

SolicitudAviso _r(
  int id,
  DateTime cuando, {
  CanalNotif c = CanalNotif.recordatorios,
  String t = 'X',
  String? clave,
  RepiteAviso r = RepiteAviso.ninguna,
}) => SolicitudAviso(
  id: id,
  canal: c,
  titulo: t,
  cuerpo: 'c',
  cuando: cuando,
  clave: clave,
  repite: r,
);

void main() {
  test('soles con miles y centavos', () {
    expect(soles(89.9), 'S/ 89.90');
    expect(soles(1234.5), 'S/ 1,234.50');
    expect(soles(1000000), 'S/ 1,000,000.00');
    expect(soles(0.999), 'S/ 1.00');
  });

  group('pagos', () {
    final pago = PagoAviso(
      id: 'p1',
      nombre: 'Luz',
      monto: 120,
      fecha: DateTime.utc(2026, 12, 12),
      avisarDiasAntes: 2,
    );

    test('antes, el día y atrasado, a las 9:00 de Lima', () {
      final s = solicitudesPago(pago, ahora);
      expect(s.map((x) => x.titulo), [
        'Paga Luz en 2 días',
        'Paga Luz hoy',
        'Paga Luz, venció ayer',
      ]);
      expect(s.first.cuando, DateTime.utc(2026, 12, 10, 14));
      expect(s[1].cuando, DateTime.utc(2026, 12, 12, 14));
      expect(s.last.cuando, DateTime.utc(2026, 12, 13, 14));
      expect(
        s.every(
          (x) =>
              x.canal == CanalNotif.pagos && x.acciones == AccionesAviso.pago,
        ),
        isTrue,
      );
      expect(s.map((x) => x.id).toSet(), idsPago('p1').toSet());
    });

    test('ya pasado y sin marcar: un solo aviso, el próximo 9:00', () {
      final viejo = PagoAviso(
        id: 'p1',
        nombre: 'Luz',
        monto: 120,
        fecha: DateTime.utc(2026, 12, 9),
      );
      final s = solicitudesPago(viejo, ahora);
      expect(s, hasLength(1));
      expect(s.single.titulo, 'Paga Luz, venció ayer');
      expect(s.single.cuerpo, 'S/ 120.00. Si ya lo hiciste, toca Ya pagué.');
      // En la pantalla bloqueada, sin el monto.
      expect(s.single.cuerpoPublico, 'Si ya lo hiciste, toca Ya pagué.');
      expect(s.single.cuando, DateTime.utc(2026, 12, 10, 14));
    });

    test('cobro dice Ya lo recibí; inactivo no avisa', () {
      final cobro = PagoAviso(
        id: 'c',
        nombre: 'Sueldo',
        monto: 3000,
        fecha: DateTime.utc(2026, 12, 15),
        esIngreso: true,
      );
      final s = solicitudesPago(cobro, ahora);
      expect(s.first.titulo, 'Te llega Sueldo mañana');
      expect(s.first.acciones, AccionesAviso.cobro);
      expect(botonesDe(AccionesAviso.cobro).first, 'Ya lo recibí');
      expect(
        solicitudesPago(
          PagoAviso(
            id: 'x',
            nombre: 'n',
            monto: 1,
            fecha: DateTime.utc(2026, 12, 15),
            activo: false,
          ),
          ahora,
        ),
        isEmpty,
      );
    });

    test('payload de pago ida y vuelta', () {
      expect(pago.payload, 'pago:p1:2026-12-12');
      expect(pagoDePayload(pago.payload), ('p1', '2026-12-12'));
      expect(pagoDePayload('tarea:1'), isNull);
      expect(PagoAviso.deFila(pago.aFila())!.payload, pago.payload);
    });

    test('el plan los incluye solo con Pagos encendido', () {
      List<SolicitudAviso> plan(PreferenciasNotif p) => planSincronizado(
        tareas: const [],
        eventos: const [],
        prefs: p,
        ahora: ahora,
        pagos: [pago],
      );
      expect(
        plan(sinSilencio).where((s) => s.canal == CanalNotif.pagos),
        hasLength(3),
      );
      expect(
        plan(
          sinSilencio.copyWith(pagos: false),
        ).where((s) => s.canal == CanalNotif.pagos),
        isEmpty,
      );
    });
  });

  group('menos molesto', () {
    final a9 = DateTime.utc(2026, 12, 10, 14);

    test('varios recordatorios a la misma hora salen en uno', () {
      final l = agruparAvisos([
        _r(30, a9, t: 'A'),
        _r(10, a9, t: 'B'),
        _r(20, a9, t: 'C'),
        _r(40, a9.add(const Duration(minutes: 1)), t: 'D'),
      ]);
      expect(l, hasLength(2));
      expect(l.first.id, 10);
      expect(l.first.titulo, '3 cosas para las 9:00 am');
      expect(l.first.cuerpo, 'A, B y C.');
      expect(l.first.lineas, hasLength(3));
      expect(l.first.payload, 'hoy');
    });

    test('los de un canal no agrupable no se juntan', () {
      final l = agruparAvisos([
        _r(1, a9, c: CanalNotif.finanzas),
        _r(2, a9, c: CanalNotif.finanzas),
      ]);
      expect(l, hasLength(2));
    });

    test('tope diario por canal', () {
      final l = aplicarTopeDiario(
        [
          for (var i = 0; i < 4; i++)
            _r(i, a9.add(Duration(hours: i)), c: CanalNotif.finanzas),
          for (var i = 0; i < 4; i++)
            _r(10 + i, a9.add(Duration(hours: i)), c: CanalNotif.recordatorios),
        ]..sort((a, b) => a.cuando.compareTo(b.cuando)),
      );
      expect(l.where((s) => s.canal == CanalNotif.finanzas), hasLength(2));
      expect(l.where((s) => s.canal == CanalNotif.recordatorios), hasLength(4));
    });

    test('lo que ya hiciste no suena; el repetido salta a mañana', () {
      final finDia = DateTime.utc(2026, 12, 11, 4, 59);
      final l = materializar(
        [
          _r(1, a9, c: CanalNotif.nutricion, clave: 'nutricion-almuerzo'),
          _r(
            2,
            DateTime.utc(2026, 12, 10, 18, 30),
            c: CanalNotif.nutricion,
            clave: 'nutricion-almuerzo',
            r: RepiteAviso.diaria,
          ),
          _r(3, a9, c: CanalNotif.nutricion, clave: 'nutricion-agua'),
        ],
        sinSilencio,
        ahora,
        hechos: {'nutricion-almuerzo': finDia},
      );
      // El 1 ya se hizo; el 2 (se arma día por día) hoy no, desde mañana sí.
      expect(l.map((s) => s.id), isNot(contains(1)));
      expect(l.map((s) => s.id), contains(3));
      expect(l.map((s) => s.id), isNot(contains(idRepetidoDia(2, 0))));
      expect(
        l.firstWhere((s) => s.id == idRepetidoDia(2, 1)).cuando,
        DateTime.utc(2026, 12, 11, 18, 30),
      );
    });
  });

  group('metas', () {
    final m1 = MetaAviso(
      id: 'a',
      titulo: 'Ahorrar',
      avance: 0.2,
      inicio: DateTime.utc(2026, 12, 1),
      limite: DateTime.utc(2026, 12, 21),
    );
    final m2 = MetaAviso(
      id: 'b',
      titulo: 'Leer',
      avance: 0.9,
      inicio: DateTime.utc(2026, 12, 1),
      limite: DateTime.utc(2026, 12, 21),
    );

    test('la más atrasada', () {
      expect(metaMasAtrasada([m1, m2], ahora)!.id, 'a');
      expect(metaMasAtrasada([m2], ahora), isNull);
    });

    test('resumen de la mañana con pagos de la semana y la meta', () {
      final x = extraResumenManana(
        ahora,
        [
          PagoAviso(
            id: '1',
            nombre: 'Luz',
            monto: 100,
            fecha: DateTime.utc(2026, 12, 12),
          ),
          PagoAviso(
            id: '2',
            nombre: 'Agua',
            monto: 50,
            fecha: DateTime.utc(2026, 12, 14),
          ),
          PagoAviso(
            id: '3',
            nombre: 'Lejos',
            monto: 50,
            fecha: DateTime.utc(2026, 12, 30),
          ),
        ],
        [m1],
      );
      expect(
        x,
        'Esta semana pagas Luz y Agua, S/ 150.00 en total. Tu meta Ahorrar va al 20%; un pasito hoy la pone al día.',
      );
    });

    test('domingo con el avance de las metas', () {
      expect(
        cuerpoTuSemana([m2, m1]),
        startsWith('Tus metas: Ahorrar 20% y Leer 90%.'),
      );
      expect(
        cuerpoTuSemana(const []),
        'Mira cómo te fue y elige el foco de la próxima.',
      );
    });

    test('serializa', () {
      expect(
        MetaAviso.fromJson(m1.toJson())!.atrasoA(ahora),
        closeTo(m1.atrasoA(ahora), 1e-9),
      );
    });
  });

  test('preferencias nuevas ida y vuelta, y listas viejas', () {
    const p = PreferenciasNotif(pagos: false, metas: false, pesarte: true);
    final q = PreferenciasNotif.deLista(p.aLista());
    expect((q.pagos, q.metas, q.pesarte), (false, false, true));
    final vieja = PreferenciasNotif.deLista(p.aLista().take(19).toList());
    expect((vieja.pagos, vieja.metas, vieja.pesarte), (true, true, false));
  });

  test('vista previa: un ejemplo por tipo, sin emojis, markdown ni voseo', () {
    final e = ejemplosAviso(ahora);
    expect(
      e.map((x) => x.canal).toSet(),
      containsAll([
        CanalNotif.recordatorios,
        CanalNotif.pagos,
        CanalNotif.metas,
        CanalNotif.nutricion,
        CanalNotif.resumen,
      ]),
    );
    expect(
      e.firstWhere((x) => x.canal == CanalNotif.pagos).botones,
      contains('Ya pagué'),
    );
    final emoji = RegExp(
      r'[\u{1F300}-\u{1FAFF}\u{2600}-\u{27BF}]',
      unicode: true,
    );
    for (final x in e) {
      final t = '${x.titulo} ${x.cuerpo}';
      expect(t.contains('*'), isFalse);
      expect(emoji.hasMatch(t), isFalse);
      expect(RegExp(r'\b(tenés|querés|podés|vos)\b').hasMatch(t), isFalse);
    }
  });

  test('lo que llega de la sección Metas', () {
    const r = ResumenMeta(
      id: 'm1',
      titulo: 'Correr',
      area: AreaMeta.general,
      progreso: 0.3,
      estado: EstadoAvanceMeta.enRiesgo,
      detalle: 'd',
    );
    final m = metaAvisoDe(r);
    expect(metaMasAtrasada([m], ahora)!.titulo, 'Correr');
    const a = AvisoMetaGeneral(
      clave: 'meta:m1:2026-12-10:toca',
      metaId: 'm1',
      titulo: 'Hoy toca: Correr',
      cuerpo: 'Llevas 1 de 3 esta semana.',
      hora: 18,
    );
    final s = solicitudMeta(a, ahora);
    expect(s.canal, CanalNotif.metas);
    expect(s.cuando, DateTime.utc(2026, 12, 10, 23));
    expect(s.payload, 'meta:m1');
  });

  test('deuda que vence: canal Pagos a las 9:00 de Lima', () {
    final s = solicitudDeuda(
      AvisoPago(
        clave: 'fin-deuda-1-2026-12-11-dia',
        titulo: 'Hoy vence lo de Ana',
        cuerpo: 'c',
        cuando: DateTime(2026, 12, 11, 9),
      ),
    );
    expect(s.canal, CanalNotif.pagos);
    expect(s.cuando, DateTime.utc(2026, 12, 11, 14));
    expect(s.payload, 'pagos');
  });

  group('ejercicio y sueño', () {
    final noche = (
      inicio: DateTime.utc(2026, 12, 11, 3),
      fin: DateTime.utc(2026, 12, 11, 11),
    ); // 22:00 a 6:00 Lima
    final dentro = DateTime.utc(2026, 12, 11, 5);

    test(
      'mientras duermes: lo demás espera a que despiertes, nutrición se salta',
      () {
        final l = materializar(
          [
            _r(1, dentro),
            _r(2, dentro, c: CanalNotif.nutricion),
            _r(3, dentro, c: CanalNotif.sueno),
          ],
          sinSilencio,
          ahora,
          sueno: [noche],
        );
        expect(l.map((s) => s.id), unorderedEquals([1, 3]));
        expect(l.firstWhere((s) => s.id == 1).cuando, noche.fin);
        expect(l.firstWhere((s) => s.id == 3).cuando, dentro);
      },
    );

    test('prioridad: suena a su hora aunque haya silencio, sueño o tope', () {
      final p = SolicitudAviso(
        id: 9,
        canal: CanalNotif.ejercicio,
        titulo: 'Se acabó el descanso',
        cuerpo: 'c',
        cuando: dentro,
        prioridad: true,
      );
      final l = materializar(
        [p],
        const PreferenciasNotif(),
        ahora,
        sueno: [noche],
      );
      expect(l.single.cuando, dentro);
      expect(SolicitudAviso.fromJson(p.toJson())!.prioridad, isTrue);
    });

    test('canales y preferencias nuevas', () {
      expect(CanalNotif.deId('matix_ejercicio'), CanalNotif.ejercicio);
      expect(CanalNotif.deId('matix_sueno'), CanalNotif.sueno);
      final q = PreferenciasNotif.deLista(
        const PreferenciasNotif(ejercicio: false, sueno: false).aLista(),
      );
      expect((q.ejercicio, q.sueno), (false, false));
      expect(
        materializar(
          [_r(1, DateTime.utc(2026, 12, 10, 20), c: CanalNotif.ejercicio)],
          sinSilencio.copyWith(ejercicio: false),
          ahora,
        ),
        isEmpty,
      );
    });
  });

  test('resumen de la mañana con Lo importante hoy, solo ese día', () {
    final l = loImportanteDeHoy([
      'Pagar luz vence hoy',
      'Entreno 18:00',
      'Hora de dormir',
      'Agua',
    ], ahora);
    expect(
      l.paraElDia(ahora),
      'Lo importante hoy: Pagar luz vence hoy, Entreno 18:00 y Hora de dormir. Y 1 más en Hoy.',
    );
    expect(l.paraElDia(ahora.add(const Duration(days: 1))), isNull);
    expect(
      LoImportante.fromJson(l.toJson())!.paraElDia(ahora),
      l.paraElDia(ahora),
    );
    final temprano = DateTime.utc(2026, 12, 10, 11); // 6:00 Lima
    final plan = planSincronizado(
      tareas: const [],
      eventos: const [],
      prefs: sinSilencio,
      ahora: temprano,
      loImportante: loImportanteDeHoy(['A'], temprano),
    );
    final hoy = plan.firstWhere((s) => s.payload == 'manana');
    expect(hoy.cuerpo, 'Lo importante hoy: A.');
    expect(
      plan.where((s) => s.payload == 'manana').skip(1).first.cuerpo,
      isNot(contains('Lo importante')),
    );
  });
}
