import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../api/matix_client.dart';
import '../../../config.dart';
import '../../eventos/providers/eventos_providers.dart';
import '../providers/google_providers.dart';

/// Cada cuánto, como mucho, se sincroniza Google solo (al abrir la Agenda o
/// el Calendario, o al volver a la app).
const intervaloSyncAuto = Duration(minutes: 10);

/// Lógica pura: ¿toca sincronizar ahora? No, si Google no está conectado, si
/// ya se intentó hace poco en esta sesión o si el último sync es reciente.
bool debeSincronizarGoogle({
  required bool conectado,
  required DateTime ahora,
  DateTime? ultimoIntento,
  DateTime? ultimoSyncEn,
  Duration intervalo = intervaloSyncAuto,
}) {
  if (!conectado) return false;
  if (ultimoIntento != null && ahora.difference(ultimoIntento) < intervalo) {
    return false;
  }
  if (ultimoSyncEn != null && ahora.difference(ultimoSyncEn) < intervalo) {
    return false;
  }
  return true;
}

/// [reconectar]: Google revocó o venció el permiso (la función responde 409);
/// es el único fallo que se le muestra a Gian, porque solo él lo arregla.
enum EstadoSyncGoogle { quieto, sincronizando, listo, fallo, reconectar }

/// Estado tras un fallo del sync. Pura (testeable).
EstadoSyncGoogle estadoTrasFallo(Object e) =>
    e is MatixApiException && e.statusCode == 409
        ? EstadoSyncGoogle.reconectar
        : EstadoSyncGoogle.fallo;

/// Sync de Google automático y silencioso. La UI solo muestra un indicador
/// sutil mientras corre; si falla no molesta (el botón de Ajustes sigue ahí).
class SyncGoogleAuto extends Notifier<EstadoSyncGoogle> {
  DateTime? _ultimoIntento;

  @override
  EstadoSyncGoogle build() => EstadoSyncGoogle.quieto;

  Future<void> alAbrir({DateTime? ahora}) async {
    if (!MatixConfig.googleVisible) return;
    if (state == EstadoSyncGoogle.sincronizando) return;
    final t = ahora ?? DateTime.now();
    // Tras pedir reconectar se reintenta en cada vuelta a la app: así el aviso
    // se va apenas Gian reconecta en Ajustes.
    final pendienteReconectar = state == EstadoSyncGoogle.reconectar;
    if (pendienteReconectar) _ultimoIntento = null;
    if (_ultimoIntento != null &&
        t.difference(_ultimoIntento!) < intervaloSyncAuto) {
      return;
    }
    final repo = ref.read(googleRepositoryProvider);
    try {
      final s = await repo.status();
      if (!s.conectado) {
        // Desconectado (p. ej. desde Ajustes): nada que avisar.
        if (pendienteReconectar) state = EstadoSyncGoogle.quieto;
        return;
      }
      if (!pendienteReconectar &&
          !debeSincronizarGoogle(
        conectado: s.conectado,
        ahora: t,
        ultimoIntento: _ultimoIntento,
        ultimoSyncEn: s.ultimoSyncEn,
      )) {
        return;
      }
      _ultimoIntento = t;
      state = EstadoSyncGoogle.sincronizando;
      await repo.sincronizar();
      ref.invalidate(eventosProvider);
      ref.invalidate(googleStatusProvider);
      state = EstadoSyncGoogle.listo;
    } catch (e) {
      _ultimoIntento = t;
      state = estadoTrasFallo(e);
    }
  }
}

final syncGoogleAutoProvider =
    NotifierProvider<SyncGoogleAuto, EstadoSyncGoogle>(SyncGoogleAuto.new);
