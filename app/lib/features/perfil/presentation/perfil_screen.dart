import 'package:matix/core/formatos.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/comandos/fechas_es.dart' show ahoraLima;
import '../../sueno/domain/horario_sueno.dart' show horaAmPm;
import '../../sueno/presentation/sueno_screen.dart';
import '../../sueno/providers/sueno_providers.dart' show horarioSuenoProvider;
import '../../../core/areas_visibles.dart';
import '../../../theme/area_colors.dart';
import '../../../theme/matix_colors.dart';
import '../../avisos/avisos_locales.dart';
import '../../finanzas/presentation/cuentas_screen.dart';
import '../../finanzas/presentation/presupuestos_screen.dart';
import '../../nutricion/presentation/perfil_nutricion_screen.dart';
import '../../nutricion/presentation/peso_screen.dart';
import '../../nutricion/providers/nutricion_providers.dart';

/// Clave de SharedPreferences con el nombre que el usuario quiere ver.
const kNombrePerfil = 'perfil_nombre';

/// Nombre del perfil (solo en el teléfono). Vacío si no lo puso.
class NombrePerfilNotifier extends AsyncNotifier<String> {
  @override
  Future<String> build() async {
    final p = await SharedPreferences.getInstance();
    return p.getString(kNombrePerfil) ?? '';
  }

  Future<void> guardar(String nombre) async {
    final limpio = nombre.trim();
    final p = await SharedPreferences.getInstance();
    await p.setString(kNombrePerfil, limpio);
    state = AsyncData(limpio);
  }
}

final nombrePerfilProvider =
    AsyncNotifierProvider<NombrePerfilNotifier, String>(
      NombrePerfilNotifier.new,
    );

/// Más > Perfil (rediseño, fila 4, boceto "Sobre mí"): lo que Matix sabe
/// de ti, en tres bloques: tu día, tu cuerpo y tu plata. No guarda nada
/// nuevo salvo el nombre: cada fila abre la pantalla que ya existe para
/// editar ese dato. Las áreas ocultas no aparecen.
class PerfilScreen extends ConsumerWidget {
  const PerfilScreen({super.key});

  String _hora(int h, int m) => horaMatix(DateTime(2000, 1, 1, h, m));

  Future<void> _elegirHora(
    BuildContext context,
    WidgetRef ref, {
    required bool manana,
  }) async {
    final a = ref.read(avisosLocalesProvider);
    final elegida = await showTimePicker(
      context: context,
      initialTime: manana
          ? TimeOfDay(hour: a.mananaHora, minute: a.mananaMin)
          : TimeOfDay(hour: a.cierreHora, minute: a.cierreMin),
    );
    if (elegida == null) return;
    await ref
        .read(avisosLocalesProvider.notifier)
        .cambiar(
          manana
              ? a.copyWith(
                  manana: true,
                  mananaHora: elegida.hour,
                  mananaMin: elegida.minute,
                )
              : a.copyWith(
                  cierre: true,
                  cierreHora: elegida.hour,
                  cierreMin: elegida.minute,
                ),
        );
  }

  Future<void> _editarNombre(BuildContext context, WidgetRef ref) async {
    final ctrl = TextEditingController(
      text: ref.read(nombrePerfilProvider).valueOrNull ?? '',
    );
    final nuevo = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('¿Cómo te llamo?'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          textCapitalization: TextCapitalization.words,
          decoration: const InputDecoration(hintText: 'Tu nombre'),
          onSubmitted: (v) => Navigator.pop(ctx, v),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, ctrl.text),
            child: const Text('Guardar'),
          ),
        ],
      ),
    );
    ctrl.dispose();
    if (nuevo == null) return;
    await ref.read(nombrePerfilProvider.notifier).guardar(nuevo);
  }

  void _ir(BuildContext context, Widget pantalla) =>
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => pantalla));

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final nombre = ref.watch(nombrePerfilProvider).valueOrNull ?? '';
    final avisos = ref.watch(avisosLocalesProvider);
    // Horas de Sueño de hoy (día de Lima): una sola fuente con la pestaña
    // Sueño de Cuerpo.
    final suenoHoy = ref
        .watch(horarioSuenoProvider)
        .valueOrNull
        ?.dia(ahoraLima().weekday);
    final ocultas = ref.watch(areasOcultasProvider);
    final verNutricion = areaVisible(ocultas, AreaMatix.nutricion);
    final verFinanzas = areaVisible(ocultas, AreaMatix.finanzas);

    String? peso;
    String? kcal;
    String? agua;
    if (verNutricion) {
      final pesos = ref.watch(pesosProvider).valueOrNull;
      final metas = ref.watch(metasNutricionProvider).valueOrNull;
      if (pesos != null && pesos.isNotEmpty) {
        final kg = pesos.first.kg;
        peso =
            '${kg == kg.roundToDouble() ? kg.round() : kg.toStringAsFixed(1)} kg';
      }
      if (metas != null) {
        kcal = '${_miles(metas.kcal)} kcal';
        agua = '${_miles(metas.aguaMl)} ml';
      }
    }

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Sobre mí'),
            Text(
              'Lo que Matix sabe de ti',
              style: TextStyle(fontSize: 12, color: MatixColors.muted),
            ),
          ],
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: MatixColors.card,
              border: Border.all(color: MatixColors.hairline),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 24,
                  backgroundColor: AreaMatix.matix.bg,
                  child: Text(
                    nombre.isEmpty
                        ? '?'
                        : nombre.characters.first.toUpperCase(),
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                      color: AreaMatix.matix.fg,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        nombre.isEmpty ? 'Sin nombre' : nombre,
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w700,
                          color: MatixColors.text,
                        ),
                      ),
                      Text(
                        'Lima · hora de Perú',
                        style: TextStyle(
                          fontSize: 13,
                          color: MatixColors.muted,
                        ),
                      ),
                    ],
                  ),
                ),
                TextButton(
                  onPressed: () => _editarNombre(context, ref),
                  child: const Text('Editar'),
                ),
              ],
            ),
          ),
          const _Titulo('TU DÍA'),
          _Grupo([
            _Fila(
              etiqueta: 'Me despierto',
              valor: suenoHoy == null
                  ? 'Sin horario'
                  : horaAmPm(suenoHoy.despertar),
              onTap: () => _ir(context, const SuenoScreen()),
            ),
            _Fila(
              etiqueta: 'Me duermo',
              valor: suenoHoy == null ? 'Sin horario' : horaAmPm(suenoHoy.dormir),
              onTap: () => _ir(context, const SuenoScreen()),
            ),
            _Fila(
              etiqueta: 'Resumen de la mañana',
              valor: avisos.manana
                  ? _hora(avisos.mananaHora, avisos.mananaMin)
                  : 'Apagado',
              onTap: () => _elegirHora(context, ref, manana: true),
            ),
            _Fila(
              etiqueta: 'Cierre del día',
              valor: avisos.cierre
                  ? _hora(avisos.cierreHora, avisos.cierreMin)
                  : 'Apagado',
              onTap: () => _elegirHora(context, ref, manana: false),
            ),
          ]),
          if (verNutricion) ...[
            const _Titulo('TU CUERPO'),
            _Grupo([
              _Fila(
                etiqueta: 'Peso',
                valor: peso ?? 'Sin registrar',
                onTap: () => _ir(context, const PesoScreen()),
              ),
              _Fila(
                etiqueta: 'Meta de calorías',
                valor: kcal ?? 'Sin calcular',
                onTap: () => _ir(context, const PerfilNutricionScreen()),
              ),
              _Fila(
                etiqueta: 'Agua al día',
                valor: agua ?? 'Sin calcular',
                onTap: () => _ir(context, const PerfilNutricionScreen()),
              ),
            ]),
          ],
          if (verFinanzas) ...[
            const _Titulo('TU PLATA'),
            _Grupo([
              const _Fila(etiqueta: 'Moneda', valor: 'Soles (S/)'),
              _Fila(
                etiqueta: 'Cuentas',
                valor: 'Banco, Yape, efectivo',
                onTap: () => _ir(context, const CuentasScreen()),
              ),
              _Fila(
                etiqueta: 'Topes del mes',
                valor: 'Por categoría',
                onTap: () => _ir(context, const PresupuestosScreen()),
              ),
            ]),
          ],
          const SizedBox(height: 20),
          Text(
            'Todo esto vive solo en tu base de datos. Matix lo usa para '
            'ordenar tu día.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12, color: MatixColors.muted),
          ),
        ],
      ),
    );
  }

  static String _miles(int n) {
    final s = n.toString();
    if (s.length <= 3) return s;
    return '${s.substring(0, s.length - 3)} ${s.substring(s.length - 3)}';
  }
}

class _Titulo extends StatelessWidget {
  const _Titulo(this.texto);
  final String texto;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 22, 4, 8),
      child: Text(
        texto,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.8,
          color: MatixColors.muted,
        ),
      ),
    );
  }
}

class _Grupo extends StatelessWidget {
  const _Grupo(this.filas);
  final List<Widget> filas;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: MatixColors.card,
        border: Border.all(color: MatixColors.hairline),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        children: [
          for (var i = 0; i < filas.length; i++) ...[
            if (i > 0) Divider(height: 1, color: MatixColors.hairline),
            filas[i],
          ],
        ],
      ),
    );
  }
}

class _Fila extends StatelessWidget {
  const _Fila({required this.etiqueta, required this.valor, this.onTap});
  final String etiqueta;
  final String valor;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        child: Row(
          children: [
            Expanded(
              child: Text(
                etiqueta,
                style: TextStyle(fontSize: 15, color: MatixColors.text),
              ),
            ),
            Text(
              valor,
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: MatixColors.text,
              ),
            ),
            if (onTap != null) ...[
              const SizedBox(width: 6),
              Icon(Icons.chevron_right, size: 18, color: MatixColors.muted),
            ],
          ],
        ),
      ),
    );
  }
}
