/// "pon lluvia", "apaga el mar", "apaga el sonido en media hora": el sonido de
/// fondo pedido por voz. Solo frases completas: "pon mar del plata en mi
/// lista" no es un sonido. Puro.
library;

/// [clave]: la de `AmbienteMatix`; null = no cambia el que suena.
/// [apagar]: true = callarlo ya. [minutos]: apagarlo en ese rato (null = el
/// temporizador de siempre; 600 = toda la noche).
typedef SonidoDicho = ({String? clave, bool apagar, int? minutos});

const _nombres = {
  'lluvia': r'lluvia|lluviecita|garua',
  'mar': r'mar|olas|oceano|playa',
  'marron': r'ruido marron|ruido blanco|ruido|ventilador',
  'noche': r'grillos|noche tranquila|noche',
  'fondo': r'fondo suave|fondo|musica(?: suave| tranquila| para dormir)?',
};

final String _alguno = _nombres.values.join('|');
const _articulo =
    r'(?:(?:el|la|los|las|un|una|unas|unos|algo de|un poco de) )?';
const _que =
    r'(?:(?:sonido|sonidos|ruido|ruidito) (?:de |del )?(?:la |el |las |los )?)?';
const _rato =
    r'(?: (?:en|por|durante|dentro de|de aqui a) (?<rato>(?:media hora|(?:una|1) hora|toda la noche|[a-z0-9]+ (?:minutos|min)))|(?<toda> toda la noche))?';

final _rePoner = RegExp(
  '^(?:pon|ponme|ponle|prende|prendeme|enciende|quiero|quiero oir|quiero escuchar|cambia a|cambialo a|cambia el sonido a|pasa a|mejor) '
  '$_articulo$_que(?<cual>$_alguno)(?: de fondo)?$_rato\$',
);
final _rePonerCualquiera = RegExp(
  '^(?:pon|ponme|prende|enciende|quiero) ${_articulo}sonidos?'
  '(?: de fondo| para dormir)?$_rato\$',
);
final _reApagar = RegExp(
  '^(?:apaga|apagalo|apagame|quita|quitame|corta|deten|para|calla|sin) ?'
  '$_articulo(?:$_que(?:$_alguno)|sonidos?|ambiente|bulla)(?: de fondo)?$_rato\$',
);

int? _minutos(String? r) {
  if (r == null) return null;
  final t = r.trim();
  if (t == 'media hora') return 30;
  if (t.endsWith('hora')) return 60;
  if (t == 'toda la noche') return 600;
  final n = t.split(' ').first;
  return int.tryParse(n) ??
      const {
        'cinco': 5,
        'diez': 10,
        'quince': 15,
        'veinte': 20,
        'treinta': 30,
        'cuarenta': 40,
        'cincuenta': 50,
        'sesenta': 60,
      }[n];
}

/// [plano]: ya sin tildes, signos ni muletillas.
SonidoDicho? sonidoDicho(String plano) {
  int? rato(RegExpMatch m) =>
      _minutos(m.namedGroup('rato') ?? m.namedGroup('toda'));
  final p = _rePoner.firstMatch(plano);
  if (p != null) {
    final cual = p.namedGroup('cual')!;
    final clave = _nombres.entries
        .firstWhere((e) => RegExp('^(?:${e.value})\$').hasMatch(cual))
        .key;
    return (clave: clave, apagar: false, minutos: rato(p));
  }
  final c = _rePonerCualquiera.firstMatch(plano);
  if (c != null) return (clave: 'lluvia', apagar: false, minutos: rato(c));
  final a = _reApagar.firstMatch(plano);
  if (a != null) {
    final m = rato(a);
    // "apaga la lluvia en 30 minutos": sigue y se apaga sola.
    return (clave: null, apagar: m == null, minutos: m);
  }
  return null;
}
