import '../../../widgets/estados.dart';
import 'package:matix/core/comandos/fechas_es.dart' show ahoraLima;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../theme/matix_colors.dart';
import '../../../theme/matix_spacing.dart';
import '../../captura_camara/presentation/captura_camara_screen.dart';
import '../../../theme/area_colors.dart';
import '../domain/apunte.dart';
import '../domain/filtro_apuntes.dart';
import '../providers/apuntes_providers.dart';
import 'editor_apunte_screen.dart';
import '../../../config.dart';

class ApuntesListScreen extends ConsumerStatefulWidget {
  const ApuntesListScreen({super.key});
  @override
  ConsumerState<ApuntesListScreen> createState() => _ApuntesListScreenState();
}

class _ApuntesListScreenState extends ConsumerState<ApuntesListScreen> {
  String _texto = '';
  String? _etiqueta;

  void _nuevo() => Navigator.of(
    context,
  ).push(MaterialPageRoute(builder: (_) => const EditorApunteScreen()));

  @override
  Widget build(BuildContext context) {
    final apuntes = ref.watch(apuntesListProvider);
    final amarillo = AreaMatix.apuntes.fg;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Apuntes'),
        actions: [
          if (MatixConfig.cerebroActivo)
            IconButton(
              tooltip: 'Cámara inteligente',
              icon: const Icon(Icons.camera_alt_outlined),
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const CapturaCamaraScreen()),
              ),
            ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'nuevo-apunte',
        onPressed: _nuevo,
        backgroundColor: amarillo,
        foregroundColor: Colors.white,
        label: const Text('Nuevo apunte'),
      ),
      body: apuntes.when(
        loading: () =>
            Center(child: CircularProgressIndicator(color: MatixColors.accent)),
        error: (_, _) => EstadoError(
          texto: 'No pude cargar tus apuntes.',
          onReintentar: () => ref.invalidate(apuntesListProvider),
        ),
        data: (lista) {
          if (lista.isEmpty) {
            return EstadoVacio(
              texto: 'Aún no tienes apuntes.',
              ejemplo:
                  'Por ejemplo: toca el botón Matix y escribe '
                  '"idea: app de recetas".',
              accion: 'Crear apunte',
              onAccion: _nuevo,
            );
          }
          final tags = etiquetasDe(lista);
          final vistos = filtrarApuntes(
            lista,
            texto: _texto,
            etiqueta: _etiqueta,
          );
          return RefreshIndicator(
            color: MatixColors.accent,
            onRefresh: () async => ref.invalidate(apuntesListProvider),
            child: ListView(
              padding: EdgeInsets.fromLTRB(
                16,
                8,
                16,
                MatixLayout.scrollBottom(context) + 72,
              ),
              children: [
                TextField(
                  onChanged: (v) => setState(() => _texto = v),
                  decoration: InputDecoration(
                    hintText: 'Buscar en tus apuntes',
                    prefixIcon: const Icon(Icons.search),
                    isDense: true,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
                if (tags.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  SizedBox(
                    height: 36,
                    child: ListView(
                      scrollDirection: Axis.horizontal,
                      children: [
                        for (final t in [null, ...tags])
                          Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: ChoiceChip(
                              label: Text(t ?? 'Todos'),
                              selected: _etiqueta == t,
                              showCheckmark: false,
                              selectedColor: amarillo,
                              backgroundColor: AreaMatix.apuntes.bg,
                              labelStyle: TextStyle(
                                fontWeight: FontWeight.w600,
                                color: _etiqueta == t
                                    ? Colors.white
                                    : MatixColors.text,
                              ),
                              side: BorderSide.none,
                              onSelected: (_) => setState(() => _etiqueta = t),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 8),
                if (vistos.isEmpty)
                  Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(
                      'Nada coincide con tu búsqueda.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: MatixColors.muted),
                    ),
                  ),
                for (final a in vistos) _Card(apunte: a),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _Card extends StatelessWidget {
  const _Card({required this.apunte});
  final Apunte apunte;
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Material(
        color: MatixColors.card,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => EditorApunteScreen(apunteId: apunte.id),
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  apunte.titulo,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: MatixColors.text,
                  ),
                ),
                if (apunte.contenido.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text(
                    apunte.contenido,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13,
                      color: MatixColors.muted,
                      height: 1.4,
                    ),
                  ),
                ],
                const SizedBox(height: 8),
                Row(
                  children: [
                    Text(
                      DateFormat(
                        "d MMM yyyy",
                        'es',
                      ).format(ahoraLima(apunte.actualizadoEn)),
                      style: TextStyle(
                        fontSize: 11.5,
                        color: MatixColors.muted,
                      ),
                    ),
                    const Spacer(),
                    ...apunte.etiquetas
                        .take(3)
                        .map(
                          (t) => Padding(
                            padding: const EdgeInsets.only(left: 6),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 7,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: AreaMatix.apuntes.bg,
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                t,
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w600,
                                  color: AreaMatix.apuntes.fg,
                                ),
                              ),
                            ),
                          ),
                        ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
