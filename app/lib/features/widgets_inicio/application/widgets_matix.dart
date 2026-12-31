/// Los widgets de pantalla de inicio de Matix (la lista está en
/// `kWidgetsOfrecidos`).
///
/// Dos trabajos, los dos iguales en la app y en segundo plano:
///  - [subirColaWidgets]: sube a Supabase lo que se tocó en un widget (la
///    cola que escribe el nativo), con la lógica de cada área.
///  - [publicarWidgets]: arma la foto de cada widget con los providers de cada
///    área (nunca recalcula nada) y la deja en el almacenamiento del widget.
///
/// Se usan con un lector de providers ([LeerProvider]): en la app es
/// `ref.read`; en segundo plano, el `read` de un `ProviderContainer` propio.
/// Nada de esto lanza: un widget nunca rompe la app. Docs: docs/Widgets.md.
library;

import 'dart:async';

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter/widgets.dart' show WidgetsFlutterBinding;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:home_widget/home_widget.dart';
import 'package:workmanager/workmanager.dart';

import '../../../core/plataforma.dart';
import '../../../core/supabase/supabase_base.dart';
import '../../ejercicio/domain/entreno_hoy.dart' show EntrenoDeHoy;
import '../../ejercicio/providers/ejercicio_providers.dart'
    show diasEntrenadosProvider, entrenoDeHoyProvider, rachaEntrenoProvider;
import '../../eventos/domain/evento.dart';
import '../../eventos/providers/eventos_providers.dart';
import '../../finanzas/application/avisos_hoy_finanzas.dart';
import '../../finanzas/application/tipo_cambio.dart';
import '../../finanzas/presentation/formato_finanzas.dart';
import '../../finanzas/providers/movimientos_providers.dart';
import '../../finanzas/providers/plata_providers.dart';
import '../../hoy/domain/aviso_hoy.dart';
import '../../hoy/domain/hoy.dart' show pared;
import '../../hoy/providers/avisos_hoy_providers.dart';
import '../../matix/providers/asistente_providers.dart';
import '../../metas/providers/fuentes_metas.dart';
import '../../metas/providers/metas_providers.dart';
import '../../nutricion/providers/nutricion_providers.dart';
import '../../sueno/domain/completar_noche.dart' show horaDormirValida;
import '../../sueno/application/acciones_sueno.dart';
import '../../sueno/providers/sueno_providers.dart';
import '../../tareas/domain/mover_tareas.dart' show cambiosPosponer;
import '../../tareas/providers/tareas_providers.dart';
import '../data/almacen_widgets.dart';
import '../data/widget_service.dart';
import '../domain/cola_widgets.dart';
import '../domain/foto_widgets.dart';
import '../domain/widget_hoy.dart';

/// Widgets en el iPhone (extensión WidgetKit en `ios/MatixWidgets`). APAGADO
/// hasta crear el App Group y el bundle id de la extensión en el portal de
/// Apple (pasos en docs/Widgets.md §3). Prenderlo exige un release completo.
const bool kWidgetsIos = false;

/// App Group que comparten la app y la extensión de widgets del iPhone.
const kGrupoWidgetsIos = 'group.dev.matix.matix';

/// `true` donde hay widgets nativos: Android siempre; iPhone solo con
/// [kWidgetsIos] prendida.
bool get hayWidgetsNativos => esAndroid || (kWidgetsIos && esIos);

/// Widgets de la extensión del iPhone (`kind` en MatixWidgets.swift).
const kWidgetsIosKinds = [
  'HoyWidget',
  'PlataWidget',
  'SuenoWidget',
  'AguaWidget',
  'AnotarWidget',
  'SiguienteWidget',
  'CalendarioWidget',
  'MetaWidget',
  'EntrenoWidget',
  'PreguntaWidget',
];

/// `ref.read` o `container.read`.
typedef LeerProvider = T Function<T>(ProviderListenable<T> provider);

/// El receptor de Android que repinta TODOS los widgets de Matix de una vez,
/// fuera del hilo principal (un aviso en vez de uno por widget).
const kRepintorWidgets = 'RelojWidgetsReceiver';

/// Tarea de WorkManager que reintenta subir la cola cuando vuelve la red.
const kTareaColaWidgets = 'matix-widget-cola';

/// Candado entre la app y el segundo plano (los dos pueden subir a la vez).
const _kClaveCandado = 'cola_candado';
const _kClaveIntentos = 'cola_intentos';
const _kMaxIntentos = 8;
const _kCandadoVence = Duration(seconds: 90);

Future<String?> _leer(String k) =>
    HomeWidget.getWidgetData<String>(k).catchError((Object _) => null);

Future<void> _guardar(String k, String v) async {
  await HomeWidget.saveWidgetData<String>(k, v);
}

/// Repinta todos los widgets de Matix (los que no estén puestos se ignoran).
Future<void> refrescarWidgetsNativos() async {
  if (esIos) {
    if (!kWidgetsIos) return;
    for (final k in kWidgetsIosKinds) {
      try {
        await HomeWidget.updateWidget(iOSName: k);
      } catch (_) {}
    }
    return;
  }
  try {
    await HomeWidget.updateWidget(androidName: kRepintorWidgets);
  } catch (e) {
    debugPrint('Widget: no pude repintar ($e).');
  }
}

/// Lo que se subió cambió la cola: hay que repintar aunque la foto quede igual
/// (el nativo pinta la cola encima).
bool _colaCambio = false;

// ── Subir la cola ────────────────────────────────────────────────────────

/// Sube lo que se tocó en los widgets. Devuelve cuántas acciones quedan
/// pendientes (sin red, o porque otro proceso ya está subiendo).
Future<int> subirColaWidgets(LeerProvider leer) async {
  if (!hayWidgetsNativos) return 0;
  try {
    final cola = leerCola(await _leer(kClaveCola));
    if (cola.isEmpty) return 0;
    if (!await _tomarCandado()) return cola.length;
    try {
      final hechosPrevios = leerHechos(await _leer(kClaveHechos));
      final intentos = _leerIntentos(await _leer(_kClaveIntentos));
      final subidas = <String>{};
      for (final a in pendientes(cola, hechosPrevios)) {
        try {
          await ejecutarAccionWidget(leer, a);
          subidas.add(a.id);
          intentos.remove(a.id);
        } catch (e) {
          debugPrint('Widget: no pude subir ${a.tipo.clave} ($e).');
          final n = (intentos[a.id] ?? 0) + 1;
          if (n >= _kMaxIntentos) {
            // No se pudo en muchos intentos (la tarea ya no existe, etc.):
            // se suelta para no trabar la cola para siempre.
            subidas.add(a.id);
            intentos.remove(a.id);
          } else {
            intentos[a.id] = n;
          }
        }
      }
      // Ya subidas antes (el proceso murió antes de sacarlas): también salen.
      subidas.addAll(
        cola.where((a) => hechosPrevios.contains(a.id)).map((a) => a.id),
      );
      await _guardar(kClaveHechos, escribirHechos(hechosPrevios, subidas));
      final quedan = restar(leerCola(await _leer(kClaveCola)), subidas);
      await _guardar(kClaveCola, escribirCola(quedan));
      if (subidas.isNotEmpty) _colaCambio = true;
      await _guardar(_kClaveIntentos, _escribirIntentos(intentos));
      if (quedan.isNotEmpty) await _reintentarConRed();
      return quedan.length;
    } finally {
      await _guardar(_kClaveCandado, '');
    }
  } catch (e) {
    debugPrint('Widget: la cola falló ($e).');
    return -1;
  }
}

/// Corre UNA acción con la lógica de su área. Lanza si no se pudo (sin red).
Future<void> ejecutarAccionWidget(LeerProvider leer, AccionWidget a) async {
  switch (a.tipo) {
    case TipoAccionWidget.completar:
      await leer(
        tareasRepositoryProvider,
      ).marcarCompletada(a.arg, completada: true);
    case TipoAccionWidget.aviso:
      // El mismo botón de Lo importante hoy ("Ya pagué", "Hoy lo hice",
      // "+1 vaso"): se busca el aviso y se corre su acción. Si ya no está,
      // ya se hizo o dejó de aplicar.
      final avisos = await leer(avisosHoyProvider.future);
      AvisoHoy? aviso;
      for (final x in avisos) {
        if (x.id == a.arg) aviso = x;
      }
      final accion = aviso?.alAccionar;
      if (accion != null) await accion();
    case TipoAccionWidget.agua:
      final ml = int.tryParse(a.arg) ?? 250;
      await leer(nutricionRepoProvider).agregarAgua(ml, a.en.toUtc());
    case TipoAccionWidget.dormir:
      await leer(accionesSuenoProvider).meVoyADormir(a.en);
    case TipoAccionWidget.despierto:
      await leer(accionesSuenoProvider).yaEstoyDespierto(a.en);
    case TipoAccionWidget.posponer:
      // La misma regla que el gesto de Tareas, con la hora real del toque.
      final repo = leer(tareasRepositoryProvider);
      final t = await repo.obtener(a.arg);
      if (t.completada) return;
      await repo.actualizar(t.id, cambiosPosponer(t, a.en));
    case TipoAccionWidget.descompletar:
      await leer(
        tareasRepositoryProvider,
      ).marcarCompletada(a.arg, completada: false);
    case TipoAccionWidget.dormido:
      final x = leerArgDormido(a.arg);
      if (x == null) return;
      final n = await leer(suenoRepositoryProvider).noche(x.noche);
      if (n == null) return;
      await leer(accionesSuenoProvider).confirmarDormido(n, x.en);
    case TipoAccionWidget.completarDormir:
      final x = leerArgDormido(a.arg);
      if (x == null) return;
      final n = await leer(suenoRepositoryProvider).noche(x.noche);
      // Ya la completó en la app, o la noche no tiene despertado.
      if (n == null || n.acostado != null || n.despertado == null) return;
      if (!horaDormirValida(n, x.en)) return;
      await leer(accionesSuenoProvider).completarDormir(n, x.en);
  }
}

Future<bool> _tomarCandado() async {
  final v = int.tryParse(await _leer(_kClaveCandado) ?? '') ?? 0;
  final ahora = DateTime.now().millisecondsSinceEpoch;
  if (v > 0 && ahora - v < _kCandadoVence.inMilliseconds) return false;
  await _guardar(_kClaveCandado, '$ahora');
  return true;
}

Map<String, int> _leerIntentos(String? s) {
  final m = <String, int>{};
  for (final par in (s ?? '').split(',')) {
    final i = par.lastIndexOf('=');
    if (i <= 0) continue;
    final n = int.tryParse(par.substring(i + 1));
    if (n != null) m[par.substring(0, i)] = n;
  }
  return m;
}

String _escribirIntentos(Map<String, int> m) =>
    m.entries.map((e) => '${e.key}=${e.value}').join(',');

/// Sin red: WorkManager lo reintenta cuando vuelva (aunque la app esté
/// cerrada). Si WorkManager no está, se sube al abrir la app.
Future<void> _reintentarConRed() async {
  // En el iPhone no hay WorkManager: se sube al abrir o volver a Matix.
  if (!esAndroid) return;
  try {
    await Workmanager().registerOneOffTask(
      kTareaColaWidgets,
      kTareaColaWidgets,
      constraints: Constraints(networkType: NetworkType.connected),
      existingWorkPolicy: ExistingWorkPolicy.keep,
      initialDelay: const Duration(minutes: 1),
    );
  } catch (_) {}
}

// ── Publicar las fotos ───────────────────────────────────────────────────

/// Arma y guarda la foto de cada widget, y los repinta si algo cambió. Cada widget por su
/// lado: si un área falla, los demás se publican igual.
Future<void> publicarWidgets(LeerProvider leer) async {
  if (!hayWidgetsNativos) return;
  final ahora = DateTime.now();
  final foto = <String, String>{};

  Future<void> parte(String nombre, Future<Foto> Function() armar) async {
    try {
      foto.addAll(await armar());
    } catch (e) {
      debugPrint('Widget $nombre: no pude armarlo ($e).');
    }
  }

  await Future.wait([
    parte('Hoy', () => _publicarHoy(leer, ahora)),
    parte('Plata', () => _fotoPlata(leer, ahora)),
    parte('Sueño', () => _fotoSueno(leer, ahora)),
    parte('Agua', () => _fotoAgua(leer)),
    parte('Metas', () => _fotoMeta(leer)),
    parte('Entreno', () => _fotoEntreno(leer, ahora)),
  ]);
  foto.addAll(fotoPregunta(asistente: _asistente(leer)));

  try {
    final cambio = await guardarFoto(foto);
    if (!cambio && !_colaCambio) return;
    _colaCambio = false;
    await refrescarWidgetsNativos();
  } catch (e) {
    debugPrint('Widget: no pude guardar la foto ($e).');
  }
}

bool _asistente(LeerProvider leer) {
  try {
    return leer(asistenteLocalProvider);
  } catch (_) {
    return false;
  }
}

Future<T?> _o<T>(Future<T> f) =>
    f.then<T?>((v) => v, onError: (Object _) => null);

/// Hoy y Próximo: la lista del día (lógica de la pantalla Hoy, en
/// [WidgetService]) más lo importante de hoy arriba.
Future<Foto> _publicarHoy(LeerProvider leer, DateTime ahora) async {
  final tareas = await leer(tareasProvider.future);
  final eventos = await leer(eventosProvider.future);
  final l = pared(ahora);
  final dia = construirDatosWidgetHoy(
    tareas: tareas,
    eventosHoy: eventosDelDia(eventos, DateTime(l.year, l.month, l.day)),
    ahora: ahora,
  );
  // Calendario: los eventos de cada día de la cuadrícula del mes.
  final ini = inicioCuadricula(ahora);
  final eventosPorDia = <DateTime, List<Evento>>{
    for (var i = 0; i < 42; i++)
      ini.add(Duration(days: i)): eventosDelDia(
        eventos,
        DateTime(ini.year, ini.month, ini.day + i),
      ),
  };
  final avisos = await _o(leer(avisosHoyProvider.future)) ?? const [];
  // Las tareas ya salen en la lista: arriba solo lo de otras áreas o las
  // atrasadas (que no salen en la lista de hoy si son viejas).
  return {
    ...WidgetService.fotoDia(dia),
    ...fotoImportante([
      for (final a in avisos)
        if (a.area != AreaAviso.agenda && !a.soloHoy) a,
    ]),
    ...fotoCalendario(
      tareas: tareas,
      eventosPorDia: eventosPorDia,
      ahora: ahora,
    ),
  };
}

Future<Foto> _fotoPlata(LeerProvider leer, DateTime ahora) async {
  // disponibleHoyProvider y pagosPrevistosProvider leen datos ya cargados:
  // primero se espera a que carguen (en segundo plano no hay pantalla que
  // los haya pedido antes).
  await Future.wait([
    _o(leer(cuentasFinProvider.future)),
    _o(leer(movimientosListProvider.future)),
    _o(leer(programadosProvider.future)),
    _o(leer(deudasProvider.future)),
    _o(leer(metasCompraProvider.future)),
  ]);
  // El tipo de cambio guardado (o el de hoy) antes de convertir los dólares.
  await _o(
    leer(
      tipoCambioProvider.notifier,
    ).cargado.timeout(const Duration(seconds: 10)),
  );
  final avisos = await _o(leer(avisosHoyFinanzasProvider.future)) ?? const [];
  final tc = leer(usaDolaresProvider) ? leer(tipoCambioProvider) : null;
  return fotoPlata(
    disponible: leer(disponibleHoyProvider),
    avisosPlata: avisos,
    pagos: leer(pagosPrevistosProvider),
    ahora: ahora,
    soles: montoSoles,
    solesCorto: (m) => 'S/ ${m.abs().round()}',
    tipoCambio: tc?.corto(pared(ahora)),
    tipoCambioViejo: tc != null && !tc.esDeHoy,
  );
}

Future<Foto> _fotoSueno(LeerProvider leer, DateTime ahora) async {
  final h = await leer(horarioSuenoProvider.future);
  final noches = await _o(leer(nochesSuenoProvider.future)) ?? const [];
  return {
    ...fotoSueno(horario: h, noches: noches, ahora: ahora),
    ...fotoNocheMatix(horario: h, ahora: ahora),
    ...fotoDormido(
      noches: noches,
      ahora: ahora,
      horario: h,
      omitidas:
          await _o(leer(omitidasSuenoProvider.future)) ?? const <String>{},
    ),
  };
}

Future<Foto> _fotoAgua(LeerProvider leer) async {
  final hoy = hoyLima();
  final resumen = await leer(resumenDiaProvider(hoy).future);
  final metas = await leer(metasDeHoyProvider.future);
  final perfil = await leer(perfilNutricionProvider.future);
  return fotoAgua(
    aguaMl: resumen.aguaMl,
    metaAguaMl: metas.aguaMl,
    vasoMl: perfil.vasoMl,
    kcal: resumen.total.kcal,
    metaKcal: metas.kcal,
    proteina: resumen.total.proteina,
    metaProteina: metas.proteina,
  );
}

Future<Foto> _fotoMeta(LeerProvider leer) async {
  await Future.wait([
    _o(leer(resumenMetasGeneralesProvider.future)),
    _o(leer(resumenMetasProyectosProvider.future)),
    _o(leer(resumenMetasFinanzasProvider.future)),
    _o(leer(resumenMetasNutricionProvider.future)),
    _o(leer(resumenMetasEjercicioProvider.future)),
    _o(leer(resumenMetasSuenoProvider.future)),
  ]);
  final meta = leer(metaMasAtrasadaProvider);
  AvisoHoy? hoySi;
  if (meta != null) {
    final avisos = await _o(leer(avisosHoyMetasProvider.future)) ?? const [];
    for (final a in avisos) {
      if (a.id == 'meta:${meta.id}:hoy' && a.alAccionar != null) hoySi = a;
    }
  }
  return fotoMeta(meta: meta, avisoHoySi: hoySi);
}

/// Entreno de hoy: lo mismo que la tarjeta de Hoy, más la racha y la semana.
Future<Foto> _fotoEntreno(LeerProvider leer, DateTime ahora) async {
  final hoy = await leer(entrenoDeHoyProvider.future);
  // El provider devuelve `nada` cuando no pudo leer: se deja la foto anterior
  // en vez de decir "Descanso" sin saberlo.
  if (identical(hoy, EntrenoDeHoy.nada)) throw StateError('sin datos');
  return fotoEntreno(
    hoy: hoy,
    racha: await _o(leer(rachaEntrenoProvider.future)) ?? 0,
    dias: await _o(leer(diasEntrenadosProvider.future)) ?? const {},
    ahora: ahora,
  );
}

// ── Segundo plano ────────────────────────────────────────────────────────

/// Lo que corre al tocar un botón de un widget (isolate de segundo plano de
/// `home_widget`, sin la app abierta): sube la cola y vuelve a publicar.
@pragma('vm:entry-point')
Future<void> widgetsEnSegundoPlano(Uri? uri) async {
  WidgetsFlutterBinding.ensureInitialized();
  await trabajoSegundoPlano();
}

/// Sube la cola y publica con un contenedor propio (sin la app). Lo usan el
/// toque de un widget y WorkManager. Nunca lanza.
Future<void> trabajoSegundoPlano() async {
  try {
    await SupabaseBase.inicializar();
    if (!SupabaseBase.listo) return;
    final c = ProviderContainer();
    try {
      await subirColaWidgets(c.read);
      await publicarWidgets(c.read);
    } finally {
      c.dispose();
    }
  } catch (e) {
    debugPrint('Widget BG: falló ($e).');
  }
}

/// Prepara los widgets nativos al abrir la app. En el iPhone apunta
/// home_widget al App Group (la extensión lee de ahí); en Android registra
/// el callback de los botones (en el iPhone los botones son App Intents y
/// la cola se sube al abrir Matix).
Future<void> registrarWidgetsInteractivos() async {
  if (esIos && kWidgetsIos) {
    try {
      await HomeWidget.setAppGroupId(kGrupoWidgetsIos);
    } catch (e) {
      debugPrint('Widget: no pude usar el App Group ($e).');
    }
    return;
  }
  if (!esAndroid) return;
  try {
    await HomeWidget.registerInteractivityCallback(widgetsEnSegundoPlano);
  } catch (e) {
    debugPrint('Widget: no pude registrar los botones ($e).');
  }
}

/// Cuándo se tocó por última vez un botón de un widget (lo escribe el
/// nativo). La app lo mira al volver para refrescar lo que cambió.
Future<int> ultimoToqueWidgets() async =>
    int.tryParse(await _leer('ultimo_toque_ms') ?? '') ?? 0;
