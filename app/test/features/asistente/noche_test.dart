import 'package:flutter_test/flutter_test.dart';
import 'package:matix/core/comandos/fechas_es.dart' show normFecha;
import 'package:matix/features/asistente/entender/entender.dart';
import 'package:matix/features/asistente/entender/plata_y_metas.dart';
import 'package:matix/features/asistente/entender/vocabulario.dart';

import 'voz_chat.dart';

/// Frases de noche que encontró el Modo cama.
void main() {
  final ahora = DateTime(2026, 12, 17, 22);
  Cosa una(String s) => entender(s, ahora).single;

  test('«me levanto a las 5» pide la alarma; contarlo no', () {
    for (final (s, h, m) in [
      ('me despierto a las 7', 7, 0),
      ('mañana me levanto a las cinco y media', 5, 30),
    ]) {
      final c = una(s);
      expect(c.tipo, TipoCosa.alarma, reason: s);
      expect((c.inicio!.day, c.inicio!.hour, c.inicio!.minute), (18, h, m));
    }
    for (final s in [
      'siempre me levanto a las 7',
      'me levanto a las 7 todos los días',
      'me desperté a las 7',
    ]) {
      expect(una(s).tipo, isNot(TipoCosa.alarma), reason: s);
    }
  });

  test('lo que se le pide a la voz no es una tarea', () {
    for (final (s, c) in [
      ('repite', Control.repetir),
      ('qué dijiste', Control.repetir),
      ('habla más bajito', Control.bajar),
      ('más despacio', Control.despacio),
      ('para', Control.parar),
      ('cállate', Control.parar),
      ('ya basta', Control.parar),
      ('sigue', Control.seguir),
      ('ya me duermo', Control.dormir),
    ]) {
      expect(una(s).tipo, TipoCosa.charla, reason: s);
      expect(controlDicho(normFecha(s)), c, reason: s);
    }
    for (final s in ['para mañana comprar pan', 'sigue pendiente lo del banco']) {
      expect(una(s).tipo, isNot(TipoCosa.charla), reason: s);
    }
  });

  test('juntar plata sin monto es una meta', () {
    final c = una('quiero juntar plata para unas zapatillas');
    expect(c.tipo, TipoCosa.meta);
    expect(c.meta?.clase, ClaseMeta.ahorro);
    expect(una('juntar a los amigos el sábado').tipo, TipoCosa.tarea);
    expect(una('juntar plata para una moto').tipo, TipoCosa.tarea);
  });

  test('en el chat: repite dice lo último y nada se guarda', () async {
    final m = MundoVoz(conversa: true, conFijos: false);
    Future<String> di(String x) async =>
        (await m.chat.enviar(historial: const [], mensaje: x)).respuesta;
    final alarma = await di('tengo alarma para mañana');
    expect(alarma, contains('Reloj'));
    expect(await di('a qué hora suena mi alarma'), alarma);
    expect(await di('repite'), alarma);
    expect(await di('qué dijiste'), alarma);
    await di('para');
    expect(await m.tareas.listar(), isEmpty);
    expect(m.apuntes, isEmpty);
  });
}
