import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Universidad apagada por defecto (11-dic-2026: Gian terminó la carrera).
///
/// Apagada, Universidad no aparece en Vida, Hoy, Agenda, búsqueda, chat ni
/// avisos, pero NO se borra nada: cursos, evaluaciones, horario y apuntes
/// siguen en Supabase. Se reactiva en Más > Avanzado. Se guarda en el
/// teléfono, como la apariencia.
const kUniversidadActiva = 'matix.universidad_activa';

class UniversidadActivaNotifier extends Notifier<bool> {
  @override
  bool build() {
    _cargar();
    return false;
  }

  Future<void> _cargar() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final v = prefs.getBool(kUniversidadActiva) ?? false;
      if (v != state) state = v;
    } catch (_) {
      // Sin preferencias: queda apagada.
    }
  }

  Future<void> cambiar(bool activa) async {
    state = activa;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(kUniversidadActiva, activa);
    } catch (_) {
      // Si no se puede guardar, vale hasta cerrar la app.
    }
  }
}

final universidadActivaProvider =
    NotifierProvider<UniversidadActivaNotifier, bool>(
      UniversidadActivaNotifier.new,
    );
