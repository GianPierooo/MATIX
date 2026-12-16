// Fixtures de las fechas ampliadas (docs/Asistente_Sin_IA.md, fase 3).
// Regrabar (y REVISAR el diff a mano) con:
//   flutter test test/core/comandos/fechas_ampliadas_test.dart \
//     --dart-define=GRABAR_FECHAS=true
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:matix/core/comandos/fechas_ampliadas.dart';

const bool _grabar = bool.fromEnvironment('GRABAR_FECHAS');
final File _archivo = File('../docs/fixtures/fechas_ampliadas.json');

DateTime _pared(String iso) {
  final d = DateTime.parse(iso);
  return DateTime.utc(d.year, d.month, d.day, d.hour, d.minute);
}

/// Jueves 2 de julio de 2026, 10:00 en Lima; y un sábado por la tarde.
const String _jueves = '2026-07-02T10:00:00';
const String _sabado = '2026-07-04T15:00:00';
const String _noche = '2026-07-02T21:30:00';

const List<(String, String)> _casos = [
  // Hora sin a. m./p. m.
  ('llamar a mamá a las 5', _jueves),
  ('reunión mañana a las 8', _jueves),
  ('gym a las 8', _jueves),
  ('cena hoy a las 8', _jueves),
  ('a las 9:30', _jueves),
  ('a las 12', _jueves),
  ('a la 1', _jueves),
  ('el viernes a las 3', _jueves),
  ('el sábado a las 10', _jueves),
  ('a las 5 en la tarde', _jueves),
  ('mañana en la mañana a las 7', _jueves),
  ('a las 7', _noche),
  ('hoy a las 6', _noche),
  // Relativas.
  ('pagar luz en 2 horas', _jueves),
  ('en media hora sacar la ropa', _jueves),
  ('en hora y media', _jueves),
  ('en 45 minutos', _jueves),
  ('dentro de 3 horas', _jueves),
  ('en un cuarto de hora', _jueves),
  ('en 2 horas y media', _jueves),
  // Días especiales.
  ('lavar el carro el finde', _jueves),
  ('el finde a las 4pm', _jueves),
  ('lavar el carro el finde', _sabado),
  ('el próximo finde', _sabado),
  ('terminar informe esta semana', _jueves),
  ('terminar informe esta semana', _sabado),
  ('la próxima semana ver al doctor', _jueves),
  ('la semana que viene', _jueves),
  ('pagar tarjeta a fin de mes', _jueves),
  // Rangos y duraciones.
  ('reunión de 3 a 5', _jueves),
  ('clase de 8 a 10', _jueves),
  ('de 11 a 1pm almuerzo', _jueves),
  ('entre las 9 y las 11', _jueves),
  ('mañana de 3 a 5 de la tarde', _jueves),
  ('reunión mañana a las 4pm por 2 horas', _jueves),
  ('el lunes desde las 4 hasta las 6', _jueves),
  ('de 9am a 1pm', _jueves),
  ('de 9 a 12', _jueves),
  ('de 10 a 2 en la oficina', _jueves),
  ('cita el viernes a las 10am durante media hora', _jueves),
  // Recurrencia.
  ('yoga cada lunes', _jueves),
  ('ir al gym los martes y jueves a las 7', _jueves),
  ('tomar pastilla todos los días a las 7', _jueves),
  ('standup de lunes a viernes a las 9', _jueves),
  ('pagar alquiler cada 15', _jueves),
  ('regar plantas cada 2 días', _jueves),
  ('reunión cada 2 semanas', _jueves),
  ('pagar netflix cada mes', _jueves),
  ('cada domingo a las 6', _jueves),
  ('sacar la basura todos los martes a las 8pm', _jueves),
  ('pagar el agua todos los 20 de cada mes', _jueves),
  ('clases los sábados de 9 a 12', _jueves),
  // Lo de siempre sigue igual.
  ('comprar pan mañana', _jueves),
  ('mañana a las 3pm', _jueves),
  ('el 15 de agosto', _jueves),
  // Vago o sin fecha: null.
  ('más tarde', _jueves),
  ('al rato', _jueves),
  ('llamar a juan', _jueves),
  ('hoy a las 8am', _jueves),
];

void main() {
  test('fechas ampliadas contra la fixture', () {
    final obtenido = [
      for (final (texto, ahora) in _casos)
        {
          'texto': texto,
          'ahora': ahora,
          'esperado': interpretarFecha(texto, _pared(ahora))?.aJson(),
        },
    ];
    if (_grabar) {
      _archivo.writeAsStringSync(
        '${const JsonEncoder.withIndent('  ').convert({'_doc': 'Fechas ampliadas (fase 3 del asistente sin IA). Hora de '
            'pared de Lima. null: vago, se pregunta. Se graban con '
            'GRABAR_FECHAS=true y se revisan a mano.', 'casos': obtenido})}\n',
      );
      return;
    }
    final fx = jsonDecode(_archivo.readAsStringSync()) as Map<String, dynamic>;
    final casos = (fx['casos'] as List).cast<Map<String, dynamic>>();
    expect(casos.length, obtenido.length, reason: 'regraba la fixture');
    for (var i = 0; i < casos.length; i++) {
      expect(
        jsonEncode(obtenido[i]),
        jsonEncode(casos[i]),
        reason: '«${casos[i]['texto']}»',
      );
    }
  });

  test('describir la recurrencia en tú peruano', () {
    final a = DateTime.utc(2026, 7, 2, 10);
    String d(String t) => interpretarFecha(t, a)!.recurrencia!.describir();
    expect(d('gym los martes y jueves'), 'cada martes y jueves');
    expect(d('standup de lunes a viernes'), 'de lunes a viernes');
    expect(d('pastilla todos los días'), 'todos los días');
    expect(d('alquiler cada 15'), 'cada mes, el 15');
    expect(horaCorta(DateTime.utc(2026, 7, 2, 17, 30)), '5:30 p. m.');
  });
}
