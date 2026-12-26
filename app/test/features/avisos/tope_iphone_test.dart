// iPhone acepta 64 avisos pendientes: con la semana llena no se pierde lo
// importante, y si no abre la app en 3 días se sabe qué deja de sonar.
import 'package:flutter_test/flutter_test.dart';
import 'package:matix/core/comandos/fechas_es.dart';
import 'package:matix/core/notificaciones/plan_avisos.dart';

import 'semana_simulada.dart';

void main() {
  final ahora = lima(diaN(0), 7, 15);

  test(
    'iPhone con la semana simulada: lo de los próximos 3 días entra entero',
    () {
      final reg = registroSemana(ahora);
      final todo = materializar(
        reg,
        prefsSemana,
        ahora,
        sueno: franjasSemana(),
        ocupado: franjasOcupado(eventosSemana()),
      );
      final ios = materializar(
        reg,
        prefsSemana,
        ahora,
        sueno: franjasSemana(),
        ocupado: franjasOcupado(eventosSemana()),
        tope: kTopeIos,
      );
      expect(ios.length, lessThanOrEqualTo(kTopeIos));
      final ids = {for (final s in ios) s.id};
      for (final s in todo) {
        if (ids.contains(s.id)) continue;
        expect(
          s.cuando.isAfter(ahora.add(kHorizonteSinAbrir)),
          isTrue,
          reason: 'Se perdió ${s.titulo} (${ahoraLima(s.cuando)})',
        );
      }
    },
  );

  test(
    'semana llena: lo Urgente e Importante de 3 días entra antes que lo Normal',
    () {
      // 80 recordatorios Normal (los que pones tú no tienen tope diario), uno
      // por hora, y 10 Urgentes repartidos en 3 días: solo por cercanía, los
      // Urgentes del 3.er día quedarían fuera.
      final reg = <SolicitudAviso>[
        for (var i = 0; i < 80; i++)
          SolicitudAviso(
            id: 9000 + i,
            canal: CanalNotif.recordatorios,
            titulo: 'Normal $i',
            cuerpo: '.',
            cuando: ahora.add(Duration(minutes: 30 + i * 60)),
            nivel: NivelAviso.normal,
          ),
        for (var i = 0; i < 10; i++)
          SolicitudAviso(
            id: 9500 + i,
            canal: CanalNotif.recordatorios,
            titulo: 'Urgente $i',
            cuerpo: '.',
            cuando: ahora.add(Duration(hours: 6 + i * 7)),
            nivel: NivelAviso.urgente,
          ),
        ...nutricionSemana(),
      ];
      final ios = materializar(reg, prefsSemana, ahora, tope: kTopeIos);
      expect(ios, hasLength(kTopeIos));
      final titulos = {for (final s in ios) s.titulo};
      for (var i = 0; i < 10; i++) {
        expect(titulos, contains('Urgente $i'));
      }
      // Lo de las próximas 24 h entra entero, Normal incluido.
      for (final s in reg) {
        if (s.repite == RepiteAviso.ninguna &&
            s.cuando.isBefore(ahora.add(kHorizonteSeguro))) {
          expect(titulos, contains(s.titulo));
        }
      }
      // Sigue en orden de hora.
      final unicos = ios.where((s) => s.repite == RepiteAviso.ninguna).toList();
      for (var i = 1; i < unicos.length; i++) {
        expect(unicos[i].cuando.isBefore(unicos[i - 1].cuando), isFalse);
      }
    },
  );

  test(
    '3 días sin abrir: solo se pierden las metas, la tarde del 4.º día y el desayuno del 5.º',
    () {
      final normal = semanaCompleta();
      final sinAbrir = semanaCompleta(diasSinAbrir: {1, 2, 3});
      String k(Disparo d) => '${d.cuando} ${d.s.titulo}';
      final quedan = {for (final d in sinAbrir) k(d)};
      // A la misma hora salió algo (lo junto cambia de texto si faltan las
      // metas del día): no se perdió el momento.
      final horas = {for (final d in sinAbrir) d.cuando};
      final perdidos = [
        for (final d in normal)
          if (d.cuando.isBefore(lima(diaN(4), kAbre.hora, kAbre.minuto)) &&
              !quedan.contains(k(d)) &&
              !horas.contains(d.cuando))
            d,
      ];
      expect(
        perdidos.every(
          (d) =>
              d.s.canal == CanalNotif.metas ||
              (d.s.canal == CanalNotif.vencidas &&
                  ahoraLima(d.cuando).day == 7) ||
              // El 5.º día, antes de abrir: agua y comidas (4 días).
              (d.s.canal == CanalNotif.nutricion &&
                  ahoraLima(d.cuando).day == 8),
        ),
        isTrue,
        reason: perdidos.map(lineaTexto).join('\n'),
      );
      // Pagos, deuda, oficina, rutina de noche y cierre siguen sonando.
      expect(
        sinAbrir.where((d) => d.s.canal == CanalNotif.pagos).length,
        normal.where((d) => d.s.canal == CanalNotif.pagos).length,
      );
    },
  );
}
