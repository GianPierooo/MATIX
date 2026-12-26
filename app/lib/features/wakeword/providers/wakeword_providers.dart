import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/wakeword_bg_service.dart';

/// Puente al canal nativo `wakeword_bg` (permisos de alarmas y pantalla
/// completa para los avisos).
final wakeWordBgServiceProvider = Provider<WakeWordBgService>(
  (ref) => WakeWordBgService(),
);
