import 'package:flutter_test/flutter_test.dart';
import 'package:matix/core/aprender/memoria.dart';
import 'package:matix/core/aprender/motor.dart';
import 'package:matix/core/aprender/sabido.dart';

final _ahora = DateTime.utc(2026, 12, 23, 20); // miércoles
const _cat = Tema(AreaAprender.plata, 'categoria', 'tienda');
const _dur = Tema(AreaAprender.tareas, 'lugar', 'compra');
const _hora = Tema(AreaAprender.tareas, 'hora', 'compra');

DateTime _hace(num dias) =>
    _ahora.subtract(Duration(minutes: (dias * 24 * 60).round()));

/// La más nueva primero, una por día.
List<Senal> _dias(Tema t, List<String> v, {int cada = 1}) => [
  for (final (i, x) in v.indexed) Senal(t, x, _hace((i + 1) * cada)),
];

Conclusion? _c(
  Tema t,
  List<Senal> l, {
  Memoria m = const Memoria(),
  Momento? momento,
  Regla regla = const Regla(),
}) => concluir(
  t,
  l,
  memoria: m,
  ahora: _ahora,
  momento: momento,
  regla: regla,
);

void main() {
  group('niveles', () {
    test('con una no dice nada, con dos sugiere, con tres lo deja puesto', () {
      expect(_c(_dur, _dias(_dur, ['a'])), isNull);
      expect(_c(_dur, _dias(_dur, ['a', 'a']))!.nivel, NivelAprender.sugiere);
      expect(_c(_dur, _dias(_dur, ['a', 'a', 'a']))!.puesto, isTrue);
    });

    test('sin mayoría clara no lo deja puesto; empatado no dice nada', () {
      final c = _c(_dur, _dias(_dur, ['a', 'b', 'a', 'b', 'a']))!;
      expect((c.valor, c.nivel), ('a', NivelAprender.sugiere));
      expect(_c(_dur, _dias(_dur, ['a', 'b', 'c'])), isNull);
    });

    test('Plata nunca lo deja puesto, ni aunque lo corrijas tú', () {
      final l = _dias(_cat, List.filled(8, 'x'));
      expect(_c(_cat, l)!.nivel, NivelAprender.sugiere);
      final m = const Memoria().corregir(_cat, 'z', _ahora);
      final c = _c(_cat, l, m: m)!;
      expect((c.valor, c.nivel), ('z', NivelAprender.sugiere));
    });
  });

  test('el porqué va en palabras', () {
    expect(
      _c(_dur, _dias(_dur, ['a', 'a', 'b', 'a', 'a']))!.porque,
      '4 de tus últimas 5 veces',
    );
    expect(
      _c(_dur, _dias(_dur, ['a', 'a', 'a']))!.porque,
      'Tus últimas 3 veces',
    );
  });

  group('lo reciente pesa', () {
    test('si cambia de costumbre, en tres veces ya propone lo nuevo', () {
      final c = _c(_dur, _dias(_dur, ['b', 'b', 'b', 'a', 'a', 'a', 'a', 'a']));
      expect(c!.valor, 'b');
    });

    test('una vez rara no cambia nada', () {
      expect(_c(_dur, _dias(_dur, ['b', 'a', 'a', 'a', 'a', 'a']))!.valor, 'a');
    });

    test('lo de hace meses se apaga solo', () {
      expect(_c(_dur, _dias(_dur, ['a', 'a', 'a'], cada: 20))!.puesto, isTrue);
      List<Senal> hace(int d) => [
        for (var i = 0; i < 3; i++) Senal(_dur, 'a', _hace(d + i)),
      ];
      expect(_c(_dur, hace(60))!.nivel, NivelAprender.sugiere);
      expect(_c(_dur, hace(90)), isNull);
      expect(_c(_dur, hace(181)), isNull);
    });
  });

  group('cuando lo cambias', () {
    final l = _dias(_dur, List.filled(5, 'a'));

    test('baja a sugerir, y al segundo no se calla', () {
      var m = const Memoria().anotar(
        _dur,
        'a',
        Gesto.deshecho,
        _hace(0.1),
      );
      expect(_c(_dur, l, m: m)!.nivel, NivelAprender.sugiere);
      m = m.anotar(_dur, 'a', Gesto.deshecho, _hace(0.05));
      expect(_c(_dur, l, m: m), isNull);
    });

    test('se repone con tres veces nuevas o si le dices que sí', () {
      final no = const Memoria().anotar(
        _dur,
        'a',
        Gesto.deshecho,
        _hace(3.5),
      );
      expect(_c(_dur, l, m: no)!.puesto, isTrue);
      final si = const Memoria()
          .anotar(_dur, 'a', Gesto.deshecho, _hace(0.2))
          .anotar(_dur, 'a', Gesto.confirmado, _hace(0.1));
      expect(_c(_dur, l, m: si)!.puesto, isTrue);
    });
  });

  test('un día con costumbre propia manda ese día', () {
    // Siempre "a", menos los miércoles, que es "b".
    final l = [
      for (var d = 1; d <= 28; d++)
        Senal(_dur, _hace(d).weekday == 3 ? 'b' : 'a', _hace(d)),
    ];
    final mie = _c(_dur, l, momento: const Momento(diaSemana: 3))!;
    expect(mie.valor, 'b');
    expect(mie.porque, 'Tus últimas 4 veces los miércoles');
    final jue = _c(_dur, l, momento: const Momento(diaSemana: 4))!;
    expect((jue.valor, jue.contexto), ('a', null));
  });

  group('horas', () {
    test('junta las parecidas y redondea a la media hora', () {
      final c = _c(
        _hora,
        _dias(_hora, ['1085', '1070', '1100', '540', '1078']),
        regla: const Regla.hora(),
      )!;
      expect(c.valor, '1080'); // 6:00 pm
      expect((c.veces, c.de), (4, 5));
    });

    test('las 11:50 pm y las 12:10 am son la misma', () {
      final c = _c(
        _hora,
        _dias(_hora, ['1430', '10', '1435', '5']),
        regla: const Regla.hora(),
      )!;
      expect(c.valor, '0');
      expect(c.veces, 4);
    });
  });

  group('memoria', () {
    final l = _dias(_dur, List.filled(5, 'a'));

    test('olvidar una borra solo esa, y vuelve a aprender desde ahí', () {
      final m = const Memoria().olvidar(_dur, _ahora);
      expect(_c(_dur, l, m: m), isNull);
      expect(_c(_cat, _dias(_cat, ['x', 'x']), m: m), isNotNull);
      final nuevas = [
        for (var i = 1; i <= 3; i++)
          Senal(_dur, 'b', _ahora.add(Duration(hours: i))),
      ];
      final c = concluir(
        _dur,
        [...l, ...nuevas],
        memoria: m,
        ahora: _ahora.add(const Duration(days: 1)),
      )!;
      expect((c.valor, c.de), ('b', 3));
    });

    test('olvidar todo limpia también lo corregido y deja las pausas', () {
      final m = const Memoria()
          .corregir(_dur, 'z', _hace(1))
          .pausar(AreaAprender.sueno, true)
          .olvidarTodo(_ahora);
      expect(_c(_dur, l, m: m), isNull);
      expect(m.fijados, isEmpty);
      expect(m.estaPausada(AreaAprender.sueno), isTrue);
    });

    test('en pausa no propone ni anota', () {
      final m = const Memoria().pausar(AreaAprender.tareas, true);
      expect(_c(_dur, l, m: m), isNull);
      expect(m.anotar(_dur, 'a', Gesto.deshecho, _ahora).senales, isEmpty);
      expect(_c(_dur, l, m: m.pausar(AreaAprender.tareas, false)), isNotNull);
    });

    test('lo que corriges manda, hasta que lo cambias dos veces', () {
      var m = const Memoria().corregir(_dur, 'z', _hace(2));
      final c = _c(_dur, l, m: m)!;
      expect((c.valor, c.puesto, c.porque), ('z', true, 'Me lo dijiste tú'));
      m = m
          .anotar(_dur, 'z', Gesto.deshecho, _hace(1))
          .anotar(_dur, 'z', Gesto.deshecho, _hace(0.5));
      expect(_c(_dur, l, m: m)!.valor, 'a');
    });

    test('no crece sin fin', () {
      var m = const Memoria();
      for (var i = 0; i < 400; i++) {
        m = m
            .anotar(_dur, '$i', Gesto.deshecho, _ahora)
            .corregir(Tema(AreaAprender.tareas, 'q', '$i'), 'v', _ahora);
      }
      expect(m.senales.length, Memoria.maxSenales);
      expect(m.fijados.length, Memoria.maxFijados);
      expect(m.fijados.containsKey('tareas|q|399'), isTrue);
    });

    test('va y vuelve del disco; dañada, empieza de cero', () {
      final m = const Memoria()
          .anotar(_dur, 'a', Gesto.deshecho, _hace(1))
          .corregir(_cat, 'z', _hace(1))
          .olvidar(_hora, _hace(1))
          .pausar(AreaAprender.comida, true)
          .verFrase('x', _hace(1));
      final v = Memoria.deTexto(m.aTexto());
      expect(v.aTexto(), m.aTexto());
      expect(v.senales.single.gesto, Gesto.deshecho);
      expect(v.frase!.clave, 'x');
      expect(Memoria.deTexto('{roto').senales, isEmpty);
      expect(Memoria.deTexto(null).pausaTotal, isFalse);
    });
  });

  group('una frase por semana', () {
    Sabido s(String id, Tema t) => Sabido(
      id: id,
      area: t.area,
      texto: id,
      porque: '',
      pregunta: '¿$id?',
      tema: t,
      valor: 'a',
    );
    final todo = [s('uno', _dur), s('dos', _hora)];

    test('la misma hasta responder, y la otra a los siete días', () {
      final primera = fraseDeLaSemana(todo, const Memoria(), _ahora)!;
      expect(primera.id, 'uno');
      final m = const Memoria().verFrase('uno', _ahora);
      DateTime en(int d) => _ahora.add(Duration(days: d));
      expect(fraseDeLaSemana(todo, m, en(3))!.id, 'uno');
      expect(fraseDeLaSemana(todo, m.responderFrase(), en(3)), isNull);
      expect(fraseDeLaSemana(todo, m, en(7))!.id, 'dos');
    });

    test('no pregunta lo confirmado, lo corregido ni lo pausado', () {
      final m = const Memoria()
          .anotar(_dur, 'a', Gesto.confirmado, _ahora)
          .corregir(_hora, '600', _ahora);
      expect(fraseDeLaSemana(todo, m, _ahora), isNull);
      expect(
        fraseDeLaSemana(todo, const Memoria().pausarTodo(true), _ahora),
        isNull,
      );
    });
  });
}
