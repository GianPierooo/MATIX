import 'dart:async';

import 'package:flutter/foundation.dart' show debugPrint, kIsWeb;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/notif_id.dart';
import '../../../core/notificaciones_service.dart';
import '../../finanzas/domain/metas.dart' show AvisoMeta;
import '../../finanzas/domain/planificacion.dart';
import '../../finanzas/providers/movimientos_providers.dart';

/// Claves de los avisos de tope ya mandados (SharedPreferences).
const kClaveTopesAvisados = 'matix.notif.topes_avisados';

/// Cuántas claves se recuerdan: de sobra para varios meses de topes.
const kTopesRecordados = 80;

/// Los avisos de [actuales] que todavía no se mandaron (cada clave una sola
/// vez: presupuesto + periodo + nivel). Pura.
List<AvisoTope> topesPorAvisar(
  List<AvisoTope> actuales,
  Iterable<String> yaAvisados,
) {
  final vistos = yaAvisados.toSet();
  return [
    for (final a in actuales)
      if (!vistos.contains(a.clave)) a,
  ];
}

/// Agrega [nuevas] a [previas] sin repetir y se queda con las últimas
/// [kTopesRecordados]. Pura.
List<String> recordarTopes(List<String> previas, Iterable<String> nuevas) {
  final todas = [...previas];
  for (final c in nuevas) {
    if (!todas.contains(c)) todas.add(c);
  }
  final sobra = todas.length - kTopesRecordados;
  return sobra > 0 ? todas.sublist(sobra) : todas;
}

/// Un aviso que se manda una sola vez por [clave].
typedef AvisoUnaVez = ({String clave, String titulo, String cuerpo});

/// Avisa, en el canal Finanzas, cuando un gasto te acerca (80 %) o te pasa
/// (100 %) de un tope. Una sola vez por clave. Escucha `avisosTopeProvider`,
/// que se recalcula al abrir la app y cada vez que cambian los movimientos.
/// Respeta el interruptor de Finanzas y las horas de silencio (espera a que
/// terminen).
class VigiaTopes {
  VigiaTopes(this._ref);
  final Ref _ref;
  bool _escuchando = false;
  Future<void> _cola = Future.value();

  void iniciar() {
    if (_escuchando || kIsWeb) return;
    _escuchando = true;
    _ref.listen<List<AvisoTope>>(avisosTopeProvider, (_, avisos) {
      // En fila: dos cambios seguidos no mandan el mismo aviso dos veces.
      _cola = _cola.then(
        (_) => _revisar([
          for (final a in avisos)
            (clave: a.clave, titulo: a.titulo, cuerpo: a.cuerpo),
        ]),
      );
    }, fireImmediately: true);
    // Metas de compra de Finanzas ("vas bien", "te atrasaste", "ya
    // juntaste", "se pasó la fecha"): mismo trato, una vez por clave.
    _ref.listen<List<AvisoMeta>>(avisosMetasProvider, (_, avisos) {
      _cola = _cola.then(
        (_) => _revisar([
          for (final a in avisos)
            (clave: a.clave, titulo: a.titulo, cuerpo: a.cuerpo),
        ]),
      );
    }, fireImmediately: true);
  }

  Future<void> _revisar(List<AvisoUnaVez> avisos) async {
    if (avisos.isEmpty) return;
    try {
      final sp = await SharedPreferences.getInstance();
      final previas = sp.getStringList(kClaveTopesAvisados) ?? const [];
      final ya = previas.toSet();
      final nuevos = [
        for (final a in avisos)
          if (!ya.contains(a.clave)) a,
      ];
      if (nuevos.isEmpty) return;
      final svc = _ref.read(notificacionesServiceProvider);
      for (final a in nuevos) {
        // Si Finanzas está apagado no suena, pero igual se marca: prenderlo
        // después no debe soltar avisos viejos.
        await svc.programar(
          id: notifIdDeNudge(a.clave, 0),
          titulo: a.titulo,
          cuerpo: a.cuerpo,
          cuando: DateTime.now().add(const Duration(seconds: 3)),
          payload: 'finanzas',
          canal: CanalNotif.finanzas,
        );
      }
      await sp.setStringList(
        kClaveTopesAvisados,
        recordarTopes(previas, nuevos.map((a) => a.clave)),
      );
    } catch (e) {
      debugPrint('Avisos de tope: no pude revisar ($e).');
    }
  }
}

final vigiaTopesProvider = Provider<VigiaTopes>((ref) => VigiaTopes(ref));
