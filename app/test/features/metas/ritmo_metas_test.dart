import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matix/core/comandos/fechas_es.dart';
import 'package:matix/features/metas/data/metas_repository.dart';
import 'package:matix/features/metas/domain/avisos_metas.dart';
import 'package:matix/features/metas/domain/meta.dart';
import 'package:matix/features/metas/domain/resumen_meta.dart';
import 'package:matix/features/metas/domain/ritmo_metas.dart';

DateTime d(int m, int dia, [int a = 2026]) => DateTime.utc(a, m, dia);

int _n = 0;
AvanceMeta av(DateTime f, [double c = 1]) =>
    AvanceMeta(id: 'a${_n++}', metaId: 'm', fecha: f, cantidad: c);

PasoMeta paso(String t, {bool hecho = false, int orden = 0}) => PasoMeta(
  id: 'p${_n++}',
  metaId: 'm',
  titulo: t,
  hecho: hecho,
  orden: orden,
);

Meta libros({DateTime? limite, String? sig}) => Meta(
  id: 'm',
  titulo: 'Leer 12 libros',
  tipo: TipoMeta.numerica,
  inicio: d(1, 1),
  fechaLimite: limite,
  objetivo: 12,
  unidad: 'libros',
  siguientePaso: sig,
);

Meta gym({List<int> dias = const [], DateTime? inicio}) => Meta(
  id: 'g',
  titulo: 'Gimnasio',
  tipo: TipoMeta.habito,
  inicio: inicio ?? d(11, 1),
  vecesSemana: 3,
  diasSemana: dias,
);

void main() {
  // 7-dic-2026 es lunes; 13-dic-2026 es domingo.
  test('semanas de lunes a domingo', () {
    expect(d(12, 7).weekday, DateTime.monday);
    expect(lunesDe(d(12, 13)), d(12, 7));
    expect(lunesDe(d(12, 7)), d(12, 7));
    expect(lunesDe(d(1, 3, 2027)), d(12, 28));
  });

  group('numérica', () {
    final limite = d(12, 31);

    test('sin fecha: solo cuenta', () {
      final r = calcularRitmo(
        MetaCompleta(libros(), [av(d(2, 1)), av(d(3, 1), 2)], const []),
        d(6, 1),
      );
      expect(r.estado, EstadoAvanceMeta.sinRitmo);
      expect(r.linea, 'Llevas 3 de 12 libros.');
      expect(r.progreso, closeTo(0.25, 1e-9));
    });

    test('adelantado vs. ritmo esperado', () {
      // A mitad de año tocaban ~6; lleva 8.
      final avs = List.generate(8, (i) => av(d(1, 1 + i)));
      final r = calcularRitmo(
        MetaCompleta(libros(limite: limite), avs, const []),
        d(7, 2),
      );
      expect(r.estado, EstadoAvanceMeta.adelantada);
      expect(r.linea, startsWith('Vas adelantado: 8 de 12 libros'));
    });

    test('al día', () {
      final avs = List.generate(6, (i) => av(d(1, 1 + i)));
      final r = calcularRitmo(
        MetaCompleta(libros(limite: limite), avs, const []),
        d(7, 2),
      );
      expect(r.estado, EstadoAvanceMeta.enCamino);
    });

    test('atrasado dice cuánto falta para ir al día', () {
      final avs = List.generate(4, (i) => av(d(1, 1 + i)));
      final r = calcularRitmo(
        MetaCompleta(libros(limite: limite), avs, const []),
        d(7, 2),
      );
      expect(r.estado, EstadoAvanceMeta.atrasada);
      expect(r.linea, 'Te faltan 3 para ir al día (4 de 12 libros).');
    });

    test('en riesgo si lo que falta pide más del doble del ritmo', () {
      final r = calcularRitmo(
        MetaCompleta(libros(limite: limite), [av(d(1, 5), 2)], const []),
        d(9, 1),
      );
      expect(r.estado, EstadoAvanceMeta.enRiesgo);
      expect(r.linea, startsWith('En riesgo: te faltan 10'));
    });

    test('se pasó la fecha', () {
      final r = calcularRitmo(
        MetaCompleta(libros(limite: d(6, 30)), [av(d(1, 5))], const []),
        d(7, 1),
      );
      expect(r.estado, EstadoAvanceMeta.enRiesgo);
      expect(r.linea, contains('Se pasó la fecha'));
    });

    test('cumplida al llegar al objetivo; avances futuros no cuentan', () {
      final r = calcularRitmo(
        MetaCompleta(libros(limite: limite), [av(d(3, 1), 12)], const []),
        d(4, 1),
      );
      expect(r.estado, EstadoAvanceMeta.cumplida);
      final futuro = calcularRitmo(
        MetaCompleta(libros(), [av(d(5, 1), 12)], const []),
        d(4, 1),
      );
      expect(futuro.estado, isNot(EstadoAvanceMeta.cumplida));
    });

    test('siguiente paso sugerido: ritmo por semana', () {
      final mc = MetaCompleta(libros(limite: limite), const [], const []);
      final r = calcularRitmo(mc, d(12, 3));
      // 12 libros en 29 días ≈ 4,1 semanas → unos 3 por semana.
      expect(
        sugerirSiguientePaso(mc, r),
        'Unos 3 libros por semana te llevan a la meta.',
      );
    });

    test('el siguiente paso propio manda', () {
      final mc = MetaCompleta(
        libros(sig: 'Comprar Rayuela'),
        const [],
        const [],
      );
      expect(
        sugerirSiguientePaso(mc, calcularRitmo(mc, d(2, 1))),
        'Comprar Rayuela',
      );
    });
  });

  group('hábito (semana de Lima)', () {
    test('1 de 3 el miércoles: al día, te faltan 2', () {
      final mc = MetaCompleta(gym(), [av(d(12, 7))], const []);
      final r = calcularRitmo(mc, d(12, 9));
      expect(r.hechasSemana, 1);
      expect(r.faltanSemana, 2);
      expect(r.diasQuedanSemana, 5);
      expect(r.estado, EstadoAvanceMeta.enCamino);
      expect(r.linea, 'Llevas 1 de 3 esta semana; te faltan 2.');
    });

    test('dos avances el mismo día cuentan una vez', () {
      final mc = MetaCompleta(gym(), [av(d(12, 7)), av(d(12, 7))], const []);
      expect(calcularRitmo(mc, d(12, 8)).hechasSemana, 1);
    });

    test('la semana pasada no cuenta en esta', () {
      final mc = MetaCompleta(gym(), [av(d(12, 6)), av(d(12, 5))], const []);
      expect(calcularRitmo(mc, d(12, 7)).hechasSemana, 0);
    });

    test('atrasado: 0 de 3 el jueves', () {
      final r = calcularRitmo(
        MetaCompleta(gym(), const [], const []),
        d(12, 10),
      );
      expect(r.estado, EstadoAvanceMeta.atrasada);
      expect(r.linea, 'Te faltan 3 esta semana (llevas 0 de 3).');
    });

    test('justo: faltan tantos como días quedan', () {
      final r = calcularRitmo(
        MetaCompleta(gym(), [av(d(12, 7))], const []),
        d(12, 12),
      );
      expect(r.estado, EstadoAvanceMeta.enRiesgo);
      expect(r.linea, contains('toca todos'));
    });

    test('imposible: domingo con 1 de 3', () {
      final r = calcularRitmo(
        MetaCompleta(gym(), [av(d(12, 7))], const []),
        d(12, 13),
      );
      expect(r.estado, EstadoAvanceMeta.enRiesgo);
      expect(r.linea, contains('solo queda 1 día'));
    });

    test('hoy ya hecho no cuenta como día disponible', () {
      final r = calcularRitmo(
        MetaCompleta(gym(), [av(d(12, 13))], const []),
        d(12, 13),
      );
      expect(r.hechoHoy, isTrue);
      expect(r.linea, contains('ya no llegas'));
    });

    test('semana cumplida y racha', () {
      final avs = [
        // semana 23-29 nov
        av(d(11, 23)), av(d(11, 25)), av(d(11, 27)),
        // semana 30 nov - 6 dic
        av(d(11, 30)), av(d(12, 2)), av(d(12, 4)),
        // esta semana
        av(d(12, 7)), av(d(12, 8)), av(d(12, 9)),
      ];
      final r = calcularRitmo(MetaCompleta(gym(), avs, const []), d(12, 10));
      expect(r.estado, EstadoAvanceMeta.adelantada);
      expect(r.racha, 3);
      expect(r.linea, 'Semana cumplida: 3 de 3. Racha de 3 semanas.');
      final res = resumirMeta(MetaCompleta(gym(), avs, const []), d(12, 10));
      expect(res.racha, 3);
      expect(res.conAbrir((_) => const SizedBox()).racha, 3);
    });

    test('la semana en curso sin cumplir no rompe la racha', () {
      final avs = [av(d(11, 30)), av(d(12, 2)), av(d(12, 4))];
      expect(rachaSemanas(gym(), avs, d(12, 8)), 1);
    });

    test('la racha no cuenta antes del inicio de la meta', () {
      final avs = [av(d(11, 30)), av(d(12, 2)), av(d(12, 4))];
      expect(rachaSemanas(gym(inicio: d(12, 7)), avs, d(12, 8)), 0);
    });

    test('tocaHoy según los días marcados', () {
      final mc = MetaCompleta(gym(dias: [1, 3, 5]), const [], const []);
      expect(calcularRitmo(mc, d(12, 9)).tocaHoy, isTrue); // miércoles
      expect(calcularRitmo(mc, d(12, 10)).tocaHoy, isFalse);
    });

    test('celebra al cumplir la semana', () {
      final m = gym();
      final antes = calcularRitmo(
        MetaCompleta(m, [av(d(12, 7)), av(d(12, 8))], const []),
        d(12, 9),
      );
      final despues = calcularRitmo(
        MetaCompleta(m, [av(d(12, 7)), av(d(12, 8)), av(d(12, 9))], const []),
        d(12, 9),
      );
      expect(celebracion(m, antes, despues), 'Semana cumplida. Así se hace.');
    });
  });

  group('hito', () {
    Meta curso({DateTime? limite}) => Meta(
      id: 'c',
      titulo: 'Terminar el curso',
      tipo: TipoMeta.hito,
      inicio: d(12, 1),
      fechaLimite: limite,
    );

    test('progreso por pasos y primer pendiente como siguiente paso', () {
      final mc = MetaCompleta(curso(), const [], [
        paso('Módulo 1', hecho: true, orden: 0),
        paso('Módulo 2', orden: 1),
        paso('Examen', orden: 2),
      ]);
      final r = calcularRitmo(mc, d(12, 5));
      expect(r.progreso, closeTo(1 / 3, 1e-9));
      expect(r.estado, EstadoAvanceMeta.sinRitmo);
      expect(sugerirSiguientePaso(mc, r), 'Módulo 2');
    });

    test('en riesgo si queda una semana y va poco', () {
      final mc = MetaCompleta(curso(limite: d(12, 20)), const [], [
        paso('a', hecho: true),
        paso('b'),
        paso('c'),
      ]);
      final r = calcularRitmo(mc, d(12, 15));
      expect(r.estado, EstadoAvanceMeta.enRiesgo);
      expect(r.linea, 'Quedan 6 días; 1 de 3 pasos.');
    });

    test('pausada no se marca como atrasada', () {
      final m = Meta(
        id: 'c',
        titulo: 'x',
        tipo: TipoMeta.hito,
        inicio: d(1, 1),
        fechaLimite: d(2, 1),
        estado: EstadoGuardado.pausada,
      );
      expect(
        calcularRitmo(MetaCompleta(m, const [], const []), d(6, 1)).estado,
        EstadoAvanceMeta.pausada,
      );
    });
  });

  group('orden y Hoy', () {
    ResumenMeta r(String id, EstadoAvanceMeta e, double p) => ResumenMeta(
      id: id,
      titulo: id,
      area: AreaMeta.general,
      progreso: p,
      estado: e,
      detalle: '',
    );

    test('la más atrasada va primero; cumplidas y pausadas no cuentan', () {
      final l = [
        r('a', EstadoAvanceMeta.enCamino, 0.1),
        r('b', EstadoAvanceMeta.atrasada, 0.6),
        r('c', EstadoAvanceMeta.atrasada, 0.2),
        r('d', EstadoAvanceMeta.cumplida, 1),
      ];
      expect(masAtrasada(l)!.id, 'c');
      expect(masAtrasada([r('x', EstadoAvanceMeta.cumplida, 1)]), isNull);
    });
  });

  group('avisos', () {
    test('hoy toca gimnasio y llevas 1 de 3', () {
      final mc = MetaCompleta(gym(dias: [1, 3, 5]), [av(d(12, 7))], const []);
      final l = avisosMetasDeHoy([mc], DateTime.utc(2026, 12, 9, 8));
      expect(l, hasLength(1));
      expect(l.single.titulo, 'Hoy toca: Gimnasio');
      expect(l.single.cuerpo, 'Llevas 1 de 3 esta semana.');
      expect(l.single.hora, kHoraAvisoHabito);
      expect(l.single.payload, 'meta:g');
    });

    test('no avisa si ya lo hizo hoy o si la hora ya pasó', () {
      final hecho = MetaCompleta(gym(dias: [3]), [av(d(12, 9))], const []);
      expect(avisosMetasDeHoy([hecho], DateTime.utc(2026, 12, 9, 8)), isEmpty);
      final tarde = MetaCompleta(gym(dias: [3]), const [], const []);
      expect(avisosMetasDeHoy([tarde], DateTime.utc(2026, 12, 9, 19)), isEmpty);
    });

    test('sin días fijos: avisa cuando ya no hay margen', () {
      final mc = MetaCompleta(gym(), [av(d(12, 7))], const []);
      expect(avisosMetasDeHoy([mc], DateTime.utc(2026, 12, 9, 8)), isEmpty);
      final l = avisosMetasDeHoy([mc], DateTime.utc(2026, 12, 12, 8));
      expect(l.single.clave, 'meta:g:2026-12-12:justo');
    });

    test('fecha límite cerca', () {
      final mc = MetaCompleta(libros(limite: d(12, 15)), const [], const []);
      final l = avisosMetasDeHoy([mc], DateTime.utc(2026, 12, 13, 7));
      expect(l.single.titulo, 'Faltan 3 días: Leer 12 libros');
    });

    test('usa la hora de pared de Lima', () {
      // 13-dic 03:00 UTC = 12-dic 22:00 en Lima.
      final pared = ahoraLima(DateTime.utc(2026, 12, 13, 3));
      expect(pared.day, 12);
      expect(soloDiaMeta(pared).weekday, DateTime.saturday);
    });
  });

  test('fila de una meta limpia lo que no aplica al tipo', () {
    final f = Meta.fila(
      titulo: ' Gimnasio ',
      tipo: TipoMeta.habito,
      vecesSemana: 3,
      diasSemana: [5, 1, 3, 1],
      objetivo: 10,
      porque: '  ',
    );
    expect(f['titulo'], 'Gimnasio');
    expect(f['objetivo'], isNull);
    expect(f['dias_semana'], [1, 3, 5]);
    expect(f['porque'], isNull);
    expect(numMeta(4.5), '4,5');
    expect(numMeta(12), '12');
  });

  test('fila de Supabase con avances y pasos embebidos', () {
    final mc = MetasGeneralesRepository.completaDesdeFila({
      'id': 'x',
      'titulo': 'Gimnasio',
      'tipo': 'habito',
      'estado': 'activa',
      'inicio': '2026-12-01',
      'veces_semana': 3,
      'dias_semana': [1, 3, 5],
      'metas_avances': [
        {'id': 'a2', 'meta_id': 'x', 'fecha': '2026-12-09', 'cantidad': '1'},
        {'id': 'a1', 'meta_id': 'x', 'fecha': '2026-12-07', 'cantidad': 1},
      ],
      'metas_pasos': [
        {'id': 'p2', 'meta_id': 'x', 'titulo': 'b', 'orden': 1},
        {'id': 'p1', 'meta_id': 'x', 'titulo': 'a', 'orden': 0, 'hecho': true},
      ],
    });
    expect(mc.meta.tipo, TipoMeta.habito);
    expect(mc.meta.diasSemana, [1, 3, 5]);
    expect(mc.avances.map((a) => a.id), ['a1', 'a2']);
    expect(mc.pasos.first.hecho, isTrue);
    expect(calcularRitmo(mc, d(12, 9)).hechasSemana, 2);
  });
}
