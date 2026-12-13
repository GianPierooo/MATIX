import 'package:flutter_test/flutter_test.dart';
import 'package:matix/core/notificaciones_service.dart';
import 'package:matix/features/avisos/application/sincronizador_avisos.dart';
import 'package:matix/features/avisos/application/vigia_topes.dart';
import 'package:matix/features/avisos/presentation/notificaciones_screen.dart';

void main() {
  group('rituales del servidor', () {
    test('solo cuentan los activos', () {
      expect(
        ritualesActivos([
          {'ritual': 'briefing', 'activo': true},
          {'ritual': 'cierre', 'activo': false},
          {'ritual': 'repaso', 'activo': true},
          {'ritual': 3, 'activo': true},
          'basura',
        ]),
        {'briefing', 'repaso'},
      );
    });
  });

  group('topes de Finanzas', () {
    test('recordarTopes no repite y se queda con las últimas', () {
      expect(recordarTopes(['a', 'b'], ['b', 'c']), ['a', 'b', 'c']);
      final muchas = [for (var i = 0; i < kTopesRecordados; i++) 'k$i'];
      final r = recordarTopes(muchas, ['nueva']);
      expect(r.length, kTopesRecordados);
      expect(r.first, 'k1');
      expect(r.last, 'nueva');
    });

    test('topesPorAvisar sin avisos da vacío', () {
      expect(topesPorAvisar(const [], const ['x']), isEmpty);
    });
  });

  group('pantalla de notificaciones', () {
    test('el banner pide arreglar lo más grave primero', () {
      expect(
        bannerPermisos(
          const EstadoPermisosNotif(
            notificaciones: true,
            alarmasExactas: false,
            bateria: false,
          ),
        ).$2,
        ArreglarPermiso.exactas,
      );
      expect(
        bannerPermisos(
          const EstadoPermisosNotif(
            notificaciones: false,
            alarmasExactas: false,
            bateria: false,
          ),
        ).$2,
        ArreglarPermiso.notificaciones,
      );
      final (texto, arreglar) = bannerPermisos(
        const EstadoPermisosNotif(
          notificaciones: true,
          alarmasExactas: true,
          bateria: true,
        ),
      );
      expect(arreglar, isNull);
      expect(texto, 'Todo listo: Matix puede avisarte a la hora exacta.');
    });

    test('texto de los minutos antes de un evento', () {
      expect(textoAntesEvento(0), 'No avisar');
      expect(textoAntesEvento(15), '15 min');
      expect(textoAntesEvento(60), '1 hora');
    });

    test('copy sin markdown ni emojis', () {
      final textos = [
        ...kPasosHonor,
        for (final m in kOpcionesAntesEvento) textoAntesEvento(m),
      ];
      final emoji = RegExp(r'[\u{1F300}-\u{1FAFF}]', unicode: true);
      for (final t in textos) {
        expect(t, isNot(contains('*')));
        expect(emoji.hasMatch(t), isFalse);
      }
    });
  });
}
