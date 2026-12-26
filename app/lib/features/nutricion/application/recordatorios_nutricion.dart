import '../../../core/notif_id.dart';
import '../../../core/notificaciones_service.dart';
import '../../../core/comandos/fechas_es.dart' show ahoraLima;
import '../domain/perfil.dart';
import '../domain/registro.dart';

/// Recordatorios locales de Nutrición (opcionales, apagados por defecto):
/// avisos diarios fijos, hora de Lima. La repetición la hace el sistema, sin
/// servidor.
///
/// La lógica es pura ([planRecordatoriosNutricion]): dice qué avisos van y
/// cuáles se cancelan. Quien los programa es el servicio de notificaciones
/// (sesión NOTIFICACIONES); [canalRecordatoriosNutricion] es el canal
/// "Nutrición" que se le pidió para poder silenciarlos aparte.
const horasComidas = <({String titulo, int hora, int minuto, Comida comida})>[
  (titulo: '¿Ya desayunaste?', hora: 8, minuto: 30, comida: Comida.desayuno),
  (titulo: '¿Ya almorzaste?', hora: 13, minuto: 30, comida: Comida.almuerzo),
  (titulo: '¿Ya cenaste?', hora: 20, minuto: 30, comida: Comida.cena),
];

/// Clave de "ya lo hice" de cada aviso (ver `NotificacionesService.yaLoHice`):
/// si ya registraste el almuerzo, el "¿Ya almorzaste?" de hoy no suena.
String? claveComida(Comida c) =>
    c == Comida.snack ? null : 'nutricion-${c.valor}';
const claveAgua = 'nutricion-agua';

/// Cada comida con su texto (sin repetir y sin sonar a chat).
String cuerpoComida(Comida c) => switch (c) {
  Comida.desayuno => 'Anótalo en Nutrición, es un toque.',
  Comida.almuerzo => 'Si ya comiste, anótalo en Nutrición.',
  _ => 'Anota la cena y cierras el día de comidas.',
};
const clavePeso = 'nutricion-peso';

/// Después de tomar un vaso, el siguiente aviso de agua espera esto.
const kPausaAgua = Duration(minutes: 90);

/// ¿[dia] es hoy en Lima? Solo lo de hoy apaga los avisos de hoy.
bool esHoyLima(DateTime dia, [DateTime? ahora]) {
  final h = ahoraLima(ahora);
  return dia.year == h.year && dia.month == h.month && dia.day == h.day;
}

/// Registraste [c] el [dia]: si es hoy, ese aviso de comida ya no suena hoy.
Future<void> avisarComidaHecha(
  NotificacionesService n,
  Comida c,
  DateTime dia,
) async {
  final k = claveComida(c);
  if (k == null || !esHoyLima(dia)) return;
  try {
    await n.yaLoHice(k);
  } catch (_) {}
}

/// Tomaste un vaso hoy: el próximo aviso de agua espera [kPausaAgua].
Future<void> avisarAguaHecha(NotificacionesService n, DateTime dia) async {
  if (!esHoyLima(dia)) return;
  try {
    await n.yaLoHice(claveAgua, hasta: DateTime.now().add(kPausaAgua));
  } catch (_) {}
}

/// Te pesaste: el recordatorio semanal no vuelve hasta la otra semana.
Future<void> avisarPesoHecho(NotificacionesService n) async {
  try {
    await n.yaLoHice(
      clavePeso,
      hasta: DateTime.now().add(const Duration(days: 6)),
    );
  } catch (_) {}
}

/// Recordatorio semanal de pesarte (lunes 7:30, Lima). Lo enciende
/// Más > Notificaciones (Nutrición > Pesarme).
final int idRecordatorioPeso = notifIdDeNudge('nutricion-peso', 0);

Future<void> aplicarRecordatorioPeso(
  NotificacionesService n, {
  required bool activo,
}) async {
  if (!activo) {
    await n.cancelar(idRecordatorioPeso);
    return;
  }
  await n.programarSemanal(
    id: idRecordatorioPeso,
    titulo: 'Hoy toca pesarte',
    cuerpo:
        'En ayunas, antes del desayuno. Anótalo en Nutrición y ajusto tu meta.',
    diaSemana: DateTime.monday,
    hora: 7,
    minuto: 30,
    payload: 'nutricion:peso',
    canal: CanalNotif.nutricion,
    clave: clavePeso,
  );
}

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
    this.clave,
  });

  final String? clave;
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
      cuerpo: cuerpoComida(horasComidas[i].comida),
      hora: horasComidas[i].hora,
      minuto: horasComidas[i].minuto,
      activo: p.recordatorioComidas,
      clave: claveComida(horasComidas[i].comida),
    ),
  for (var i = 0; i < horasAgua.length; i++)
    RecordatorioNutricion(
      id: idRecordatorioAgua(i),
      titulo: 'Toma un vaso de agua',
      cuerpo: 'Y súmalo en Nutrición tocando la tarjeta de agua.',
      hora: horasAgua[i],
      minuto: 0,
      activo: p.recordatorioAgua,
      clave: claveAgua,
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
        payload: r.clave == claveAgua ? 'nutricion:agua' : 'nutricion',
        clave: r.clave,
      );
    } else {
      await n.cancelar(r.id);
    }
  }
}
