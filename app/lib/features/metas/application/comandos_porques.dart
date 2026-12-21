/// Comandos de "Mis porqués" para el asistente SIN IA (patrón ComandoMatix):
///
/// - "anota una motivación: …", "por qué quiero el dinero: …", "lo que no
///   quiero volver a vivir: …", "anota un porqué: …" → lo guarda con SUS
///   palabras (mayúsculas y tildes intactas), con Deshacer.
/// - "dame mi motivación", "motívame" → la motivación de hoy, la misma que
///   muestra Hoy.
///
/// Los textos son muy personales: no se registran en el aprendizaje ni en
/// logs; solo viajan en la respuesta del chat.
library;

import '../../asistente/registro/comando_matix.dart';
import '../../matix/data/matix_chat_repository.dart';
import '../../matix/domain/respuesta_asistente.dart';
import '../domain/motivacion.dart';

typedef CrearPorque = Future<Porque> Function(OrdenPorque o);

class ComandosPorques {
  ComandosPorques({
    required CrearPorque crear,
    required Future<void> Function(String id) borrar,
    required Future<List<Porque>> Function() listar,
    required DateTime Function() hoy,
  }) : _crear = crear,
       _borrar = borrar,
       _listar = listar,
       _hoy = hoy;

  final CrearPorque _crear;
  final Future<void> Function(String id) _borrar;
  final Future<List<Porque>> Function() _listar;

  /// Día de Lima (para elegir la motivación igual que Hoy).
  final DateTime Function() _hoy;

  /// Por encima de Plata (1000) y Comida (990): las frases son muy
  /// específicas ("por qué quiero el dinero: …") y no deben caer en un gasto.
  static const prioridad = 1010;

  List<ComandoMatix> comandos() => [
    ComandoMatix(
      nombre: 'anotar_porque',
      dominio: 'metas',
      descripcion:
          'Anota un porqué, lo que no quiere volver a vivir o una frase que '
          'lo motive, con sus palabras.',
      riesgo: Riesgo.segura,
      reconocer: (m, _) {
        final o = leerOrdenPorque(m);
        return o == null
            ? null
            : Reconocimiento(
                'anotar_porque',
                entidades: {'tipo': o.tipo.valor},
                dato: o,
              );
      },
      handler: (r, ctx) => _anotar(
        // Con la frase original, para guardar sus mayúsculas y tildes.
        leerOrdenPorque(ctx.mensaje) ?? r.dato! as OrdenPorque,
      ),
      verbos: const ['anota', 'apunta', 'guarda'],
      sustantivos: const ['motivacion', 'porque', 'frase', 'dinero'],
      entidades: const ['texto', 'tipo'],
      tablas: const ['porques'],
      ejemplos: const [
        'anota una motivación: hoy sí se puede',
        'por qué quiero el dinero: para ayudar a mi familia',
        'lo que no quiero volver a vivir: quedarme sin nada',
      ],
      prioridad: prioridad,
    ),
    ComandoMatix(
      nombre: 'dar_motivacion',
      dominio: 'metas',
      descripcion: 'Le da su motivación de hoy (uno de sus porqués).',
      riesgo: Riesgo.segura,
      reconocer: (m, _) =>
          pidenMotivacion(m) ? const Reconocimiento('dar_motivacion') : null,
      handler: (_, _) => _motivacion(),
      verbos: const ['dame', 'motivame'],
      sustantivos: const ['motivacion'],
      ejemplos: const ['dame mi motivación', 'motívame'],
      prioridad: prioridad,
    ),
  ];

  static ChatTurno _turno(
    String r, {
    List<String> tablas = const [],
    DeshacerAccion? deshacer,
  }) => ChatTurno(
    respuesta: r,
    toolsUsadas: const [],
    tablasCambiadas: tablas,
    deshacer: deshacer,
  );

  Future<ChatTurno> _anotar(OrdenPorque o) async {
    final Porque p;
    try {
      p = await _crear(o);
    } catch (_) {
      return _turno(
        'No pude guardarlo ahorita, revisa tu internet y me lo vuelves a '
        'decir.',
      );
    }
    final donde = switch (o.tipo) {
      TipoPorque.porque =>
        o.sobrePlata
            ? 'Lo guardé en Mis porqués, junto a tus metas de plata.'
            : 'Lo guardé en Mis porqués.',
      TipoPorque.noQuiero =>
        'Lo guardé en Mis porqués, en lo que no quieres volver a vivir.',
      TipoPorque.frase => 'Guardé tu frase en Mis porqués.',
    };
    return _turno(
      '$donde Un día de estos te la muestro en Hoy.',
      tablas: const ['porques'],
      deshacer: DeshacerAccion(
        ejecutar: () async {
          await _borrar(p.id);
          return 'Listo, lo saqué de Mis porqués.';
        },
      ),
    );
  }

  Future<ChatTurno> _motivacion() async {
    List<Porque> l;
    try {
      l = await _listar();
    } catch (_) {
      l = const [];
    }
    final m = motivacionDelDia(l, _hoy());
    final cola = l.isEmpty
        ? ' Si me dices "por qué quiero el dinero: …" lo guardo y te muestro '
              'los tuyos.'
        : '';
    return _turno('${m.etiqueta}: ${m.texto}$cola');
  }
}
