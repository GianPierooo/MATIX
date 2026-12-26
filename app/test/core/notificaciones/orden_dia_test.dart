// Menos y mejor: juntar lo cercano, tope de lo Normal, la oficina e
// insistencia solo de lo Urgente. Con la semana simulada (datos inventados).
import 'package:flutter_test/flutter_test.dart';
import 'package:matix/core/comandos/fechas_es.dart';
import 'package:matix/core/notificaciones/plan_avisos.dart';

import '../../features/avisos/semana_simulada.dart';

void main() {
  final semana = semanaCompleta();
  List<Disparo> delDia(int i) => [
    for (final d in semana)
      if (ahoraLima(d.cuando).day == diaN(i).day) d,
  ];
  int minuto(DateTime t) {
    final p = ahoraLima(t);
    return p.hour * 60 + p.minute;
  }

  test('lo Urgente nunca se junta con otra cosa', () {
    for (final d in semana) {
      if (d.s.nivel == NivelAviso.urgente) {
        expect(d.s.titulo, isNot(contains('cosas para')), reason: d.s.titulo);
        expect(d.s.titulo, isNot(contains('pagos para')), reason: d.s.titulo);
      }
    }
  });

  test('en la oficina (mar a jue, 9 a 1) lo Normal espera a la 1 pm', () {
    for (final i in [1, 2, 3]) {
      for (final d in delDia(i)) {
        final m = minuto(d.cuando);
        if (m >= 9 * 60 && m < 13 * 60) {
          expect(d.s.nivel, isNot(NivelAviso.normal), reason: lineaTexto(d));
        }
      }
    }
  });

  test('como mucho 4 avisos Normales automáticos al día', () {
    for (var i = 0; i < 7; i++) {
      final n = delDia(
        i,
      ).where((d) => d.s.grupo != kGrupoInsiste && cuentaParaTope(d.s)).length;
      expect(n, lessThanOrEqualTo(kTopeNormalDia), reason: kDias[i]);
    }
  });

  test('solo lo Urgente insiste, una vez, a los 12 min', () {
    final insisten = [
      for (final d in semana)
        if (d.s.grupo == kGrupoInsiste) d,
    ];
    expect(insisten, isNotEmpty);
    for (final r in insisten) {
      expect(r.s.nivel, NivelAviso.urgente);
      expect(r.s.cuerpo, startsWith('Sigue pendiente.'));
      final original = semana.where(
        (d) =>
            d.s.grupo != kGrupoInsiste &&
            d.s.titulo == r.s.titulo &&
            d.cuando == r.cuando.subtract(kInsistencia),
      );
      expect(original, hasLength(1), reason: lineaTexto(r));
    }
  });

  test('un pago vencido no persigue todos los días', () {
    final luz = [
      for (final d in semana)
        if (d.s.titulo.contains('Paga Luz, venció') ||
            d.s.cuerpo.toLowerCase().contains('paga luz, venció'))
          if (d.s.grupo != kGrupoInsiste) ahoraLima(d.cuando).day,
    ];
    // Venció el miércoles 6: avisa el 7 y el 9 (al día siguiente y a los 3).
    expect(luz, [7, 9]);
  });

  test('la semana tiene menos de 100 avisos y ninguno de noche', () {
    expect(semana.length, lessThan(100));
    for (final d in semana) {
      final m = minuto(d.cuando);
      if (m >= 22 * 60 || m < 6 * 60) {
        expect(d.s.canal, CanalNotif.sueno, reason: lineaTexto(d));
      }
    }
  });

  test('franjasOcupado toma el trabajo y la iglesia (estricta), con fin', () {
    final f = franjasOcupado(eventosSemana());
    // Martes a jueves y la iglesia del domingo, las dos semanas simuladas.
    expect(f, hasLength(8));
    expect(f.where((x) => x.estricto), hasLength(2));
    expect(esRecogimiento('Iglesia'), isTrue);
    expect(esTrabajo('Iglesia'), isFalse);
    expect(esTrabajo('Turno en la tienda'), isTrue);
  });

  test('una lista que cierra en pregunta no lleva "?."', () {
    expect(
      conPunto('Toma agua y ¿Ya almorzaste?'),
      'Toma agua y ¿Ya almorzaste?',
    );
    expect(conPunto('Toma agua'), 'Toma agua.');
    for (final d in semana) {
      expect(d.s.cuerpo, isNot(contains('?.')), reason: lineaTexto(d));
    }
  });
}
