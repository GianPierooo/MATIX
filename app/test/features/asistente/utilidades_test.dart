// Fase 5 del asistente sin IA: utilidades. La red es falsa: respuestas
// grabadas a mano con la forma de Open-Meteo, open.er-api y Wikipedia.
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:matix/features/asistente/registro/comando_matix.dart';
import 'package:matix/features/asistente/utilidades/calculo.dart';
import 'package:matix/features/asistente/utilidades/utilidades_asistente.dart';

/// Jueves 17-dic-2026, 10:05 en Lima (pared).
final _ahora = DateTime.utc(2026, 12, 17, 10, 5);

Object? _respuestaFalsa(Uri u) {
  if (u.host == 'geocoding-api.open-meteo.com') {
    if (u.queryParameters['name'] == 'atlantida') return {'results': []};
    return {
      'results': [
        {'name': 'Cusco', 'latitude': -13.5, 'longitude': -71.9},
      ],
    };
  }
  if (u.host == 'api.open-meteo.com') {
    return {
      'current': {
        'temperature_2m': 19.4,
        'apparent_temperature': 17.1,
        'weather_code': 3,
      },
      'daily': {
        'temperature_2m_max': [22.6, 23.1],
        'temperature_2m_min': [17.2, 16.8],
        'precipitation_probability_max': [10, 70],
        'weather_code': [2, 61],
      },
    };
  }
  if (u.host == 'open.er-api.com') {
    return {
      'result': 'success',
      'rates': {'USD': 1, 'PEN': 3.75, 'EUR': 0.9},
    };
  }
  if (u.path.endsWith('/Machu_Picchu')) {
    return {
      'type': 'standard',
      'extract':
          'Machu Picchu es una ciudadela inca ubicada en Cusco. Fue '
          'construida en el siglo XV. Es Patrimonio de la Humanidad.',
    };
  }
  if (u.path.endsWith('/Mercurio')) {
    return {'type': 'disambiguation', 'extract': 'Mercurio puede ser...'};
  }
  if (u.path == '/w/api.php' && u.queryParameters['search'] == 'zzzqqq') {
    return ['zzzqqq', []];
  }
  if (u.path == '/w/api.php') {
    return [
      'machu pichu',
      ['Machu Picchu'],
    ];
  }
  throw const NoEncontrado();
}

void main() {
  late RegistroComandos registro;
  late List<Uri> pedidas;

  RegistroComandos armar(ObtenerJson obtener) =>
      RegistroComandos()
        ..registrarTodos(UtilidadesAsistente(obtener: obtener).comandos());

  setUp(() {
    pedidas = [];
    registro = armar((u) async {
      pedidas.add(u);
      return _respuestaFalsa(u);
    });
  });

  Future<String> di(String m) async {
    final t = await registro.despachar(m, _ahora);
    expect(t, isNotNull, reason: 'no reconoció «$m»');
    return t!.respuesta;
  }

  group('hora y fecha', () {
    test('la hora en Lima', () async {
      expect(await di('¿qué hora es?'), contains('10:05 a. m.'));
    });
    test('la fecha', () async {
      expect(
        await di('qué día es hoy'),
        'Hoy es jueves 17 de diciembre de 2026.',
      );
      expect(await di('a cuántos estamos'), contains('17 de diciembre'));
    });
  });

  group('qué día cae y cuántos faltan', () {
    test('fechas con nombre y dichas', () async {
      expect(
        await di('qué día cae navidad'),
        'Navidad cae viernes 25 de diciembre.',
      );
      expect(
        await di('que dia cae el 28 de julio'),
        'El 28 de julio de 2027 cae miércoles.',
      );
      expect(await di('qué día cae el 25'), 'El 25 de diciembre cae viernes.');
      expect(
        await di('qué día es el día de la madre'),
        contains('domingo 9 de mayo de 2027'),
      );
    });
    test('cuántos días faltan', () async {
      expect(
        await di('cuántos días faltan para navidad'),
        'Faltan 8 días para Navidad (viernes 25 de diciembre).',
      );
      expect(await di('cuanto falta para año nuevo'), contains('15 días'));
    });
  });

  group('cuentas', () {
    test('porcentajes y operaciones', () async {
      expect(await di('cuánto es el 15% de 230'), 'El 15 % de 230 es 34.5.');
      expect(await di('cuanto es 18 por ciento de 50'), 'El 18 % de 50 es 9.');
      expect(await di('calcula 25 x 4'), 'Da 100.');
      expect(await di('cuánto es 120 entre 3'), 'Da 40.');
      expect(await di('cuanto es 2 elevado a 10'), 'Da 1,024.');
      expect(await di('cuánto es la raíz de 144'), 'Da 12.');
      expect(await di('cuanto es 230 mas el 18%'), '230 más el 18 % da 271.4.');
      expect(await di('12*(3+1)'), 'Da 48.');
      expect(await di('cuánto es 1,500 más 2,5'), 'Da 1,502.5.');
      expect(await di('cuanto es 5 entre 0'), contains('dividir entre cero'));
    });
    test('lo que no es cuenta no se toca', () {
      expect(calcular('cuánto es mi deuda'), isNull);
      expect(calcular('gasté 15 en almuerzo'), isNull);
      expect(calcular('2026'), isNull);
    });
  });

  group('conversiones', () {
    test('largo, peso, volumen y temperatura', () async {
      expect(await di('10 km a millas'), '10 kilómetros son 6.21 millas.');
      expect(
        await di('cuántas libras son 70 kilos'),
        '70 kilos son 154.32 libras.',
      );
      expect(
        await di('convierte 30 grados a fahrenheit'),
        '30 grados Celsius son 86 grados Fahrenheit.',
      );
      expect(await di('2 galones a litros'), '2 galones son 7.57 litros.');
      expect(await di('cuanto es 1 pie en cm'), '1 pie son 30.48 centímetros.');
    });
    test('unidades que no se mezclan', () {
      expect(convertir('10 km a kilos'), isNull);
    });
  });

  group('clima', () {
    test('Lima por defecto, ahora', () async {
      final r = await di('¿cómo está el clima?');
      expect(
        r,
        'En Lima ahora hay 19 grados (se siente como 17), nublado. '
        'Hoy entre 17 y 23 grados.',
      );
      expect(pedidas.single.queryParameters['timezone'], 'America/Lima');
    });
    test('mañana en otra ciudad y si va a llover', () async {
      expect(
        await di('cómo estará el clima mañana en Cusco'),
        'Mañana en Cusco: con lluvia, entre 17 y 23 grados, 70 % de '
        'probabilidad de lluvia.',
      );
      expect(
        await di('va a llover mañana'),
        contains('lo más probable es que llueva (70 %'),
      );
    });
    test('lugar desconocido', () async {
      expect(await di('clima en atlantida'), contains('No encontré el lugar'));
    });
    test('«tengo tiempo» no es el clima', () {
      expect(registro.mejor('tengo tiempo mañana', _ahora), isNull);
    });
  });

  group('tipo de cambio', () {
    test('el dólar y una conversión', () async {
      expect(
        await di('a cuánto está el dólar'),
        startsWith('El dólar está en S/ 3.750.'),
      );
      expect(
        await di('100 dólares a soles'),
        startsWith('US\$ 100 son S/ 375.'),
      );
      expect(
        await di('cuanto es 375 soles en dolares'),
        startsWith('S/ 375 son US\$ 100.'),
      );
    });
  });

  group('Wikipedia', () {
    test('resumen corto, con búsqueda si el título no calza', () async {
      expect(
        await di('qué es Machu Picchu'),
        'Machu Picchu es una ciudadela inca ubicada en Cusco. Fue construida '
        'en el siglo XV. (Según Wikipedia.)',
      );
      expect(await di('qué es machu pichu'), contains('ciudadela inca'));
    });
    test('varios significados y nada', () async {
      expect(await di('qué es mercurio'), contains('varias cosas'));
      expect(await di('quién es zzzqqq'), contains('No encontré'));
    });
    test('no se mete con lo del chat', () {
      expect(registro.mejor('qué es eso', _ahora), isNull);
      expect(registro.mejor('qué es lo de mañana', _ahora), isNull);
    });
    test('va al fondo: cualquier otro comando le gana', () {
      final c = registro.mejor('qué es Machu Picchu', _ahora)!;
      expect(c.comando.prioridad, UtilidadesAsistente.prioridadWikipedia);
    });
  });

  group('sin red', () {
    test('sin conexión o tiempo agotado lo dice claro', () async {
      final sinRed = armar((u) async => throw TimeoutException('lento'));
      for (final f in [
        'clima',
        'a cuánto está el dólar',
        'qué es Machu Picchu',
      ]) {
        final t = await sinRed.despachar(f, _ahora);
        expect(
          t!.respuesta,
          anyOf(contains('No pude conectarme'), contains('Sin conexión')),
        );
      }
    });
    test('lo puro no necesita red', () async {
      final sinRed = armar((u) async => throw TimeoutException('lento'));
      expect(
        (await sinRed.despachar('qué hora es', _ahora))!.respuesta,
        contains('10:05'),
      );
      expect(
        (await sinRed.despachar('10 km a millas', _ahora))!.respuesta,
        contains('6.21'),
      );
    });
  });
}
