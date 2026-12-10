import 'package:flutter_test/flutter_test.dart';
import 'package:matix/features/apuntes/data/apuntes_repository.dart';
import 'package:matix/features/cursos/data/cursos_repository.dart';
import 'package:matix/features/evaluaciones/data/evaluaciones_repository.dart';
import 'package:matix/features/evaluaciones/domain/evaluacion.dart';
import 'package:matix/features/proyectos/data/proyectos_repository.dart';
import 'package:matix/features/proyectos/domain/avance.dart';
import 'package:matix/features/proyectos/domain/proyecto.dart';
import 'package:matix/features/repaso/data/repaso_repository.dart';
import 'package:matix/features/universidad/data/supabase_errores.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

Map<String, dynamic> _n(
  String id,
  String? parent, [
  String estado = 'pendiente',
  int orden = 0,
  String? tamano,
]) => {
  'id': id,
  'parent_id': parent,
  'estado': estado,
  'orden': orden,
  if (tamano != null) 'tamano': tamano,
};

void main() {
  group('porcentajeAvance (paridad con cerebro/tests/test_avance.py)', () {
    test('sin plan es null', () {
      expect(porcentajeAvance([]), isNull);
      expect(porcentajeAvance([_n('a', 'x')]), isNull);
    });

    test('todo hecho 100, nada 0', () {
      expect(
        porcentajeAvance([
          _n('f', null),
          _n('a', 'f', 'hecho'),
          _n('b', 'f', 'hecho'),
        ]),
        100,
      );
      expect(porcentajeAvance([_n('f', null), _n('a', 'f'), _n('b', 'f')]), 0);
    });

    test('en curso vale medio', () {
      expect(porcentajeAvance([_n('f', null), _n('a', 'f', 'en_curso')]), 50);
    });

    test('pondera por fase, no por hoja cruda', () {
      final nodos = [
        _n('f1', null, 'hecho', 0),
        _n('f2', null, 'pendiente', 1),
        for (var i = 0; i < 10; i++) _n('l$i', 'f2', 'pendiente', i),
        _n('f3', null, 'pendiente', 2),
      ];
      expect(porcentajeAvance(nodos), 33);
    });

    test('fase actual detallada aporta su fracción real', () {
      final nodos = [
        _n('f1', null, 'pendiente', 0),
        _n('a', 'f1', 'hecho', 0),
        _n('b', 'f1', 'pendiente', 1),
        _n('f2', null, 'pendiente', 1),
        _n('f3', null, 'pendiente', 2),
      ];
      expect(porcentajeAvance(nodos), 17);
    });

    test('peso por tamaño dentro de la fase', () {
      final nodos = [
        _n('f', null),
        _n('g', 'f', 'hecho', 0, 'grande'),
        _n('c', 'f', 'pendiente', 1, 'chico'),
      ];
      expect(porcentajeAvance(nodos), 75);
    });

    test('la fase interna ignora su propio estado', () {
      expect(
        porcentajeAvance([
          _n('f', null),
          _n('a', 'f', 'hecho'),
          _n('b', 'f', 'hecho'),
        ]),
        100,
      );
    });

    test('avancePorProyecto agrupa y deja null sin árbol', () {
      final nodos = [
        {..._n('f', null), 'proyecto_id': 'p1'},
        {..._n('a', 'f', 'hecho'), 'proyecto_id': 'p1'},
      ];
      expect(avancePorProyecto(['p1', 'p2'], nodos), {'p1': 100, 'p2': null});
    });
  });

  group('redactarRepaso (port del fallback del cerebro)', () {
    test('semana con todo', () {
      final (resumen, focos) = redactarRepaso(
        completadas: 1,
        vencidas: 2,
        eventos: 3,
      );
      expect(
        resumen,
        'Esta semana cerraste 1 tarea. Tuviste 3 eventos. 2 quedaron sin '
        'cerrar, las puedes reprogramar sin drama.',
      );
      expect(focos.first, 'Reprograma o suelta lo que se pasó de fecha.');
      expect(focos.length, 2);
    });

    test('semana vacía no regaña', () {
      final (resumen, focos) = redactarRepaso(
        completadas: 0,
        vencidas: 0,
        eventos: 0,
      );
      expect(
        resumen,
        'Esta semana no marcaste tareas completadas, y está bien.',
      );
      expect(focos, hasLength(1));
    });

    test('proyectos quietos suman un foco y nunca pasan de 3', () {
      final (_, focos) = redactarRepaso(
        completadas: 0,
        vencidas: 1,
        eventos: 0,
        proyectosEnRiesgo: ['Tesis', 'Matix'],
      );
      expect(focos, hasLength(3));
      expect(focos[1], contains('Tesis, Matix'));
    });

    test('sin markdown ni emojis', () {
      final (resumen, focos) = redactarRepaso(
        completadas: 5,
        vencidas: 1,
        eventos: 1,
        proyectosEnRiesgo: ['X'],
      );
      for (final t in [resumen, ...focos]) {
        expect(t.contains('*'), isFalse);
        expect(t.contains('#'), isFalse);
      }
    });

    test('repasoDesdeRpc arma el modelo de siempre', () {
      final r = repasoDesdeRpc({
        'semana_desde': '2026-12-04',
        'semana_hasta': '2026-12-10',
        'completadas': 4,
        'vencidas': [
          {
            'id': 't1',
            'titulo': 'Informe',
            'contexto': 'Cálculo',
            'vence_en': '2026-12-01T15:00:00+00:00',
          },
        ],
        'eventos': 2,
        'apuntes_nuevos': 1,
        'proyectos_en_riesgo': <String>[],
      });
      expect(r.completadas, 4);
      expect(r.vencidas.single.contexto, 'Cálculo');
      expect(r.apuntesNuevos, 1);
      expect(r.resumen, startsWith('Esta semana cerraste 4 tareas'));
    });
  });

  group('filas puras', () {
    test('curso limpia espacios y omite profesor vacío', () {
      expect(CursosRepository.filaCurso(nombre: ' Cálculo ', profesor: ' '), {
        'nombre': 'Cálculo',
      });
    });

    test('sesión de clase', () {
      expect(
        CursosRepository.filaSesion(
          cursoId: 'c',
          diaSemana: 0,
          horaInicio: '08:00',
          horaFin: '10:00',
        ),
        {
          'curso_id': 'c',
          'dia_semana': 0,
          'hora_inicio': '08:00',
          'hora_fin': '10:00',
        },
      );
    });

    test('evaluación manda fechas en UTC', () {
      final f = EvaluacionesRepository.filaEvaluacion(
        cursoId: 'c',
        titulo: 'Parcial',
        tipo: TipoEvaluacion.examen,
        fecha: DateTime.utc(2026, 12, 15, 14),
        peso: 30,
      );
      expect(f['fecha'], '2026-12-15T14:00:00.000Z');
      expect(f['tipo'], 'examen');
      expect(f['peso'], 30);
      expect(f.containsKey('descripcion'), isFalse);
    });

    test('etiquetas sin vacías ni repetidas', () {
      expect(
        ApuntesRepository.normalizarEtiquetas([' ia ', '', 'IA', 'mate']),
        ['ia', 'mate'],
      );
    });

    test('proyecto aparcado sin opcionales', () {
      expect(
        ProyectosRepository.filaProyecto(
          nombre: 'Tesis',
          estado: EstadoProyecto.aparcado,
          lineaMeta: '',
        ),
        {'nombre': 'Tesis', 'estado': 'aparcado'},
      );
    });
  });

  group('traducirPostgrest', () {
    test('las reglas de la base salen como 409 con su mensaje', () {
      final e = traducirPostgrest(
        const PostgrestException(
          message:
              'Ya tienes 3 proyectos activos: aparca o termina uno primero.',
          code: 'P0001',
          hint: 'tope_proyectos',
        ),
      );
      expect(e.statusCode, 409);
      expect(e.message, startsWith('Ya tienes 3 proyectos activos'));
    });

    test('sin filas es 404', () {
      final e = traducirPostgrest(
        const PostgrestException(message: 'x', code: 'PGRST116'),
      );
      expect(e.statusCode, 404);
    });
  });
}
