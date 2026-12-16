/// Utilidades del asistente sin IA (docs/Asistente_Sin_IA.md, fase 5): hora,
/// fecha, "¿qué día cae…?", "¿cuántos días faltan…?", cuentas, porcentajes y
/// conversiones (puras, sin red); clima (Open-Meteo), tipo de cambio
/// (open.er-api.com) y resumen de Wikipedia en español (con red, sin claves).
///
/// Todo lo que sale a internet tiene un tiempo límite y, si falla, Matix lo
/// dice claro ("no pude conectarme...") en vez de quedarse mudo. A esas APIs
/// solo viaja lo que Gian preguntó (una ciudad, un tema), nunca datos suyos.
library;

import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../../core/comandos/fechas_ampliadas.dart' show horaCorta;
import '../../../core/comandos/fechas_es.dart' as fechas;
import '../../matix/data/matix_chat_repository.dart';
import '../registro/comando_matix.dart';
import 'calculo.dart';

/// Trae el JSON de [uri] o lanza (sin red, tiempo agotado, código ≠ 200).
typedef ObtenerJson = Future<Object?> Function(Uri uri);

/// Lo de verdad: `package:http` con tiempo límite y un User-Agent genérico
/// (Wikipedia lo pide; no lleva nada del usuario).
Future<Object?> obtenerJsonHttp(Uri uri) async {
  final r = await http
      .get(uri, headers: const {'User-Agent': 'Matix/1.0 (asistente personal)'})
      .timeout(UtilidadesAsistente.tiempoLimite);
  if (r.statusCode == 404) throw const NoEncontrado();
  if (r.statusCode != 200) throw http.ClientException('HTTP ${r.statusCode}');
  return jsonDecode(utf8.decode(r.bodyBytes));
}

/// La API respondió que no existe (Wikipedia sin artículo, ciudad sin
/// resultados).
class NoEncontrado implements Exception {
  const NoEncontrado();
}

class UtilidadesAsistente {
  UtilidadesAsistente({ObtenerJson? obtener})
    : _obtener = obtener ?? obtenerJsonHttp;

  final ObtenerJson _obtener;

  static const tiempoLimite = Duration(seconds: 6);

  /// Por encima de Consultas (600): "qué día cae navidad" no es buscar un
  /// evento. Wikipedia va al fondo (5): solo si nada más lo entendió.
  static const prioridad = 650;
  static const prioridadWikipedia = 5;

  /// Lima por defecto para el clima.
  static const lima = (lat: -12.0464, lon: -77.0428, nombre: 'Lima');

  int _giro = 0;
  String _una(List<String> v) => v[_giro++ % v.length];

  List<ComandoMatix> comandos() => [
    _cmd(
      'decir_hora',
      'La hora en Lima.',
      (m, a) => _reHora.hasMatch(_norm(m))
          ? const Reconocimiento('decir_hora')
          : null,
      (r, c) async => _turno(_hora(c.ahora)),
      ejemplos: const ['qué hora es'],
    ),
    _cmd(
      'decir_fecha',
      'La fecha de hoy.',
      (m, a) => _reFecha.hasMatch(_norm(m))
          ? const Reconocimiento('decir_fecha')
          : null,
      (r, c) async => _turno('Hoy es ${_fechaLarga(c.ahora)}.'),
      ejemplos: const ['qué día es hoy'],
    ),
    _cmd(
      'dia_cae',
      'Qué día de la semana cae una fecha.',
      (m, a) {
        final d = _diaCae(m, a);
        return d == null ? null : Reconocimiento('dia_cae', dato: d);
      },
      (r, c) async => _turno(r.dato! as String),
      ejemplos: const ['qué día cae el 28 de julio'],
    ),
    _cmd(
      'dias_faltan',
      'Cuántos días faltan para una fecha.',
      (m, a) {
        final d = _faltan(m, a);
        return d == null ? null : Reconocimiento('dias_faltan', dato: d);
      },
      (r, c) async => _turno(r.dato! as String),
      ejemplos: const ['cuántos días faltan para navidad'],
    ),
    _cmd(
      'calcular',
      'Cuentas y porcentajes.',
      (m, a) {
        final x = calcular(m);
        return x == null ? null : Reconocimiento('calcular', dato: x);
      },
      (r, c) async => _turno((r.dato! as Cuenta).texto),
      ejemplos: const ['cuánto es el 15% de 230'],
    ),
    _cmd(
      'convertir',
      'Conversión de medidas, pesos y temperaturas.',
      (m, a) {
        final x = convertir(m);
        return x == null ? null : Reconocimiento('convertir', dato: x);
      },
      (r, c) async => _turno(r.dato! as String),
      ejemplos: const ['10 km a millas'],
    ),
    _cmd(
      'clima',
      'El clima de hoy o mañana (Open-Meteo).',
      (m, a) {
        final x = _pedidoClima(m);
        return x == null ? null : Reconocimiento('clima', dato: x);
      },
      (r, c) => _clima(r.dato! as _PedidoClima),
      ejemplos: const ['cómo está el clima', 'va a llover mañana'],
    ),
    _cmd(
      'tipo_cambio',
      'El dólar o el euro en soles (referencial).',
      (m, a) {
        final x = _pedidoCambio(m);
        return x == null ? null : Reconocimiento('tipo_cambio', dato: x);
      },
      (r, c) => _cambio(r.dato! as _PedidoCambio),
      ejemplos: const ['a cuánto está el dólar', '100 dólares a soles'],
    ),
    ComandoMatix(
      nombre: 'wikipedia',
      dominio: 'utilidades',
      descripcion: 'Qué es o quién es algo, resumido de Wikipedia.',
      riesgo: Riesgo.segura,
      reconocer: (m, a) {
        final t = _temaWiki(m);
        return t == null ? null : Reconocimiento('wikipedia', dato: t);
      },
      handler: (r, c) => _wiki(r.dato! as String),
      verbos: const ['que es', 'quien es'],
      ejemplos: const ['quién fue César Vallejo'],
      prioridad: prioridadWikipedia,
    ),
  ];

  ComandoMatix _cmd(
    String nombre,
    String descripcion,
    Reconocedor reconocer,
    Future<ChatTurno?> Function(Reconocimiento, ContextoComando) handler, {
    List<String> ejemplos = const [],
  }) => ComandoMatix(
    nombre: nombre,
    dominio: 'utilidades',
    descripcion: descripcion,
    riesgo: Riesgo.segura,
    reconocer: reconocer,
    handler: handler,
    ejemplos: ejemplos,
    prioridad: prioridad,
  );

  static String _norm(String m) => fechas
      .normFecha(m)
      .replaceAll(RegExp(r'[¿?¡!.]'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();

  static ChatTurno _turno(String r) =>
      ChatTurno(respuesta: r, toolsUsadas: const [], tablasCambiadas: const []);

  // ── Hora y fecha ───────────────────────────────────────────────────────

  static final RegExp _reHora = RegExp(
    r'^(?:y\s+)?(?:(?:que|q)\s+hora\s+(?:es|son|tienes)(?:\s+ahora)?|'
    r'(?:me\s+(?:dices|das)\s+)?la\s+hora|hora)$',
  );
  static final RegExp _reFecha = RegExp(
    r'^(?:y\s+)?(?:(?:que|q)\s+(?:dia|fecha)\s+es(?:\s+hoy)?|'
    r'a\s+cuantos\s+estamos(?:\s+hoy)?|(?:la\s+)?fecha\s+de\s+hoy|'
    r'en\s+que\s+(?:dia|fecha)\s+estamos|hoy\s+que\s+(?:dia|fecha)\s+es)$',
  );

  String _hora(DateTime ahora) {
    final h = horaCorta(ahora);
    final es = ahora.hour % 12 == 1 ? 'Es la' : 'Son las';
    return _una(['$es $h.', 'Ahorita ${es.toLowerCase()} $h.']);
  }

  // ── Qué día cae / cuántos faltan ───────────────────────────────────────

  static final RegExp _reDiaCae = RegExp(
    r'^(?:y\s+)?(?:que\s+dia|en\s+que\s+dia|que\s+dia\s+de\s+la\s+semana)\s+'
    r'(?:cae|es|sera|toca|caera)\s+(.+)$',
  );
  static final RegExp _reFaltan = RegExp(
    r'^(?:y\s+)?cuant[oa]s?\s+(?:dias\s+)?(?:faltan|falta|quedan|queda)\s+'
    r'(?:para|pa)\s+(.+)$',
  );

  String? _diaCae(String m, DateTime ahora) {
    final x = _reDiaCae.firstMatch(_norm(m));
    if (x == null) return null;
    final f = _fechaDe(x.group(1)!, ahora);
    if (f == null) return null;
    final dia = _nombreDia[f.fecha.weekday - 1];
    final paso = f.fecha.isBefore(_dia(ahora));
    final cae = paso ? 'cayó' : 'cae';
    final anio = f.fecha.year != ahora.year ? ' de ${f.fecha.year}' : '';
    final fecha = '${f.fecha.day} de ${_nombreMes[f.fecha.month - 1]}$anio';
    // "El 28 de julio cae miércoles." / "Navidad cae viernes 25 de diciembre."
    if (RegExp(r'^el \d').hasMatch(f.nombre)) return 'El $fecha $cae $dia.';
    return '${_mayus(f.nombre)} $cae $dia $fecha.';
  }

  String? _faltan(String m, DateTime ahora) {
    final x = _reFaltan.firstMatch(_norm(m));
    if (x == null) return null;
    var f = _fechaDe(x.group(1)!, ahora);
    if (f == null) return null;
    final dias = f.fecha.difference(_dia(ahora)).inDays;
    f = (fecha: f.fecha, nombre: _comoLoDijo(f.nombre, m));
    final cuando =
        '${_nombreDia[f.fecha.weekday - 1]} ${f.fecha.day} de '
        '${_nombreMes[f.fecha.month - 1]}';
    if (dias == 0) return '¡Es hoy! ${_mayus(f.nombre)} es hoy, $cuando.';
    if (dias == 1) return 'Falta 1 día: ${f.nombre} es mañana, $cuando.';
    return 'Faltan $dias días para ${f.nombre} ($cuando).';
  }

  /// [nombre] (sin tildes, de la frase normalizada) tal como vino en
  /// [original]: "tu cumpleanos" → "tu cumpleaños". Si no lo ubica, lo deja.
  static String _comoLoDijo(String nombre, String original) {
    // Los nombres propios ("Navidad") ya vienen bien escritos.
    if (nombre != nombre.toLowerCase()) return nombre;
    const variantes = {
      'a': '[aáÁA]',
      'e': '[eéÉE]',
      'i': '[iíÍI]',
      'o': '[oóÓO]',
      'u': '[uúüÚÜU]',
      'n': '[nñNÑ]',
    };
    final palabras = nombre.split(' ');
    // "tu" lo puso Matix en lugar de "mi": se busca lo demás.
    final inicio = palabras.first == 'tu' ? 1 : 0;
    final patron = palabras
        .skip(inicio)
        .map(
          (w) =>
              w.split('').map((c) => variantes[c] ?? RegExp.escape(c)).join(),
        )
        .join(r'\s+');
    final x = RegExp(patron, caseSensitive: false).firstMatch(original);
    if (x == null) return nombre;
    return [...palabras.take(inicio), x.group(0)!].join(' ');
  }

  /// Fechas con nombre propio (feriados y fechas comunes en Perú) o una
  /// fecha dicha ("el 25", "el 28 de julio"). La próxima que viene.
  static ({DateTime fecha, String nombre})? _fechaDe(String t, DateTime ahora) {
    final s = t
        .trim()
        .replaceFirst(RegExp(r'^(?:el\s+|la\s+)'), '')
        .replaceFirst(RegExp(r'\s+(?:este\s+ano|de\s+este\s+ano)$'), '');
    final hoy = _dia(ahora);
    DateTime proximo(int mes, int dia) {
      final f = DateTime.utc(hoy.year, mes, dia);
      return f.isBefore(hoy) ? DateTime.utc(hoy.year + 1, mes, dia) : f;
    }

    DateTime enesimoDomingo(int anio, int mes, int n) {
      final primero = DateTime.utc(anio, mes, 1);
      final delta = (7 - primero.weekday) % 7;
      return primero.add(Duration(days: delta + 7 * (n - 1)));
    }

    DateTime proximoDomingo(int mes, int n) {
      final f = enesimoDomingo(hoy.year, mes, n);
      return f.isBefore(hoy) ? enesimoDomingo(hoy.year + 1, mes, n) : f;
    }

    final fijas = <String, (DateTime, String)>{
      'navidad': (proximo(12, 25), 'Navidad'),
      'nochebuena': (proximo(12, 24), 'Nochebuena'),
      'ano nuevo': (proximo(1, 1), 'Año Nuevo'),
      'fin de ano': (proximo(12, 31), 'fin de año'),
      'fiestas patrias': (proximo(7, 28), 'Fiestas Patrias'),
      '28 de julio': (proximo(7, 28), 'el 28 de julio'),
      'san valentin': (proximo(2, 14), 'San Valentín'),
      'dia de la madre': (proximoDomingo(5, 2), 'el Día de la Madre'),
      'dia del padre': (proximoDomingo(6, 3), 'el Día del Padre'),
      'halloween': (proximo(10, 31), 'Halloween'),
      'dia de la cancion criolla': (
        proximo(10, 31),
        'el Día de la Canción Criolla',
      ),
      'santa rosa': (proximo(8, 30), 'Santa Rosa'),
      'todos los santos': (proximo(11, 1), 'Todos los Santos'),
      'inmaculada concepcion': (proximo(12, 8), 'la Inmaculada Concepción'),
      'dia del trabajo': (proximo(5, 1), 'el Día del Trabajo'),
    };
    final f = fijas[s];
    if (f != null) return (fecha: f.$1, nombre: f.$2);
    // "el 25", "28 de julio", "el viernes": el parser estricto, mirado
    // desde la medianoche para que "hoy" cuente.
    final dicha = RegExp(r'^\d').hasMatch(s) ? 'el $s' : s;
    final r = fechas.parsear(dicha, hoy);
    if (r == null) return null;
    final d = _dia(r.fecha);
    if (r.textoLimpio.isNotEmpty) {
      // "mi cumpleaños el 3 de marzo": la ocasión con su fecha dicha.
      final ocasion = r.textoLimpio.trim();
      if (!RegExp(r'\d').hasMatch(s) || ocasion.split(' ').length > 4) {
        return null;
      }
      return (fecha: d, nombre: ocasion.replaceFirst(RegExp(r'^mi\s+'), 'tu '));
    }
    return (fecha: d, nombre: s == 'manana' ? 'mañana' : dicha);
  }

  // ── Clima ──────────────────────────────────────────────────────────────

  static final RegExp _reClima = RegExp(
    r'^(?:y\s+)?(?:(?:como|que\s+tal)\s+(?:esta|estara|va\s+a\s+estar)\s+)?'
    r'(?:el\s+)?(?:clima|tiempo|pronostico)\b(.*)$'
    r'|\b(?:temperatura|va\s+a\s+llover|llovera|llueve|hace\s+(?:frio|calor)|'
    r'hara\s+(?:frio|calor)|clima)\b(.*)$',
  );

  _PedidoClima? _pedidoClima(String m) {
    final n = _norm(m);
    final x = _reClima.firstMatch(n);
    if (x == null) return null;
    final resto = (x.group(1) ?? x.group(2) ?? '').trim();
    // "tiempo" solo al inicio; "tengo tiempo" nunca llega aquí.
    final manana =
        RegExp(r'\bmanana\b').hasMatch(resto) ||
        RegExp(r'\bmanana\b').hasMatch(n.substring(0, x.start));
    final lugar = RegExp(
      r'\ben\s+([a-z ]+?)(?:\s+(?:hoy|manana|ahora))?$',
    ).firstMatch(resto)?.group(1)?.trim();
    final lluvia = RegExp(r'llov|llueve').hasMatch(n);
    if (lugar != null && RegExp(r'^(?:la|el)\s').hasMatch(lugar)) return null;
    return _PedidoClima(
      manana: manana,
      lugar: lugar == null || lugar.isEmpty ? null : lugar,
      lluvia: lluvia,
    );
  }

  Future<ChatTurno> _clima(_PedidoClima p) async {
    try {
      var lat = lima.lat;
      var lon = lima.lon;
      var nombre = lima.nombre;
      if (p.lugar != null && p.lugar != 'lima') {
        final g = await _obtener(
          Uri.https('geocoding-api.open-meteo.com', '/v1/search', {
            'name': p.lugar!,
            'count': '1',
            'language': 'es',
          }),
        );
        final res = (g as Map)['results'] as List?;
        if (res == null || res.isEmpty) {
          return _turno(
            'No encontré el lugar «${p.lugar}». Dímelo como sale en el mapa.',
          );
        }
        final r0 = res.first as Map;
        lat = (r0['latitude'] as num).toDouble();
        lon = (r0['longitude'] as num).toDouble();
        nombre = r0['name'] as String;
      }
      final j =
          await _obtener(
                Uri.https('api.open-meteo.com', '/v1/forecast', {
                  'latitude': '$lat',
                  'longitude': '$lon',
                  'current': 'temperature_2m,apparent_temperature,weather_code',
                  'daily':
                      'temperature_2m_max,temperature_2m_min,'
                      'precipitation_probability_max,weather_code',
                  'timezone': 'America/Lima',
                  'forecast_days': '2',
                }),
              )
              as Map;
      final d = j['daily'] as Map;
      final i = p.manana ? 1 : 0;
      final max = (d['temperature_2m_max'] as List)[i] as num;
      final min = (d['temperature_2m_min'] as List)[i] as num;
      final lluvia = (d['precipitation_probability_max'] as List)[i] as num?;
      final codigo = ((d['weather_code'] as List)[i] as num).toInt();
      final rango = 'entre ${min.round()} y ${max.round()} grados';
      final probLluvia = lluvia?.round();
      if (p.lluvia) {
        final cuando = p.manana ? 'Mañana' : 'Hoy';
        if (probLluvia == null) {
          return _turno('$cuando en $nombre: ${_cielo(codigo)}, $rango.');
        }
        final dice = probLluvia >= 60
            ? 'sí, lo más probable es que llueva'
            : probLluvia >= 30
            ? 'puede que llueva'
            : 'no se ve lluvia';
        return _turno(
          '$cuando en $nombre $dice ($probLluvia % de probabilidad), $rango.',
        );
      }
      final extraLluvia = probLluvia == null || probLluvia < 20
          ? ''
          : ', $probLluvia % de probabilidad de lluvia';
      if (p.manana) {
        return _turno(
          'Mañana en $nombre: ${_cielo(codigo)}, $rango$extraLluvia.',
        );
      }
      final cur = j['current'] as Map?;
      if (cur == null) {
        return _turno('Hoy en $nombre: ${_cielo(codigo)}, $rango$extraLluvia.');
      }
      final t = (cur['temperature_2m'] as num).round();
      final se = (cur['apparent_temperature'] as num?)?.round();
      final cieloAhora = _cielo((cur['weather_code'] as num).toInt());
      final sensacion = se == null || (se - t).abs() < 2
          ? ''
          : ' (se siente como $se)';
      return _turno(
        'En $nombre ahora hay $t grados$sensacion, $cieloAhora. Hoy '
        '$rango$extraLluvia.',
      );
    } on NoEncontrado {
      return _turno('No encontré el lugar «${p.lugar}».');
    } catch (_) {
      return _turno(_sinRed('ver el clima'));
    }
  }

  /// Códigos WMO de Open-Meteo, en simple.
  static String _cielo(int c) => switch (c) {
    0 => 'despejado',
    1 => 'mayormente despejado',
    2 => 'parcialmente nublado',
    3 => 'nublado',
    45 || 48 => 'con neblina',
    51 || 53 || 55 || 56 || 57 => 'con garúa',
    61 || 63 || 66 => 'con lluvia',
    65 || 67 => 'con lluvia fuerte',
    71 || 73 || 75 || 77 => 'con nieve',
    80 || 81 => 'con chubascos',
    82 => 'con chubascos fuertes',
    85 || 86 => 'con nevadas',
    95 || 96 || 99 => 'con tormenta',
    _ => 'variable',
  };

  // ── Tipo de cambio ─────────────────────────────────────────────────────

  static const Map<String, String> _moneda = {
    'dolar': 'USD',
    'dolares': 'USD',
    'usd': 'USD',
    'dolarcitos': 'USD',
    'euro': 'EUR',
    'euros': 'EUR',
    'eur': 'EUR',
    'sol': 'PEN',
    'soles': 'PEN',
    'pen': 'PEN',
    'lucas': 'PEN',
  };

  static final RegExp _reCambio = RegExp(
    r'\b(?:tipo\s+de\s+cambio|(?:a\s+)?cuanto\s+(?:esta|anda|se\s+cotiza)\s+el\s+'
    r'(dolar|euro)|precio\s+del\s+(dolar|euro)|como\s+esta\s+el\s+(dolar|euro))\b',
  );
  static final RegExp _reConvierteMoneda = RegExp(
    r'^(?:y\s+)?(?:cuanto\s+(?:es|son|seria|serian)\s+|convierte(?:me)?\s+|'
    r'pasa(?:me)?\s+)?(\d+(?:[.,]\d+)?)\s*(dolares|dolar|usd|euros|euro|eur|'
    r'soles|sol|pen|lucas)\s+(?:a|en)\s+(dolares|usd|euros|eur|soles|pen)$',
  );

  _PedidoCambio? _pedidoCambio(String m) {
    final n = _norm(m);
    final c = _reConvierteMoneda.firstMatch(n);
    if (c != null) {
      final v = leerNumero(c.group(1)!);
      final de = _moneda[c.group(2)]!;
      final a = _moneda[c.group(3)]!;
      if (v == null || de == a) return null;
      return _PedidoCambio(monto: v, de: de, a: a);
    }
    final x = _reCambio.firstMatch(n);
    if (x == null) return null;
    final cual = x.group(1) ?? x.group(2) ?? x.group(3) ?? 'dolar';
    return _PedidoCambio(de: _moneda[cual]!, a: 'PEN');
  }

  Future<ChatTurno> _cambio(_PedidoCambio p) async {
    try {
      final j =
          await _obtener(Uri.https('open.er-api.com', '/v6/latest/USD')) as Map;
      final rates = (j['rates'] as Map).cast<String, num>();
      double enUsd(String m) => m == 'USD' ? 1 : 1 / rates[m]!.toDouble();
      double tasa(String de, String a) =>
          enUsd(de) / (a == 'USD' ? 1 : enUsd(a));
      final t = tasa(p.de, p.a);
      final nota = _una([
        'Es referencial; en la casa de cambio o el banco varía un poco.',
        'Ojo, es el cambio de referencia, no el de compra o venta.',
      ]);
      if (p.monto == null) {
        final nombre = p.de == 'EUR' ? 'El euro' : 'El dólar';
        return _turno(
          '$nombre está en ${_simbolo('PEN')} ${t.toStringAsFixed(3)}. $nota',
        );
      }
      final r = p.monto! * t;
      return _turno(
        '${_simbolo(p.de)} ${numeroBonito(p.monto!)} son ${_simbolo(p.a)} '
        '${numeroBonito(r)}. $nota',
      );
    } catch (_) {
      return _turno(_sinRed('ver el tipo de cambio'));
    }
  }

  static String _simbolo(String m) => switch (m) {
    'PEN' => 'S/',
    'USD' => 'US\$',
    'EUR' => '€',
    _ => m,
  };

  // ── Wikipedia ──────────────────────────────────────────────────────────

  static final RegExp _reWiki = RegExp(
    r'^(?:y\s+)?(?:(?:que|quien|quienes)\s+(?:es|era|fue|son|eran|fueron)\s+|'
    r'que\s+significa\s+|hablame\s+(?:de|sobre)\s+|cuentame\s+(?:de|sobre)\s+|'
    r'(?:busca|buscame)\s+en\s+wikipedia\s+|(?:que\s+)?sabes\s+(?:de|sobre)\s+)'
    r'(.+)$',
  );
  static final RegExp _noWiki = RegExp(
    r'^(?:eso|esto|aquello|lo\s+de|lo\s+que|mi|mis|tu|tus|matix|lo\s+mejor|'
    r'mejor|mas\s|el\s+que|la\s+que|hoy|manana)\b',
  );

  static String? _temaWiki(String m) {
    final x = _reWiki.firstMatch(_norm(m));
    if (x == null) return null;
    // El tema con sus tildes, tal como lo dijo (el título va así a la API).
    final original = m
        .replaceAll(RegExp(r'[¿?¡!.]'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    var tema = original.substring(original.length - x.group(1)!.length).trim();
    if (_noWiki.hasMatch(_norm(tema))) return null;
    tema = tema.replaceFirst(
      RegExp(r'^(?:el|la|los|las|un|una)\s+', caseSensitive: false),
      '',
    );
    if (tema.isEmpty || tema.length > 80) return null;
    return tema;
  }

  Future<ChatTurno> _wiki(String tema) async {
    try {
      Map? s;
      try {
        s = await _resumen(tema);
      } on NoEncontrado {
        final b =
            await _obtener(
                  Uri.https('es.wikipedia.org', '/w/api.php', {
                    'action': 'opensearch',
                    'search': tema,
                    'limit': '1',
                    'namespace': '0',
                    'format': 'json',
                  }),
                )
                as List;
        final titulos = b.length > 1 ? b[1] as List : const [];
        if (titulos.isEmpty) {
          return _turno('No encontré «$tema» en Wikipedia.');
        }
        s = await _resumen(titulos.first as String);
      }
      if (s['type'] == 'disambiguation') {
        return _turno(
          '«$tema» puede ser varias cosas. Dime un poco más, por ejemplo '
          '«qué es $tema en música».',
        );
      }
      final extracto = (s['extract'] as String? ?? '').trim();
      if (extracto.isEmpty) return _turno('No encontré «$tema» en Wikipedia.');
      return _turno('${_dosOraciones(extracto)} (Según Wikipedia.)');
    } on NoEncontrado {
      return _turno('No encontré «$tema» en Wikipedia.');
    } catch (_) {
      return _turno(_sinRed('buscar eso en Wikipedia'));
    }
  }

  Future<Map> _resumen(String titulo) async =>
      await _obtener(
            Uri.https(
              'es.wikipedia.org',
              '/api/rest_v1/page/summary/${_mayus(titulo).replaceAll(' ', '_')}',
              {'redirect': 'true'},
            ),
          )
          as Map;

  static String _dosOraciones(String t) {
    final limpio = t.replaceAll(RegExp(r'\s+'), ' ');
    final oraciones = RegExp(r'[^.]+(?:\.(?!\d)|$)').allMatches(limpio);
    final out = StringBuffer();
    var n = 0;
    for (final o in oraciones) {
      out.write(o.group(0));
      if (++n == 2 || out.length > 280) break;
    }
    return out.toString().trim();
  }

  String _sinRed(String que) => _una([
    'No pude conectarme para $que. Revisa tu internet y vuelve a intentar.',
    'Sin conexión no puedo $que. Cuando tengas internet, pregúntame de nuevo.',
  ]);
}

class _PedidoClima {
  const _PedidoClima({required this.manana, this.lugar, this.lluvia = false});
  final bool manana;
  final String? lugar;
  final bool lluvia;
}

class _PedidoCambio {
  const _PedidoCambio({required this.de, required this.a, this.monto});
  final String de;
  final String a;
  final double? monto;
}

const List<String> _nombreDia = [
  'lunes',
  'martes',
  'miércoles',
  'jueves',
  'viernes',
  'sábado',
  'domingo',
];
const List<String> _nombreMes = [
  'enero',
  'febrero',
  'marzo',
  'abril',
  'mayo',
  'junio',
  'julio',
  'agosto',
  'septiembre',
  'octubre',
  'noviembre',
  'diciembre',
];

DateTime _dia(DateTime d) => DateTime.utc(d.year, d.month, d.day);

String _mayus(String s) =>
    s.isEmpty ? s : '${s[0].toUpperCase()}${s.substring(1)}';

String _fechaLarga(DateTime d) =>
    '${_nombreDia[d.weekday - 1]} ${d.day} de ${_nombreMes[d.month - 1]} '
    'de ${d.year}';
