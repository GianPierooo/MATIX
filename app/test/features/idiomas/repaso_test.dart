import 'package:flutter_test/flutter_test.dart';
import 'package:matix/features/idiomas/domain/comparar.dart';
import 'package:matix/features/idiomas/domain/frases_ingles.dart';
import 'package:matix/features/idiomas/domain/repaso.dart';
import 'package:matix/features/idiomas/presentation/escuchar_screen.dart';

final hoy = DateTime.utc(2026, 12, 28);
DateTime mas(int n) => DateTime.utc(2026, 12, 28 + n);

Tarjeta t(
  String clave, {
  int nivel = 0,
  int toca = 0,
  int repasos = 1,
  int empezada = -9,
}) => Tarjeta(
  clave: clave,
  es: 'x',
  texto: 'x',
  nivel: nivel,
  toca: mas(toca),
  repasos: repasos,
  empezada: mas(empezada),
);

void main() {
  test('el curso alcanza para los 60 días, sin claves ni frases repetidas', () {
    expect(kFrasesIngles.length, kDiasPlan * kNuevasPorDia);
    expect(kFrasePorClave.length, kFrasesIngles.length);
    expect({for (final f in kFrasesIngles) f.en}.length, kFrasesIngles.length);
    for (final f in kFrasesIngles) {
      expect(f.es.trim(), f.es);
      expect(RegExp(r'[.?!]$').hasMatch(f.en), isTrue, reason: f.en);
      expect(f.es.contains('¿'), f.es.endsWith('?'), reason: f.es);
    }
  });

  test('sube, se queda o vuelve a empezar', () {
    var c = sesionDeHoy(const [], hoy).first;
    c = responder(c, Respuesta.meSalio, hoy);
    expect((c.nivel, c.toca), (1, mas(2)));
    c = responder(c, Respuesta.meCosto, hoy);
    expect((c.nivel, c.toca, c.repasos), (1, mas(2), 2));
    c = responder(c, Respuesta.noMeSalio, hoy);
    expect((c.nivel, c.toca, c.fallos), (0, mas(1), 1));
    for (var i = 0; i < 20; i++) {
      c = responder(c, Respuesta.meSalio, hoy);
    }
    expect(c.toca, mas(60));
    expect(yaMeLaSe(sesionDeHoy(const [], hoy).first, hoy).toca, mas(30));
  });

  test('el primer día trae 5 nuevas; al terminarlas, ninguna más', () {
    final s = sesionDeHoy(const [], hoy);
    expect(s.map((x) => x.clave), kFrasesIngles.take(5).map((f) => f.clave));
    final hechas = [for (final x in s) responder(x, Respuesta.meCosto, hoy)];
    expect(sesionDeHoy(hechas, hoy), isEmpty);
    // Mañana vuelven esas 5 y llegan otras 5.
    expect(sesionDeHoy(hechas, mas(1)), hasLength(10));
  });

  test('las que ya se sabía no gastan el cupo del día', () {
    final s = sesionDeHoy(const [], hoy);
    final l = [
      yaMeLaSe(s[0], hoy),
      yaMeLaSe(s[1], hoy),
      for (final x in s.skip(2)) responder(x, Respuesta.meSalio, hoy),
    ];
    expect(sesionDeHoy(l, hoy), hasLength(2));
  });

  test('tras una semana sin entrar no cae todo junto, y sin nuevas', () {
    final l = [
      for (final f in kFrasesIngles.take(60)) t(f.clave, toca: -3),
      t('x', toca: -8),
    ];
    final s = sesionDeHoy(l, hoy);
    expect(s, hasLength(kMaxRepasos));
    expect(s.first.clave, 'x', reason: 'lo más atrasado va antes');
  });

  test('las suyas van antes que las del curso y no quitan cupo', () {
    final mia = Tarjeta(
      id: 'a',
      es: 'Trabajo con barberías',
      texto: 'I work with barbershops',
      toca: hoy,
      empezada: hoy,
    );
    final s = sesionDeHoy([mia], hoy);
    expect(s.first.id, 'a');
    expect(s, hasLength(6));
  });

  test(
    'fila de la base: curso por clave, suya con texto, desconocida fuera',
    () {
      final base = {'id': '1', 'toca': '2026-12-28', 'empezada': '2026-12-20'};
      expect(
        Tarjeta.desdeFila({...base, 'clave': 'salvavidas-1'})!.texto,
        kFrasesIngles.first.en,
      );
      expect(
        Tarjeta.desdeFila({...base, 'es': 'Hola', 'texto': 'Hi'})!.texto,
        'Hi',
      );
      expect(Tarjeta.desdeFila({...base, 'clave': 'otra-99'}), isNull);
    },
  );

  group('comparar', () {
    test('contracciones, signos y mayúsculas no cuentan como error', () {
      for (final (a, b) in const [
        ("I'm from Peru.", 'i am from peru'),
        ("I didn't get the last part.", 'I did not get the last part'),
        ("Let's go with that.", 'let us go with that'),
        ("It's delicious.", 'it is delicious'),
        ("I'll be there in ten minutes.", "I'll be there in 10 minutes"),
        ("I can't miss it", 'I cannot miss it'),
        ("I'm going to start today.", "I'm gonna start today"),
        ('I get up at six.', 'I get up at 6:00'),
        ('Is there Wi-Fi here?', 'is there wifi here'),
        ("I’d rather wait.", 'I would rather wait'),
      ]) {
        expect(comparar(a, b).completa, isTrue, reason: '$a / $b');
      }
    });

    test('marca solo lo que faltó', () {
      final c = comparar(
        'Can you say that again, please?',
        'can you say again',
      );
      expect(
        [
          for (final p in c.palabras)
            if (!p.bien) p.texto,
        ],
        ['that', 'please?'],
      );
      expect(comparar('What do you think?', '').bien, 0);
      expect(comparar('What do you think?', 'hola que tal').bien, 0);
    });

    test('elige la versión que más se parece', () {
      expect(
        mejorVersion('I live in Lima.', ['I leave in lima', 'I live in Lima']),
        'I live in Lima',
      );
    });

    test('cada frase del curso se entiende a sí misma', () {
      for (final f in kFrasesIngles) {
        expect(comparar(f.en, f.en.toLowerCase()).completa, isTrue);
      }
    });
  });

  test('enlaces y consejo de escucha', () {
    expect(enlaceValido('youtube.com/x')?.scheme, 'https');
    expect(enlaceValido('javascript:alert(1)'), isNull);
    expect(enlaceValido('hola'), isNull);
    expect(consejoEscucha(20), contains('más fácil'));
    expect(consejoEscucha(65), contains('Es tu nivel'));
    expect(consejoEscucha(100), contains('más difícil'));
  });
}
