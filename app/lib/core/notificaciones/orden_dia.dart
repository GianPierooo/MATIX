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

/// Un bloque de la agenda en que no conviene que suene lo de siempre. En
/// uno de trabajo (oficina, turno) lo Normal espera a que termine; en uno
/// [estricto] (iglesia, misa, velorio) nada suena salvo lo Urgente.
typedef FranjaOcupado = ({DateTime inicio, DateTime fin, bool estricto});

FranjaOcupado? bloqueDe(DateTime t, List<FranjaOcupado> bloques) {
  for (final f in bloques) {
    if (!t.isBefore(f.inicio) && t.isBefore(f.fin)) return f;
  }
  return null;
}

/// ¿Lo puso él (tarea, evento, pago o deuda con su fecha)? Lo demás es
/// automático (resumen, cierre, agua, comidas, metas, entreno, rutina).
bool esDeUsuario(SolicitudAviso s) {
  final p = s.payload ?? '';
  return s.prioridad ||
      s.canal == CanalNotif.pagos ||
      p.startsWith('tarea:') ||
      p.startsWith('evento:');
}

/// Cuánto antes de entrar a la oficina sale un pago que vence ese día.
const kAntesDeSalir = Duration(minutes: 60);

/// Lo que cae en un bloque ocupado:
/// - Un pago Urgente (vence ese día) sale antes de salir de casa (una hora
///   antes del bloque, no antes de despertar): así no se vence. Si ya no se
///   puede, al terminar.
/// - Lo Normal (y en un bloque estricto también lo Importante automático)
///   espera a que termine.
/// - En un bloque estricto, lo Importante que pusiste tú entra callado.
/// Devuelve la lista ordenada.
List<SolicitudAviso> esperarOcupado(
  List<SolicitudAviso> ordenados,
  List<FranjaOcupado> ocupado, {
  List<FranjaSueno> sueno = const [],
  DateTime? ahora,
}) {
  if (ocupado.isEmpty) return ordenados;
  SolicitudAviso mover(SolicitudAviso s) {
    final f = bloqueDe(s.cuando, ocupado);
    if (f == null || s.prioridad || s.canal == CanalNotif.sueno) return s;
    if (s.canal == CanalNotif.pagos && s.nivel == NivelAviso.urgente) {
      var t = f.inicio.subtract(kAntesDeSalir);
      final dormido = franjaDe(t, sueno);
      if (dormido != null) t = dormido.fin;
      final ok = (ahora == null || t.isAfter(ahora)) && t.isBefore(f.inicio);
      return s.copyWith(cuando: ok ? t : f.fin);
    }
    if (s.nivel == NivelAviso.urgente) return s;
    // Lo de plata que no vence ese día, al terminar.
    if (s.canal == CanalNotif.pagos) return s.copyWith(cuando: f.fin);
    if (s.nivel == NivelAviso.normal && s.canal != CanalNotif.resumen) {
      return s.copyWith(cuando: f.fin);
    }
    if (f.estricto) {
      return esDeUsuario(s) || s.canal == CanalNotif.resumen
          ? s.copyWith(callado: true)
          : s.copyWith(cuando: f.fin);
    }
    return s;
  }

  return [for (final s in ordenados) mover(s)]
    ..sort((a, b) => a.cuando.compareTo(b.cuando));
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
      // Solo se junta lo de la misma clase (agua con comidas, metas con
      // metas): cosas distintas no hacen una frase.
      if (usados.contains(k) || !juntable(o) || o.canal != s.canal) continue;
      racimo.add(o);
      usados.add(k);
    }
    // El mismo aviso dos veces (agua de las 10 y de las 12 esperando a la
    // 1 pm) cuenta una.
    final vistos = <String>{};
    final unicos = [
      for (final r in racimo)
        if (vistos.add(r.clave ?? r.titulo)) r,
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
    cuerpo: conPunto(enumerar(partesJuntas(titulos))),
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
List<SolicitudAviso> topeNormal(
  List<SolicitudAviso> ordenados, {
  List<SolicitudAviso> pasados = const [],
  DateTime? ahora,
}) {
  final cuenta = <DateTime, int>{};
  // Lo que ya sonó hoy (lo programó una pasada anterior) también cuenta.
  if (ahora != null) {
    final hoy = _diaLima(ahora);
    cuenta[hoy] = _deHoy(
      pasados,
      ahora,
    ).where((s) => s.grupo != kGrupoInsiste && cuentaParaTope(s)).length;
  }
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

/// Bloques de la agenda con inicio y fin: de trabajo (oficina, trabajo,
/// chamba, turno, jornada) y de recogimiento (iglesia, misa, culto, velorio),
/// estos estrictos.
List<FranjaOcupado> franjasOcupado(List<OcurrenciaAviso> eventos) => [
  for (final o in eventos)
    if (!o.todoElDia &&
        o.fin != null &&
        (esTrabajo(o.titulo) || esRecogimiento(o.titulo)))
      (inicio: o.inicio, fin: o.fin!, estricto: esRecogimiento(o.titulo)),
];

final _trabajo = RegExp(
  r'\b(oficina|trabajo|chamba|turno|jornada)\b',
  caseSensitive: false,
);

final _recogimiento = RegExp(
  r'\b(iglesia|misa|culto|velorio|funeral|entierro)\b',
  caseSensitive: false,
);

/// ¿El título es de un bloque de trabajo?
bool esTrabajo(String titulo) => _trabajo.hasMatch(titulo);

/// ¿El título es de un bloque en que nada debe sonar?
bool esRecogimiento(String titulo) => _recogimiento.hasMatch(titulo);

// ─── La noche en dos avisos ────────────────────────────────────────────────

final _reUnaHora = RegExp(r'^En una hora a dormir');
final _reHoraCama = RegExp(r'a las (.+?) toca cama');

/// La noche a la que pertenece [t] (las 0:30 cuentan como la noche de antes).
DateTime nocheDe(DateTime t) => _diaLima(t.subtract(const Duration(hours: 6)));

/// El cierre del día va dentro de "En una hora a dormir" (la rutina de
/// Sueño): de noche quedan dos avisos, ese y "Hora de ir a la cama".
/// - Si esa noche ya no hay rutina pero sí la hay la siguiente, ya tocaste
///   "Me voy a dormir": el cierre no sale.
/// - Si la rutina está apagada, el cierre sale solo, como siempre.
/// - Si ya cerraste el día, el sincronizador no pide el cierre y la rutina
///   queda como es.
/// Clave del cierre del día: si ya lo cerraste, `hechos[kClaveCierre]`.
const kClaveCierre = 'cierre-dia';

/// [cerradoHasta]: si ya cerraste el día, "En una hora a dormir" de esa
/// noche entra callado (Hora de ir a la cama sigue sonando).
List<SolicitudAviso> fundirNoche(
  List<SolicitudAviso> l, {
  DateTime? cerradoHasta,
}) {
  if (cerradoHasta != null) {
    l = [
      for (final s in l)
        if (s.canal == CanalNotif.sueno &&
            _reUnaHora.hasMatch(s.titulo) &&
            s.cuando.isBefore(cerradoHasta))
          s.copyWith(callado: true)
        else
          s,
    ];
  }
  final rutinas = <DateTime, SolicitudAviso>{
    for (final s in l)
      if (s.canal == CanalNotif.sueno && _reUnaHora.hasMatch(s.titulo))
        nocheDe(s.cuando): s,
  };
  if (rutinas.isEmpty) return l;
  final ultima = rutinas.keys.reduce((a, b) => a.isAfter(b) ? a : b);
  final cierres = <DateTime, SolicitudAviso>{
    for (final s in l)
      if (s.payload == kPayloadCierre) nocheDe(s.cuando): s,
  };
  return [
    for (final s in l)
      if (s.payload == kPayloadCierre) ...[
        if (!rutinas.containsKey(nocheDe(s.cuando)) &&
            nocheDe(s.cuando).isAfter(ultima))
          s,
      ] else if (s.canal == CanalNotif.sueno &&
          _reUnaHora.hasMatch(s.titulo) &&
          cierres[nocheDe(s.cuando)] != null)
        cierreEnRutina(s, cierres[nocheDe(s.cuando)]!)
      else
        s,
  ];
}

/// "En una hora a dormir" con el cierre del día adentro. Tocarlo abre el
/// cierre; el id sigue siendo el de Sueño (si lo cancela, se va).
SolicitudAviso cierreEnRutina(SolicitudAviso rutina, SolicitudAviso cierre) {
  final h = _reHoraCama.firstMatch(rutina.cuerpo)?.group(1);
  return rutina.copyWith(
    titulo: 'En una hora a dormir: cierra el día',
    cuerpo: h == null ? cierre.cuerpo : '${cierre.cuerpo} A las $h, a la cama.',
    payload: kPayloadCierre,
  );
}

// ─── El desayuno según tu hora de despertar ────────────────────────────────

/// Clave del aviso del desayuno (Nutrición).
const kClaveDesayuno = 'nutricion-desayuno';

/// El desayuno se avisa esto después de despertar.
const kDesayunoTrasDespertar = Duration(minutes: 45);

/// Pesarte (en ayunas, antes del desayuno) se avisa esto después de despertar.
const kClavePeso = 'nutricion-peso';
const kPesoTrasDespertar = Duration(minutes: 10);

/// "¿Ya desayunaste?" sale [kDesayunoTrasDespertar] después de tu hora de
/// despertar de ese día (si Sueño la sabe), no a una hora fija que te agarra
/// en camino.
List<SolicitudAviso> desayunoAlDespertar(
  List<SolicitudAviso> l,
  List<FranjaSueno> sueno, {
  DateTime? ahora,
}) {
  if (sueno.isEmpty) return l;
  final movidos = [
    for (final s in l)
      if (s.clave != kClaveDesayuno && s.clave != kClavePeso)
        s
      else if (_alDespertar(s, sueno, ahora) case final d?)
        d,
  ];
  // El día de pesarte, ese es el que suena: el desayuno entra callado.
  final diasPeso = {
    for (final s in movidos)
      if (s.clave == kClavePeso) _diaLima(s.cuando),
  };
  return [
    for (final s in movidos)
      if (s.clave == kClaveDesayuno && diasPeso.contains(_diaLima(s.cuando)))
        s.copyWith(callado: true)
      else
        s,
  ]..sort((a, b) => a.cuando.compareTo(b.cuando));
}

/// El desayuno de ese día a su hora nueva; null si esa hora ya pasó (ya
/// sonó: lo programó la pasada de antes).
SolicitudAviso? _alDespertar(
  SolicitudAviso s,
  List<FranjaSueno> sueno,
  DateTime? ahora,
) {
  final dia = _diaLima(s.cuando);
  for (final f in sueno) {
    if (_diaLima(f.fin) != dia) continue;
    final t = f.fin.add(
      s.clave == kClavePeso ? kPesoTrasDespertar : kDesayunoTrasDespertar,
    );
    if (ahora != null && !t.isAfter(ahora)) return null;
    return s.copyWith(cuando: t);
  }
  return s;
}

// ─── Agua: pocas veces y sin repetir el texto ──────────────────────────────

/// Clave del aviso de agua (Nutrición).
const kClaveAgua = 'nutricion-agua';

/// Avisos de agua por día, como mucho. Si ya llegaste a tu meta, ninguno
/// (el sincronizador lo marca hecho hasta el fin del día).
const kAguaMaxDia = 3;

/// Ya anotaste agua hoy (marca del sincronizador hasta el fin del día):
/// solo entonces el segundo vaso dice "Vas bien".
const kClaveAguaAnotada = 'nutricion-agua-anotada';

const _textosAgua = [
  ('Toma un vaso de agua', 'Y súmalo en Nutrición de un toque.'),
  ('Otro vaso de agua', 'Si ya tomaste, anótalo en Nutrición.'),
  ('El último vaso de agua del día', 'Anótalo y quedas al día.'),
];
const _aguaVasBien = ('Otro vaso de agua', 'Vas bien. Anótalo en Nutrición.');

/// Deja [kAguaMaxDia] avisos de agua por día (repartidos: el primero, el
/// del medio y el último) y a cada uno le da su texto.
List<SolicitudAviso> aguaMedida(
  List<SolicitudAviso> ordenados, {
  DateTime? anotadaHasta,
}) {
  final porDia = <DateTime, List<SolicitudAviso>>{};
  for (final s in ordenados) {
    if (s.clave == kClaveAgua) (porDia[_diaLima(s.cuando)] ??= []).add(s);
  }
  if (porDia.isEmpty) return ordenados;
  final quedan = <int, (String, String)>{};
  for (final del in porDia.values) {
    final idx = del.length <= kAguaMaxDia
        ? [for (var i = 0; i < del.length; i++) i]
        : [0, del.length ~/ 2, del.length - 1];
    for (var k = 0; k < idx.length; k++) {
      final s = del[idx[k]];
      final anoto = anotadaHasta != null && s.cuando.isBefore(anotadaHasta);
      final texto = k == idx.length - 1 && idx.length > 1
          ? _textosAgua[2]
          : k >= 1 && anoto
          ? _aguaVasBien
          : _textosAgua[k.clamp(0, 1)];
      quedan[del[idx[k]].id] = texto;
    }
  }
  return [
    for (final s in ordenados)
      if (s.clave != kClaveAgua)
        s
      else if (quedan[s.id] case final t?)
        s.copyWith(titulo: t.$1, cuerpo: t.$2),
  ];
}

// ─── Nunca dos timbres a la vez ─────────────────────────────────────────────

/// Dos avisos a menos de esto suenan "a la vez".
const kVentanaChoque = Duration(minutes: 15);

/// Urgente pesa más que Importante y este más que Normal (el índice va al
/// revés); a igual nivel, lo tuyo pesa más.
int _peso(SolicitudAviso s) =>
    (NivelAviso.values.length - s.nivel.index) * 10 + (esDeUsuario(s) ? 5 : 0);

/// ¿[a] le gana a [b] para sonar? Más peso; a igual peso, el mejor rango
/// (la rutina y el resumen antes que el agua).
bool _gana(SolicitudAviso a, SolicitudAviso b) {
  final p = _peso(a) - _peso(b);
  if (p != 0) return p > 0;
  return _rangoSonoro(a) < _rangoSonoro(b);
}

/// Si varios caen dentro de [kVentanaChoque], suena uno: lo Urgente (todo lo
/// Urgente suena) o, si no hay, el de más nivel (lo tuyo antes que lo
/// automático). Los demás entran callados. Recibe y devuelve la lista
/// ordenada.
List<SolicitudAviso> noChocar(List<SolicitudAviso> ordenados) {
  final fuera = [...ordenados];
  var i = 0;
  while (i < fuera.length) {
    var j = i + 1;
    while (j < fuera.length &&
        fuera[j].cuando.difference(fuera[i].cuando) <= kVentanaChoque) {
      j++;
    }
    if (j - i > 1) {
      final grupo = [for (var k = i; k < j; k++) k];
      final sonoros = grupo.where((k) => !fuera[k].callado).toList();
      final urgentes = sonoros
          .where((k) => fuera[k].nivel == NivelAviso.urgente)
          .toSet();
      final suena = urgentes.isNotEmpty
          ? urgentes
          : {
              if (sonoros.isNotEmpty)
                sonoros.reduce((a, b) => _gana(fuera[b], fuera[a]) ? b : a),
            };
      for (final k in grupo) {
        if (!suena.contains(k) && fuera[k].nivel != NivelAviso.urgente) {
          fuera[k] = fuera[k].copyWith(callado: true);
        }
      }
    }
    i = j;
  }
  return fuera;
}

// ─── Máximo de avisos automáticos que suenan al día ─────────────────────────

/// De lo automático (sin contar lo que pusiste tú), cuántos suenan al día.
const kMaxSuenanDia = 6;

/// Orden para quedarse sonando: más nivel primero; a igual nivel, la rutina
/// de la noche y el resumen (los que ordenan el día) antes que lo demás.
int _rangoSonoro(SolicitudAviso s) =>
    s.nivel.index * 10 +
    (s.canal == CanalNotif.sueno
        ? 0
        : s.canal == CanalNotif.resumen || s.clave == kClavePeso
        ? 1
        : 2);

/// Deja sonar como mucho [kMaxSuenanDia] avisos automáticos por día de Lima
/// (ver [_rangoSonoro]; a igual rango, los primeros). Los demás entran
/// callados: están en la barra y en la bandeja, sin sonar. Lo Urgente
/// siempre suena. [yaSonaron]: los automáticos que ya sonaron hoy (los
/// programó una pasada anterior), para no pasarse al replanear.
List<SolicitudAviso> topeSonoros(
  List<SolicitudAviso> ordenados, {
  int yaSonaron = 0,
  DateTime? ahora,
}) {
  final porDia = <DateTime, List<int>>{};
  for (var i = 0; i < ordenados.length; i++) {
    final s = ordenados[i];
    if (s.callado ||
        esDeUsuario(s) ||
        s.nivel == NivelAviso.urgente ||
        s.grupo == kGrupoInsiste) {
      continue;
    }
    (porDia[_diaLima(s.cuando)] ??= []).add(i);
  }
  final hoy = ahora == null ? null : _diaLima(ahora);
  final callar = <int>{};
  for (final e in porDia.entries) {
    final idx = e.value;
    final usados = e.key == hoy ? yaSonaron : 0;
    final cupo = (kMaxSuenanDia - usados).clamp(0, kMaxSuenanDia);
    if (idx.length <= cupo) continue;
    final orden = [...idx]
      ..sort((a, b) {
        final n = _rangoSonoro(ordenados[a]) - _rangoSonoro(ordenados[b]);
        return n != 0 ? n : a.compareTo(b);
      });
    callar.addAll(orden.skip(cupo));
  }
  if (callar.isEmpty) return ordenados;
  return [
    for (var i = 0; i < ordenados.length; i++)
      callar.contains(i) ? ordenados[i].copyWith(callado: true) : ordenados[i],
  ];
}

// ─── Lo que decidiste sobre avisos que no atendías ──────────────────────────

/// Qué tipo de aviso es, para aprender de él ('nutricion-agua', 'metas'…).
String tipoAviso(SolicitudAviso s) => s.clave ?? s.canal.id;

/// ¿De este aviso se puede aprender (y ofrecer bajarlo)? Solo lo Normal
/// automático: nunca tareas, pagos, deudas, eventos, Sueño ni la alarma.
bool aprendible(SolicitudAviso s) =>
    s.nivel == NivelAviso.normal &&
    !esDeUsuario(s) &&
    s.canal != CanalNotif.sueno &&
    s.canal != CanalNotif.recordatorios &&
    s.grupo != kGrupoInsiste;

/// Lo que respondiste a "¿Bajo este aviso?": entra callado, o a otra hora.
class AjusteAprendido {
  const AjusteAprendido({this.callado = false, this.minutos = 0});

  /// Entra a la barra sin sonar.
  final bool callado;

  /// Se corre esto (puede ser negativo).
  final int minutos;

  Map<String, dynamic> toJson() => {'q': callado, 'm': minutos};

  static AjusteAprendido deJson(Map<String, dynamic> j) => AjusteAprendido(
    callado: (j['q'] as bool?) ?? false,
    minutos: (j['m'] as num?)?.toInt() ?? 0,
  );
}

/// Aplica a cada aviso [aprendible] lo que decidiste sobre su tipo.
List<SolicitudAviso> aplicarAprendido(
  List<SolicitudAviso> ordenados,
  Map<String, AjusteAprendido> aprendido, {
  DateTime? ahora,
}) {
  if (aprendido.isEmpty) return ordenados;
  return [
    for (final s in ordenados)
      if (!aprendible(s) || aprendido[tipoAviso(s)] == null)
        s
      else
        _ajustar(s, aprendido[tipoAviso(s)]!, ahora),
  ]..sort((a, b) => a.cuando.compareTo(b.cuando));
}

SolicitudAviso _ajustar(SolicitudAviso s, AjusteAprendido a, DateTime? ahora) {
  final t = s.cuando.add(Duration(minutes: a.minutos));
  final vale = ahora == null || t.isAfter(ahora);
  return s.copyWith(
    cuando: vale ? t : s.cuando,
    callado: a.callado || s.callado,
  );
}

// ─── La lista de pasadas: espaciar y proponer una salida ───────────────────

/// Payload del aviso que propone qué hacer con las pasadas (abre Matix y
/// pide confirmar).
const kPayloadSalidaVencidas = 'vencidas_salida';

/// Prefijo de la clave del aviso de pasadas: lleva la firma de la lista.
const kClaveVencidas = 'vencidas:';

/// Días entre un aviso de la misma lista y el siguiente, si no la tocas: la
/// 2.ª vez a los 2 días, la 3.ª (con la salida) a los 4 más; después, nada
/// hasta que la lista cambie.
const kEsperaVencidas = [2, 4];

/// La lista que sale y cuántas veces seguidas salió igual sin que la tocaras.
class RachaVencidas {
  const RachaVencidas({
    required this.firma,
    required this.veces,
    required this.ultimo,
  });
  final String firma;
  final int veces;

  /// Día (Lima, a medianoche UTC) en que salió por última vez.
  final DateTime ultimo;

  Map<String, dynamic> toJson() => {
    'f': firma,
    'v': veces,
    'u': ultimo.toIso8601String(),
  };

  static RachaVencidas deJson(Map<String, dynamic> j) => RachaVencidas(
    firma: j['f'] as String,
    veces: (j['v'] as num).toInt(),
    ultimo: DateTime.parse(j['u'] as String),
  );
}

/// La firma de una lista de pasadas (la misma lista, la misma firma).
String firmaVencidas(Iterable<String> ids) => (ids.toList()..sort()).join(',');

enum TurnoVencidas { normal, salida, no }

/// ¿Qué toca el [dia] con la lista [firma]? Una lista nueva (o que tocaste)
/// sale normal; la misma sin tocar, espaciada; a la tercera, la salida.
TurnoVencidas turnoVencidas(String firma, RachaVencidas? r, DateTime dia) {
  if (r == null || r.firma != firma || r.veces <= 0) {
    return TurnoVencidas.normal;
  }
  final d = _diaLima(dia);
  if (!d.isAfter(r.ultimo)) return TurnoVencidas.normal; // el mismo día
  if (r.veces > kEsperaVencidas.length) return TurnoVencidas.no;
  final espera = kEsperaVencidas[r.veces - 1];
  if (d.difference(r.ultimo).inDays < espera) return TurnoVencidas.no;
  return r.veces == kEsperaVencidas.length
      ? TurnoVencidas.salida
      : TurnoVencidas.normal;
}

/// La racha después de que salió un aviso de pasadas el [dia].
RachaVencidas rachaSiguiente(
  RachaVencidas? r,
  String firma,
  DateTime dia, {
  bool tocado = false,
  bool salida = false,
}) {
  final d = _diaLima(dia);
  if (tocado) return RachaVencidas(firma: firma, veces: 0, ultimo: d);
  if (salida) {
    return RachaVencidas(
      firma: firma,
      veces: kEsperaVencidas.length + 1,
      ultimo: d,
    );
  }
  if (r == null || r.firma != firma) {
    return RachaVencidas(firma: firma, veces: 1, ultimo: d);
  }
  if (!d.isAfter(r.ultimo)) return r;
  return RachaVencidas(firma: firma, veces: r.veces + 1, ultimo: d);
}

/// El próximo sábado después de [dia] (Lima, a medianoche UTC).
DateTime proximoSabado(DateTime dia) {
  var d = _diaLima(dia).add(const Duration(days: 1));
  while (d.weekday != DateTime.saturday) {
    d = d.add(const Duration(days: 1));
  }
  return d;
}

/// "¿Suelto estas 5 tareas o las paso al sábado?": nada cambia sin que
/// confirmes en Matix.
(String, String) textoSalidaVencidas(List<String> titulos) {
  final n = titulos.length;
  final titulo = n == 1
      ? '¿Suelto ${titulos.single} o la paso al sábado?'
      : '¿Suelto estas $n tareas o las paso al sábado?';
  return (
    titulo,
    n == 1
        ? 'Lleva días igual. Toca y eliges; nada cambia sin que confirmes.'
        : 'Llevan días igual: ${enumerar(titulos)}. Toca y eliges; nada '
              'cambia sin que confirmes.',
  );
}

/// Lo entregado que sonó hoy (Lima) hasta [ahora].
Iterable<SolicitudAviso> _deHoy(List<SolicitudAviso> pasados, DateTime ahora) {
  final hoy = _diaLima(ahora);
  return pasados.where(
    (s) => !s.cuando.isAfter(ahora) && _diaLima(s.cuando) == hoy,
  );
}

/// De lo ya entregado, cuántos automáticos sonaron hoy (Lima) hasta [ahora].
int sonaronHoy(List<SolicitudAviso> entregados, DateTime ahora) =>
    _deHoy(entregados, ahora)
        .where(
          (s) =>
              !s.callado &&
              !esDeUsuario(s) &&
              s.nivel != NivelAviso.urgente &&
              s.grupo != kGrupoInsiste,
        )
        .length;

/// Los títulos de lo que va junto, para leerse como una frase: "Hoy toca:
/// X" pierde los dos puntos, "Hoy toca" no se repite ("Hoy toca Fuerza y
/// Leer 20 min") y lo de en medio va con minúscula ("…, toma un vaso de agua
/// y ¿ya almorzaste?"). Las siglas y nombres en mayúsculas no se tocan.
/// Con [minusculas] en false (nombres de tareas) no se toca la mayúscula.
List<String> partesJuntas(List<String> titulos, {bool minusculas = true}) {
  const hoyToca = 'Hoy toca ';
  var vioHoyToca = false;
  final fuera = <String>[];
  for (var i = 0; i < titulos.length; i++) {
    var t = titulos[i].replaceFirst(RegExp(r'^Hoy toca:\s*'), hoyToca);
    if (t.startsWith(hoyToca)) {
      if (vioHoyToca) {
        fuera.add(t.substring(hoyToca.length));
        continue;
      }
      vioHoyToca = true;
    }
    if (i > 0 && minusculas) t = _minusculaInicial(t);
    fuera.add(t);
  }
  return fuera;
}

String _minusculaInicial(String t) {
  final abre = t.startsWith('¿') || t.startsWith('¡') ? 1 : 0;
  if (t.length < abre + 2) return t;
  final a = t[abre];
  final b = t[abre + 1];
  // "DNI", "S/": se quedan. Solo "Toma" → "toma".
  if (b.toLowerCase() != b || b.toUpperCase() == b) return t;
  return t.substring(0, abre) + a.toLowerCase() + t.substring(abre + 1);
}
