import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/notif_id.dart';
import '../../core/notificaciones_service.dart';

/// Avisos fijos del día que el teléfono programa solo, sin servidor
/// (Más > Avisos): el resumen de la mañana y el cierre del día. Cada uno con
/// su interruptor y su hora (hora de Lima). Al tocarlos abren su pantalla
/// (payload `manana` / `cierre_dia`).
class AvisosLocales {
  const AvisosLocales({
    this.manana = true,
    this.mananaHora = 7,
    this.mananaMin = 0,
    this.cierre = true,
    this.cierreHora = 22,
    this.cierreMin = 0,
    this.semana = true,
  });

  final bool manana;
  final int mananaHora;
  final int mananaMin;
  final bool cierre;
  final int cierreHora;
  final int cierreMin;

  /// Tu semana: el domingo a las 7 p. m.
  final bool semana;

  AvisosLocales copyWith({
    bool? manana,
    int? mananaHora,
    int? mananaMin,
    bool? cierre,
    int? cierreHora,
    int? cierreMin,
    bool? semana,
  }) => AvisosLocales(
    manana: manana ?? this.manana,
    mananaHora: mananaHora ?? this.mananaHora,
    mananaMin: mananaMin ?? this.mananaMin,
    cierre: cierre ?? this.cierre,
    cierreHora: cierreHora ?? this.cierreHora,
    cierreMin: cierreMin ?? this.cierreMin,
    semana: semana ?? this.semana,
  );
}

String horaAviso(int h, int m) => '$h:${m.toString().padLeft(2, '0')}';

const _k = 'matix.avisos_locales';
final int idAvisoManana = notifIdDeNudge('rediseno-manana', 0);
final int idAvisoCierre = notifIdDeNudge('rediseno-cierre', 0);
final int idAvisoSemana = notifIdDeNudge('rediseno-semana', 0);

class AvisosLocalesNotifier extends Notifier<AvisosLocales> {
  @override
  AvisosLocales build() {
    _cargar();
    return const AvisosLocales();
  }

  Future<void> _cargar() async {
    try {
      final p = await SharedPreferences.getInstance();
      final l = p.getStringList(_k);
      // 6 campos (antes de Tu semana) o 7.
      if (l == null || (l.length != 6 && l.length != 7)) return;
      state = AvisosLocales(
        manana: l[0] == '1',
        mananaHora: int.parse(l[1]),
        mananaMin: int.parse(l[2]),
        cierre: l[3] == '1',
        cierreHora: int.parse(l[4]),
        cierreMin: int.parse(l[5]),
        semana: l.length < 7 || l[6] == '1',
      );
    } catch (_) {
      // Sin preferencias: quedan los de fábrica.
    }
  }

  Future<void> cambiar(AvisosLocales nuevo) async {
    state = nuevo;
    try {
      final p = await SharedPreferences.getInstance();
      await p.setStringList(_k, [
        nuevo.manana ? '1' : '0',
        '${nuevo.mananaHora}',
        '${nuevo.mananaMin}',
        nuevo.cierre ? '1' : '0',
        '${nuevo.cierreHora}',
        '${nuevo.cierreMin}',
        nuevo.semana ? '1' : '0',
      ]);
    } catch (_) {
      // Si no se puede guardar, vale hasta cerrar la app.
    }
    await aplicar();
  }

  /// Al abrir la app: lee lo guardado y deja los avisos programados.
  Future<void> iniciar() async {
    await _cargar();
    await aplicar();
  }

  /// Programa o cancela los dos avisos según la configuración.
  Future<void> aplicar() async {
    final n = ref.read(notificacionesServiceProvider);
    final c = state;
    try {
      if (c.manana) {
        await n.programarDiaria(
          id: idAvisoManana,
          titulo: 'Buenos días',
          cuerpo: 'Tu resumen de hoy está listo. Ábrelo y empieza el día.',
          hora: c.mananaHora,
          minuto: c.mananaMin,
          payload: 'manana',
        );
      } else {
        await n.cancelar(idAvisoManana);
      }
      if (c.cierre) {
        await n.programarDiaria(
          id: idAvisoCierre,
          titulo: 'Hora de cerrar el día',
          cuerpo: 'Tres cosas que sí hiciste y lo primero de mañana.',
          hora: c.cierreHora,
          minuto: c.cierreMin,
          payload: 'cierre_dia',
        );
      } else {
        await n.cancelar(idAvisoCierre);
      }
      if (c.semana) {
        await n.programarSemanal(
          id: idAvisoSemana,
          titulo: 'Tu semana',
          cuerpo: 'Mira cómo te fue y elige el foco de la próxima.',
          diaSemana: DateTime.sunday,
          hora: 19,
          minuto: 0,
          payload: 'semana',
        );
      } else {
        await n.cancelar(idAvisoSemana);
      }
    } catch (_) {
      // Sin permiso de notificaciones: se reintenta la próxima vez.
    }
  }
}

final avisosLocalesProvider =
    NotifierProvider<AvisosLocalesNotifier, AvisosLocales>(
      AvisosLocalesNotifier.new,
    );
