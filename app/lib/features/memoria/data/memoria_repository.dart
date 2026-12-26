import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Resto de la memoria del cerebro (Sobre mí), que ya no existe: Matix va
/// sin servidor y sin IA. Queda solo este provider vacío porque
/// `asistente/entender/refrescar.dart` lo invalida al ver la tabla
/// `memoria`. Cuando ese `case` se quite, este archivo se borra.
final memoriaListProvider = FutureProvider<List<Object>>((_) async => const []);
