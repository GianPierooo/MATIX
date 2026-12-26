// Banco de pedidos del asistente sin IA (docs/fixtures/asistente_es.json,
// fase 6): mide el % de frases que atiende el comando correcto con el chat
// completo (tareas, apuntes, agenda, consultas, utilidades, plata y comida).
// Meta para encender el asistente: >= 95 %.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:matix/core/comandos/fechas_es.dart' as fechas;
import 'package:matix/features/agenda/application/comandos_agenda.dart';
import 'package:matix/features/asistente/consultas/consultas_datos.dart';
import 'package:matix/features/asistente/entender/guardar_cosas.dart';
import 'package:matix/features/asistente/utilidades/utilidades_asistente.dart';
import 'package:matix/features/ejercicio/domain/sesion.dart';
import 'package:matix/features/eventos/domain/recurrencia.dart';
import 'package:matix/features/finanzas/application/finanzas_chat.dart';
import 'package:matix/features/finanzas/domain/catalogo_finanzas.dart'
    show ArbolCategorias;
import 'package:matix/features/matix/data/matix_chat_local.dart';
import 'package:matix/features/matix/data/matix_chat_repository.dart';
import 'package:matix/features/metas/domain/resumen_meta.dart';
import 'package:matix/features/nutricion/application/nutricion_chat.dart';
import 'package:matix/features/nutricion/domain/alimento.dart';
import 'package:matix/features/sueno/domain/registro_sueno.dart';

import '../agenda/comandos_agenda_test.dart' show MemEventos;
import 'fakes_asistente.dart';
import 'voz_chat.dart' show MemEjercicio, MemSueno;

/// Jueves 17-dic-2026, 10:00 en Lima (pared).
final _ahora = DateTime.utc(2026, 12, 17, 10);
DateTime _lima(int mes, int dia, int h) =>
    fechas.limaAInstante(DateTime.utc(2026, mes, dia, h));

const double meta = 95;

/// Lo que cualquiera tiene en su catálogo: "comí X" solo registra si X existe.
final _masAlimentos = [
  for (final (id, nombre, kcal) in [
    ('manz', 'Manzana', 52.0),
    ('ham', 'Hamburguesa', 250.0),
    ('emp', 'Empanada', 300.0),
  ])
    Alimento(
      id: id,
      nombre: nombre,
      kcal: kcal,
      proteina: 5,
      porciones: [Porcion(id: 'p$id', nombre: '1 unidad', gramos: 100)],
    ),
];

/// [motor]: con el que separa por significado (así corre en el teléfono).
Future<MatixChatLocal> _mundo({bool motor = false}) async {
  final tareas = MemTareas();
  await tareas.crear(titulo: 'pagar la luz', venceEn: _lima(12, 18, 9));
  await tareas.crear(titulo: 'llamar al dentista');
  await tareas.crear(titulo: 'regalo para Juan', venceEn: _lima(12, 20, 9));
  await tareas.crear(titulo: 'comprar pan');
  await tareas.crear(
    titulo: 'estudiar para el examen',
    venceEn: _lima(12, 19, 9),
  );
  final leido = await tareas.crear(titulo: 'leer el libro de historia');
  await tareas.marcarCompletada(leido.id, completada: true);
  final carro = await tareas.crear(titulo: 'lavar el carro');
  await tareas.borrar(carro.id);

  final eventos = MemEventos();
  await eventos.crear(
    titulo: 'Reunión con Ana',
    iniciaEn: _lima(12, 18, 15),
    terminaEn: _lima(12, 18, 16),
  );
  await eventos.crear(titulo: 'Dentista', iniciaEn: _lima(12, 19, 11));
  await eventos.crear(
    titulo: 'Clase de inglés',
    iniciaEn: _lima(12, 1, 18),
    regla: const ReglaRecurrencia(
      frecuencia: FrecuenciaRecurrencia.semanal,
      diasSemana: {2},
    ),
  );
  await eventos.crear(
    titulo: 'Gym',
    iniciaEn: _lima(12, 1, 19),
    regla: const ReglaRecurrencia(
      frecuencia: FrecuenciaRecurrencia.semanal,
      diasSemana: {1, 3, 5},
    ),
  );

  final movs = MemMovs();
  final nutri = MemNutricion()..cat.addAll(_masAlimentos);
  final plata = FinanzasChat(
    movimientos: movs,
    catalogo: MemCat(),
    planificacion: MemPlan(),
    deudas: MemDeudas(),
    hoy: () => DateTime(2026, 12, 17),
  );
  return MatixChatLocal(
    guardador: !motor
        ? null
        : GuardadorCosas(
            tareas: tareas,
            eventos: eventos,
            movimientos: movs,
            nutricion: nutri,
            reloj: () => _ahora,
            crearApunte: (t) async => ('a1', () async {}),
            sueno: MemSueno(),
            ejercicio: MemEjercicio(),
            ponerAlarma: (h, m) async => true,
            deudaPorFrase: plata.anotarDeuda,
          ),
    datosAreas: () async => DatosAreas(
      arbol: ArbolCategorias(await MemCat().listarCategorias()),
      cuentas: await MemCat().listarCuentas(),
      movimientos: movs.lista,
      programados: await MemPlan().listarProgramados(),
      alimentos: nutri.cat,
    ),
    tareas: tareas,
    reloj: () => _ahora,
    crearApunte: (t) async => 'a1',
    extensiones: [
      plata,
      NutricionChat(
        repo: nutri,
        relojUtc: () => DateTime.utc(2026, 12, 17, 15),
      ),
    ],
    comandos: [
      ...ComandosAgenda(eventos: eventos).comandos(),
      ...ConsultasDatos(
        tareas: tareas.listar,
        eventos: eventos.listar,
        noches: (d) async => [
          NocheSueno(
            noche: DateTime.utc(2026, 12, 16),
            acostado: _lima(12, 16, 23),
            despertado: _lima(12, 17, 6),
          ),
        ],
        sesiones: (d, h) async => [
          Sesion(dia: DateTime.utc(2026, 12, 16), titulo: 'Piernas'),
        ],
        metas: () async => const [
          ResumenMeta(
            id: 'm1',
            titulo: 'Ahorrar para la bici',
            area: AreaMeta.general,
            progreso: 0.5,
            estado: EstadoAvanceMeta.enCamino,
            detalle: 'Vas bien',
          ),
          ResumenMeta(
            id: 'm2',
            titulo: 'Inglés B2',
            area: AreaMeta.general,
            progreso: 0.2,
            estado: EstadoAvanceMeta.atrasada,
            detalle: 'Te faltan 2 clases',
          ),
        ],
      ).comandos(),
      ...UtilidadesAsistente(obtener: _redFalsa).comandos(),
    ],
  );
}

Future<Object?> _redFalsa(Uri u) async {
  if (u.host.contains('geocoding')) {
    return {
      'results': [
        {'name': 'Cusco', 'latitude': -13.5, 'longitude': -71.9},
      ],
    };
  }
  if (u.host == 'api.open-meteo.com') {
    return {
      'current': {
        'temperature_2m': 19,
        'apparent_temperature': 19,
        'weather_code': 3,
      },
      'daily': {
        'temperature_2m_max': [22, 23],
        'temperature_2m_min': [17, 16],
        'precipitation_probability_max': [10, 70],
        'weather_code': [2, 61],
      },
    };
  }
  if (u.host == 'open.er-api.com') {
    return {
      'rates': {'USD': 1, 'PEN': 3.75, 'EUR': 0.9},
    };
  }
  return {'type': 'standard', 'extract': 'Un resumen. Otra oración.'};
}

bool _calza(String esperado, String? obtenido) {
  if (esperado.isEmpty) return obtenido == null;
  return obtenido != null && esperado.split('|').contains(obtenido);
}

/// Lo que guarda el motor nuevo no pasa por un comando: se compara lo que hizo.
bool _hizo(String esperado, ChatTurno t) => esperado
    .split('|')
    .any(
      (e) => t.toolsUsadas.contains(switch (e) {
        'crear_tarea_fecha_ampliada' => 'crear_tarea',
        'plata_registrar' => 'crear_movimiento',
        'comida_registrar' => 'registrar_comida',
        'comida_agua' => 'registrar_agua',
        'comida_peso' => 'registrar_peso',
        'crear_evento' || 'agendar_evento' => 'crear_evento',
        _ => e,
      }),
    );

void main() {
  test('el motor por significado no cambia lo que ya funcionaba', () async {
    final fx =
        jsonDecode(
              File('../docs/fixtures/asistente_es.json').readAsStringSync(),
            )
            as Map<String, dynamic>;
    final frases = (fx['frases'] as List).cast<Map<String, dynamic>>();
    final cambian = <String>[];
    for (final c in frases) {
      final frase = c['frase'] as String;
      final esperado = c['esperado'];
      final chat = await _mundo(motor: true);
      final t = await chat.enviar(historial: const [], mensaje: frase);
      final hechos = chat.registro.despachados;
      final es = esperado is List
          ? esperado.cast<String>()
          : [esperado as String];
      final ok = es.every(
        (e) => e.isEmpty
            ? t.noEntendido
            : hechos.any((h) => _calza(e, h)) || _hizo(e, t),
      );
      if (!ok)
        cambian.add(
          '«$frase» era $esperado y es $hechos ${t.toolsUsadas}: ${t.respuesta.split('\n').first}',
        );
    }
    // ignore: avoid_print
    print(
      'MOTOR: ${frases.length - cambian.length}/${frases.length}\n${cambian.join('\n')}',
    );
    expect(
      (frases.length - cambian.length) * 100 / frases.length,
      greaterThanOrEqualTo(meta),
      reason: cambian.join('\n'),
    );
  });

  test('banco de pedidos: % de aciertos', () async {
    final fx =
        jsonDecode(
              File('../docs/fixtures/asistente_es.json').readAsStringSync(),
            )
            as Map<String, dynamic>;
    final frases = (fx['frases'] as List).cast<Map<String, dynamic>>();
    expect(frases.length, greaterThanOrEqualTo(400));
    var bien = 0;
    final fallas = <String>[];
    for (final c in frases) {
      final frase = c['frase'] as String;
      final esperado = c['esperado'];
      final chat = await _mundo();
      final t = await chat.enviar(historial: const [], mensaje: frase);
      final hechos = List.of(chat.registro.despachados);
      bool ok;
      if (esperado is List) {
        ok =
            hechos.length == esperado.length &&
            [
              for (var i = 0; i < hechos.length; i++)
                _calza(esperado[i] as String, hechos[i]),
            ].every((x) => x);
      } else {
        final e = esperado as String;
        ok = e.isEmpty
            ? hechos.isEmpty && t.noEntendido
            : hechos.length == 1 && _calza(e, hechos.single);
      }
      if (ok) {
        bien++;
      } else {
        final r = t.respuesta.split('\n').first;
        fallas.add(
          '«$frase» esperaba $esperado y fue $hechos: '
          '${r.length > 70 ? r.substring(0, 70) : r}',
        );
      }
    }
    final pct = bien * 100 / frases.length;
    // ignore: avoid_print
    print(
      'BANCO: $bien/${frases.length} = ${pct.toStringAsFixed(1)} %\n'
      '${fallas.join('\n')}',
    );
    expect(pct, greaterThanOrEqualTo(meta), reason: fallas.join('\n'));
  });
}
