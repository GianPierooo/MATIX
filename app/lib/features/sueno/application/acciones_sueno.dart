/// Lo que hace Sueño fuera de la pantalla: programar la alarma y la rutina de
/// la noche, y registrar los botones "Me voy a dormir" / "Ya estoy despierto"
/// (también los que se tocaron con la app cerrada).
library;

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/notif_id.dart';
import '../../../core/notificaciones/plan_avisos.dart'
    show AccionesAviso, CanalNotif, FranjaSueno;
import '../../../core/notificaciones_service.dart';
import '../../avisos/application/sincronizador_avisos.dart';
import '../../avisos/domain/sueno_meta.dart' show nocheConMeta;
import '../data/salud_nativa.dart';
import '../data/sueno_rapido_nativo.dart';
import '../domain/horario_sueno.dart';
import '../domain/registro_sueno.dart';
import '../domain/completar_noche.dart';
import '../domain/estimar_dormido.dart';
import '../domain/rutina_sueno.dart';
import '../domain/salud_sueno.dart';
import '../domain/ajuste_sueno.dart' show AjusteSueno;
import '../providers/sueno_providers.dart';
import 'recuperar_sueno.dart' show ajusteSuenoProvider;

/// Ids fijos de la rutina: 2 avisos por noche, para las próximas 2 noches.
int idRutina(int noche, int aviso) =>
    notifIdDeNudge('sueno-rutina', noche * 2 + aviso);

/// Payload que abre la pestaña Sueño.
const payloadSueno = 'sueno';

/// Deja la alarma y la rutina al día con el horario (al abrir la app, al
/// volver y al cambiar el horario). No lanza.
Future<void> sincronizarSueno(Ref ref) async {
  try {
    final h = await ref.read(horarioSuenoProvider.future);
    final prefs = await ref.read(prefsSuenoProvider.future);
    final ahora = DateTime.now();
    final nativa = ref.read(alarmaNativaProvider);
    if (prefs.alarma) {
      await nativa.programar(
        h.proximasAlarmas(ahora, n: 7),
        titulo: 'Ya tienes que levantarte',
        posponerMax: prefs.posponerMax,
        posponerMin: kPosponer.inMinutes,
        reto: prefs.reto,
        comprobar: prefs.comprobar,
        comprobarMin: kComprobarDePie.inMinutes,
        suave: prefs.suave,
      );
    } else {
      await nativa.cancelar();
    }
    await _programarRutina(ref, h, prefs.rutina, ahora);
    // Silencio mientras duermes (NOTIFICACIONES): las próximas noches.
    await ref
        .read(sincronizadorAvisosProvider)
        .actualizarSueno(franjasSilencio(h, ahora));
  } catch (e) {
    debugPrint('Sueño: no pude sincronizar ($e).');
  }
}

Future<void> _programarRutina(
  Ref ref,
  HorarioSueno h,
  bool activa,
  DateTime ahora,
) async {
  final n = ref.read(notificacionesServiceProvider);
  for (var i = 0; i < kNochesRutina * 2; i++) {
    await n.cancelar(idRutina(i ~/ 2, i % 2));
  }
  final prefs = await SharedPreferences.getInstance();
  if (!activa) {
    await prefs.remove(kRutinaNoches);
    await ref.read(alarmaNativaProvider).rutina(const {});
    return;
  }
  // Ya marcó "Me voy a dormir" esa noche (widget, panel, atajo, Siri): sus
  // avisos sobran aunque al volver a la app se reprograme todo.
  final yaDurmio = prefs.getString(kMarcoDormir);
  // El plan gradual (si hay): la rutina de esa noche va según su meta.
  AjusteSueno? plan;
  try {
    plan = await ref.read(ajusteSuenoProvider.future);
  } catch (_) {}
  final noches = nochesDeRutina(h, plan, ahora);
  final dias = <DateTime>[];
  final ids = <String, List<int>>{};
  for (var k = 0; k < noches.length; k++) {
    final noche = noches[k];
    dias.add(noche.diaLima);
    ids[diaIso(noche.diaLima)] = [idRutina(k, 0), idRutina(k, 1)];
    final avisos = diaIso(noche.diaLima) == yaDurmio
        ? const <AvisoRutina>[]
        : rutinaNoche(noche, ahora);
    for (final a in avisos) {
      await n.programar(
        id: idRutina(k, a.conBoton ? 1 : 0),
        titulo: a.titulo,
        cuerpo: a.cuerpo,
        cuando: a.cuando,
        exacto: true,
        payload: payloadSueno,
        canal: CanalNotif.sueno,
        acciones: a.conBoton ? AccionesAviso.dormir : AccionesAviso.ninguna,
      );
    }
  }
  await prefs.setString(kRutinaNoches, escribirNochesRutina(dias));
  await ref.read(alarmaNativaProvider).rutina(ids);
}

/// Las [n] noches de la rutina desde [ahora], la del plan gradual con la
/// hora de su meta (`nocheConMeta`). Si ya pasó la hora guardada pero no la
/// meta (10:15 pm con meta 11:30 pm), esa noche sigue siendo la primera: su
/// "Hora de ir a la cama" todavía no sonó. Puro.
List<NocheProgramada> nochesDeRutina(
  HorarioSueno h,
  AjusteSueno? plan,
  DateTime ahora, {
  int n = kNochesRutina,
}) {
  var noche = h.proximaHoraDeDormir(ahora);
  final enCurso = nocheConMeta(h.proximaNoche(ahora), plan);
  if (enCurso.inicio.isAfter(ahora) &&
      enCurso.diaLima.isBefore(noche.diaLima)) {
    noche = enCurso;
  }
  final out = <NocheProgramada>[];
  for (var k = 0; k < n; k++) {
    out.add(nocheConMeta(noche, plan));
    noche = h.nocheDe(noche.diaLima.add(const Duration(days: 1)));
  }
  return out;
}

/// Cuántas noches adelante se programa la rutina: si no abre la app en unos
/// días, igual le llega "Hora de ir a la cama". Son 2 avisos por noche (8 en
/// total), dentro del tope de iPhone ([kTopeIos]), que deja primero los más
/// cercanos. El plan gradual fija la meta de esta noche; las siguientes van
/// con la hora guardada (más temprano que la meta) hasta que la app abra y
/// recalcule.
const kNochesRutina = 4;

/// Noches de la rutina programada (`escribirNochesRutina`).
const kRutinaNoches = 'sueno_rutina_noches';

/// La última noche en que marcó "Me voy a dormir" ("yyyy-MM-dd").
const kMarcoDormir = 'sueno_marco_dormir';

/// Silencia los avisos de rutina de [dia] SIN red: se anota la noche y se
/// cancelan sus ids. Corre antes de guardar en Supabase para que un toque sin
/// internet (o desde el segundo plano del widget) igual apague los avisos; y
/// `sincronizarSueno` no los vuelve a programar al abrir la app. No lanza.
Future<void> silenciarRutinaDe(Ref ref, DateTime dia) async {
  List<int>? ks;
  try {
    final p = await SharedPreferences.getInstance();
    await p.setString(kMarcoDormir, diaIso(dia));
    ks = nochesRutinaDe(p.getString(kRutinaNoches), dia);
  } catch (e) {
    debugPrint('Sueño: no pude anotar la noche local ($e).');
  }
  try {
    if (ks == null) {
      // Rutina de una versión anterior (sin noches guardadas): la de esta
      // noche es la 0 si su hora de dormir cae en [dia].
      final h = await ref.read(horarioSuenoProvider.future);
      ks = h.proximaHoraDeDormir(DateTime.now()).diaLima == dia ? [0] : [];
    }
    final n = ref.read(notificacionesServiceProvider);
    for (final k in ks) {
      for (var i = 0; i < 2; i++) {
        await n.cancelar(idRutina(k, i));
      }
    }
  } catch (e) {
    debugPrint('Sueño: no pude cancelar la rutina ($e).');
  }
}

/// Las noches en curso y de los próximos 7 días, para silenciar avisos.
List<FranjaSueno> franjasSilencio(HorarioSueno h, DateTime ahora) {
  final primera = h.proximaNoche(ahora);
  return [
    for (var i = 0; i < 8; i++)
      () {
        final n = h.nocheDe(primera.diaLima.add(Duration(days: i)));
        return (inicio: n.inicio, fin: n.fin);
      }(),
  ];
}

/// "Me voy a dormir": guarda la hora real de acostarse.
Future<void> registrarMeVoyADormir(Ref ref, [DateTime? en]) =>
    _registrarDormir(ref, en, actividad: true);

/// [actividad]: prender la actividad en vivo del iPhone. Al subir la cola de
/// la alarma solo se prende si no hay un "despierto" después (ya se levantó).
Future<void> _registrarDormir(
  Ref ref,
  DateTime? en, {
  required bool actividad,
}) async {
  final t = (en ?? DateTime.now()).toUtc();
  final repo = ref.read(suenoRepositoryProvider);
  final dia = nocheDeAcostarse(t);
  // Primero lo local: los avisos de rutina de esta noche sobran aunque no
  // haya red o el guardado falle y se reintente después.
  await silenciarRutinaDe(ref, dia);
  final previa = await repo.noche(dia);
  await repo.guardar(
    (previa ?? NocheSueno(noche: dia)).copyWith(
      acostado: t,
      fuente: FuenteSueno.boton,
      // Se volvió a acostar: una hora de dormido anterior ya no vale.
      borrarDormido: true,
    ),
  );
  ref.invalidate(nochesSuenoProvider);
  // iPhone: "Durmiendo desde las 23:10" en la pantalla de bloqueo.
  if (!actividad) return;
  try {
    await ref.read(alarmaNativaProvider).actividadIniciar(t);
  } catch (_) {}
}

/// "Ya estoy despierto": guarda la hora real y apaga lo que esté sonando.
Future<void> registrarDespierto(
  Ref ref, {
  DateTime? en,
  int pospuso = 0,
}) async {
  final t = (en ?? DateTime.now()).toUtc();
  // Desde el widget corre en un isolate de fondo sin el canal de la alarma:
  // no poder apagarla no debe impedir guardar la hora.
  try {
    await ref.read(alarmaNativaProvider).detener();
    await ref.read(alarmaNativaProvider).actividadTerminar();
  } catch (_) {}
  final repo = ref.read(suenoRepositoryProvider);
  final dia = nocheDeDespertar(t);
  final previa = await repo.noche(dia);
  final base = previa ?? NocheSueno(noche: dia);
  await repo.guardar(
    base.copyWith(
      despertado: base.despertado ?? t,
      pospuso: base.pospuso + pospuso,
    ),
  );
  ref.invalidate(nochesSuenoProvider);
}

/// Pasa a Supabase lo que se tocó en la alarma con la app cerrada.
Future<void> procesarEventosAlarma(Ref ref) async {
  try {
    final eventos = await ref.read(alarmaNativaProvider).eventos();
    if (eventos.isEmpty) return;
    var pospuso = 0;
    for (final e in eventos) {
      // "Me voy a dormir" desde Siri, Atajos o el botón de Acción (iPhone).
      if (e.tipo == 'dormir') {
        // La actividad la prendió el mismo toque; solo se rehace si es lo
        // último que pasó (si después se despertó, no se vuelve a abrir).
        final despues = eventos.skipWhile((x) => !identical(x, e)).skip(1);
        await _registrarDormir(
          ref,
          e.en,
          actividad: !despues.any((x) => x.tipo == 'despierto'),
        );
      }
      if (e.tipo == 'pospuso') pospuso++;
      if (e.tipo == 'despierto') {
        await registrarDespierto(ref, en: e.en, pospuso: pospuso);
        pospuso = 0;
      }
    }
    if (pospuso > 0) {
      // Pospuso y todavía no confirma: lo anotamos en la noche de anoche.
      final repo = ref.read(suenoRepositoryProvider);
      final dia = nocheDeDespertar(eventos.last.en);
      final previa = await repo.noche(dia) ?? NocheSueno(noche: dia);
      await repo.guardar(previa.copyWith(pospuso: previa.pospuso + pospuso));
      ref.invalidate(nochesSuenoProvider);
    }
  } catch (e) {
    debugPrint('Sueño: no pude leer los eventos de la alarma ($e).');
  }
}

/// Al abrir la app y al volver al frente.
Future<void> alVolverSueno(Ref ref) async {
  await procesarEventosAlarma(ref);
  await importarSuenoDeSalud(ref);
  await proponerHoraDormido(ref);
  await sincronizarSueno(ref);
}

/// En la mañana: si anoche siguió con el teléfono después de acostarse,
/// guarda la hora estimada en que se durmió (sin confirmar) para que Sueño
/// pregunte "¿Te dormiste como a las 11:20 pm?". Solo Android, con la opción
/// prendida y el permiso de Acceso al uso. Devuelve si propuso. No lanza.
Future<bool> proponerHoraDormido(Ref ref) async {
  try {
    final prefs = await ref.read(prefsSuenoProvider.future);
    final nativo = ref.read(suenoRapidoProvider);
    if (!prefs.estimar || !SuenoRapidoNativo.esAndroid) return false;
    final ahora = DateTime.now().toUtc();
    final repo = ref.read(suenoRepositoryProvider);
    final n = await repo.noche(nocheDeDespertar(ahora));
    if (n == null || !n.completa || n.dormidoEn != null) return false;
    // Health Connect ya trae cuándo se durmió de verdad.
    if (n.fuente == FuenteSueno.salud) return false;
    // Solo la mañana de esa noche (no se pregunta días después).
    if (ahora.difference(n.despertado!) > const Duration(hours: 14)) {
      return false;
    }
    if (!await nativo.usoPermiso()) return false;
    final usos = await nativo.usos(
      n.acostado!.subtract(const Duration(minutes: 30)),
      n.despertado!,
    );
    final est = estimarDormido(
      acostado: n.acostado!,
      despertado: n.despertado!,
      usos: usos,
    );
    if (est == null) return false;
    await repo.guardar(n.copyWith(dormidoEn: est, dormidoConfirmado: false));
    ref.invalidate(nochesSuenoProvider);
    return true;
  } catch (e) {
    debugPrint('Sueño: no pude estimar a qué hora te dormiste ($e).');
    return false;
  }
}

/// Confirma (o corrige) a qué hora se durmió [n]. Con [en] null: se durmió
/// apenas se acostó.
Future<void> confirmarHoraDormido(Ref ref, NocheSueno n, DateTime? en) async {
  final hora = en ?? n.acostado;
  if (hora == null) return;
  await ref
      .read(suenoRepositoryProvider)
      .guardar(n.copyWith(dormidoEn: hora.toUtc(), dormidoConfirmado: true));
  ref.invalidate(nochesSuenoProvider);
}

/// Completa una noche que solo tenía la hora de levantarse con la hora en que
/// él dice que se durmió. Solo esa hora, la que él eligió: nunca se inventa.
Future<void> completarHoraDormir(Ref ref, NocheSueno n, DateTime en) async {
  if (!horaDormirValida(n, en)) {
    throw ArgumentError('La hora no cabe en esa noche.');
  }
  final repo = ref.read(suenoRepositoryProvider);
  // Se lee de nuevo por si cambió (otro teléfono, la cola del widget).
  final actual = await repo.noche(n.noche) ?? n;
  await repo.guardar(actual.copyWith(acostado: en.toUtc()));
  ref.invalidate(nochesSuenoProvider);
  ref.invalidate(avisosHoySuenoProvider);
}

/// "No me acuerdo": esa noche deja de pedirse (solo en este teléfono).
Future<void> omitirNocheSinHora(Ref ref, DateTime noche) async {
  await ref.read(omitidasSuenoProvider.notifier).agregar(fechaIso(noche));
}

/// Android con el permiso de Acceso al uso: a qué hora se durmió según el
/// teléfono, para ofrecerla como opción. Null si no se puede. No lanza.
Future<DateTime?> horaDormirPorTelefono(Ref ref, NocheSueno n) async {
  try {
    final d = n.despertado;
    if (d == null || !SuenoRapidoNativo.esAndroid) return null;
    final nativo = ref.read(suenoRapidoProvider);
    if (!await nativo.usoPermiso()) return null;
    final usos = await nativo.usos(d.subtract(kNocheMasLarga), d);
    return estimarDormidoSinAcostarse(despertado: d, usos: usos);
  } catch (e) {
    debugPrint('Sueño: no pude leer el uso del teléfono ($e).');
    return null;
  }
}

/// Cuántos días atrás se leen de Health Connect cada vez.
const int kDiasSalud = 14;

/// Trae las noches de Health Connect (si lo activó y hay permiso) sin pisar
/// los toques. Devuelve cuántas noches guardó. No lanza.
Future<int> importarSuenoDeSalud(Ref ref) async {
  try {
    final prefs = await ref.read(prefsSuenoProvider.future);
    if (!prefs.salud || !SaludNativa.soportado) return 0;
    final salud = ref.read(saludNativaProvider);
    final e = await salud.estado();
    if (e.disponible != DisponibleSalud.disponible || !e.permiso) return 0;
    final ahora = DateTime.now().toUtc();
    final sesiones = await salud.leer(
      ahora.subtract(const Duration(days: kDiasSalud)),
      ahora,
    );
    if (sesiones.isEmpty) return 0;
    final repo = ref.read(suenoRepositoryProvider);
    final desde = nocheDeAcostarse(
      ahora,
    ).subtract(const Duration(days: kDiasSalud + 1));
    final cambios = importarDeSalud(sesiones, await repo.noches(desde: desde));
    for (final n in cambios) {
      await repo.guardar(n);
    }
    if (cambios.isNotEmpty) ref.invalidate(nochesSuenoProvider);
    return cambios.length;
  } catch (e) {
    debugPrint('Sueño: no pude leer Health Connect ($e).');
    return 0;
  }
}

/// Para llamar desde widgets (los `WidgetRef` no son `Ref`).
final accionesSuenoProvider = Provider<AccionesSueno>(AccionesSueno.new);

class AccionesSueno {
  AccionesSueno(this._ref);

  final Ref _ref;

  Future<void> sincronizar() => sincronizarSueno(_ref);
  Future<void> alVolver() => alVolverSueno(_ref);
  Future<int> importarDeSalud() => importarSuenoDeSalud(_ref);
  Future<void> meVoyADormir([DateTime? en]) => registrarMeVoyADormir(_ref, en);
  Future<void> yaEstoyDespierto([DateTime? en]) =>
      registrarDespierto(_ref, en: en);
  Future<bool> proponerDormido() => proponerHoraDormido(_ref);
  Future<void> confirmarDormido(NocheSueno n, DateTime? en) =>
      confirmarHoraDormido(_ref, n, en);
  Future<void> completarDormir(NocheSueno n, DateTime en) =>
      completarHoraDormir(_ref, n, en);
  Future<void> omitirNoche(DateTime noche) => omitirNocheSinHora(_ref, noche);
  Future<DateTime?> dormirPorTelefono(NocheSueno n) =>
      horaDormirPorTelefono(_ref, n);

  Future<void> guardarHorario(HorarioSueno h) async {
    await _ref.read(suenoRepositoryProvider).guardarHorario(h);
    _ref.invalidate(horarioSuenoProvider);
    await sincronizarSueno(_ref);
  }

  Future<void> guardarNoche(NocheSueno n) async {
    await _ref.read(suenoRepositoryProvider).guardar(n);
    _ref.invalidate(nochesSuenoProvider);
  }

  Future<void> borrarNoche(DateTime noche) async {
    await _ref.read(suenoRepositoryProvider).borrar(noche);
    _ref.invalidate(nochesSuenoProvider);
  }
}
