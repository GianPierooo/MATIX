// Fase 6 del asistente sin IA: aprende de las correcciones (alias de
// términos, hora preferida, empates) y anota lo no entendido en la base.
// Offline-first: sin red queda en cola. Datos inventados.
import 'package:flutter_test/flutter_test.dart';
import 'package:matix/features/asistente/aprendizaje/aprendizaje_repository.dart';
import 'package:matix/features/asistente/entender/aprendido.dart';
import 'package:matix/features/asistente/entender/entender.dart';
import 'package:matix/features/asistente/registro/comando_matix.dart';
import 'package:matix/features/atajos/data/atajos_repository.dart';
import 'package:matix/features/matix/data/matix_chat_local.dart';
import 'package:matix/features/matix/data/matix_chat_repository.dart';

import 'fakes_asistente.dart';

/// Jueves 17-dic-2026, 10:00 en Lima (pared).
final _ahora = DateTime.utc(2026, 12, 17, 10);

class _Remoto implements AprendizajeRemoto {
  final alias = <String, AliasAprendido>{};
  final noEntendidas = <String, (String, int)>{};
  bool caido = false;

  void _red() {
    if (caido) throw Exception('sin red');
  }

  @override
  Future<List<AliasAprendido>> listarAlias() async {
    _red();
    return alias.values.toList();
  }

  @override
  Future<void> upsertAlias(AliasAprendido a) async {
    _red();
    alias[a.id] = a;
  }

  @override
  Future<void> borrarAlias(AliasAprendido a) async {
    _red();
    alias.remove(a.id);
  }

  @override
  Future<void> anotarNoEntendido(String f, String n, int veces) async {
    _red();
    final previo = noEntendidas[n]?.$2 ?? 0;
    noEntendidas[n] = (f, previo + veces);
  }
}

class _Almacen implements AtajosAlmacen {
  final datos = <String, String>{};
  @override
  Future<String?> leer(String clave) async => datos[clave];
  @override
  Future<void> escribir(String clave, String valor) async =>
      datos[clave] = valor;
}

void main() {
  late _Remoto remoto;
  late _Almacen almacen;
  late AprendizajeRepository repo;

  setUp(() {
    remoto = _Remoto();
    almacen = _Almacen();
    repo = AprendizajeRepository(remoto: remoto, almacen: almacen);
  });

  group('repositorio offline-first', () {
    test('sin red aprende igual y sube al volver la conexión', () async {
      remoto.caido = true;
      await repo.aprender(TipoAlias.termino, 'Dentsta', 'llamar al dentista');
      expect(
        await repo.alias(TipoAlias.termino, 'dentsta'),
        'llamar al dentista',
      );
      expect(remoto.alias, isEmpty);

      // Otra instancia (la app reabierta) lee la copia local.
      final otra = AprendizajeRepository(remoto: remoto, almacen: almacen);
      expect(
        await otra.alias(TipoAlias.termino, 'dentsta'),
        'llamar al dentista',
      );

      remoto.caido = false;
      await otra.sincronizar();
      expect(remoto.alias.values.single.valor, 'llamar al dentista');
    });

    test('olvidar lo quita en la copia y en la nube', () async {
      await repo.aprender(TipoAlias.hora, 'h5', 'am');
      final a = (await repo.listar()).single;
      expect(a.describir(), 'a las 5 es de la mañana');
      await repo.olvidar(a);
      expect(await repo.alias(TipoAlias.hora, 'h5'), isNull);
      expect(remoto.alias, isEmpty);
    });

    test('lo no entendido se junta sin red y se sube con sus veces', () async {
      remoto.caido = true;
      await repo.anotarNoEntendido('lo de la luz');
      await repo.anotarNoEntendido('Lo de la luz');
      remoto.caido = false;
      await repo.sincronizar();
      expect(remoto.noEntendidas.values.single.$2, 2);
    });
  });

  group('el chat aprende', () {
    late MemTareas tareas;
    late MatixChatLocal chat;

    MatixChatLocal armar({List<ComandoMatix> comandos = const []}) =>
        MatixChatLocal(
          tareas: tareas,
          reloj: () => _ahora,
          aprendizaje: repo,
          comandos: comandos,
        );

    setUp(() {
      tareas = MemTareas();
      chat = armar();
    });

    Future<ChatTurno> di(String m) =>
        chat.enviar(historial: const [], mensaje: m);

    test('lo que no entiende va a la base (no a logs)', () async {
      final t = await di('blablá con la cosa esa');
      expect(t.noEntendido, isTrue);
      await Future<void>.delayed(Duration.zero);
      expect(remoto.noEntendidas.values.single.$1, 'blablá con la cosa esa');
    });

    test('«¿Te refieres a X?» con sí: la próxima ya no pregunta', () async {
      await tareas.crear(titulo: 'llamar al dentista');
      final t = await di('mueve la tarea dentsta para el viernes');
      expect(t.respuesta, contains('¿Te refieres a «llamar al dentista»?'));
      expect((await di('sí')).toolsUsadas, ['editar_tarea']);
      await Future<void>.delayed(Duration.zero);

      final otra = await di('mueve la tarea dentsta para el lunes');
      expect(otra.toolsUsadas, ['editar_tarea']);
      expect(otra.respuesta, isNot(contains('¿Te refieres')));
    });

    test('corrigió «a las 5» a la mañana: la próxima ya la pone así', () async {
      final t = await di('recuérdame llamar a mamá mañana a las 5');
      expect(t.respuesta, contains('5 p. m.'));
      await di('no, de la mañana');
      await Future<void>.delayed(Duration.zero);
      expect(await repo.alias(TipoAlias.hora, 'h5'), 'am');

      final otra = await di('recuérdame regar las plantas mañana a las 5');
      expect(otra.respuesta, contains('5 a. m.'));
      // Y el chip ofrece la de la tarde.
      expect(otra.correcciones.single.etiqueta, contains('p. m.'));
    });

    test('tocar el chip de la otra hora también se aprende', () async {
      final t = await di('recuérdame sacar la basura mañana a las 6');
      await di(t.correcciones.single.mensaje);
      await Future<void>.delayed(Duration.zero);
      expect(await repo.alias(TipoAlias.hora, 'h6'), 'am');
    });

    test('empate elegido: la próxima va directo', () async {
      ComandoMatix cmd(String nombre, String dominio) => ComandoMatix(
        nombre: nombre,
        dominio: dominio,
        descripcion: 'Hacer $nombre',
        riesgo: Riesgo.segura,
        reconocer: (m, _) => m.contains('zeta') ? Reconocimiento(nombre) : null,
        handler: (r, c) async => ChatTurno(
          respuesta: 'hice $nombre',
          toolsUsadas: [nombre],
          tablasCambiadas: const [],
        ),
        prioridad: 500,
      );
      chat = armar(comandos: [cmd('uno', 'a'), cmd('dos', 'b')]);
      expect((await di('zeta')).opciones, isNotNull);
      expect((await di('2')).respuesta, 'hice dos');
      await Future<void>.delayed(Duration.zero);
      expect((await di('zeta')).respuesta, 'hice dos');
    });
  });

  test('la hora que corriges en una tarjeta se aprende', () async {
    const f = 'cita con Ana mañana a las 7';
    final antes = entender(f, _ahora).single;
    expect(antes.alternativa, isNotNull);
    aprenderDe(antes, antes.conLaOtra(), repo);
    await Future<void>.delayed(Duration.zero);
    final luego = segunLoAprendido(
      entender('cita con Luis mañana a las 7', _ahora),
      repo,
    ).single;
    expect(luego.inicio, antes.alternativa);
  });

  test('el tipo que corriges se aprende, y solo para eso mismo', () async {
    final antes = entender('recarga del celular', _ahora).single;
    aprenderDe(antes, antes.copyWith(tipo: TipoCosa.gasto), repo);
    await Future<void>.delayed(Duration.zero);
    TipoCosa leer(String s) =>
        segunLoAprendido(entender(s, _ahora), repo).single.tipo;
    expect(leer('recarga del celular'), TipoCosa.gasto);
    expect(leer('llamar a mi mamá'), TipoCosa.tarea);
  });
}
