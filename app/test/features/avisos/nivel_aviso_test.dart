// Avisos por nivel (Urgente, Importante, Normal), la bandeja ordenada por
// nivel, los títulos sin emojis al mostrar y el evento de las 23:30 que no
// debe salir a las 6:00 al despertar. Hora de Lima.
import 'package:flutter_test/flutter_test.dart';
import 'package:matix/core/comandos/fechas_es.dart' show limaAInstante;
import 'package:matix/core/notificaciones/plan_avisos.dart';
import 'package:matix/core/notificaciones/preferencias_notif.dart';
import 'package:matix/features/avisos/domain/bandeja.dart';

DateTime lima(int a, int m, int d, int h, [int min = 0]) =>
    limaAInstante(DateTime.utc(a, m, d, h, min));

const prefs = PreferenciasNotif(silencio: false, antesEvento: 0);

OcurrenciaAviso evento(String titulo, DateTime inicio, {int id = 1}) =>
    OcurrenciaAviso(
      eventoId: 'ev-$id',
      titulo: titulo,
      inicio: inicio,
      notifId: id,
      // Google con recordatorio_offset 0: avisa al empezar.
      recordarEn: inicio,
    );

List<SolicitudAviso> plan(
  DateTime ahora, {
  List<TareaAviso> tareas = const [],
  List<OcurrenciaAviso> eventos = const [],
}) => planSincronizado(
  tareas: tareas,
  eventos: eventos,
  prefs: prefs,
  ahora: ahora,
);

void main() {
  group('nivel', () {
    test('tarea: a su hora es Importante; vencida, Urgente; baja, Normal', () {
      final h = lima(2026, 12, 26, 15);
      final t = TareaAviso(
        id: 't',
        titulo: 'Llamar',
        venceEn: lima(2026, 12, 26, 18),
        recordarEn: h,
      );
      expect(nivelRecordatorioTarea(t, h), NivelAviso.importante);
      final vencida = TareaAviso(
        id: 't',
        titulo: 'Llamar',
        venceEn: lima(2026, 12, 26, 12),
        recordarEn: h,
      );
      expect(nivelRecordatorioTarea(vencida, h), NivelAviso.urgente);
      final baja = TareaAviso(
        id: 't',
        titulo: 'Llamar',
        venceEn: lima(2026, 12, 26, 18),
        prioridad: 'baja',
      );
      expect(nivelRecordatorioTarea(baja, h), NivelAviso.normal);
      // La vencida gana aunque sea de prioridad baja.
      final vb = TareaAviso(
        id: 't',
        titulo: 'Llamar',
        venceEn: lima(2026, 12, 26, 12),
        prioridad: 'baja',
      );
      expect(nivelRecordatorioTarea(vb, h), NivelAviso.urgente);
    });

    test(
      'evento: por empezar (15 min o menos) es Urgente; antes, Importante',
      () {
        final ini = lima(2026, 12, 26, 16);
        final o = evento('Cita', ini);
        expect(nivelRecordatorioEvento(o, ini), NivelAviso.urgente);
        expect(
          nivelRecordatorioEvento(o, ini.subtract(const Duration(minutes: 15))),
          NivelAviso.urgente,
        );
        expect(
          nivelRecordatorioEvento(o, ini.subtract(const Duration(hours: 1))),
          NivelAviso.importante,
        );
      },
    );

    test('el plan pone el nivel y sobrevive a guardarse', () {
      final ahora = lima(2026, 12, 26, 10);
      final s = plan(
        ahora,
        eventos: [evento('Cita', lima(2026, 12, 26, 16))],
      ).firstWhere((s) => s.payload == 'evento:ev-1');
      expect(s.nivel, NivelAviso.urgente); // suena al empezar
      final ida = SolicitudAviso.fromJson(s.toJson());
      expect(ida!.nivel, NivelAviso.urgente);
    });

    test('lo guardado antes (sin nivel) lo deduce del canal', () {
      final s = SolicitudAviso(
        id: 1,
        canal: CanalNotif.vencidas,
        titulo: 'x',
        cuerpo: 'y',
        cuando: lima(2026, 12, 26, 10),
      );
      final j = s.toJson()..remove('n');
      expect(SolicitudAviso.fromJson(j)!.nivel, NivelAviso.urgente);
      expect(
        SolicitudAviso(
          id: 2,
          canal: CanalNotif.ejercicio,
          titulo: 'x',
          cuerpo: 'y',
          cuando: lima(2026, 12, 26, 10),
        ).nivel,
        NivelAviso.normal,
      );
    });

    test('agrupar: lo Urgente sale solo, lo demás con el nivel más alto', () {
      final c = lima(2026, 12, 26, 15);
      SolicitudAviso a(int id, NivelAviso n) => SolicitudAviso(
        id: id,
        canal: CanalNotif.recordatorios,
        titulo: 'T$id',
        cuerpo: 'c',
        cuando: c,
        nivel: n,
      );
      final g = agruparAvisos([
        a(1, NivelAviso.normal),
        a(2, NivelAviso.urgente),
        a(3, NivelAviso.importante),
      ]);
      // Lo Urgente sale solo; lo demás se junta con el nivel más alto.
      expect(g, hasLength(2));
      expect(g.first.nivel, NivelAviso.importante);
      expect(g.last.id, 2);
    });

    test('prioridad de Lo importante hoy a nivel', () {
      expect(nivelDePrioridadHoy(90), NivelAviso.urgente);
      expect(nivelDePrioridadHoy(75), NivelAviso.importante);
      expect(nivelDePrioridadHoy(60), NivelAviso.normal);
      expect(nivelDePrioridadHoy(40), NivelAviso.normal);
    });
  });

  group('bandeja', () {
    SolicitudAviso s(int id, DateTime c, NivelAviso n) => SolicitudAviso(
      id: id,
      canal: CanalNotif.recordatorios,
      titulo: 'A$id',
      cuerpo: 'c',
      cuando: c,
      nivel: n,
    );

    test('hoy: lo sin atender primero, lo urgente arriba; ayer por hora', () {
      final ahora = lima(2026, 12, 26, 20);
      final b = armarBandeja(
        entregados: [
          s(1, lima(2026, 12, 26, 19), NivelAviso.normal),
          s(2, lima(2026, 12, 26, 9), NivelAviso.urgente),
          s(3, lima(2026, 12, 26, 18), NivelAviso.importante),
          s(4, lima(2026, 12, 26, 17), NivelAviso.urgente),
          s(5, lima(2026, 12, 25, 10), NivelAviso.normal),
          s(6, lima(2026, 12, 25, 11), NivelAviso.urgente),
        ],
        bitacora: [
          (id: 4, accion: AccionNotif.hecho, en: lima(2026, 12, 26, 17, 5)),
        ],
        activas: null,
        ahora: ahora,
      );
      expect([for (final i in b.hoy) i.aviso.id], [2, 3, 1, 4]);
      expect(b.hoy.last.atendido, isTrue);
      expect([for (final i in b.ayer) i.aviso.id], [6, 5]);
    });

    test(
      'los títulos de Google se muestran sin emojis (el dato no cambia)',
      () {
        final ahora = lima(2026, 12, 26, 20);
        final aviso = SolicitudAviso(
          id: 9,
          canal: CanalNotif.recordatorios,
          titulo: '🛏️ A DORMIR 😴',
          cuerpo: 'Directo a la cama 💤',
          cuando: lima(2026, 12, 26, 19),
        );
        final i = armarBandeja(
          entregados: [aviso],
          bitacora: const [],
          activas: null,
          ahora: ahora,
        ).hoy.single;
        expect(i.titulo, 'A DORMIR');
        expect(i.cuerpo, 'Directo a la cama');
        expect(i.aviso.titulo, '🛏️ A DORMIR 😴');
      },
    );
  });

  group('sin emojis', () {
    test('quita emojis, banderas, tonos y uniones', () {
      expect(sinEmojis('🎂 Cumple de Ana 🎉'), 'Cumple de Ana');
      expect(sinEmojis('Viaje 🇵🇪 a Cusco'), 'Viaje a Cusco');
      expect(sinEmojis('Gym 💪🏽'), 'Gym');
      expect(sinEmojis('Familia 👨‍👩‍👧 almuerzo'), 'Familia almuerzo');
      expect(sinEmojis('Pagar luz ⚡️'), 'Pagar luz');
    });

    test('lo normal no se toca (tildes, ñ, números, signos)', () {
      const t = '¿Reunión a las 9:30? Año 2026, señor Núñez (50%)';
      expect(sinEmojis(t), t);
    });
  });

  group('evento durante el sueño', () {
    test('A DORMIR a las 23:30 no se corre a las 6:00 "Empieza ahora"', () {
      final ahora = lima(2026, 12, 26, 8, 57);
      final dormir = evento('A DORMIR', lima(2026, 12, 26, 23, 30), id: 7);
      final sueno = [
        (inicio: lima(2026, 12, 26, 23), fin: lima(2026, 12, 27, 6)),
      ];
      final m = materializar(
        plan(ahora, eventos: [dormir]),
        prefs,
        ahora,
        sueno: sueno,
      );
      expect(m.where((s) => s.payload == 'evento:ev-7'), isEmpty);
      // Sin la franja de sueño suena a las 23:30 (la prueba no pasa vacía).
      final sinSueno = materializar(
        plan(ahora, eventos: [dormir]),
        prefs,
        ahora,
      ).where((s) => s.payload == 'evento:ev-7' && s.grupo != kGrupoInsiste);
      expect(sinSueno.single.cuando, lima(2026, 12, 26, 23, 30));
      expect(
        m.where((s) => ahoraLimaHora(s.cuando) == 6 && s.titulo == 'A DORMIR'),
        isEmpty,
      );
    });

    test('una tarea que cae mientras duermes sí espera a que despiertes', () {
      final ahora = lima(2026, 12, 26, 8, 57);
      final t = TareaAviso(
        id: 't1',
        titulo: 'Sacar la basura',
        venceEn: lima(2026, 12, 27, 12),
        recordarEn: lima(2026, 12, 26, 23, 30),
      );
      final sueno = [
        (inicio: lima(2026, 12, 26, 23), fin: lima(2026, 12, 27, 6)),
      ];
      final m = materializar(
        plan(ahora, tareas: [t]),
        prefs,
        ahora,
        sueno: sueno,
      ).where((s) => s.payload == 'tarea:t1');
      expect(m.single.cuando, lima(2026, 12, 27, 6));
    });

    test('un evento fuera del sueño suena a su hora', () {
      final ahora = lima(2026, 12, 26, 8, 57);
      final m = materializar(
        plan(ahora, eventos: [evento('Clase', lima(2026, 12, 26, 18), id: 8)]),
        prefs,
        ahora,
        sueno: [(inicio: lima(2026, 12, 26, 23), fin: lima(2026, 12, 27, 6))],
      ).where((s) => s.payload == 'evento:ev-8' && s.grupo != kGrupoInsiste);
      expect(m.single.cuando, lima(2026, 12, 26, 18));
    });
  });
}

int ahoraLimaHora(DateTime t) =>
    t.toUtc().subtract(const Duration(hours: 5)).hour;
