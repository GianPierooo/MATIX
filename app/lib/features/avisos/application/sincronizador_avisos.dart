import 'dart:async';

import 'package:flutter/foundation.dart' show debugPrint, kIsWeb;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/comandos/fechas_es.dart' show ahoraLima, limaAInstante;
import '../../../core/supabase/supabase_base.dart';

import '../../../core/notif_id.dart';
import '../../../core/notificaciones/plan_avisos.dart';
import '../../../core/notificaciones/registro_avisos.dart';
import '../../../core/notificaciones_service.dart';
import '../../eventos/domain/evento.dart';
import '../../eventos/domain/recurrencia.dart';
import '../../eventos/providers/eventos_providers.dart';
import '../../finanzas/domain/pagos.dart' show AvisoPago;
import '../../finanzas/providers/movimientos_providers.dart'
    show avisosDeudasProvider;
import '../../hoy/domain/aviso_hoy.dart';
import '../../hoy/providers/avisos_hoy_providers.dart';
import '../../metas/domain/avisos_metas.dart';
import '../../metas/domain/resumen_meta.dart';
import '../../metas/domain/motivacion.dart' show Porque;
import '../../metas/providers/metas_providers.dart';
import '../../metas/providers/porques_providers.dart';
import '../../sueno/application/recuperar_sueno.dart' show ajusteSuenoProvider;
import '../../sueno/domain/ajuste_sueno.dart' show AjusteSueno;
import '../../tareas/domain/tarea.dart';
import '../../nutricion/providers/nutricion_providers.dart'
    show hoyLima, metasDeHoyProvider, resumenDiaProvider;
import '../../cierre/providers/cierres_providers.dart'
    show cierreDeFechaProvider;
import '../domain/racha_vencidas.dart';
import 'aprender_avisos_app.dart' show contarAvisos;
import '../domain/sueno_meta.dart';
import '../../tareas/providers/tareas_providers.dart';

/// Días de eventos que se miran hacia adelante (recordatorios de series y
/// resumen de la mañana).
const kDiasEventos = 14;

TareaAviso tareaAviso(Tarea t) => TareaAviso(
  id: t.id,
  titulo: t.titulo,
  venceEn: t.venceEn,
  recordarEn: t.recordarEn,
  completada: t.completada,
  prioridad: t.prioridad.name,
);

/// Ocurrencias de los eventos en `[ahora − 1 día, ahora + dias]`, con su
/// recordatorio (inicio − offset) y el id estable de cada una (el mismo que
/// usa `recordatoriosVentana`). Pura.
List<OcurrenciaAviso> ocurrenciasAviso(
  List<Evento> eventos,
  DateTime ahora, {
  int dias = kDiasEventos,
}) {
  final desde = ahora.subtract(const Duration(days: 1));
  final hasta = ahora.add(Duration(days: dias));
  final fuera = <OcurrenciaAviso>[];
  for (final e in eventos) {
    if (e.eliminadoEn != null) continue;
    final regla = e.regla;
    final offset = e.recordatorioOffsetMin;
    if (regla == null) {
      if (e.iniciaEn.isBefore(desde) || e.iniciaEn.isAfter(hasta)) continue;
      fuera.add(
        OcurrenciaAviso(
          eventoId: e.id,
          titulo: e.titulo,
          inicio: e.iniciaEn,
          notifId: notifIdDe(e.id),
          recordarEn: offset != null
              ? e.iniciaEn.subtract(Duration(minutes: offset))
              : e.recordarEn,
          todoElDia: e.todoElDia,
          ubicacion: e.ubicacion,
          variosDias: ocupaVariosDias(e),
          repetido: esInstanciaDeGoogle(e.externalId),
          fin: e.terminaEn,
        ),
      );
      continue;
    }
    final occs = ocurrenciasEntre(
      regla: regla,
      inicioSerie: e.iniciaEn.toLocal(),
      desde: desde.toLocal(),
      hasta: hasta.toLocal(),
    );
    for (final occ in occs) {
      fuera.add(
        OcurrenciaAviso(
          eventoId: e.id,
          titulo: e.titulo,
          inicio: occ.toUtc(),
          notifId: notifIdDeOcurrencia(e.id, occ),
          recordarEn: offset == null
              ? null
              : occ.subtract(Duration(minutes: offset)).toUtc(),
          todoElDia: e.todoElDia,
          ubicacion: e.ubicacion,
          variosDias: ocupaVariosDias(e),
          repetido: true,
          fin: e.terminaEn == null
              ? null
              : occ.toUtc().add(e.terminaEn!.difference(e.iniciaEn)),
        ),
      );
    }
  }
  return marcarRepetidos(fuera);
}

/// ¿El evento ocupa más de un día? (vacaciones, viajes, bloques largos). Un
/// día entero de varios días guarda como fin su último día (medianoche de
/// Lima, ver la Edge Function `google-calendar`); uno de un solo día, nada
/// o ese mismo día.
bool ocupaVariosDias(Evento e) {
  final fin = e.terminaEn;
  if (fin == null) return false;
  if (!e.todoElDia)
    return fin.difference(e.iniciaEn) > const Duration(hours: 24);
  final a = ahoraLima(e.iniciaEn);
  final b = ahoraLima(fin);
  return DateTime.utc(
    b.year,
    b.month,
    b.day,
  ).isAfter(DateTime.utc(a.year, a.month, a.day));
}

/// Las instancias sueltas de una serie de Google traen un id con la fecha
/// al final ("abc_20261226" o "abc_20261226T130000Z").
bool esInstanciaDeGoogle(String? externalId) =>
    externalId != null && RegExp(r'_\d{8}(T\d{6}Z)?$').hasMatch(externalId);

/// Lo que el resumen y el domingo necesitan de una meta de "Mis metas".
/// El atraso sale del estado que calcula la sección Metas. Pura.
MetaAviso metaAvisoDe(ResumenMeta r) => MetaAviso(
  id: '${r.area.name}:${r.id}',
  titulo: r.titulo,
  avance: r.progreso,
  atraso: switch (r.estado) {
    EstadoAvanceMeta.enRiesgo => 0.3,
    EstadoAvanceMeta.atrasada => 0.15,
    _ => 0,
  },
  detalle: r.detalle,
);

/// Un aviso del canal Metas (lo decide `avisosMetasDeHoy`) para su día (hoy
/// si no dice) a su hora de Lima. Pura.
SolicitudAviso solicitudMeta(AvisoMetaGeneral a, DateTime ahora) {
  final hoy = a.dia ?? ahoraLima(ahora);
  return SolicitudAviso(
    id: notifIdDeNudge(a.clave, 0),
    canal: CanalNotif.metas,
    titulo: a.titulo,
    cuerpo: a.cuerpo,
    cuando: limaAInstante(
      DateTime.utc(hoy.year, hoy.month, hoy.day, a.hora, a.minuto),
    ),
    payload: a.payload,
    grupo: GrupoAviso.sync,
    exacto: false,
  );
}

/// Aviso de una deuda que vence (lo decide Finanzas, `avisosDeudasPorVencer`;
/// `cuando` es hora de pared de Lima). Canal Pagos; tocar abre Por pagar.
/// Pura.
SolicitudAviso solicitudDeuda(AvisoPago a) => SolicitudAviso(
  id: notifIdDeNudge(a.clave, 0),
  canal: CanalNotif.pagos,
  titulo: a.titulo,
  cuerpo: a.cuerpo,
  cuando: limaAInstante(
    DateTime.utc(
      a.cuando.year,
      a.cuando.month,
      a.cuando.day,
      a.cuando.hour,
      a.cuando.minute,
    ),
  ),
  payload: 'pagos',
  grupo: GrupoAviso.sync,
  exacto: false,
  // En la pantalla bloqueada, sin a quién ni cuánto.
  tituloPublico: tituloDeudaPublico(a.titulo),
  cuerpoPublico: 'Toca para ver el detalle en Matix.',
);

/// Los rituales activos de las filas de `config_rituales`. Pura.
Set<String> ritualesActivos(List<dynamic> filas) => {
  for (final f in filas)
    if (f is Map && f['activo'] == true && f['ritual'] is String)
      f['ritual'] as String,
};

/// Mantiene programados, en el teléfono, los avisos que salen de tus datos:
/// recordatorios de tareas y eventos, atrasadas agrupadas, resumen de la
/// mañana, cierre del día y Tu semana.
///
/// Se dispara solo: escucha la lista de tareas y la de eventos (que se
/// recargan tras cualquier cambio, ver `invalidarHub`), y también al abrir
/// la app, al volver a ella y al cambiar las preferencias. Sin red usa la
/// última foto guardada.
class SincronizadorAvisos {
  SincronizadorAvisos(this._ref);
  final Ref _ref;

  List<Tarea>? _tareas;
  List<Evento>? _eventos;
  List<AvisoMetaGeneral> _avisosMetas = const [];
  List<AvisoPago>? _avisosDeudas;
  Timer? _espera;
  bool _escuchando = false;

  /// Empieza a escuchar tareas y eventos. Idempotente.
  void iniciar() {
    if (_escuchando || kIsWeb) return;
    _escuchando = true;
    _ref.listen<AsyncValue<List<Tarea>>>(tareasProvider, (_, s) {
      final v = s.valueOrNull;
      if (v == null) return;
      _tareas = v;
      _programarPronto();
    }, fireImmediately: true);
    _ref.listen<AsyncValue<List<Evento>>>(eventosProvider, (_, s) {
      final v = s.valueOrNull;
      if (v == null) return;
      _eventos = v;
      _programarPronto();
    }, fireImmediately: true);
    // Metas: sus avisos de hoy y la foto para el resumen y el domingo.
    _ref.listen<AsyncValue<List<AvisoMetaGeneral>>>(
      avisosMetasGeneralesProvider,
      (_, s) {
        final v = s.valueOrNull;
        if (v == null) return;
        _avisosMetas = v;
        _programarPronto();
      },
      fireImmediately: true,
    );
    // "Lo importante hoy" de Hoy: el resumen de la mañana de hoy dice lo
    // mismo, en el mismo orden.
    _ref.listen<AsyncValue<List<AvisoHoy>>>(avisosHoyProvider, (_, s) {
      final v = s.valueOrNull;
      if (v == null) return;
      unawaited(
        actualizarLoImportante([
          for (final a in v)
            if (!a.soloHoy) a.titulo,
        ]),
      );
    }, fireImmediately: true);
    // Deudas que vencen (Finanzas): sin red se queda lo último que se vio.
    _ref.listen<List<AvisoPago>>(avisosDeudasProvider, (_, v) {
      _avisosDeudas = v;
      _programarPronto();
    });
    // Mis porqués (Metas): si cambian, cambia la motivación del resumen.
    _ref.listen<AsyncValue<List<Porque>>>(porquesProvider, (_, s) {
      if (s.hasValue) _programarPronto();
    });
    // Al cerrar el día, la rutina de la noche ya no te lo pide.
    _ref.listen(cierreDeFechaProvider(hoyLima()), (_, s) {
      if (s.hasValue && s.value != null) _programarPronto();
    });
    // Agua: al llegar a tu meta de hoy, el agua deja de sonar.
    _ref.listen(resumenDiaProvider(hoyLima()), (_, s) {
      if (s.hasValue) _programarPronto();
    });
    _ref.listen<MetasDeTodas>(todasLasMetasProvider, (_, t) {
      if (t.cargando) return;
      unawaited(actualizarMetas([for (final m in t.metas) metaAvisoDe(m)]));
    }, fireImmediately: true);
  }

  /// Junta cambios seguidos (crear + invalidar varias listas) en una pasada.
  void _programarPronto() {
    _espera?.cancel();
    _espera = Timer(const Duration(milliseconds: 800), () {
      unawaited(sincronizar());
    });
  }

  /// Rehace el plan con lo último que se sabe y lo entrega. Nunca lanza.
  Future<void> sincronizar() async {
    if (kIsWeb) return;
    final svc = _ref.read(notificacionesServiceProvider);
    try {
      final ahora = DateTime.now();
      List<TareaAviso> tareas;
      List<OcurrenciaAviso> eventos;
      final t = _tareas;
      final e = _eventos;
      if (t != null && e != null) {
        tareas = [for (final x in t) tareaAviso(x)];
        eventos = ocurrenciasAviso(e, ahora);
        await RegistroAvisos.guardarFoto(tareas, eventos);
      } else {
        final foto = await RegistroAvisos.leerFoto();
        if (foto == null) {
          // Sin datos ni foto: no tocamos los avisos de tareas/eventos; solo
          // re-aplicamos lo que ya hay (preferencias nuevas, iPhone).
          await svc.reaplicar();
          return;
        }
        (tareas, eventos) = foto;
        // Los eventos de la foto pueden ser de días atrás: se filtran por
        // fecha en el plan (solo cuenta lo futuro).
      }
      final prefs = await RegistroAvisos.preferencias();
      // Lo de hoy sin hora que va en el aviso de la tarde (mientras no
      // suene); lo que llegue después va al de la noche.
      final enLaTarde = avisadasEnLaTardeDeHoy(tareas, prefs, ahora);
      if (enLaTarde != null) {
        await RegistroAvisos.guardarAvisadasTarde(ahora, enLaTarde);
      }
      final racha = await _rachaAlDia(ahora);
      await _aguaCumplida(ahora);
      await _diaCerrado(ahora);
      // Cuenta lo que no atendiste antes de que salga de lo entregado (3
      // días); la pregunta la hace la bandeja.
      try {
        await contarAvisos(_ref.read(notificacionesServiceProvider));
      } catch (_) {}
      final plan = planSincronizado(
        tareas: tareas,
        eventos: eventos,
        prefs: prefs,
        ahora: ahora,
        ritualesPush: await _ritualesPush(),
        pagos: await _pagos(),
        metas: await RegistroAvisos.leerMetas(),
        loImportante: await RegistroAvisos.leerLoImportante(),
        // Motivación del día (Metas), solo si Gian la prendió.
        motivaciones: await motivacionesParaAvisos(_ref),
        avisadasEnLaTarde:
            enLaTarde ?? await RegistroAvisos.leerAvisadasTarde(ahora),
        rachaVencidas: racha,
      );
      // La oficina (bloques de trabajo de la agenda): lo Normal espera.
      await RegistroAvisos.guardarFranjasOcupado(franjasOcupado(eventos));
      plan.addAll([for (final a in _avisosMetas) solicitudMeta(a, ahora)]);
      if (prefs.pagos) {
        plan.addAll([
          for (final a in _avisosDeudas ?? const <AvisoPago>[])
            solicitudDeuda(a),
        ]);
      }
      await svc.sincronizar(
        plan,
        tareasPendientes: idsTareasPendientes(tareas),
      );
    } catch (err) {
      debugPrint('Avisos: no pude sincronizar ($err).');
    }
  }

  /// Pone al día la racha de la lista de pasadas con lo que ya sonó y lo
  /// que hiciste con eso (ver `turnoVencidas`).
  Future<RachaVencidas?> _rachaAlDia(DateTime ahora) async {
    var r = await RegistroAvisos.rachaVencidas();
    try {
      final r0 = r;
      final nuevos = rachaConEntregados(
        r,
        await RegistroAvisos.entregados(),
        await RegistroAvisos.bitacora(),
        ahora,
      );
      if (nuevos != null && nuevos != r0) {
        r = nuevos;
        await RegistroAvisos.guardarRachaVencidas(nuevos);
      }
    } catch (_) {}
    return r;
  }

  /// Si hoy ya cerraste el día, "En una hora a dormir" entra callado.
  Future<void> _diaCerrado(DateTime ahora) async {
    try {
      final c = await _ref.read(cierreDeFechaProvider(hoyLima()).future);
      if (c != null) {
        await RegistroAvisos.marcarHecho(kClaveCierre, finDelDiaLima(ahora));
      }
    } catch (_) {}
  }

  /// Si hoy ya llegaste a tu meta de agua, el agua no suena más hoy.
  Future<void> _aguaCumplida(DateTime ahora) async {
    try {
      final resumen = await _ref.read(resumenDiaProvider(hoyLima()).future);
      final metas = await _ref.read(metasDeHoyProvider.future);
      if (resumen.aguaMl > 0) {
        await RegistroAvisos.marcarHecho(
          kClaveAguaAnotada,
          finDelDiaLima(ahora),
        );
      }
      if (metas.aguaMl > 0 && resumen.aguaMl >= metas.aguaMl) {
        await RegistroAvisos.marcarHecho(kClaveAgua, finDelDiaLima(ahora));
      }
    } catch (_) {}
  }

  /// Rituales que el servidor todavía manda por push (ver
  /// `planSincronizado`). Se leen de `config_rituales` y se guardan en el
  /// teléfono; sin red se usa lo último que se supo.
  Future<Set<String>> _ritualesPush() async {
    const clave = RegistroAvisos.kRitualesPush;
    final sp = await SharedPreferences.getInstance();
    try {
      final filas = await _ref
          .read(supabaseClientProvider)
          .from('config_rituales')
          .select('ritual, activo')
          .timeout(const Duration(seconds: 6));
      final activos = ritualesActivos(filas);
      await sp.setStringList(clave, activos.toList());
      return activos;
    } catch (_) {
      return (sp.getStringList(clave) ?? const <String>[]).toSet();
    }
  }

  /// Pagos programados activos de Finanzas (`fin_programados`). Sin red, la
  /// última lista guardada.
  Future<List<PagoAviso>> _pagos() async {
    try {
      final filas = await _ref
          .read(supabaseClientProvider)
          .from('fin_programados')
          .select(
            'id, nombre, monto, proxima_fecha, tipo, avisar_dias_antes, activo',
          )
          .eq('activo', true)
          .timeout(const Duration(seconds: 6));
      final pagos = [for (final f in filas) ?PagoAviso.deFila(f)];
      await RegistroAvisos.guardarPagos(pagos);
      return pagos;
    } catch (_) {
      return RegistroAvisos.leerPagos();
    }
  }

  /// Metas que llegan de su sección (ver la sesión METAS): se guardan para
  /// el resumen de la mañana y el del domingo, y se rehace el plan.
  Future<void> actualizarMetas(List<MetaAviso> metas) async {
    await RegistroAvisos.guardarMetas(metas);
    _programarPronto();
  }

  /// Franjas de sueño de los próximos días (sección Sueño): mientras
  /// duermes no suena nada salvo el canal Sueño y lo de prioridad.
  ///
  /// Si sigues el plan de dormir más temprano, la noche del plan empieza en
  /// la meta de esta noche (antes de eso estás despierto).
  Future<void> actualizarSueno(List<FranjaSueno> franjas) async {
    AjusteSueno? plan;
    try {
      plan = await _ref.read(ajusteSuenoProvider.future);
    } catch (_) {}
    await RegistroAvisos.guardarFranjasSueno(franjasConMeta(franjas, plan));
    await _ref.read(notificacionesServiceProvider).reaplicar();
  }

  /// "Lo importante hoy" (los `AvisoHoy` ya ordenados, sus títulos): el
  /// resumen de la mañana de hoy dice lo mismo que muestra Hoy.
  Future<void> actualizarLoImportante(List<String> titulos) async {
    await RegistroAvisos.guardarLoImportante(
      loImportanteDeHoy(titulos, DateTime.now()),
    );
    _programarPronto();
  }

  /// Rehace el plan pronto (p. ej. después de marcar un pago).
  void pedirSincronizar() => _programarPronto();

  /// Al volver a la app: pide datos frescos (el listener sincroniza) o, si
  /// ya están, rehace el plan (los textos dependen de la hora).
  void alVolver() {
    if (kIsWeb) return;
    if (_tareas == null || _eventos == null) {
      unawaited(sincronizar());
      return;
    }
    _ref.invalidate(tareasProvider);
    _ref.invalidate(eventosProvider);
  }
}

final sincronizadorAvisosProvider = Provider<SincronizadorAvisos>(
  (ref) => SincronizadorAvisos(ref),
);
