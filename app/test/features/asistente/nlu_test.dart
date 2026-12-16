// Pipeline del asistente sin IA (fase 2): normalizar, separar compuestos,
// memoria corta y búsqueda difusa. Frases inventadas.
import 'package:flutter_test/flutter_test.dart';
import 'package:matix/features/asistente/nlu/compuestos.dart';
import 'package:matix/features/asistente/nlu/difuso.dart';
import 'package:matix/features/asistente/nlu/memoria.dart';
import 'package:matix/features/asistente/nlu/normalizar.dart';

void main() {
  group('prepararFrase', () {
    final casos = {
      'Oye Matix, recuérdame pagar la luz porfa': 'recuérdame pagar la luz',
      'a ver, qué tareas tengo hoy': 'qué tareas tengo hoy',
      'oe crea tarea comprar pan pe': 'crea tarea comprar pan',
      'por favor anota: idea': 'anota: idea',
      'gasté veinte lucas en taxi': 'gasté 20 soles en taxi',
      'recuérdame llamar a las cinco y media pm':
          'recuérdame llamar a las 5:30 pm',
      'a las ocho menos cuarto': 'a las 7:45',
      'a la una y cuarto': 'a la 1:15',
      'a las diez y veinte': 'a las 10:20',
      'gasté ciento veinte soles': 'gasté 120 soles',
      'me pagaron mil quinientos': 'me pagaron 1500',
      'gasté treinta y cinco en la cena': 'gasté 35 en la cena',
      'tomé dos vasos de agua': 'tomé 2 vasos de agua',
      'que hay pa hoy': 'que hay para hoy',
      'q tengo mñn': 'que tengo mañana',
      'trabajo en la U': 'trabajo en la universidad',
      'tomé un vaso de agua': 'tomé un vaso de agua',
      'crea una tarea': 'crea una tarea',
      'hola': 'hola',
      'ya hice comprar pan': 'ya hice comprar pan',
      'este mes cuánto gasté': 'este mes cuánto gasté',
      'oye': 'oye',
    };
    casos.forEach((entrada, esperado) {
      test(entrada, () => expect(prepararFrase(entrada), esperado));
    });
  });

  group('separarCompuesto', () {
    test('dos pedidos con verbo', () {
      expect(
        separarCompuesto(
          'agéndame dentista el lunes a las 10 y recuérdame llevar las placas',
        ),
        ['agéndame dentista el lunes a las 10', 'recuérdame llevar las placas'],
      );
    });
    test('tres pedidos', () {
      expect(
        separarCompuesto(
          'gasté 15 en almuerzo, anota: idea y también recuérdame pagar',
        ).length,
        3,
      );
    });
    test('no corta sin verbo', () {
      expect(separarCompuesto('almorcé pan con palta y café'), [
        'almorcé pan con palta y café',
      ]);
      expect(separarCompuesto('crea tarea comprar pan y leche'), [
        'crea tarea comprar pan y leche',
      ]);
    });
  });

  group('similitud', () {
    test('tolera errores y palabras vacías', () {
      expect(similitud('dentsta', 'llamar al dentista'), greaterThan(0.6));
      expect(similitud('el dentista', 'llamar al dentista'), 1);
      expect(similitud('volar a marte', 'llamar al dentista'), 0);
      expect(distanciaEdicion('casa', 'cosa'), 1);
    });
    test('buscarDifuso ordena por parecido', () {
      final r = buscarDifuso(
        ['comprar pan', 'comprar leche', 'llamar al dentista'],
        'compar lehe',
        (s) => s,
      );
      expect(r.first, 'comprar leche');
    });
  });

  group('MemoriaConversacion', () {
    final t0 = DateTime.utc(2026, 12, 17, 10);
    test('lo último por tipo y con vigencia', () {
      final m = MemoriaConversacion()
        ..recordar(Referente(tipo: 'tarea', id: '1', titulo: 'a', cuando: t0))
        ..recordar(Referente(tipo: 'evento', id: '2', titulo: 'b', cuando: t0));
      expect(m.ultimo()!.id, '2');
      expect(m.ultimo(tipo: 'tarea')!.id, '1');
      expect(
        m.ultimo(tipo: 'tarea', ahora: t0.add(const Duration(hours: 2))),
        isNull,
      );
      m.olvidar('tarea', '1');
      expect(m.ultimo(tipo: 'tarea'), isNull);
    });
  });
}
