import 'package:flutter_test/flutter_test.dart';
import 'package:matix/core/aprender/memoria.dart';
import 'package:matix/core/aprender/motor.dart';
import 'package:matix/core/comandos/fechas_es.dart' show limaAInstante;
import 'package:matix/features/modo_cama/domain/aprendizaje_cama.dart';
import 'package:matix/features/modo_cama/domain/frases_cama.dart';
import 'package:matix/features/modo_cama/domain/pantalla_cama.dart';

/// Hora de pared de Lima, como la da `ahoraLima()`.
DateTime d(int dia, int h, [int m = 0]) => DateTime.utc(2026, 12, dia, h, m);

List<PedidoCama> anotar(List<(String, DateTime)> xs) {
  var l = <PedidoCama>[];
  for (final (t, en) in xs) {
    l = anotarPedido(l, t, en);
  }
  return l;
}

void main() {
  const nada = Memoria();
  group('aprender (motor común)', () {
    test('una sola vez no basta; dos sugiere; tres lo deja puesto', () {
      final una = anotar([('qué tengo mañana', d(25, 23))]);
      expect(sugerenciasCama(una, nada, d(26, 23)), isEmpty);
      final dos = anotar([
        ('qué tengo mañana', d(24, 23)),
        ('Oye Matix, ¿qué tengo mañana?', d(25, 23, 10)),
      ]);
      final s = sugerenciasCama(dos, nada, d(26, 23));
      expect(s, hasLength(1));
      expect(s.single.conclusion.veces, 2);
      expect(s.single.conclusion.nivel, NivelAprender.sugiere);
      // Se muestra como lo dijo la última vez.
      expect(s.single.texto, 'Oye Matix, ¿qué tengo mañana?');
      final tres = anotar([
        ('qué tengo mañana', d(23, 23)),
        ('qué tengo mañana', d(24, 23)),
        ('qué tengo mañana', d(25, 23)),
      ]);
      expect(
        sugerenciasCama(tres, nada, d(26, 23)).single.conclusion.puesto,
        isTrue,
      );
    });

    test('solo lo de esta hora (± 1 h), dando la vuelta a medianoche', () {
      final l = anotar([
        ('cómo dormí esta semana', d(20, 23)),
        ('cómo dormí esta semana', d(21, 23)),
        ('qué tengo hoy', d(20, 9)),
        ('qué tengo hoy', d(21, 9)),
      ]);
      expect(sugerenciasCama(l, nada, d(26, 0)).map((h) => h.clave), [
        'como dormi esta semana',
      ]);
      expect(sugerenciasCama(l, nada, d(26, 9)).map((h) => h.clave), [
        'que tengo hoy',
      ]);
      expect(sugerenciasCama(l, nada, d(26, 15)), isEmpty);
    });

    test('lo que ya es costumbre va primero; lo de hace meses no cuenta', () {
      final l = anotar([
        for (var i = 0; i < 4; i++) ('cuánto gasté hoy', d(20 + i, 22)),
        ('pon música para dormir', d(24, 22)),
        ('pon música para dormir', d(25, 22)),
      ]);
      expect(sugerenciasCama(l, nada, d(26, 22)).map((h) => h.clave), [
        'cuanto gaste hoy',
        'pon musica para dormir',
      ]);
      final viejo = [
        PedidoCama(texto: 'algo de antes', en: DateTime.utc(2026, 3, 1, 22)),
        PedidoCama(texto: 'algo de antes', en: DateTime.utc(2026, 3, 2, 22)),
      ];
      expect(sugerenciasCama(viejo, nada, d(26, 22)), isEmpty);
    });

    test('como mucho 3 sugerencias', () {
      final l = anotar([
        for (final f in ['uno dos', 'tres cuatro', 'cinco seis', 'siete ocho'])
          for (var i = 0; i < 2; i++) (f, d(25 - i, 22)),
      ]);
      expect(sugerenciasCama(l, nada, d(26, 22)), hasLength(3));
    });

    test('no aprende sí, no, gracias ni una sola palabra', () {
      for (final f in [
        'sí',
        'no',
        'gracias',
        'eso es todo',
        'mañana',
        'dale',
      ]) {
        expect(aprendible(f), isFalse, reason: f);
      }
      expect(aprendible('qué tengo mañana'), isTrue);
    });

    final l = anotar([
      ('qué tengo mañana', d(23, 23)),
      ('qué tengo mañana', d(24, 23)),
      ('qué tengo mañana', d(25, 23)),
    ]);
    final tema = temaPedidoCama('que tengo manana');

    test('en pausa no sugiere ni se ve; al reanudar vuelve', () {
      final m = nada.pausar(AreaAprender.sueno, true);
      expect(sugerenciasCama(l, m, d(26, 23)), isEmpty);
      expect(sabidoCama(l, m, d(26, 23)), isEmpty);
      expect(
        sugerenciasCama(l, m.pausar(AreaAprender.sueno, false), d(26, 23)),
        hasLength(1),
      );
      // La pausa general también.
      expect(sugerenciasCama(l, nada.pausarTodo(true), d(26, 23)), isEmpty);
    });

    test('olvidar: lo de antes deja de contar, lo nuevo vuelve a contar', () {
      final m = nada.olvidar(tema, limaAInstante(d(26, 10)));
      expect(sugerenciasCama(l, m, d(26, 23)), isEmpty);
      final despues = anotar([
        ('qué tengo mañana', d(26, 23)),
        ('qué tengo mañana', d(27, 23)),
      ]);
      expect(sugerenciasCama([...l, ...despues], m, d(28, 23)), hasLength(1));
      // Olvidar todo también.
      final todo = nada.olvidarTodo(limaAInstante(d(26, 10)));
      expect(sabidoCama(l, todo, d(26, 23)), isEmpty);
    });

    test('corregir la hora con el reloj: manda lo que dijiste', () {
      final m = nada.corregir(tema, '${22 * 60}', DateTime.utc(2026, 12, 26));
      final h = todoLoAprendido(l, m, d(26, 10)).single;
      expect(h.minuto, 22 * 60);
      expect(h.conclusion.porque, 'Me lo dijiste tú');
      expect(sugerenciasCama(l, m, d(26, 22)), hasLength(1));
    });

    test('se ve en Lo que Matix sabe de ti, con el porqué', () {
      final s = sabidoCama(l, nada, d(26, 10)).single;
      expect(s.area, AreaAprender.sueno);
      expect(
        s.texto,
        'En la cama sueles pedir «qué tengo mañana» cerca de las 11 pm',
      );
      expect(s.porque, 'Tus últimas 3 veces');
      expect(s.sePuedeCorregir, isTrue);
      expect(s.pregunta, isNull);
      final una = anotar([
        ('cuánto dormí', d(24, 1)),
        ('cuánto dormí', d(25, 1)),
      ]);
      expect(
        sabidoCama(una, nada, d(26, 10)).single.texto,
        endsWith('cerca de la 1 am'),
      );
    });

    test('olvidar una frase guardada y lo muy viejo', () {
      var l = anotar([
        ('qué tengo mañana', d(24, 23)),
        ('cómo dormí', d(24, 23)),
      ]);
      l = olvidarPedido(l, claveCama('¿Qué tengo mañana?'));
      expect(l.map((p) => p.clave), ['como dormi']);
      final viejo = anotarPedido(
        [PedidoCama(texto: 'algo viejo ya', en: DateTime.utc(2026, 5, 1))],
        'algo nuevo hoy',
        d(26, 22),
      );
      expect(viejo.map((p) => p.texto), ['algo nuevo hoy']);
    });

    test('ida y vuelta a JSON', () {
      final p = PedidoCama(texto: 'qué tengo mañana', en: d(25, 23, 5));
      final q = PedidoCama.fromJson(p.toJson());
      expect(q.texto, p.texto);
      expect(q.en, p.en);
    });
  });

  group('frases', () {
    test('intenciones', () {
      expect(intencionCama('Gracias'), IntencionCama.cerrar);
      expect(intencionCama('ya no, gracias'), IntencionCama.cerrar);
      expect(
        intencionCama('Oye Matix, me voy a dormir'),
        IntencionCama.meVoyADormir,
      );
      expect(intencionCama('buenas noches'), IntencionCama.meVoyADormir);
      expect(
        intencionCama('hagamos el cierre del día'),
        IntencionCama.cierreDelDia,
      );
      expect(intencionCama('qué tengo mañana'), IntencionCama.asistente);
      expect(
        intencionCama('gracias por recordarme lo del banco'),
        IntencionCama.asistente,
      );
    });

    test('sí o no', () {
      expect(siONoCama('Sí, guárdalo'), isTrue);
      expect(siONoCama('dale'), isTrue);
      expect(siONoCama('No.'), isFalse);
      expect(siONoCama('mejor no'), isFalse);
      expect(siONoCama('quizás'), isNull);
    });

    test('las cosas del cierre', () {
      expect(cosasDelCierre('comí bien, avancé la tesis y fui al gym'), [
        'Comí bien',
        'Avancé la tesis',
        'Fui al gym',
      ]);
      expect(cosasDelCierre(''), isEmpty);
    });

    test('la plata se oculta en pantalla', () {
      expect(ocultarPlata('Gastaste S/ 120.50 hoy'), 'Gastaste S/ ••• hoy');
      expect(
        ocultarPlata('Le debes 50 soles a Juan'),
        'Le debes S/ ••• a Juan',
      );
      expect(
        ocultarPlata('Mañana a las 9 tienes Flambo.'),
        'Mañana a las 9 tienes Flambo.',
      );
    });
  });

  group('pantalla', () {
    test('se mueve un poco cada minuto y vuelve en 8', () {
      final vistos = {for (var m = 0; m < 8; m++) desplazamientoCama(m)};
      expect(vistos, hasLength(8));
      expect(desplazamientoCama(9), desplazamientoCama(1));
      for (final o in vistos) {
        expect(o.distance, lessThanOrEqualTo(kRadioMovimiento + 1));
      }
    });

    test('brillo: conversando siempre a full; sin tocar se atenúa', () {
      expect(
        brilloCama(dormido: true, conversando: true, sinTocar: Duration.zero),
        kBrilloNormal,
      );
      expect(
        brilloCama(dormido: false, conversando: false, sinTocar: kAtenuarTras),
        kBrilloAtenuado,
      );
      expect(
        brilloCama(dormido: true, conversando: false, sinTocar: Duration.zero),
        kBrilloDormido,
      );
    });

    test('hora y fecha grandes', () {
      expect(horaGrande(d(26, 23, 5)), (hora: '11:05', ampm: 'pm'));
      expect(horaGrande(d(26, 0, 40)), (hora: '12:40', ampm: 'am'));
      expect(fechaCama(d(26, 23)), 'sábado 26');
    });
  });
}
