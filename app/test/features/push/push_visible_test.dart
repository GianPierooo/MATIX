import 'package:flutter_test/flutter_test.dart';
import 'package:matix/core/notif_id.dart';
import 'package:matix/core/notificaciones/plan_avisos.dart' show idPospuesto;
import 'package:matix/features/push/domain/push_visible.dart';

void main() {
  test(
    'el push de respaldo no se repite si el aviso local está a la vista',
    () {
      final local = notifIdDe('t1');
      // Android: las locales no traen payload, se reconocen por el id.
      expect(pushYaVisible('tarea:t1', [(id: local, payload: null)]), isTrue);
      // La pospuesta también cuenta.
      expect(
        pushYaVisible('tarea:t1', [(id: idPospuesto(local), payload: null)]),
        isTrue,
      );
      // iPhone: por el payload.
      expect(
        pushYaVisible('evento:e1', [(id: 5, payload: 'evento:e1')]),
        isTrue,
      );
    },
  );

  test(
    'si el local no está a la vista (Honor lo mató o ya lo quitaste), el push se muestra',
    () {
      expect(pushYaVisible('tarea:t1', const []), isFalse);
      expect(
        pushYaVisible('tarea:t1', [(id: notifIdDe('otra'), payload: null)]),
        isFalse,
      );
      // Rituales y pruebas no se filtran.
      expect(
        pushYaVisible('briefing', [(id: 1, payload: 'briefing')]),
        isFalse,
      );
      expect(pushYaVisible(null, const []), isFalse);
      expect(pushYaVisible('tarea:', const []), isFalse);
    },
  );
}
