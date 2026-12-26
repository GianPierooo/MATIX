/// Menos avisos y mejores: lo que [materializar] hace con lo único (no
/// repetido por el sistema) antes de entregarlo. PURO.
///
/// 1. En la oficina (o lo que tenga tu agenda como trabajo), lo Normal espera
///    a que termines.
/// 2. Lo que cae cerca (30 min) y no es Urgente va en un solo aviso: "3 cosas
///    para esta tarde". Lo Urgente nunca se junta.
/// 3. Un tope al día para lo Normal. Lo Urgente y lo Importante no cuentan.
/// 4. Insistencia: solo lo Urgente sin atender vuelve a avisar, una vez, a
///    los [kInsistencia]. Lo demás no persigue.
library;

import '../comandos/fechas_es.dart' show ahoraLima, limaAInstante;
import '../notif_id.dart';
import 'plan_avisos.dart';

/// Cuánto se mira para juntar avisos cercanos.
const kVentanaJuntar = Duration(minutes: 30);

/// Avisos Normales (o grupos) por día de Lima.
const kTopeNormalDia = 4;

/// Cuándo vuelve a avisar lo Urgente que no atendiste.
const kInsistencia = Duration(minutes: 12);

/// Grupo de los avisos de insistencia (la bandeja no los muestra aparte).
const kGrupoInsiste = 'insiste';

/// Lo repetido por el sistema (agua, comidas) se programa día por día estos
/// días (hoy y 3 más), para poder juntarlo, topearlo y hacerlo esperar en la
/// oficina. Si no abres la app en 3 días, sigue sonando; después se calla
/// hasta que la abras.
const kDiasExpandir = 4;

DateTime _diaLima(DateTime t) {
  final p = ahoraLima(t);
  return DateTime.utc(p.year, p.month, p.day);
}

/// Id de la vez [dia] (0 = hoy) de un aviso repetido.
int idRepetidoDia(int id, int dia) => notifIdDeNudge('rep-$id', dia);

/// Id del aviso de insistencia de [id].
int idInsistencia(int id) => notifIdDeNudge('insiste-$id', 0);

/// Los repetidos (no de prioridad) como avisos sueltos, uno por cada vez de
/// los próximos [kDiasExpandir] días. Respeta lo ya hecho ([hechos]).
List<SolicitudAviso> expandirRepetidos(
  List<SolicitudAviso> repetidos,
  DateTime ahora, {
  Map<String, DateTime> hechos = const {},
}) {
  final fuera = <SolicitudAviso>[];
  final hoy = _diaLima(ahora);
  for (final s in repetidos) {
    final base = ahoraLima(s.cuando);
    final hecho = s.clave == null ? null : hechos[s.clave];
    for (var i = 0; i < kDiasExpandir; i++) {
      final d = hoy.add(Duration(days: i));
      if (s.repite == RepiteAviso.semanal && d.weekday != base.weekday) {
        continue;
      }
      final t = limaAInstante(
        DateTime.utc(d.year, d.month, d.day, base.hour, base.minute),
      );
      if (!t.isAfter(ahora)) continue;
      if (hecho != null && t.isBefore(hecho)) continue;
      fuera.add(
        SolicitudAviso(
          id: idRepetidoDia(s.id, i),
          canal: s.canal,
          titulo: s.titulo,
          cuerpo: s.cuerpo,
          cuando: t,
          payload: s.payload,
          acciones: s.acciones,
          grupo: s.grupo,
          politica: s.politica,
          exacto: s.exacto,
          clave: s.clave,
          lineas: s.lineas,
          nivel: s.nivel,
        ),
      );
    }
  }
  return fuera;
}

bool _esperaOficina(SolicitudAviso s) =>
    !s.prioridad &&
    s.nivel == NivelAviso.normal &&
    s.canal != CanalNotif.sueno &&
    s.canal != CanalNotif.resumen;

/// Lo Normal que cae en un bloque [ocupado] (oficina, trabajo) sale al
/// terminar el bloque. Devuelve la lista ordenada.
List<SolicitudAviso> esperarOcupado(
  List<SolicitudAviso> ordenados,
  List<FranjaSueno> ocupado,
) {
  if (ocupado.isEmpty) return ordenados;
  final fuera = [
    for (final s in ordenados)
      if (_esperaOficina(s) && franjaDe(s.cuando, ocupado) != null)
        s.copyWith(cuando: franjaDe(s.cuando, ocupado)!.fin)
      else
        s,
  ]..sort((a, b) => a.cuando.compareTo(b.cuando));
  return fuera;
}

/// ¿Puede ir junto con otros? Solo lo Normal automático (agua, comidas,
/// metas, entreno): lo Urgente nunca se junta, lo Importante sale a su hora
/// con sus botones y lo que tú pusiste a una hora (tareas, pagos) no se
/// adelanta.
bool juntable(SolicitudAviso s) =>
    cuentaParaTope(s) && s.grupo != kGrupoInsiste;

/// ¿Cuenta para el tope de lo Normal? Solo lo automático (agua, comidas,
/// metas, entreno, finanzas): lo que tú pusiste a una hora (recordatorios,
/// pagos) sale siempre.
bool cuentaParaTope(SolicitudAviso s) =>
    s.nivel == NivelAviso.normal &&
    !s.prioridad &&
    s.canal != CanalNotif.sueno &&
    s.canal != CanalNotif.resumen &&
    s.canal != CanalNotif.recordatorios &&
    s.canal != CanalNotif.pagos;

String _momento(DateTime t) {
  final h = ahoraLima(t).hour;
  if (h < 12) return 'esta mañana';
  if (h < 19) return 'esta tarde';
  return 'esta noche';
}

/// Junta lo [juntable] que cae dentro de [kVentanaJuntar] del primero de
/// cada racimo: un solo aviso a la hora del primero ("3 cosas para esta
/// tarde"), con la lista. Recibe y devuelve la lista ordenada por hora.
List<SolicitudAviso> juntarCercanos(List<SolicitudAviso> ordenados) {
  final fuera = <SolicitudAviso>[];
  final usados = <int>{};
  for (var i = 0; i < ordenados.length; i++) {
    if (usados.contains(i)) continue;
    final s = ordenados[i];
    if (!juntable(s)) {
      fuera.add(s);
      continue;
    }
    final racimo = [s];
    for (var k = i + 1; k < ordenados.length; k++) {
      final o = ordenados[k];
      if (o.cuando.difference(s.cuando) > kVentanaJuntar) break;
      if (usados.contains(k) || !juntable(o)) continue;
      racimo.add(o);
      usados.add(k);
    }
    // El mismo aviso dos veces (agua de las 10 y de las 12 esperando a la
    // 1 pm) cuenta una.
    final vistos = <String>{};
    final unicos = [
      for (final r in racimo)
        if (vistos.add(r.titulo)) r,
    ];
    fuera.add(unicos.length == 1 ? s : avisoJunto(unicos));
  }
  return fuera;
}

/// Un aviso con todo el [racimo] (cosas cercanas de distinto tipo).
SolicitudAviso avisoJunto(List<SolicitudAviso> racimo) {
  final primero = racimo.first;
  final n = racimo.length;
  final nivel = racimo.map((s) => s.nivel).reduce((a, b) => a.max(b));
  final titulos = [for (final s in racimo) s.titulo];
  final privado = racimo.any(
    (s) => s.tituloPublico != null || s.cuerpoPublico != null,
  );
  return SolicitudAviso(
    id: racimo.map((s) => s.id).reduce((a, b) => a < b ? a : b),
    canal: racimo.any((s) => s.canal == CanalNotif.recordatorios)
        ? CanalNotif.recordatorios
        : primero.canal,
    titulo: '$n cosas para ${_momento(primero.cuando)}',
    cuerpo: conPunto(enumerar(titulos)),
    cuando: primero.cuando,
    payload: 'hoy',
    grupo: primero.grupo,
    politica: PoliticaSilencio.respetar,
    exacto: racimo.any((s) => s.exacto),
    lineas: [for (final s in racimo) '${s.titulo}: ${s.cuerpo}'],
    nivel: nivel,
    cuerpoPublico: privado
        ? conPunto(
            enumerar([for (final s in racimo) s.tituloPublico ?? s.titulo]),
          )
        : null,
  );
}

/// Deja como mucho [kTopeNormalDia] avisos Normales automáticos por día de
/// Lima (los primeros; ver [cuentaParaTope]).
List<SolicitudAviso> topeNormal(List<SolicitudAviso> ordenados) {
  final cuenta = <DateTime, int>{};
  return [
    for (final s in ordenados)
      if (!cuentaParaTope(s))
        s
      else if ((cuenta[_diaLima(s.cuando)] =
              (cuenta[_diaLima(s.cuando)] ?? 0) + 1) <=
          kTopeNormalDia)
        s,
  ];
}

/// Suma, a cada aviso Urgente, uno que vuelve a avisar a los
/// [kInsistencia] si no lo atendiste (se cancela al tocarlo o usar un
/// botón). No si cae mientras duermes. Devuelve la lista ordenada.
List<SolicitudAviso> conInsistencia(
  List<SolicitudAviso> ordenados, {
  List<FranjaSueno> sueno = const [],
}) {
  final extra = <SolicitudAviso>[
    for (final s in ordenados)
      if (s.nivel == NivelAviso.urgente &&
          !s.prioridad &&
          s.repite == RepiteAviso.ninguna &&
          s.grupo != kGrupoInsiste &&
          franjaDe(s.cuando.add(kInsistencia), sueno) == null)
        SolicitudAviso(
          id: idInsistencia(s.id),
          canal: s.canal,
          titulo: s.titulo,
          cuerpo: 'Sigue pendiente. ${s.cuerpo}',
          cuando: s.cuando.add(kInsistencia),
          payload: s.payload,
          acciones: s.acciones,
          grupo: kGrupoInsiste,
          politica: PoliticaSilencio.respetar,
          exacto: s.exacto,
          lineas: s.lineas,
          nivel: s.nivel,
          tituloPublico: s.tituloPublico,
          cuerpoPublico: s.cuerpoPublico == null
              ? null
              : 'Sigue pendiente. ${s.cuerpoPublico}',
        ),
  ];
  if (extra.isEmpty) return ordenados;
  return [...ordenados, ...extra]..sort((a, b) => a.cuando.compareTo(b.cuando));
}

/// Bloques de trabajo de la agenda (oficina, trabajo, chamba, turno) con
/// hora de inicio y fin.
List<FranjaSueno> franjasOcupado(List<OcurrenciaAviso> eventos) => [
  for (final o in eventos)
    if (!o.todoElDia && o.fin != null && esTrabajo(o.titulo))
      (inicio: o.inicio, fin: o.fin!),
];

final _trabajo = RegExp(
  r'\b(oficina|trabajo|chamba|turno|jornada)\b',
  caseSensitive: false,
);

/// ¿El título es de un bloque de trabajo?
bool esTrabajo(String titulo) => _trabajo.hasMatch(titulo);
