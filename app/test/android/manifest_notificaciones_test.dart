// El plugin de notificaciones locales (v17) no declara sus receivers: si
// faltan en el manifiesto de la app, las alarmas programadas no disparan, los
// botones de la notificación no llegan con la app cerrada y al reiniciar el
// teléfono se pierde todo. Test de archivo (dart:io), cwd = app/.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  final manifest = File(
    'android/app/src/main/AndroidManifest.xml',
  ).readAsStringSync();
  const pkg = 'com.dexterous.flutterlocalnotifications';

  test('declara los tres receivers del plugin', () {
    for (final r in [
      'ActionBroadcastReceiver',
      'ScheduledNotificationReceiver',
      'ScheduledNotificationBootReceiver',
    ]) {
      expect(manifest, contains('$pkg.$r'), reason: 'falta $r');
    }
  });

  test('reprograma al reiniciar el teléfono', () {
    expect(manifest, contains('android.permission.RECEIVE_BOOT_COMPLETED'));
    expect(manifest, contains('android.intent.action.BOOT_COMPLETED'));
  });

  test('permisos de notificaciones y alarmas exactas', () {
    expect(manifest, contains('android.permission.POST_NOTIFICATIONS'));
    expect(manifest, contains('android.permission.SCHEDULE_EXACT_ALARM'));
  });
}
