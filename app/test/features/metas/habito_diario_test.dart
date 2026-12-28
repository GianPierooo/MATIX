// Hábitos de todos los días: un mal día no rompe nada, y el aviso va a su hora.
import 'package:flutter_test/flutter_test.dart';
import 'package:matix/features/avisos/application/sincronizador_avisos.dart';
import 'package:matix/features/metas/domain/avisos_hoy_metas.dart';
import 'package:matix/features/metas/domain/avisos_metas.dart';
import 'package:matix/features/metas/domain/meta.dart';
import 'package:matix/features/metas/domain/resumen_meta.dart';
import 'package:matix/features/metas/domain/ritmo_metas.dart';

// Lunes 4 de enero de 2027.
DateTime d(int n) => DateTime.utc(2027, 1, 4 + n);

MetaCompleta mc(
  List<int> hechos, {
  int inicio = 0,
  String? clave,
  int? aviso,
}) => MetaCompleta(
  Meta(
    id: 'm',
    titulo: 'Leer',
    tipo: TipoMeta.habito,
    inicio: d(inicio),
    vecesSemana: 7,
    diasSemana: const [1, 2, 3, 4, 5, 6, 7],
    clave: clave,
    despuesDe: 'cenar',
    versionMinima: '1 página',
    avisoMinuto: aviso,
  ),
  [for (final h in hechos) AvanceMeta(id: '$h', metaId: 'm', fecha: d(h))],
  const [],
);

void main() {
  test('una semana con un día fallado sigue en racha; con dos, no', () {
    expect(
      rachaSemanas(
        mc([0, 1, 2, 4, 5, 6]).meta,
        mc([0, 1, 2, 4, 5, 6]).avances,
        d(7),
      ),
      1,
    );
    expect(
      rachaSemanas(mc([0, 1, 4, 5, 6]).meta, mc([0, 1, 4, 5, 6]).avances, d(7)),
      0,
    );
  });

  test('empezar a media semana no nace en riesgo', () {
    for (var i = 0; i < 7; i++) {
      final r = calcularRitmo(mc([], inicio: i), d(i));
      expect(r.estado, EstadoAvanceMeta.enCamino, reason: 'día $i');
    }
    final m = mc([4, 5, 6], inicio: 4);
    expect(rachaSemanas(m.meta, m.avances, d(7)), 1);
  });

  test('si ayer falló lo dice sin alarma, y al hacerlo se le pasa', () {
    final r = calcularRitmo(mc([0]), d(2));
    expect(r.estado, EstadoAvanceMeta.atrasada);
    expect(r.linea, contains('no borra tu avance'));
    expect(calcularRitmo(mc([0, 2]), d(2)).estado, EstadoAvanceMeta.enCamino);
  });

  test('avisa a su hora, con el después de y lo mínimo', () {
    final a = avisosMetasDeHoy([
      mc([0], aviso: 450),
    ], d(1)).single;
    expect((a.hora, a.minuto), (7, 30));
    expect(a.titulo, 'Hoy toca: Leer');
    expect(a.cuerpo, 'Después de cenar. En un día pesado basta con: 1 página.');
    final sin = avisosMetasDeHoy([
      mc([0]),
    ], d(1)).single;
    expect((sin.hora, sin.minuto), (18, 0));
  });

  test('el domingo avisa aunque la semana ya esté cumplida', () {
    expect(
      avisosMetasDeHoy([
        mc([0, 1, 2, 3, 4, 5]),
      ], d(6)),
      hasLength(1),
    );
    expect(
      avisosMetasDeHoy([
        mc([0, 1, 2, 3, 4, 5, 6]),
      ], d(6)),
      isEmpty,
    );
  });

  test('deja listos los dos días siguientes, cada uno en su día', () {
    final l = avisosHabitosProximos([
      mc([0]),
    ], d(0));
    expect([for (final a in l) a.dia], [d(1), d(2)]);
    expect(l.first.titulo, 'Hoy toca: Leer');
    // Si mañana tampoco abre la app, pasado ya sería el segundo seguido.
    expect(l.last.titulo, 'Que no sean dos seguidos: Leer');
    final s = solicitudMeta(l.first, DateTime.utc(2027, 1, 4, 20));
    expect(s.cuando.toUtc(), DateTime.utc(2027, 1, 5, 23)); // 6 pm Lima
  });

  test('inglés abre su pantalla', () {
    final m = mc([0], clave: 'ingles');
    expect(avisosMetasDeHoy([m], d(1)).single.payload, 'ingles');
    final h = avisosHoyMetas(generales: [m], proyectos: const [], hoy: d(1));
    expect((h.single.ruta, h.single.accion), ('ingles', 'Empezar'));
  });

  test('hora de la base ida y vuelta', () {
    expect(minutoDesdeHora('07:30:00'), 450);
    expect(horaDesdeMinuto(450), '07:30');
    expect(minutoDesdeHora('99:00'), isNull);
    expect(horaDesdeMinuto(null), isNull);
  });
}
