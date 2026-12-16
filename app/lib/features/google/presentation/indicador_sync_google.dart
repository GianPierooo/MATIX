import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../screens/ajustes_screen.dart';
import '../../../theme/matix_colors.dart';
import '../application/empuje_google.dart';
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
    ref.read(empujeGoogleProvider.notifier).reintentarSiHayPendiente();
    ref.read(syncGoogleAutoProvider.notifier).alAbrir();
  }

  @override
  Widget build(BuildContext context) {
    final sync = ref.watch(syncGoogleAutoProvider);
    final empuje = ref.watch(empujeGoogleProvider);
    final aviso = avisoGoogle(sync, empuje);
    if (aviso == null) return const SizedBox.shrink();
    final fila = Row(
      children: [
        if (aviso.girando)
          SizedBox(
            width: 12,
            height: 12,
            child: CircularProgressIndicator(
              strokeWidth: 1.5,
              color: MatixColors.muted,
            ),
          )
        else
          Icon(Icons.sync_problem, size: 14, color: MatixColors.muted),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            aviso.texto,
            style: TextStyle(fontSize: 12, color: MatixColors.muted),
          ),
        ),
      ],
    );
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: aviso.aAjustes
          ? InkWell(
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const AjustesScreen()),
              ),
              child: fila,
            )
          : fila,
    );
  }
}

/// Qué línea mostrar (o ninguna). Pura. Lo que pide a Gian hacer algo
/// (reconectar) gana a lo que solo informa.
({String texto, bool girando, bool aAjustes})? avisoGoogle(
  EstadoSyncGoogle sync,
  EstadoEmpuje empuje,
) {
  if (sync == EstadoSyncGoogle.reconectar ||
      empuje == EstadoEmpuje.reconectar) {
    return (
      texto: 'Google pide que lo vuelvas a conectar. Toca para ir a Ajustes.',
      girando: false,
      aAjustes: true,
    );
  }
  if (empuje == EstadoEmpuje.soloLectura) {
    return (
      texto: 'Google está conectado solo para leer: reconéctalo en Ajustes '
          'para que tus cambios lleguen a tu calendario.',
      girando: false,
      aAjustes: true,
    );
  }
  if (empuje == EstadoEmpuje.pendiente) {
    return (
      texto: 'Guardado en Matix. Lo subo a Google apenas vuelva la conexión.',
      girando: false,
      aAjustes: false,
    );
  }
  if (sync == EstadoSyncGoogle.sincronizando) {
    return (texto: 'Sincronizando con Google', girando: true, aAjustes: false);
  }
  return null;
}
