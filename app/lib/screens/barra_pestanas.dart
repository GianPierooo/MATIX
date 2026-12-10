import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../features/eventos/presentation/calendario_screen.dart';
import '../features/finanzas/presentation/finanzas_screen.dart';
import '../features/nutricion/presentation/nutricion_screen.dart';
import '../features/proyectos/presentation/proyectos_list_screen.dart';
import '../features/tareas/presentation/tareas_list_screen.dart';
import '../theme/matix_colors.dart';
import 'inicio_screen.dart';
import 'universidad_screen.dart';

/// Barra a elección (docs/Nutricion.md, fase N4): en Ajustes eliges qué 4
/// secciones van en la barra inferior, 2 a cada lado de Matix, que siempre
/// queda al centro. Se guarda en el teléfono (SharedPreferences), como la
/// apariencia. Apuntes no se ofrece: vive fuera de la barra (CLAUDE.md §4).
enum PestanaBarra {
  inicio('Inicio', Icons.home_outlined, Icons.home),
  tareas('Tareas', Icons.checklist_outlined, Icons.checklist),
  proyectos('Proyectos', Icons.flag_outlined, Icons.flag),
  universidad('Universidad', Icons.school_outlined, Icons.school),
  calendario('Calendario', Icons.calendar_today_outlined, Icons.calendar_today),
  finanzas(
    'Finanzas',
    Icons.account_balance_wallet_outlined,
    Icons.account_balance_wallet,
  ),
  nutricion('Nutrición', Icons.restaurant_outlined, Icons.restaurant);

  const PestanaBarra(this.etiqueta, this.icono, this.iconoActivo);
  final String etiqueta;
  final IconData icono;
  final IconData iconoActivo;

  Widget pantalla() => switch (this) {
    PestanaBarra.inicio => const InicioScreen(),
    PestanaBarra.tareas => const TareasListScreen(),
    PestanaBarra.proyectos => const ProyectosListScreen(),
    PestanaBarra.universidad => const UniversidadScreen(),
    PestanaBarra.calendario => const CalendarioScreen(),
    PestanaBarra.finanzas => const FinanzasScreen(),
    PestanaBarra.nutricion => const NutricionScreen(),
  };
}

/// La barra de siempre (la que había antes de poder elegir).
const barraPorDefecto = [
  PestanaBarra.inicio,
  PestanaBarra.tareas,
  PestanaBarra.calendario,
  PestanaBarra.proyectos,
];

/// Lee la barra guardada ("inicio,tareas,calendario,proyectos"). Si algo no
/// cuadra (menos de 4, repetidas, nombres viejos) vuelve a la de siempre.
List<PestanaBarra> barraDesdeTexto(String? texto) {
  if (texto == null) return barraPorDefecto;
  final partes = texto.split(',');
  final out = <PestanaBarra>[];
  for (final p in partes) {
    final m = PestanaBarra.values.where((e) => e.name == p.trim());
    if (m.isEmpty) return barraPorDefecto;
    out.add(m.first);
  }
  if (out.length != 4 || out.toSet().length != 4) return barraPorDefecto;
  return out;
}

String barraATexto(List<PestanaBarra> b) => b.map((e) => e.name).join(',');

/// Pone [nueva] en la posición [pos]. Si ya estaba en otra posición, las
/// intercambia (así nunca hay repetidas).
List<PestanaBarra> elegirEnPosicion(
  List<PestanaBarra> actual,
  int pos,
  PestanaBarra nueva,
) {
  final out = [...actual];
  final j = out.indexOf(nueva);
  if (j == pos) return out;
  if (j >= 0) out[j] = out[pos];
  out[pos] = nueva;
  return out;
}

const _kBarra = 'matix.barra_pestanas';

class BarraNotifier extends Notifier<List<PestanaBarra>> {
  @override
  List<PestanaBarra> build() {
    _cargar();
    return barraPorDefecto;
  }

  Future<void> _cargar() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final guardada = barraDesdeTexto(prefs.getString(_kBarra));
      if (barraATexto(guardada) != barraATexto(state)) state = guardada;
    } catch (_) {
      // Sin preferencias: queda la de siempre.
    }
  }

  Future<void> cambiar(List<PestanaBarra> nueva) async {
    state = nueva;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_kBarra, barraATexto(nueva));
    } catch (_) {
      // Si no se puede guardar, el cambio vale hasta cerrar la app.
    }
  }
}

final barraPestanasProvider =
    NotifierProvider<BarraNotifier, List<PestanaBarra>>(BarraNotifier.new);

/// El selector de Ajustes: 4 casillas (2 a cada lado de Matix).
class BarraPestanasTile extends ConsumerWidget {
  const BarraPestanasTile({super.key});

  static const _lugares = [
    'Izquierda 1',
    'Izquierda 2',
    'Derecha 1',
    'Derecha 2',
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final barra = ref.watch(barraPestanasProvider);
    final ctrl = ref.read(barraPestanasProvider.notifier);
    final esDefecto = barraATexto(barra) == barraATexto(barraPorDefecto);
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 4, 16, 4),
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
      decoration: BoxDecoration(
        color: MatixColors.card,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Qué va en la barra',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: MatixColors.text,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            'Matix siempre queda al centro. Si eliges una que ya está, se '
            'intercambian.',
            style: TextStyle(fontSize: 12, color: MatixColors.muted),
          ),
          const SizedBox(height: 6),
          for (var i = 0; i < 4; i++)
            Row(
              children: [
                Expanded(
                  child: Text(
                    _lugares[i],
                    style: TextStyle(fontSize: 13, color: MatixColors.muted),
                  ),
                ),
                DropdownButton<PestanaBarra>(
                  value: barra[i],
                  underline: const SizedBox.shrink(),
                  items: [
                    for (final p in PestanaBarra.values)
                      DropdownMenuItem(value: p, child: Text(p.etiqueta)),
                  ],
                  onChanged: (p) {
                    if (p != null) ctrl.cambiar(elegirEnPosicion(barra, i, p));
                  },
                ),
              ],
            ),
          if (!esDefecto)
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: () => ctrl.cambiar(barraPorDefecto),
                child: const Text('Volver a la de siempre'),
              ),
            ),
        ],
      ),
    );
  }
}
