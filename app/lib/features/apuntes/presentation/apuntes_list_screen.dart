import '../../../widgets/estados.dart';
import 'package:matix/core/comandos/fechas_es.dart' show ahoraLima;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../theme/matix_colors.dart';
import '../../../theme/matix_spacing.dart';
import '../../captura_camara/presentation/captura_camara_screen.dart';
import '../domain/apunte.dart';
import '../providers/apuntes_providers.dart';
import 'editor_apunte_screen.dart';
import '../../../config.dart';

class ApuntesListScreen extends ConsumerWidget {
  const ApuntesListScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final apuntes = ref.watch(apuntesListProvider);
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
          IconButton(
            tooltip: 'Nuevo apunte',
            icon: const Icon(Icons.add),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const EditorApunteScreen()),
            ),
          ),
        ],
      ),
      body: apuntes.when(
        loading: () =>
            Center(child: CircularProgressIndicator(color: MatixColors.accent)),
        error: (_, _) => EstadoError(
          texto: 'No pude cargar tus apuntes.',
          onReintentar: () => ref.invalidate(apuntesListProvider),
        ),
        data: (lista) => lista.isEmpty
            ? EstadoVacio(
                texto: 'Aún no tienes apuntes.',
                ejemplo:
                    'Por ejemplo: toca el botón Matix y escribe '
                    '"idea: app de recetas".',
                accion: 'Crear apunte',
                onAccion: () => Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const EditorApunteScreen()),
                ),
              )
            : RefreshIndicator(
                color: MatixColors.accent,
                onRefresh: () async => ref.invalidate(apuntesListProvider),
                child: ListView.builder(
                  padding: EdgeInsets.fromLTRB(
                    16,
                    8,
                    16,
                    MatixLayout.scrollBottom(context),
                  ),
                  itemCount: lista.length,
                  itemBuilder: (_, i) => _Card(apunte: lista[i]),
                ),
              ),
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
                                color: MatixColors.accent.withValues(
                                  alpha: 0.14,
                                ),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                '#$t',
                                style: TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w600,
                                  color: MatixColors.accent,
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
