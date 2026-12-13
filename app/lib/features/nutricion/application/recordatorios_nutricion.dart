import '../../../core/notif_id.dart';
import '../../../core/notificaciones_service.dart';
import '../domain/perfil.dart';

/// Recordatorios locales de Nutrición (opcionales, apagados por defecto):
/// avisos diarios fijos, hora de Lima. La repetición la hace el sistema, sin
/// servidor.
///
/// La lógica es pura ([planRecordatoriosNutricion]): dice qué avisos van y
/// cuáles se cancelan. Quien los programa es el servicio de notificaciones
/// (sesión NOTIFICACIONES); [canalRecordatoriosNutricion] es el canal
/// "Nutrición" que se le pidió para poder silenciarlos aparte.
const horasComidas = <({String titulo, int hora, int minuto})>[
  (titulo: '¿Ya desayunaste?', hora: 8, minuto: 30),
  (titulo: '¿Ya almorzaste?', hora: 13, minuto: 30),
  (titulo: '¿Ya cenaste?', hora: 20, minuto: 30),
];
const horasAgua = [10, 12, 15, 17, 19];

/// Id del canal Android pedido para estos avisos.
const canalRecordatoriosNutricion = 'matix_nutricion';

int idRecordatorioComida(int i) => notifIdDeNudge('nutricion-comida', i);
int idRecordatorioAgua(int i) => notifIdDeNudge('nutricion-agua', i);

/// Un aviso diario de Nutrición: si [activo], se programa; si no, se cancela.
class RecordatorioNutricion {
  const RecordatorioNutricion({
    required this.id,
    required this.titulo,
    required this.cuerpo,
    required this.hora,
    required this.minuto,
    required this.activo,
  });

  final int id;
  final String titulo;
  final String cuerpo;
  final int hora;
  final int minuto;
  final bool activo;
}

/// Todos los avisos posibles (3 de comida y 5 de agua) con su estado según
/// el perfil. Siempre devuelve los 8 para que apagar cancele los que había.
List<RecordatorioNutricion> planRecordatoriosNutricion(PerfilNutricion p) => [
  for (var i = 0; i < horasComidas.length; i++)
    RecordatorioNutricion(
      id: idRecordatorioComida(i),
      titulo: horasComidas[i].titulo,
      cuerpo:
          'Anótalo en Nutrición de un toque, o dile a Matix qué '
          'comiste.',
      hora: horasComidas[i].hora,
      minuto: horasComidas[i].minuto,
      activo: p.recordatorioComidas,
    ),
  for (var i = 0; i < horasAgua.length; i++)
    RecordatorioNutricion(
      id: idRecordatorioAgua(i),
      titulo: 'Toma un vaso de agua',
      cuerpo: 'Y súmalo en Nutrición tocando la tarjeta de agua.',
      hora: horasAgua[i],
      minuto: 0,
      activo: p.recordatorioAgua,
    ),
];

/// Aplica el plan con el servicio de notificaciones, en el canal Nutrición
/// (sin sonido, se puede silenciar aparte en Más > Notificaciones).
Future<void> aplicarRecordatoriosNutricion(
  NotificacionesService n,
  PerfilNutricion p,
) async {
  for (final r in planRecordatoriosNutricion(p)) {
    if (r.activo) {
      await n.programarDiaria(
        id: r.id,
        titulo: r.titulo,
        cuerpo: r.cuerpo,
        hora: r.hora,
        minuto: r.minuto,
        canal: CanalNotif.nutricion,
        payload: 'nutricion',
      );
    } else {
      await n.cancelar(r.id);
    }
  }
}
