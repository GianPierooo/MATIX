// Paridad del asistente sin IA: el chat local responde EXACTAMENTE igual que
// antes del registro único `ComandoMatix` (Asistente_Sin_IA.md, fase 1).
//
// `docs/fixtures/asistente_paridad.json` se grabó con el chat de antes del
// registro (cada caso en un mundo nuevo, con reloj fijo y repos en memoria).
// Para regrabarla a propósito (solo si el cambio de comportamiento es
// deseado): `flutter test test/features/asistente/paridad_test.dart
// --dart-define=GRABAR_PARIDAD=true`.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:matix/features/atajos/data/atajos_repository.dart';
import 'package:matix/features/atajos/domain/atajo.dart';
import 'package:matix/features/finanzas/application/finanzas_chat.dart';
import 'package:matix/features/matix/data/matix_chat_local.dart';
import 'package:matix/features/nutricion/application/nutricion_chat.dart';
import 'package:matix/features/tareas/domain/tarea.dart';

import 'fakes_asistente.dart';

const _grabar = bool.fromEnvironment('GRABAR_PARIDAD');
const _ruta = '../docs/fixtures/asistente_paridad.json';

/// Jueves 17-dic-2026, 10:00 en Lima (pared).
final _ahoraLima = DateTime.utc(2026, 12, 17, 10);

class _Remoto implements AtajosRemoto {
  final filas = <String, Atajo>{};
  @override
  Future<List<Atajo>> listar() async => filas.values.toList();
  @override
  Future<void> upsert(Atajo a) async => filas[a.frase] = a;
  @override
  Future<void> borrar(String frase) async => filas.remove(frase);
}

class _Almacen implements AtajosAlmacen {
  final datos = <String, String>{};
  @override
  Future<String?> leer(String clave) async => datos[clave];
  @override
  Future<void> escribir(String clave, String valor) async =>
      datos[clave] = valor;
}

Future<MatixChatLocal> _mundo() async {
  final tareas = MemTareas();
  await tareas.crear(
    titulo: 'pagar la luz',
    venceEn: DateTime.utc(2026, 12, 17, 22),
  );
  await tareas.crear(titulo: 'llamar al dentista');
  await tareas.crear(titulo: 'comprar pan');
  await tareas.crear(titulo: 'comprar leche');
  final leida = await tareas.crear(titulo: 'leer el libro');
  await tareas.marcarCompletada(leida.id, completada: true);
  final gym = await tareas.crear(
    titulo: 'ir al gym',
    repeticion: Repeticion.diaria,
  );
  await tareas.borrar(gym.id);
  return MatixChatLocal(
    tareas: tareas,
    crearApunte: (t) async => 'apunte-1',
    reloj: () => _ahoraLima,
    extensiones: [
      FinanzasChat(
        movimientos: MemMovs(),
        catalogo: MemCat(),
        planificacion: MemPlan(),
        hoy: () => DateTime(2026, 12, 17),
      ),
      NutricionChat(
        repo: MemNutricion(),
        relojUtc: () => DateTime.utc(2026, 12, 17, 15),
      ),
    ],
    atajos: AtajosRepository(remoto: _Remoto(), almacen: _Almacen()),
  );
}

Future<List<Map<String, Object?>>> _correr(List<String> turnos) async {
  final chat = await _mundo();
  final salida = <Map<String, Object?>>[];
  for (final m in turnos) {
    final t = await chat.enviar(historial: const [], mensaje: m);
    salida.add({
      'mensaje': m,
      'respuesta': t.respuesta,
      'tools': t.toolsUsadas,
      'tablas': t.tablasCambiadas,
      'opciones': t.opciones?.opciones,
    });
  }
  return salida;
}

/// Frases (una por caso) y conversaciones de varios turnos. Sin datos
/// personales: todo inventado.
const _frases = [
  // Saludos y ayuda.
  'hola', 'HOLA!', 'buenos días', 'buenas noches', 'gracias', 'oye',
  // Crear tareas.
  'crea tarea pagar el agua',
  'crea tarea pagar el agua mañana',
  'recuérdame llamar al banco mañana a las 3pm',
  'recuérdame sacar la basura a las 8 pm',
  'agrega tarea revisar el informe el viernes',
  'pon tarea comprar regalo el 24 de diciembre',
  'nueva tarea estudiar cálculo',
  'crea tarea comprar pilas el 15',
  'recuerdame pagar el internet el lunes a las 9am',
  'crea una tarea para mañana a las 7',
  'agenda reunión con el equipo el martes a las 4',
  'recuérdame tomar agua',
  // Apuntes.
  'anota: idea para el proyecto',
  'anota que el wifi de la casa cambió',
  'apunta: comprar focos led',
  // Consultas de tareas.
  'qué tareas tengo hoy', 'qué tengo mañana', 'mis pendientes',
  'qué tareas tengo esta semana', 'que tengo para hoy',
  'cuáles son mis tareas',
  // Órdenes sobre tareas.
  'completa la tarea pagar la luz', 'ya hice comprar pan',
  'marca como hecha llamar al dentista', 'reabre la tarea leer el libro',
  'mueve la tarea dentista para el viernes',
  'pasa comprar leche a mañana a las 6pm',
  'borra la tarea comprar pan', 'elimina la tarea comprar',
  'restaura la tarea ir al gym', 'completa la tarea comprar',
  'completa la tarea volar a marte',
  // Plata.
  'gasté 15 en almuerzo con yape', 'gaste 20 soles en taxi',
  'me pagaron 500 de sueldo', 'pasé 100 del banco a yape',
  'cuánto gasté este mes', 'cuánto gasté en comida este mes',
  'cuánto tengo en yape', 'qué me toca pagar', 'cómo cierro el mes',
  'le presté 50 a Juan', 'Juan me devolvió 20', 'quién me debe',
  'borra el último gasto', 'gasté en el cine', 'pagué 44.90 de netflix',
  // Comida.
  'almorcé lomo saltado', 'desayuné pan con palta', 'tomé 2 vasos de agua',
  'tomé un vaso de agua', 'peso 72.5 kilos', 'qué comí hoy',
  'cené lo mismo que ayer', 'comí un pan',
  // No entendidas y bordes.
  'lo de la luz', 'asdf', 'qué hora es', 'cuánto es 15% de 80',
  'cómo estará el clima mañana', 'quién es Grau', '¿?', 'ok',
];

const _conversaciones = [
  ['recuérdame llamar a mamá mañana a las 5', '5 p. m.'],
  ['recuérdame llamar a mamá mañana a las 5', 'de la mañana'],
  ['completa la tarea comprar', '2'],
  ['completa la tarea comprar', 'comprar leche'],
  ['gasté en el cine', '25'],
  ['borra el último gasto', 'sí'],
  ['lo de la luz', 'Crear una tarea con eso', 'lo de la luz'],
  ['que hay pa hoy', '4', 'qué tareas tengo hoy', 'que hay pa hoy'],
  ['blablabla', 'nada'],
  ['gasté 15 en almuerzo con yape', 'borra el último gasto', 'sí'],
];

void main() {
  test('el chat local responde igual que antes del registro', () async {
    final casos = <Map<String, Object?>>[
      for (final f in _frases)
        {
          'turnos': await _correr([f]),
        },
      for (final c in _conversaciones) {'turnos': await _correr(c)},
    ];
    final f = File(_ruta);
    if (_grabar) {
      const enc = JsonEncoder.withIndent('  ');
      await f.writeAsString(
        '${enc.convert({'_doc': 'Grabado con el chat local de antes del registro ComandoMatix. '
            'Lo usa test/features/asistente/paridad_test.dart.', 'casos': casos})}\n',
      );
      return;
    }
    final esperado =
        (jsonDecode(await f.readAsString()) as Map)['casos'] as List;
    expect(casos.length, esperado.length);
    for (var i = 0; i < casos.length; i++) {
      expect(
        jsonDecode(jsonEncode(casos[i])),
        esperado[i],
        reason: 'caso $i: ${(esperado[i] as Map)['turnos']}',
      );
    }
  });
}
