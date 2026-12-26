import 'package:flutter_test/flutter_test.dart';
import 'package:matix/core/notif_id.dart';
import 'package:matix/core/notificaciones/plan_avisos.dart';
import 'package:matix/core/notificaciones/preferencias_notif.dart';

/// Instante a partir de una hora de pared de Lima (UTC-5).
DateTime lima(int a, int m, int d, int h, [int min = 0]) =>
    DateTime.utc(a, m, d, h + 5, min);

SolicitudAviso sol(
  int id,
  DateTime cuando, {
  CanalNotif canal = CanalNotif.recordatorios,
  RepiteAviso repite = RepiteAviso.ninguna,
}) => SolicitudAviso(
  id: id,
  canal: canal,
  titulo: 't$id',
  cuerpo: 'c',
  cuando: cuando,
  repite: repite,
);

void main() {
  // Silencio 22:30 → 7:00 (fijo aquí para no depender de los de fábrica).
  const prefs = PreferenciasNotif(
    silencioDesdeHora: 22,
    silencioDesdeMin: 30,
    silencioHastaHora: 7,
    silencioHastaMin: 0,
  );
  // Lunes 14-dic-2026, 15:00 en Lima.
  final ahora = lima(2026, 12, 14, 15);

  group('horas de silencio', () {
    test('la franja cruza la medianoche', () {
      const d = HoraDia(22, 30);
      const h = HoraDia(7, 0);
      expect(minutoEnSilencio(23 * 60, d, h), isTrue);
      expect(minutoEnSilencio(3 * 60, d, h), isTrue);
      expect(minutoEnSilencio(7 * 60, d, h), isFalse);
      expect(minutoEnSilencio(12 * 60, d, h), isFalse);
      expect(minutoEnSilencio(22 * 60 + 29, d, h), isFalse);
    });

    test('franja dentro del día y franja vacía', () {
      expect(
        minutoEnSilencio(14 * 60, const HoraDia(13, 0), const HoraDia(15, 0)),
        isTrue,
      );
      expect(
        minutoEnSilencio(14 * 60, const HoraDia(9, 0), const HoraDia(9, 0)),
        isFalse,
      );
    });

    test('de noche se corre a las 7:00 del día siguiente', () {
      expect(
        fueraDeSilencio(lima(2026, 12, 14, 23, 15), prefs),
        lima(2026, 12, 15, 7),
      );
    });

    test('de madrugada se corre a las 7:00 del mismo día', () {
      expect(
        fueraDeSilencio(lima(2026, 12, 15, 3), prefs),
        lima(2026, 12, 15, 7),
      );
    });

    test('con el silencio apagado no se mueve nada', () {
      final p = prefs.copyWith(silencio: false);
      final t = lima(2026, 12, 14, 23);
      expect(enSilencio(t, p), isFalse);
      expect(fueraDeSilencio(t, p), t);
    });
  });

  group('materializar', () {
    test('lo que ya pasó no se programa', () {
      final r = materializar([sol(1, lima(2026, 12, 14, 14))], prefs, ahora);
      expect(r, isEmpty);
    });

    test('un tipo apagado no se programa', () {
      final r = materializar(
        [
          sol(1, lima(2026, 12, 14, 18), canal: CanalNotif.finanzas),
          sol(2, lima(2026, 12, 14, 18)),
        ],
        prefs.copyWith(finanzas: false),
        ahora,
      );
      expect(r.map((s) => s.id), [2]);
    });

    test('recordatorio que pusiste de noche suena igual', () {
      final r = materializar([sol(1, lima(2026, 12, 14, 23))], prefs, ahora);
      expect(r.single.cuando, lima(2026, 12, 14, 23));
    });

    test('las atrasadas de noche esperan al fin del silencio', () {
      final r = materializar(
        [sol(1, lima(2026, 12, 14, 23), canal: CanalNotif.vencidas)],
        prefs,
        ahora,
      ).where((s) => s.grupo != kGrupoInsiste);
      expect(r.single.cuando, lima(2026, 12, 15, 7));
    });

    test('el agua en silencio se salta', () {
      final r = materializar(
        [
          sol(
            1,
            lima(2026, 12, 14, 23),
            canal: CanalNotif.nutricion,
            repite: RepiteAviso.diaria,
          ),
          sol(2, lima(2026, 12, 14, 23), canal: CanalNotif.nutricion),
        ],
        prefs,
        ahora,
      );
      expect(r, isEmpty);
    });

    test('sin duplicados por id', () {
      final r = materializar(
        [sol(1, lima(2026, 12, 14, 18)), sol(1, lima(2026, 12, 14, 19))],
        prefs,
        ahora,
      );
      expect(r, hasLength(1));
    });

    test('iPhone: con tope entran los repetidos y los más cercanos', () {
      final lista = [
        for (var i = 0; i < 80; i++)
          sol(100 + i, ahora.add(Duration(hours: 80 - i))),
        sol(1, lima(2026, 12, 15, 22), repite: RepiteAviso.diaria),
      ];
      final r = materializar(lista, prefs, ahora, tope: kTopeIos);
      expect(r, hasLength(kTopeIos));
      // Lo más cercano entra (el repetido de esta noche, armado día por
      // día, también), lo más lejano no.
      final cuandos = r.map((s) => s.cuando).toList();
      expect(cuandos, contains(lima(2026, 12, 14, 22)));
      expect(cuandos, contains(ahora.add(const Duration(hours: 1))));
      expect(cuandos, isNot(contains(ahora.add(const Duration(hours: 80)))));
    });

    test('un repetido se entrega en su próximo disparo', () {
      final r = materializar(
        [sol(1, lima(2026, 12, 10, 22), repite: RepiteAviso.diaria)],
        prefs,
        ahora,
      );
      // Uno por día, los próximos días, desde el próximo disparo.
      expect(r, hasLength(kDiasExpandir));
      expect(r.first.cuando, lima(2026, 12, 14, 22));
      expect(r.first.id, idRepetidoDia(1, 0));
    });
  });

  group('próximo disparo', () {
    test('diario: hoy si aún no pasa, si no mañana', () {
      expect(
        proximoDisparo(
          sol(1, lima(2026, 12, 1, 16), repite: RepiteAviso.diaria),
          ahora,
        ),
        lima(2026, 12, 14, 16),
      );
      expect(
        proximoDisparo(
          sol(1, lima(2026, 12, 1, 9), repite: RepiteAviso.diaria),
          ahora,
        ),
        lima(2026, 12, 15, 9),
      );
    });

    test('semanal: mismo día de la semana', () {
      // 13-dic-2026 es domingo.
      final r = proximoDisparo(
        sol(1, lima(2026, 12, 13, 19), repite: RepiteAviso.semanal),
        ahora,
      );
      expect(r, lima(2026, 12, 20, 19));
    });
  });

  group('posponer', () {
    test('botones de iPhone', () {
      expect(posposicionDe(AccionNotif.diezMin), Posposicion.diezMin);
      expect(posposicionDe(AccionNotif.unaHora), Posposicion.unaHora);
      expect(posposicionDe(AccionNotif.manana), Posposicion.manana);
      expect(posposicionDe(AccionNotif.hecho), isNull);
      expect(posposicionDe('hecho'), isNull);
    });

    test('Android: la opción elegida en Posponer', () {
      expect(
        posposicionDe(AccionNotif.posponer, AccionNotif.opcionDiez),
        Posposicion.diezMin,
      );
      expect(
        posposicionDe(AccionNotif.posponer, AccionNotif.opcionHora),
        Posposicion.unaHora,
      );
      expect(
        posposicionDe(AccionNotif.posponer, AccionNotif.opcionManana),
        Posposicion.manana,
      );
      // Sin opción (o rara): 10 min, nunca se pierde.
      expect(posposicionDe(AccionNotif.posponer), Posposicion.diezMin);
      expect(posposicionDe(AccionNotif.posponer, '???'), Posposicion.diezMin);
    });

    test('10 min, 1 hora y mañana a las 9:00', () {
      expect(
        momentoPospuesto(ahora, Posposicion.diezMin),
        lima(2026, 12, 14, 15, 10),
      );
      expect(
        momentoPospuesto(ahora, Posposicion.unaHora),
        lima(2026, 12, 14, 16),
      );
      expect(
        momentoPospuesto(ahora, Posposicion.manana),
        lima(2026, 12, 15, 9),
      );
    });

    test('mañana de madrugada es hoy a las 9:00', () {
      expect(
        momentoPospuesto(lima(2026, 12, 15, 2), Posposicion.manana),
        lima(2026, 12, 15, 9),
      );
    });

    test('el pospuesto tiene id propio y suena aunque sea de noche', () {
      final o = SolicitudAviso(
        id: 42,
        canal: CanalNotif.vencidas,
        titulo: 'x',
        cuerpo: 'y',
        cuando: ahora,
        payload: 'tarea:t1',
        acciones: AccionesAviso.tarea,
        grupo: GrupoAviso.sync,
      );
      final p = solicitudPospuesta(o, ahora, Posposicion.unaHora);
      expect(p.id, idPospuesto(42));
      expect(p.id, isNot(42));
      expect(p.grupo, GrupoAviso.pospuesto);
      expect(p.politica, PoliticaSilencio.respetar);
      expect(p.payload, 'tarea:t1');
      expect(p.acciones, AccionesAviso.tarea);
    });

    test('pospuesto de una tarea ya hecha deja de valer', () {
      final s = SolicitudAviso(
        id: 1,
        canal: CanalNotif.recordatorios,
        titulo: 'x',
        cuerpo: 'y',
        cuando: ahora,
        payload: 'tarea:t1',
      );
      expect(pospuestoVigente(s, {'t1'}), isTrue);
      expect(pospuestoVigente(s, {'t2'}), isFalse);
      final ev = SolicitudAviso(
        id: 2,
        canal: CanalNotif.recordatorios,
        titulo: 'x',
        cuerpo: 'y',
        cuando: ahora,
        payload: 'evento:e1',
      );
      expect(pospuestoVigente(ev, {}), isTrue);
    });
  });

  group('plan del sincronizador', () {
    final tareas = [
      TareaAviso(
        id: 'a',
        titulo: 'Pagar la luz',
        venceEn: lima(2026, 12, 14, 18),
        recordarEn: lima(2026, 12, 14, 17),
      ),
      TareaAviso(
        id: 'hecha',
        titulo: 'Ya fue',
        recordarEn: lima(2026, 12, 14, 17),
        completada: true,
      ),
      TareaAviso(
        id: 'pasada',
        titulo: 'Recordatorio viejo',
        recordarEn: lima(2026, 12, 14, 10),
      ),
      TareaAviso(id: 'v1', titulo: 'Informe', venceEn: lima(2026, 12, 12, 10)),
      TareaAviso(
        id: 'v2',
        titulo: 'Llamar al banco',
        venceEn: lima(2026, 12, 13, 10),
      ),
    ];
    final eventos = [
      OcurrenciaAviso(
        eventoId: 'e',
        titulo: 'Dentista',
        inicio: lima(2026, 12, 15, 10),
        notifId: 777,
        recordarEn: lima(2026, 12, 15, 9, 45),
        ubicacion: 'Miraflores',
      ),
    ];

    List<SolicitudAviso> plan([PreferenciasNotif p = prefs]) =>
        planSincronizado(
          tareas: tareas,
          eventos: eventos,
          prefs: p,
          ahora: ahora,
        );

    test('recordatorio de tarea con Hecho y Posponer', () {
      final s = plan().firstWhere((x) => x.id == notifIdDe('a'));
      expect(s.cuando, lima(2026, 12, 14, 17));
      expect(s.canal, CanalNotif.recordatorios);
      expect(s.acciones, AccionesAviso.tarea);
      expect(s.payload, 'tarea:a');
      expect(s.cuerpo, 'Vence hoy a las 6:00 pm.');
    });

    test('no avisa tareas hechas ni recordatorios que ya pasaron', () {
      final ids = plan().map((s) => s.id).toSet();
      expect(ids.contains(notifIdDe('hecha')), isFalse);
      expect(ids.contains(notifIdDe('pasada')), isFalse);
    });

    test('recordatorio de evento con su lugar y Posponer', () {
      final s = plan().firstWhere((x) => x.id == 777);
      expect(s.payload, 'evento:e');
      expect(s.acciones, AccionesAviso.posponer);
      expect(s.cuerpo, 'Empieza en 15 min, a las 10:00 am, en Miraflores.');
    });

    test('las atrasadas van en UNA notificación por día', () {
      final v = plan().where((s) => s.canal == CanalNotif.vencidas).toList();
      // El 3.er día es la misma lista del 2.º sin tocar: espera (ver
      // turnoVencidas), así que salen 2 de 3.
      expect(v, hasLength(kDiasVencidas - 1));
      final hoy = v.first;
      expect(hoy.cuando, lima(2026, 12, 14, 17));
      expect(hoy.titulo, 'Ordena 2 tareas que se pasaron');
      expect(hoy.cuerpo, startsWith('Informe y Llamar al banco.'));
      expect(hoy.payload, 'vencidas');
      // Al día siguiente también cuenta "Pagar la luz" (venció a las 18:00).
      expect(v[1].titulo, 'Ordena 3 tareas que se pasaron');
    });

    test('sin atrasadas no hay aviso', () {
      final r = planSincronizado(
        tareas: const [],
        eventos: const [],
        prefs: prefs,
        ahora: ahora,
      );
      expect(r.where((s) => s.canal == CanalNotif.vencidas), isEmpty);
    });

    test('una sola atrasada habla de ella', () {
      final t = textoVencidas([const TareaAviso(id: 'x', titulo: 'Informe')])!;
      expect(t.$1, 'Decide qué haces con Informe');
      expect(t.$2, 'Se pasó su fecha. Hazla hoy o muévela a otro día.');
    });

    test('resumen de la mañana con lo de ese día', () {
      final m = plan().where((s) => s.payload == 'manana').toList();
      expect(m, hasLength(kDiasResumen));
      // Primero: martes 15 a las 7:00 (el de hoy ya pasó).
      expect(m.first.cuando, lima(2026, 12, 15, 7));
      expect(
        m.first.cuerpo,
        'Hoy tienes 1 evento. Lo primero: Dentista a las 10:00 am.',
      );
      expect(
        m[1].cuerpo,
        'Hoy no tienes nada agendado. Buen día para avanzar lo tuyo.',
      );
    });

    test('cierre del día, uno por día, y Tu semana el domingo', () {
      final cs = plan().where((s) => s.payload == 'cierre_dia').toList();
      expect(cs, hasLength(kDiasResumen));
      final c = cs.first;
      expect(c.id, idCierreDia);
      expect(c.repite, RepiteAviso.ninguna);
      expect(c.cuando, lima(2026, 12, 14, 22));
      expect(c.canal, CanalNotif.resumen);
      expect(cs[1].cuando, lima(2026, 12, 15, 22));
      final w = plan().firstWhere((s) => s.payload == 'semana');
      expect(w.repite, RepiteAviso.semanal);
      expect(w.cuando, lima(2026, 12, 20, 19));
    });

    test('lo apagado no se pide', () {
      final r = plan(
        prefs.copyWith(
          manana: false,
          cierre: false,
          semana: false,
          vencidas: false,
        ),
      );
      expect(r.map((s) => s.payload).toSet(), {'tarea:a', 'evento:e'});
    });

    test('ningún texto lleva markdown ni emojis', () {
      for (final s in plan()) {
        for (final t in [s.titulo, s.cuerpo]) {
          expect(
            t.contains('*') || t.contains('#') || t.contains('_'),
            isFalse,
          );
          expect(
            RegExp(r'[\u{1F300}-\u{1FAFF}]', unicode: true).hasMatch(t),
            isFalse,
          );
        }
      }
    });
  });

  group('serialización', () {
    test('solicitud ida y vuelta', () {
      final s = SolicitudAviso(
        id: 9,
        canal: CanalNotif.finanzas,
        titulo: 'Te toca pagar',
        cuerpo: 'S/ 50',
        cuando: ahora,
        repite: RepiteAviso.semanal,
        payload: 'finanzas',
        acciones: AccionesAviso.posponer,
        grupo: GrupoAviso.pospuesto,
        politica: PoliticaSilencio.omitir,
        exacto: false,
      );
      final r = SolicitudAviso.fromJson(s.toJson())!;
      expect(r.id, 9);
      expect(r.canal, CanalNotif.finanzas);
      expect(r.cuando, ahora);
      expect(r.repite, RepiteAviso.semanal);
      expect(r.payload, 'finanzas');
      expect(r.acciones, AccionesAviso.posponer);
      expect(r.grupo, GrupoAviso.pospuesto);
      expect(r.politica, PoliticaSilencio.omitir);
      expect(r.exacto, isFalse);
      expect(SolicitudAviso.fromJson({'id': 'malo'}), isNull);
    });

    test('preferencias viejas (7 campos) se leen con lo nuevo de fábrica', () {
      final p = PreferenciasNotif.deLista([
        '0',
        '8',
        '15',
        '1',
        '21',
        '30',
        '0',
      ]);
      expect(p.manana, isFalse);
      expect(p.horaManana, const HoraDia(8, 15));
      expect(p.horaCierre, const HoraDia(21, 30));
      expect(p.semana, isFalse);
      expect(p.recordatorios, isTrue);
      expect(p.silencio, isTrue);
      expect(p.silencioDesde, const HoraDia(23, 0));
      expect(p.silencioHasta, const HoraDia(6, 30));
      expect(p.antesEvento, 15);
    });

    test('preferencias ida y vuelta, y basura da las de fábrica', () {
      final p = const PreferenciasNotif().copyWith(
        finanzas: false,
        silencioHastaHora: 6,
        silencioHastaMin: 0,
        antesEvento: 30,
        vencidasHora: 12,
      );
      final r = PreferenciasNotif.deLista(p.aLista());
      expect(r.finanzas, isFalse);
      expect(r.silencioHasta, const HoraDia(6, 0));
      expect(r.horaVencidas, const HoraDia(12, 0));
      expect(r.antesEvento, 30);
      expect(
        PreferenciasNotif.deLista(['x', 'y', 'z', '1', '2', '3']).manana,
        isTrue,
      );
    });
  });

  group('segunda ronda', () {
    final evento = OcurrenciaAviso(
      eventoId: 'e',
      titulo: 'Clase',
      inicio: lima(2026, 12, 15, 10),
      notifId: 555,
    );

    test('evento sin recordatorio avisa 15 min antes por defecto', () {
      expect(
        recordatorioDeEvento(evento, const PreferenciasNotif()),
        lima(2026, 12, 15, 9, 45),
      );
      expect(
        recordatorioDeEvento(
          evento,
          const PreferenciasNotif().copyWith(antesEvento: 0),
        ),
        isNull,
      );
    });

    test('evento de todo el día no avisa por defecto', () {
      final e = OcurrenciaAviso(
        eventoId: 'f',
        titulo: 'Feriado',
        inicio: lima(2026, 12, 15, 0),
        notifId: 556,
        todoElDia: true,
      );
      expect(recordatorioDeEvento(e, const PreferenciasNotif()), isNull);
    });

    test('el plan incluye el aviso de antes del evento', () {
      final r = planSincronizado(
        tareas: const [],
        eventos: [evento],
        prefs: prefs,
        ahora: ahora,
      );
      final s = r.firstWhere((x) => x.id == 555);
      expect(s.cuando, lima(2026, 12, 15, 9, 45));
    });

    test('si el servidor manda el ritual por push, no hay copia local', () {
      List<int> ids(Set<String> push) => planSincronizado(
        tareas: const [],
        eventos: const [],
        prefs: prefs,
        ahora: ahora,
        ritualesPush: push,
      ).map((s) => s.id).toList();
      final todos = ids(const {});
      expect(todos, contains(idCierreDia));
      expect(todos, contains(idResumenManana(0)));
      expect(todos, contains(idTuSemana));
      final sin = ids(const {'briefing', 'cierre', 'repaso'});
      expect(sin, isNot(contains(idCierreDia)));
      expect(sin, isNot(contains(idResumenManana(0))));
      expect(sin, isNot(contains(idTuSemana)));
    });

    test('las atrasadas traen Ver y ordenar / Mover a hoy', () {
      final r = planSincronizado(
        tareas: [
          TareaAviso(id: 'x', titulo: 'Vieja', venceEn: lima(2026, 12, 10, 9)),
        ],
        eventos: const [],
        prefs: prefs,
        ahora: ahora,
      );
      final v = r.firstWhere((s) => s.canal == CanalNotif.vencidas);
      expect(v.acciones, AccionesAviso.vencidas);
      expect(AccionNotif.abrenApp, contains(AccionNotif.moverHoy));
    });

    test('posponer a un momento elegido', () {
      final base = sol(100, ahora);
      final cuando = lima(2026, 12, 14, 20);
      final p = solicitudPospuestaA(base, cuando);
      expect(p.id, idPospuesto(100));
      expect(p.cuando, cuando);
      expect(p.grupo, GrupoAviso.pospuesto);
      // Volver a posponer un pospuesto reusa su id.
      final otra = solicitudPospuestaA(p, lima(2026, 12, 15, 9));
      expect(otra.id, idPospuesto(100));
    });

    test('serializa las acciones de atrasadas', () {
      final s = SolicitudAviso(
        id: 1,
        canal: CanalNotif.vencidas,
        titulo: 't',
        cuerpo: 'c',
        cuando: ahora,
        acciones: AccionesAviso.vencidas,
      );
      expect(
        SolicitudAviso.fromJson(s.toJson())!.acciones,
        AccionesAviso.vencidas,
      );
    });
  });
}
