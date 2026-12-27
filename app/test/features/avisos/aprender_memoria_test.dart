// Los avisos aprenden con el motor y la memoria comunes (core/aprender):
// migración de lo ya respondido, pausa, olvidar, corregir y la semana
// simulada. Datos inventados.
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matix/core/aprender/aprender_providers.dart';
import 'package:matix/core/aprender/memoria.dart';
import 'package:matix/core/aprender/motor.dart';
import 'package:matix/core/notificaciones/memoria_avisos.dart';
import 'package:matix/core/notificaciones/plan_avisos.dart';
import 'package:matix/core/notificaciones/registro_avisos.dart';
import 'package:matix/features/avisos/application/aprender_avisos_app.dart';
import 'package:matix/features/avisos/domain/aprender_avisos.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'semana_simulada.dart';

const _kCena = 'nutricion-cena';
const _kDesayuno = 'nutricion-desayuno';

SolicitudAviso _agua(int i, {NivelAviso nivel = NivelAviso.normal}) =>
    SolicitudAviso(
      id: 300 + i,
      canal: CanalNotif.nutricion,
      titulo: 'Toma un vaso de agua',
      cuerpo: 'Un vaso.',
      cuando: lima(diaN(i), 10),
      nivel: nivel,
      clave: kClaveAgua,
    );

/// Cuentas con [n] avisos de agua quitados sin abrir, del día [desde] en
/// adelante.
Map<String, CuentaAviso> _ignorados(
  int n, {
  int desde = 0,
  Map<String, CuentaAviso> antes = const {},
}) => actualizarCuentas(
  antes,
  entregados: [for (var i = desde; i < desde + n; i++) _agua(i)],
  bitacora: const [],
  activas: const {},
  hechos: const {},
  ahora: lima(diaN(desde + n + 1), 12),
);

void main() {
  final ahora = lima(diaN(8), 12);

  group('migración de lo ya respondido (ronda 3)', () {
    final migrada = migrarAvisos(
      const Memoria(),
      ajustes: {
        kClaveAgua: const AjusteAprendido(callado: true),
        _kCena: const AjusteAprendido(minutos: 60),
      },
      preguntados: {kClaveAgua, _kCena, _kDesayuno},
      ahora: ahora,
    );

    test('conserva cada ajuste y el "No" queda como suena igual', () {
      final a = ajustesDeMemoria(migrada);
      expect(a.keys, unorderedEquals([kClaveAgua, _kCena]));
      expect(a[kClaveAgua]!.callado, isTrue);
      expect(a[_kCena]!.minutos, 60);
      expect(
        migrada.fijado(temaAviso(_kDesayuno))?.valor,
        kValorIgual,
        reason: 'respondió que no: no se baja ni se vuelve a preguntar',
      );
      expect(respondidos(migrada), {kClaveAgua, _kCena, _kDesayuno});
    });

    test('no vuelve a preguntar lo que ya respondiste', () {
      expect(
        tipoParaPreguntar(
          _ignorados(6),
          memoria: migrada,
          sabeSiLoQuitaste: true,
          ahora: ahora,
        ),
        isNull,
      );
    });

    test('no pisa lo que ya estaba en la memoria y se puede repetir', () {
      final antes = const Memoria().corregir(
        temaAviso(kClaveAgua),
        kValorIgual,
        ahora,
      );
      final m = migrarAvisos(
        antes,
        ajustes: {kClaveAgua: const AjusteAprendido(callado: true)},
        preguntados: {kClaveAgua},
        ahora: ahora,
      );
      expect(m.fijado(temaAviso(kClaveAgua))!.valor, kValorIgual);
      final dos = migrarAvisos(
        migrada,
        ajustes: const {},
        preguntados: {kClaveAgua},
        ahora: ahora,
      );
      expect(dos.aTexto(), migrada.aTexto());
    });

    test('se guarda y se lee igual del teléfono', () {
      final leida = Memoria.deTexto(migrada.aTexto());
      expect(firmaAvisos(leida), firmaAvisos(migrada));
    });

    test('las cuentas viejas (solo "seguidos") siguen contando', () {
      final vieja = CuentaAviso.deJson({
        's': 4,
        'h': lima(diaN(3), 10).toUtc().toIso8601String(),
        't': 'Toma un vaso de agua',
        'm': 600,
      });
      expect(vieja.seguidos(), 4);
      expect(vieja.hora, 600);
      // Una más sin atender y llega a 5: ahí pregunta, una vez.
      final c = _ignorados(1, desde: 4, antes: {kClaveAgua: vieja});
      expect(c[kClaveAgua]!.seguidos(), 5);
      expect(
        tipoParaPreguntar(
          c,
          memoria: const Memoria(),
          sabeSiLoQuitaste: true,
          ahora: ahora,
        ),
        kClaveAgua,
      );
      // Y se guarda con la lista nueva.
      final otra = CuentaAviso.deJson(c[kClaveAgua]!.toJson());
      expect(otra.seguidos(), 5);
      final cero = CuentaAviso.deJson({
        's': 0,
        'h': lima(diaN(3), 10).toUtc().toIso8601String(),
      });
      expect(cero.seguidos(), 0);
    });
  });

  group('pausa', () {
    final callado = const Memoria().corregir(
      temaAviso(kClaveAgua),
      kValorCallado,
      ahora,
    );

    test('en pausa los avisos suenan como siempre y no pregunta', () {
      for (final m in [
        callado.pausar(AreaAprender.avisos, true),
        callado.pausarTodo(true),
      ]) {
        expect(ajustesDeMemoria(m), isEmpty);
        expect(
          tipoParaPreguntar(
            _ignorados(6),
            memoria: const Memoria().pausar(AreaAprender.avisos, true),
            sabeSiLoQuitaste: true,
            ahora: ahora,
          ),
          isNull,
        );
        expect(firmaAvisos(m), isNot(firmaAvisos(callado)));
      }
    });

    test('al reanudar vuelve lo que dijiste', () {
      final m = callado
          .pausar(AreaAprender.avisos, true)
          .pausar(AreaAprender.avisos, false);
      expect(ajustesDeMemoria(m)[kClaveAgua]!.callado, isTrue);
    });

    test('pausar otra área no toca los avisos', () {
      final m = callado.pausar(AreaAprender.plata, true);
      expect(ajustesDeMemoria(m)[kClaveAgua]!.callado, isTrue);
    });

    test('en la pantalla, en pausa solo se ve lo que dijiste', () {
      final l = sabidoDeAvisos(
        callado.pausar(AreaAprender.avisos, true),
        {_kCena: _ignorados(3)[kClaveAgua]!},
        sabeSiLoQuitaste: true,
        olvidar: (_) async {},
      );
      expect(l.map((s) => s.id), ['avisos|$kClaveAgua']);
    });
  });

  group('olvidar y corregir', () {
    final callado = const Memoria().corregir(
      temaAviso(kClaveAgua),
      kValorCallado,
      lima(diaN(0), 8),
    );

    test('olvidar uno: vuelve a sonar y empieza a contar de cero', () {
      final c = _ignorados(6);
      final olvidada = callado.olvidar(temaAviso(kClaveAgua), ahora);
      expect(ajustesDeMemoria(olvidada), isEmpty);
      // Lo de antes de olvidar ya no cuenta.
      expect(
        tipoParaPreguntar(
          c,
          memoria: olvidada,
          sabeSiLoQuitaste: true,
          ahora: ahora,
        ),
        isNull,
      );
      // Con 5 nuevas sin atender, pregunta otra vez (una).
      final despues = _ignorados(5, desde: 9, antes: c);
      expect(
        tipoParaPreguntar(
          despues,
          memoria: olvidada,
          sabeSiLoQuitaste: true,
          ahora: lima(diaN(15), 12),
        ),
        kClaveAgua,
      );
    });

    test('olvidar todo borra también lo de avisos', () {
      final m = callado.olvidarTodo(ahora);
      expect(ajustesDeMemoria(m), isEmpty);
      expect(respondidos(m), isEmpty);
    });

    test('corregir a "como siempre" lo deja sonar y no pregunta', () {
      final m = callado.corregir(temaAviso(kClaveAgua), kValorIgual, ahora);
      expect(ajustesDeMemoria(m), isEmpty);
      expect(
        tipoParaPreguntar(
          _ignorados(6),
          memoria: m,
          sabeSiLoQuitaste: true,
          ahora: ahora,
        ),
        isNull,
      );
    });

    test('en la pantalla: se lee, se corrige y se olvida', () async {
      final m = callado.corregir(
        temaAviso(_kCena),
        valorDeAjuste(const AjusteAprendido(minutos: 60)),
        ahora,
      );
      final cuentas = {
        _kCena: CuentaAviso(
          veces: [(cuando: lima(diaN(2), 20), atendido: false)],
          hasta: lima(diaN(2), 20),
          titulo: 'La cena',
          hora: 20 * 60,
        ),
        _kDesayuno: _ignorados(3)[kClaveAgua]!,
      };
      Tema? olvidado;
      final l = sabidoDeAvisos(
        m,
        cuentas,
        sabeSiLoQuitaste: true,
        olvidar: (t) async => olvidado = t,
      );
      final agua = l.firstWhere((s) => s.id == 'avisos|$kClaveAgua');
      expect(agua.texto, '"Toma un vaso de agua" llega callado');
      expect(agua.porque, 'Me lo dijiste tú');
      expect(agua.sePuedeCorregir, isTrue);
      expect(agua.opciones.keys, containsAll([kValorIgual, kValorCallado]));
      final cena = l.firstWhere((s) => s.id == 'avisos|$_kCena');
      expect(cena.texto, '"La cena" llega a las 9:00 pm');
      expect(cena.opciones[cena.valor], 'Que llegue a las 9:00 pm');
      final cuenta = l.firstWhere((s) => s.id == 'avisos-cuenta|$_kDesayuno');
      expect(cuenta.texto, contains('sonó 3 veces seguidas'));
      expect(cuenta.porque, 'Con 5 seguidas te pregunto una vez si lo bajo');
      expect(cuenta.pregunta, isNull, reason: 'no va a la frase de la semana');
      await cuenta.alOlvidar!();
      expect(olvidado, temaAviso(_kDesayuno));
    });
  });

  group('las reglas de siempre', () {
    test('lo Importante o Urgente nunca se baja solo, ni con lo dicho', () {
      final m = const Memoria().corregir(
        temaAviso(kClaveAgua),
        kValorCallado,
        ahora,
      );
      final importante = _agua(1, nivel: NivelAviso.importante);
      final urgente = _agua(2, nivel: NivelAviso.urgente);
      final l = aplicarAprendido([importante, urgente], ajustesDeMemoria(m));
      expect(l.every((s) => !s.callado), isTrue);
      // Y no se cuentan: nunca se pregunta por ellos.
      final c = actualizarCuentas(
        const {},
        entregados: [
          for (var i = 0; i < 6; i++) _agua(i, nivel: NivelAviso.importante),
        ],
        bitacora: const [],
        activas: const {},
        hechos: const {},
        ahora: ahora,
      );
      expect(c, isEmpty);
    });

    test('sin nada aprendido, la semana es la misma de antes', () {
      final antes = semanaCompleta();
      final ahoraConMemoria = semanaCompleta(
        aprendido: ajustesDeMemoria(const Memoria()),
      );
      expect(ahoraConMemoria.length, antes.length);
      expect(
        [for (final d in ahoraConMemoria) '${d.cuando} ${d.s.titulo}'],
        [for (final d in antes) '${d.cuando} ${d.s.titulo}'],
      );
    });

    test('con el agua callada: los mismos avisos, ninguno suena de más', () {
      final antes = semanaCompleta();
      final m = const Memoria().corregir(
        temaAviso(kClaveAgua),
        kValorCallado,
        ahora,
      );
      final despues = semanaCompleta(aprendido: ajustesDeMemoria(m));
      expect(despues.length, antes.length);
      int suenan(List<Disparo> l) => l.where((d) => !d.s.callado).length;
      expect(suenan(despues), lessThanOrEqualTo(suenan(antes)));
      expect(
        despues.where((d) => d.s.clave == kClaveAgua && !d.s.callado),
        isEmpty,
      );
    });
  });

  group('en el teléfono', () {
    setUp(() => SharedPreferences.setMockInitialValues({}));

    test('pasa lo respondido una vez y desde ahí manda la memoria', () async {
      SharedPreferences.setMockInitialValues({
        'matix.notif.aprendido':
            '{"$kClaveAgua":{"q":true,"m":0},"$_kCena":{"q":false,"m":-30}}',
        'matix.notif.preguntados': [kClaveAgua, _kCena, _kDesayuno],
      });
      // Antes de pasar: lo viejo.
      expect((await RegistroAvisos.aprendido()).keys, hasLength(2));

      final app = ProviderContainer();
      addTearDown(app.dispose);
      final notifier = app.read(memoriaAprenderProvider.notifier);
      await notifier.listo;
      await pasarAvisosAMemoriaComun(notifier);
      expect(await RegistroAvisos.enMemoria(), isTrue);

      final a = await RegistroAvisos.aprendido();
      expect(a[kClaveAgua]!.callado, isTrue);
      expect(a[_kCena]!.minutos, -30);
      expect(a.containsKey(_kDesayuno), isFalse);

      // Pausar desde la pantalla: el servicio deja de aplicarlo.
      await notifier.pausar(AreaAprender.avisos, true);
      expect(await RegistroAvisos.aprendido(), isEmpty);
      await notifier.pausar(AreaAprender.avisos, false);

      // Olvidar el agua: vuelve a sonar. Y no se migra de nuevo.
      await notifier.olvidar(temaAviso(kClaveAgua));
      await pasarAvisosAMemoriaComun(notifier);
      final b = await RegistroAvisos.aprendido();
      expect(b.containsKey(kClaveAgua), isFalse);
      expect(b[_kCena]!.minutos, -30);
    });

    test('responder la pregunta queda en la memoria común', () async {
      final app = ProviderContainer();
      addTearDown(app.dispose);
      final notifier = app.read(memoriaAprenderProvider.notifier);
      await notifier.listo;
      await pasarAvisosAMemoriaComun(notifier);
      await notifier.corregir(
        temaAviso(kClaveAgua),
        valorDeAjuste(const AjusteAprendido(callado: true)),
      );
      final guardada = await RegistroAvisos.memoriaComun();
      expect(guardada.fijado(temaAviso(kClaveAgua))!.valor, kValorCallado);
      expect((await RegistroAvisos.aprendido())[kClaveAgua]!.callado, isTrue);
    });
  });
}
