/// Las piezas de verdad del Modo cama: el dictado del teléfono, su voz, el
/// asistente de siempre, Sueño y el cierre del día. Nada nuevo: se reusan.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:permission_handler/permission_handler.dart';

import '../../../core/comandos/fechas_es.dart' show ahoraLima;
import '../../../core/markdown_plano.dart';
import '../../../core/sonido/sonido_matix.dart';
import '../../cierre/providers/cierres_providers.dart';
import '../../matix/data/dictado_nativo_service.dart';
import '../../matix/data/tts_service.dart';
import '../../matix/domain/mensaje.dart';
import '../../matix/providers/matix_chat_providers.dart';
import '../../sueno/application/acciones_sueno.dart';
import '../data/lo_aprendido_cama.dart';
import 'conversacion_cama.dart';

class OidoDictado implements OidoCama {
  OidoDictado([DictadoNativoService? d]) : _d = d ?? DictadoNativoService();

  final DictadoNativoService _d;

  Future<bool> _sinPermiso() async {
    try {
      final s = await Permission.microphone.status;
      return s.isPermanentlyDenied || s.isRestricted;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<Oido> escuchar(Duration limite) async {
    if (await _sinPermiso()) return const OidoSinPermiso();
    if (!await _d.disponible()) {
      try {
        final s = await Permission.microphone.status;
        if (!s.isGranted) return const OidoSinPermiso();
      } catch (_) {}
      return const OidoError();
    }
    // Cierra solo al callarse; [limite] es el tope.
    return OidoTexto(await _d.escuchar(limite: limite));
  }

  @override
  Future<void> cancelar() => _d.cancelarSesion();
}

class VozTelefono implements VozCama {
  VozTelefono([VozDispositivo? v]) : _v = v ?? VozDispositivoFlutterTts();

  final VozDispositivo _v;
  bool _listo = false;

  @override
  Future<void> decir(String texto) async {
    if (!_listo) _listo = await _v.preparar();
    await _v.hablarYEsperar(limpiarMarkdown(texto));
  }

  @override
  Future<void> detener() => _v.detener();
}

/// Pasa la frase al chat de siempre y trae lo que contestó.
Future<RespuestaCama> preguntarAlChat(Ref ref, String dicho) async {
  final n = ref.read(chatMatixProvider.notifier);
  final antes = ref.read(chatMatixProvider).mensajes.length;
  await n.enviar(dicho);
  final s = ref.read(chatMatixProvider);
  if (s.sinRed) return const RespuestaCama('', sinRed: true);
  if (s.errorUltimoEnvio != null) return const RespuestaCama('', error: true);
  final nuevos = s.mensajes.skip(antes);
  final suyo = nuevos.lastWhere(
    (m) => m.rol == RolMensaje.matix,
    orElse: () => Mensaje(
      rol: RolMensaje.matix,
      contenido: '',
      enviadoEn: DateTime.now(),
    ),
  );
  final texto = limpiarMarkdown(suyo.contenido).trim();
  return RespuestaCama(
    texto,
    esperaRespuesta: s.opcionesUltimoTurno != null || texto.contains('¿'),
  );
}

/// Mientras el micrófono está abierto, el ambiente se calla (lo oiría) y
/// vuelve al cerrarse: se le avisa al motor de sonido de APP.
class OidoQueCallaAmbiente implements OidoCama {
  OidoQueCallaAmbiente(this._oido, this._avisar);

  final OidoCama _oido;
  final Future<void> Function(EstadoVoz) _avisar;

  Future<void> _aviso(EstadoVoz v) async {
    try {
      await _avisar(v);
    } catch (_) {}
  }

  @override
  Future<Oido> escuchar(Duration limite) async {
    await _aviso(EstadoVoz.dictando);
    try {
      return await _oido.escuchar(limite);
    } finally {
      await _aviso(EstadoVoz.libre);
    }
  }

  @override
  Future<void> cancelar() async {
    await _oido.cancelar();
    await _aviso(EstadoVoz.libre);
  }
}

PuertosCama puertosDeVerdad(Ref ref) => PuertosCama(
  oido: OidoQueCallaAmbiente(
    OidoDictado(),
    (v) => ref.read(sonidoMatixProvider).cambiarVoz(v),
  ),
  voz: VozTelefono(),
  preguntar: (d) => preguntarAlChat(ref, d),
  meVoyADormir: () => ref.read(accionesSuenoProvider).meVoyADormir(),
  guardarCierre: (cosas, nota) async {
    final p = ahoraLima();
    await ref
        .read(cierresRepoProvider)
        .guardar(
          fecha: DateTime(p.year, p.month, p.day),
          items: cosas,
          notaExtra: nota,
        );
    ref.invalidate(cierresListProvider);
  },
  anotar: (d) => ref.read(loAprendidoCamaProvider.notifier).anotar(d),
);

/// Se puede cambiar en las pruebas.
final puertosCamaProvider = Provider<PuertosCama>(puertosDeVerdad);

/// Una conversación por cada vez que se abre el Modo cama.
final conversacionCamaProvider = Provider.autoDispose<ConversacionCama>((ref) {
  final c = ConversacionCama(ref.watch(puertosCamaProvider));
  ref.onDispose(c.cerrar);
  return c;
});
