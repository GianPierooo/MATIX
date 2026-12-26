import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:matix/theme/matix_typography.dart';

/// Antes de toda la suite: Inter (que va dentro de la app) se carga una vez
/// y sin red. Así cada prueba mide el texto con la letra real y ninguna
/// carga termina a destiempo, con la pantalla de la prueba ya cerrada.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  TestWidgetsFlutterBinding.ensureInitialized();
  GoogleFonts.config.allowRuntimeFetching = false;
  await GoogleFonts.pendingFonts([
    for (final w in pesosInterEnApp.keys) GoogleFonts.inter(fontWeight: w),
  ]);
  await testMain();
}
