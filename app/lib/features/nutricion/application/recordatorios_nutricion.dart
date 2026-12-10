import '../../../core/notif_id.dart';
import '../../../core/notificaciones_service.dart';
import '../domain/perfil.dart';

/// Recordatorios locales de Nutrición (fase N4): avisos diarios fijos, hora
/// de Lima. Se programan al guardar el perfil; la repetición la hace el
/// sistema, sin servidor.
const horasComidas = <({String titulo, int hora, int minuto})>[
  (titulo: '¿Ya desayunaste?', hora: 8, minuto: 30),
  (titulo: '¿Ya almorzaste?', hora: 13, minuto: 30),
  (titulo: '¿Ya cenaste?', hora: 20, minuto: 30),
];
const horasAgua = [10, 12, 15, 17, 19];

int idRecordatorioComida(int i) => notifIdDeNudge('nutricion-comida', i);
int idRecordatorioAgua(int i) => notifIdDeNudge('nutricion-agua', i);

Future<void> aplicarRecordatoriosNutricion(
  NotificacionesService n,
  PerfilNutricion p,
) async {
  for (var i = 0; i < horasComidas.length; i++) {
    final h = horasComidas[i];
    if (p.recordatorioComidas) {
      await n.programarDiaria(
        id: idRecordatorioComida(i),
        titulo: h.titulo,
        cuerpo:
            'Anótalo en Nutrición de un toque, o dile a Matix qué '
            'comiste.',
        hora: h.hora,
        minuto: h.minuto,
      );
    } else {
      await n.cancelar(idRecordatorioComida(i));
    }
  }
  for (var i = 0; i < horasAgua.length; i++) {
    if (p.recordatorioAgua) {
      await n.programarDiaria(
        id: idRecordatorioAgua(i),
        titulo: 'Toma un vaso de agua',
        cuerpo: 'Y súmalo en Nutrición con "1 vaso".',
        hora: horasAgua[i],
        minuto: 0,
      );
    } else {
      await n.cancelar(idRecordatorioAgua(i));
    }
  }
}
