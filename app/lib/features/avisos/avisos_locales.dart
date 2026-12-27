import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/notificaciones/plan_avisos.dart'
    show idCierreDia, idResumenManana, idTuSemana;
import '../../core/notificaciones/preferencias_notif.dart';
import 'application/aprender_avisos_app.dart' show vigiaAprenderAvisosProvider;
import 'application/sincronizador_avisos.dart';
import 'application/vigia_topes.dart';

export '../../core/notificaciones/preferencias_notif.dart'
    show PreferenciasNotif, HoraDia, horaAviso;

/// Preferencias de notificaciones (Más > Notificaciones). Se mantiene el
/// nombre `AvisosLocales` porque lo usan varias pantallas.
typedef AvisosLocales = PreferenciasNotif;

/// Ids de los avisos fijos (los reusa el sincronizador).
final int idAvisoManana = idResumenManana(0);
final int idAvisoCierre = idCierreDia;
final int idAvisoSemana = idTuSemana;

class AvisosLocalesNotifier extends Notifier<PreferenciasNotif> {
  @override
  PreferenciasNotif build() {
    _cargar();
    return const PreferenciasNotif();
  }

  Future<void> _cargar() async {
    try {
      final p = await SharedPreferences.getInstance();
      state = PreferenciasNotif.deLista(p.getStringList(kClavePrefsNotif));
    } catch (_) {
      // Sin preferencias: quedan las de fábrica.
    }
  }

  Future<void> cambiar(PreferenciasNotif nuevo) async {
    state = nuevo;
    try {
      final p = await SharedPreferences.getInstance();
      await p.setStringList(kClavePrefsNotif, nuevo.aLista());
    } catch (_) {
      // Si no se puede guardar, vale hasta cerrar la app.
    }
    await aplicar();
  }

  /// Al abrir la app: lee lo guardado, empieza a escuchar tareas y eventos
  /// y deja todo programado.
  Future<void> iniciar() async {
    await _cargar();
    final s = ref.read(sincronizadorAvisosProvider);
    s.iniciar();
    ref.read(vigiaTopesProvider).iniciar();
    // Antes de armar los avisos: lo que respondiste pasa a la memoria común.
    await ref.read(vigiaAprenderAvisosProvider).iniciar();
    await aplicar();
  }

  /// Rehace los avisos con las preferencias de ahora.
  Future<void> aplicar() async {
    try {
      await ref.read(sincronizadorAvisosProvider).sincronizar();
    } catch (_) {
      // Sin permiso o sin plugin: se reintenta la próxima vez.
    }
  }
}

final avisosLocalesProvider =
    NotifierProvider<AvisosLocalesNotifier, PreferenciasNotif>(
      AvisosLocalesNotifier.new,
    );
