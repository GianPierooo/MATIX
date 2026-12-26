// Aprender lo que el teléfono le oye mal: qué se guarda, qué nunca, y cómo se
// usa, se enseña y se olvida hablando.
import 'package:flutter_test/flutter_test.dart';
import 'package:matix/features/asistente/aprendizaje/aprendizaje_repository.dart';
import 'package:matix/features/asistente/aprendizaje/palabras.dart';
import 'package:matix/features/asistente/entender/ruido.dart';

import 'voz_chat.dart';

const _suyos = NombresPropios(
  personas: ['Mario Rojas', 'María', 'Jimena'],
  cosas: ['Tambora'],
);

List<String> _cambia(String a, String b) => [
  for (final p in palabrasCorregidas(a, b, suyos: _suyos)) '${p.oida}>${p.es}',
];

void main() {
  test('aprende solo lo que suena parecido', () {
    expect(_cambia('gaste 5 en paje', 'gaste 5 en pasaje'), ['paje>pasaje']);
    expect(_cambia('avance de tan bora', 'avance de Tambora'), [
      'tan bora>Tambora',
    ]);
  });

  test('nunca de montos, fechas, horas, personas ni cambios de idea', () {
    for (final (a, b) in const [
      ('gaste 15 en pan', 'gaste 50 en pan'),
      ('gaste quince en pan', 'gaste cincuenta en pan'),
      ('cita el martes', 'cita el viernes'),
      ('cita a las seis', 'cita a las siete'),
      ('pago en junio', 'pago en julio'),
      ('le debo 20 a mario', 'le debo 20 a María'),
      ('le debo 20 a luis', 'le debo 20 a marco'),
      ('comprar pan', 'comprar plan'),
      ('comprar zapato', 'comprar zapatos'),
      ('cita con el oculista', 'cita con el dentista'),
    ]) {
      expect(_cambia(a, b), isEmpty, reason: '$a → $b');
    }
  });

  test('cambia palabras enteras, una pasada, y no toca un nombre suyo', () {
    const s = [
      Palabra('paje', 'pasaje', usos: 2),
      Palabra('mario', 'María', usos: 5),
      Palabra('la chamba', 'Tambora', usos: 2),
      Palabra('sulamar', 'Zulimar', usos: 1),
    ];
    String c(String t) => conPalabras(t, s, suyos: _suyos).texto;
    expect(c('pagué el paje y el homenaje'), 'pagué el pasaje y el homenaje');
    expect(c('le debo 20 a mario'), 'le debo 20 a mario');
    expect(c('voy a la chamba'), 'voy a Tambora');
    expect(c('salgo del paje'), 'salgo del pasaje');
    final una = conPalabras('compré en sulamar', s, suyos: _suyos);
    expect(una.texto, 'compré en sulamar', reason: 'una vez solo sugiere');
    expect(una.sugeridas.single.es, 'Zulimar');
  });

  group('en el chat', () {
    late AprendizajeRepository repo;
    setUp(() => repo = AprendizajeRepository(
      remoto: MemAprendizaje(),
      almacen: MemAlmacen(),
    ));
    MundoVoz otroDia() => MundoVoz(
      conversa: true,
      confirma: true,
      aprende: repo,
      suyos: _suyos,
    );
    List<String> sabe() => ['${palabrasDe(repo)}'];

    test('dos correcciones iguales y ya lo entiende, diciéndolo', () async {
      var m = otroDia();
      await m.correr('gasté 5 en paje');
      await m.correr('no, quise decir pasaje');
      expect(m.movs.lista.single.nota.toLowerCase(), contains('pasaje'));
      m = otroDia();
      await m.correr('ayer gasté 8 en paje');
      expect(m.ultimo.respuesta, contains('Si era «pasaje»'));
      expect(m.ultimo.correcciones.last.mensaje, 'quise decir pasaje');
      await m.correr(m.ultimo.correcciones.last.mensaje);
      expect(m.movs.lista.single.monto, 8);
      m = otroDia();
      await m.correr('gasté 3 en paje');
      expect(m.ultimo.respuesta, contains('Entendí «pasaje» donde oí «paje»'));
      expect(m.movs.lista.single.monto, 3);

      // Lo deshace: baja la confianza y vuelve a solo sugerir.
      await m.correr('deshaz eso');
      expect(m.movs.lista, isEmpty);
      m = otroDia();
      await m.correr('gasté 4 en paje');
      expect(m.ultimo.respuesta, isNot(contains('Entendí «pasaje»')));
    });

    test('se enseña hablando y se olvida', () async {
      final m = otroDia();
      await m.correr('cuando digo la chamba es Tambora');
      expect(m.ultimo.respuesta, contains('entiendo «Tambora»'));
      expect(await m.tareas.listar(), isEmpty);
      await m.correr('avanzar la chamba mañana');
      expect((await m.tareas.listar()).single.titulo, contains('Tambora'));
      await m.correr('ya no cambies la chamba');
      expect(palabrasDe(repo), isEmpty, reason: '${sabe()}');
    });

    test('una deuda con una palabra cambiada se ve antes', () async {
      aprenderPalabras(
        const [Palabra('gimena', 'Jimena')],
        repo,
        ensenada: true,
      );
      final m = otroDia();
      await m.correr('le debo 20 a gimena');
      expect(m.deudas.lista, isEmpty);
      expect(m.tarjeta.actual, isNotNull);
    });

    test('dos nombres que suenan igual: pregunta cuál', () async {
      final m = MundoVoz(
        conversa: true,
        confirma: true,
        suyos: const NombresPropios(personas: ['Jhon', 'Jon']),
      );
      await m.correr('le debo 20 a john');
      expect(m.ultimo.respuesta, contains('¿era Jhon o Jon?'));
      await m.correr('quise decir Jon');
      await m.correr('sí');
      expect(m.deudas.lista.single.persona, 'Jon');
    });
  });
}
