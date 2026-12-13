import 'package:flutter_test/flutter_test.dart';
import 'package:matix/features/hoy/domain/aviso_hoy.dart';
import 'package:matix/features/metas/domain/avisos_hoy_metas.dart';
import 'package:matix/features/metas/domain/meta.dart';
import 'package:matix/features/metas/domain/resumen_meta.dart';

DateTime d(int m, int dia) => DateTime.utc(2026, m, dia);

MetaCompleta gym({
  List<int> dias = const [],
  List<DateTime> hechos = const [],
}) => MetaCompleta(
  Meta(
    id: 'g',
    titulo: 'Gimnasio',
    tipo: TipoMeta.habito,
    inicio: d(11, 1),
    vecesSemana: 3,
    diasSemana: dias,
  ),
  [
    for (final (i, f) in hechos.indexed)
      AvanceMeta(id: 'a$i', metaId: 'g', fecha: f),
  ],
  const [],
);

ResumenMeta proy(EstadoAvanceMeta e) => ResumenMeta(
  id: 'p',
  titulo: 'Matix',
  area: AreaMeta.proyectos,
  progreso: 0.3,
  estado: e,
  detalle: 'Lleva 20 días sin movimiento.',
);

void main() {
  test('hábito que toca hoy y no está hecho', () {
    final l = avisosHoyMetas(
      generales: [
        gym(dias: [3], hechos: [d(12, 7)]),
      ],
      proyectos: const [],
      hoy: d(12, 9),
    );
    expect(l.single.id, 'meta:g:hoy');
    expect(l.single.titulo, 'Hoy toca: Gimnasio');
    expect(l.single.detalle, 'Llevas 1 de 3 esta semana');
    expect(l.single.accion, 'Hoy lo hice');
    expect(l.single.area, AreaAviso.metas);
  });

  test('no avisa si hoy ya lo hizo o si no toca y hay margen', () {
    expect(
      avisosHoyMetas(
        generales: [
          gym(dias: [3], hechos: [d(12, 9)]),
        ],
        proyectos: const [],
        hoy: d(12, 9),
      ),
      isEmpty,
    );
    expect(
      avisosHoyMetas(generales: [gym()], proyectos: const [], hoy: d(12, 8)),
      isEmpty,
    );
  });

  test('sin margen avisa aunque no tenga días fijos, y sube de prioridad', () {
    final l = avisosHoyMetas(
      generales: [
        gym(hechos: [d(12, 7)]),
      ],
      proyectos: [proy(EstadoAvanceMeta.enRiesgo)],
      hoy: d(12, 12),
    );
    expect(l.map((a) => a.id), ['meta:g:hoy', 'proyecto:p:riesgo']);
    expect(l.first.prioridad, greaterThan(l.last.prioridad));
  });

  test('proyecto solo si va en riesgo; máximo dos avisos', () {
    expect(
      avisosHoyMetas(
        generales: const [],
        proyectos: [proy(EstadoAvanceMeta.atrasada)],
        hoy: d(12, 9),
      ),
      isEmpty,
    );
    final muchos = avisosHoyMetas(
      generales: const [],
      proyectos: [
        for (var i = 0; i < 4; i++)
          ResumenMeta(
            id: 'p$i',
            titulo: 'P$i',
            area: AreaMeta.proyectos,
            progreso: 0,
            estado: EstadoAvanceMeta.enRiesgo,
            detalle: '',
          ),
      ],
      hoy: d(12, 9),
    );
    expect(muchos, hasLength(kMaxAvisosHoyMetas));
  });
}
