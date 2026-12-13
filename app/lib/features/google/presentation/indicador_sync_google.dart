import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../screens/ajustes_screen.dart';
import '../../../theme/matix_colors.dart';
import '../application/sync_auto.dart';

/// Dispara el sync automático de Google al aparecer y al volver a la app, y
/// muestra una línea sutil solo mientras sincroniza, o si Google pide volver
/// a conectarlo (toca para ir a Ajustes). Si no hay nada que mostrar no
/// ocupa espacio.
class IndicadorSyncGoogle extends ConsumerStatefulWidget {
  const IndicadorSyncGoogle({super.key});

  @override
  ConsumerState<IndicadorSyncGoogle> createState() =>
      _IndicadorSyncGoogleState();
}

class _IndicadorSyncGoogleState extends ConsumerState<IndicadorSyncGoogle>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) => _sync());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s == AppLifecycleState.resumed) _sync();
  }

  void _sync() {
    if (!mounted) return;
    ref.read(syncGoogleAutoProvider.notifier).alAbrir();
  }

  @override
  Widget build(BuildContext context) {
    final estado = ref.watch(syncGoogleAutoProvider);
    if (estado == EstadoSyncGoogle.reconectar) {
      return Padding(
        padding: const EdgeInsets.only(top: 6),
        child: InkWell(
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute(builder: (_) => const AjustesScreen()),
          ),
          child: Row(
            children: [
              Icon(Icons.sync_problem, size: 14, color: MatixColors.muted),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Google pide que lo vuelvas a conectar. Toca para ir a Ajustes.',
                  style: TextStyle(fontSize: 12, color: MatixColors.muted),
                ),
              ),
            ],
          ),
        ),
      );
    }
    if (estado != EstadoSyncGoogle.sincronizando) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Row(
        children: [
          SizedBox(
            width: 12,
            height: 12,
            child: CircularProgressIndicator(
              strokeWidth: 1.5,
              color: MatixColors.muted,
            ),
          ),
          const SizedBox(width: 8),
          Text(
            'Sincronizando con Google',
            style: TextStyle(fontSize: 12, color: MatixColors.muted),
          ),
        ],
      ),
    );
  }
}
