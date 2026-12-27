import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../aprender/aprender_providers.dart' show MemoriaAprenderNotifier;
import '../aprender/memoria.dart';
import '../comandos/fechas_es.dart' show ahoraLima;
import 'memoria_avisos.dart';
import 'plan_avisos.dart';
import 'preferencias_notif.dart';

/// Registro, en el teléfono, de todo lo que Matix pidió programar.
///
/// Sirve para tres cosas: re-aplicar al cambiar preferencias (apagar
/// Finanzas cancela sus avisos; encenderla los devuelve), respetar el tope de
/// 64 pendientes del iPhone (entran los más cercanos) y que el isolate de
/// fondo de los botones encuentre el aviso original para posponerlo. Es
/// SharedPreferences para que funcione igual en el isolate principal y en el
/// de fondo (por eso cada lectura hace `reload`).
class RegistroAvisos {
  const RegistroAvisos._();

  static const _k = 'matix.notif.registro';
  static const _kSnapshot = 'matix.notif.snapshot';
  static const _kHechos = 'matix.notif.hechos';
  static const _kPagos = 'matix.notif.pagos';
  static const _kMetas = 'matix.notif.metas';
  static const _kSueno = 'matix.notif.sueno';
  static const _kOcupado = 'matix.notif.ocupado';
  static const _kAprendido = 'matix.notif.aprendido';
  static const _kPreguntados = 'matix.notif.preguntados';
  static const _kCuentas = 'matix.notif.cuentas';
  static const _kEnMemoria = 'matix.notif.aprendido_en_memoria';
  static const _kRacha = 'matix.notif.racha_vencidas';
  static const _kEntregados = 'matix.notif.entregados';
  static const _kImportante = 'matix.notif.lo_importante';
  static const _kBitacora = 'matix.notif.bitacora';

  /// Cuánto se guarda para la bandeja (hoy y ayer, con margen).
  static const _ventanaBandeja = Duration(days: 3);

  static Future<SharedPreferences> _p() async {
    final p = await SharedPreferences.getInstance();
    try {
      await p.reload();
    } catch (_) {}
    return p;
  }

  /// Lo registrado, sin los únicos que ya pasaron hace más de un día.
  static Future<Map<int, SolicitudAviso>> leer() async {
    try {
      final p = await _p();
      final raw = p.getString(_k);
      if (raw == null) return {};
      final lista = jsonDecode(raw) as List;
      final limite = DateTime.now().subtract(const Duration(days: 1));
      final fuera = <int, SolicitudAviso>{};
      for (final j in lista) {
        final s = SolicitudAviso.fromJson((j as Map).cast<String, dynamic>());
        if (s == null) continue;
        if (s.repite == RepiteAviso.ninguna && s.cuando.isBefore(limite)) {
          continue;
        }
        fuera[s.id] = s;
      }
      return fuera;
    } catch (_) {
      return {};
    }
  }

  static Future<void> guardar(Map<int, SolicitudAviso> registro) async {
    try {
      final p = await _p();
      await p.setString(
        _k,
        jsonEncode([for (final s in registro.values) s.toJson()]),
      );
    } catch (_) {}
  }

  static Future<PreferenciasNotif> preferencias() async {
    try {
      final p = await _p();
      return PreferenciasNotif.deLista(p.getStringList(kClavePrefsNotif));
    } catch (_) {
      return const PreferenciasNotif();
    }
  }

  /// Última foto de tareas y eventos que vio el sincronizador. Si al abrir la
  /// app no hay red, se rehace el plan con esta.
  static Future<void> guardarFoto(
    List<TareaAviso> tareas,
    List<OcurrenciaAviso> eventos,
  ) async {
    try {
      final p = await _p();
      await p.setString(
        _kSnapshot,
        jsonEncode({
          't': [for (final t in tareas) t.toJson()],
          'e': [for (final e in eventos) e.toJson()],
        }),
      );
    } catch (_) {}
  }

  static Future<(List<TareaAviso>, List<OcurrenciaAviso>)?> leerFoto() async {
    try {
      final p = await _p();
      final raw = p.getString(_kSnapshot);
      if (raw == null) return null;
      final j = jsonDecode(raw) as Map<String, dynamic>;
      return (
        [
          for (final t in j['t'] as List)
            TareaAviso.fromJson((t as Map).cast<String, dynamic>()),
        ],
        [
          for (final e in j['e'] as List)
            OcurrenciaAviso.fromJson((e as Map).cast<String, dynamic>()),
        ],
      );
    } catch (_) {
      return null;
    }
  }

  /// Lo que ya hiciste (`clave` → hasta cuándo no avisar). Se limpian solos
  /// los vencidos.
  static Future<Map<String, DateTime>> hechos() async {
    try {
      final p = await _p();
      final raw = p.getString(_kHechos);
      if (raw == null) return {};
      final ahora = DateTime.now();
      final j = (jsonDecode(raw) as Map).cast<String, dynamic>();
      return {
        for (final e in j.entries)
          if (DateTime.tryParse(e.value as String)?.isAfter(ahora) ?? false)
            e.key: DateTime.parse(e.value as String),
      };
    } catch (_) {
      return {};
    }
  }

  static Future<void> marcarHecho(String clave, DateTime hasta) async {
    try {
      final h = await hechos();
      h[clave] = hasta;
      final p = await _p();
      await p.setString(
        _kHechos,
        jsonEncode({
          for (final e in h.entries) e.key: e.value.toUtc().toIso8601String(),
        }),
      );
    } catch (_) {}
  }

  /// Última lista de pagos programados (para el resumen y sin red).
  static Future<void> guardarPagos(List<PagoAviso> pagos) async {
    try {
      final p = await _p();
      await p.setString(
        _kPagos,
        jsonEncode([for (final x in pagos) x.aFila()]),
      );
    } catch (_) {}
  }

  static Future<List<PagoAviso>> leerPagos() async {
    try {
      final p = await _p();
      final raw = p.getString(_kPagos);
      if (raw == null) return const [];
      return [
        for (final j in jsonDecode(raw) as List)
          ?PagoAviso.deFila((j as Map).cast<String, dynamic>()),
      ];
    } catch (_) {
      return const [];
    }
  }

  /// Última lista de metas (para el resumen y sin red).
  static Future<void> guardarMetas(List<MetaAviso> metas) async {
    try {
      final p = await _p();
      await p.setString(
        _kMetas,
        jsonEncode([for (final m in metas) m.toJson()]),
      );
    } catch (_) {}
  }

  static Future<List<MetaAviso>> leerMetas() async {
    try {
      final p = await _p();
      final raw = p.getString(_kMetas);
      if (raw == null) return const [];
      return [
        for (final j in jsonDecode(raw) as List)
          ?MetaAviso.fromJson((j as Map).cast<String, dynamic>()),
      ];
    } catch (_) {
      return const [];
    }
  }

  /// Franjas de sueño de los próximos días (las manda la sección Sueño).
  static Future<void> guardarFranjasSueno(List<FranjaSueno> franjas) =>
      _guardarFranjas(_kSueno, franjas);

  static Future<List<FranjaSueno>> franjasSueno() => _leerFranjas(_kSueno);

  /// Bloques de la agenda (oficina, iglesia): ver `esperarOcupado`.
  static Future<void> guardarFranjasOcupado(List<FranjaOcupado> f) async {
    try {
      final p = await _p();
      await p.setString(
        _kOcupado,
        jsonEncode([
          for (final x in f)
            [
              x.inicio.toUtc().toIso8601String(),
              x.fin.toUtc().toIso8601String(),
              x.estricto,
            ],
        ]),
      );
    } catch (_) {}
  }

  static Future<List<FranjaOcupado>> franjasOcupado() async {
    try {
      final p = await _p();
      final raw = p.getString(_kOcupado);
      if (raw == null) return const [];
      return [
        for (final f in jsonDecode(raw) as List)
          (
            inicio: DateTime.parse((f as List)[0] as String),
            fin: DateTime.parse(f[1] as String),
            estricto: f.length > 2 && f[2] == true,
          ),
      ];
    } catch (_) {
      return const [];
    }
  }

  /// Lo que decidiste sobre tipos de avisos que no atendías: desde que se
  /// pasó a la memoria común, lo que diga ella (en pausa, nada).
  static Future<Map<String, AjusteAprendido>> aprendido() async {
    if (await enMemoria()) return ajustesDeMemoria(await memoriaComun());
    return aprendidoViejo();
  }

  /// La memoria común de lo aprendido, leída del disco (sirve también en el
  /// isolate de fondo, donde no hay providers).
  static Future<Memoria> memoriaComun() async {
    try {
      final p = await _p();
      return Memoria.deTexto(p.getString(MemoriaAprenderNotifier.clavePrefs));
    } catch (_) {
      return const Memoria();
    }
  }

  /// Si lo decidido ya vive en la memoria común.
  static Future<bool> enMemoria() async {
    try {
      return (await _p()).getBool(_kEnMemoria) ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<void> marcarEnMemoria() async {
    try {
      await (await _p()).setBool(_kEnMemoria, true);
    } catch (_) {}
  }

  /// Lo guardado aparte en la ronda 3 (antes de la memoria común). Se deja
  /// como estaba: solo se lee una vez, para pasarlo.
  static Future<Map<String, AjusteAprendido>> aprendidoViejo() async {
    try {
      final p = await _p();
      final raw = p.getString(_kAprendido);
      if (raw == null) return const {};
      return {
        for (final e in (jsonDecode(raw) as Map).entries)
          e.key as String: AjusteAprendido.deJson(
            (e.value as Map).cast<String, dynamic>(),
          ),
      };
    } catch (_) {
      return const {};
    }
  }

  /// La cuenta por tipo de aviso (ver `actualizarCuentas`), en crudo: el
  /// dominio de avisos la interpreta.
  static Future<Map<String, Map<String, dynamic>>> cuentasCrudas() async {
    try {
      final p = await _p();
      final raw = p.getString(_kCuentas);
      if (raw == null) return const {};
      return {
        for (final e in (jsonDecode(raw) as Map).entries)
          e.key as String: (e.value as Map).cast<String, dynamic>(),
      };
    } catch (_) {
      return const {};
    }
  }

  static Future<void> guardarCuentasCrudas(
    Map<String, Map<String, dynamic>> c,
  ) async {
    try {
      final p = await _p();
      await p.setString(_kCuentas, jsonEncode(c));
    } catch (_) {}
  }

  /// Tipos a los que se les preguntó "¿Bajo este aviso?" en la ronda 3 (solo
  /// se lee para pasarlos a la memoria común).
  static Future<Set<String>> preguntados() async {
    try {
      final p = await _p();
      return (p.getStringList(_kPreguntados) ?? const []).toSet();
    } catch (_) {
      return const {};
    }
  }

  /// Cuántas veces seguidas salió la misma lista de pasadas sin que la
  /// tocaras (ver `rachaSiguiente`).
  static Future<RachaVencidas?> rachaVencidas() async {
    try {
      final p = await _p();
      final raw = p.getString(_kRacha);
      return raw == null
          ? null
          : RachaVencidas.deJson((jsonDecode(raw) as Map).cast());
    } catch (_) {
      return null;
    }
  }

  static Future<void> guardarRachaVencidas(RachaVencidas r) async {
    try {
      final p = await _p();
      await p.setString(_kRacha, jsonEncode(r.toJson()));
    } catch (_) {}
  }

  static Future<void> _guardarFranjas(
    String clave,
    List<FranjaSueno> franjas,
  ) async {
    try {
      final p = await _p();
      await p.setString(
        clave,
        jsonEncode([
          for (final f in franjas)
            [
              f.inicio.toUtc().toIso8601String(),
              f.fin.toUtc().toIso8601String(),
            ],
        ]),
      );
    } catch (_) {}
  }

  static Future<List<FranjaSueno>> _leerFranjas(String clave) async {
    try {
      final p = await _p();
      final raw = p.getString(clave);
      if (raw == null) return const [];
      return [
        for (final f in jsonDecode(raw) as List)
          (
            inicio: DateTime.parse((f as List)[0] as String),
            fin: DateTime.parse(f[1] as String),
          ),
      ];
    } catch (_) {
      return const [];
    }
  }

  /// "Lo importante hoy" tal como lo vio Hoy (para el resumen de la mañana).
  static Future<void> guardarLoImportante(LoImportante l) async {
    try {
      final p = await _p();
      await p.setString(_kImportante, jsonEncode(l.toJson()));
    } catch (_) {}
  }

  static Future<LoImportante?> leerLoImportante() async {
    try {
      final p = await _p();
      final raw = p.getString(_kImportante);
      if (raw == null) return null;
      return LoImportante.fromJson(
        (jsonDecode(raw) as Map).cast<String, dynamic>(),
      );
    } catch (_) {
      return null;
    }
  }

  /// Rituales que el servidor todavía manda por push (los escribe el
  /// sincronizador; los lee también el botón "Listo, hecho" en el fondo).
  static const kRitualesPush = 'matix.notif.rituales_push';

  static Future<Set<String>> ritualesPush() async {
    try {
      final p = await _p();
      return (p.getStringList(kRitualesPush) ?? const <String>[]).toSet();
    } catch (_) {
      return const {};
    }
  }

  static const _kTarde = 'matix.notif.avisadas_tarde';

  /// Lo de hoy sin hora que va en el aviso de la tarde de hoy (ver
  /// `avisadasEnLaTardeDeHoy`). Se guarda mientras ese aviso no suena.
  static Future<void> guardarAvisadasTarde(
    DateTime ahora,
    Set<String> ids,
  ) async {
    try {
      final p = await _p();
      await p.setString(
        _kTarde,
        jsonEncode({'d': _diaDe(ahora), 'i': ids.toList()}),
      );
    } catch (_) {}
  }

  /// Lo que iba en el aviso de la tarde de HOY; `null` si no se sabe.
  static Future<Set<String>?> leerAvisadasTarde(DateTime ahora) async {
    try {
      final p = await _p();
      final raw = p.getString(_kTarde);
      if (raw == null) return null;
      final j = (jsonDecode(raw) as Map).cast<String, dynamic>();
      if (j['d'] != _diaDe(ahora)) return null;
      return (j['i'] as List).cast<String>().toSet();
    } catch (_) {
      return null;
    }
  }

  static String _diaDe(DateTime ahora) {
    final d = ahoraLima(ahora);
    return '${d.year}-${d.month}-${d.day}';
  }

  // ─── Bandeja ────────────────────────────────────────────────────────

  /// Lo entregado al sistema, con su hora final. Se guarda lo que ya sonó
  /// (de antes) más lo que está programado ahora; lo viejo se suelta.
  static Future<List<SolicitudAviso>> entregados() async {
    try {
      final p = await _p();
      final raw = p.getString(_kEntregados);
      if (raw == null) return const [];
      return [
        for (final j in jsonDecode(raw) as List)
          ?SolicitudAviso.fromJson((j as Map).cast<String, dynamic>()),
      ];
    } catch (_) {
      return const [];
    }
  }

  /// Reemplaza lo programado a futuro por [ahoraProgramado] y conserva lo
  /// que ya sonó. Ver `fusionarEntregados`.
  static Future<void> anotarEntregados(
    List<SolicitudAviso> ahoraProgramado, {
    bool reemplazarFuturo = true,
    Set<int> soltarFuturos = const {},
  }) async {
    try {
      final previos = await entregados();
      final nuevos = fusionarEntregados(
        previos,
        ahoraProgramado,
        DateTime.now(),
        reemplazarFuturo: reemplazarFuturo,
        soltarFuturos: soltarFuturos,
        ventana: _ventanaBandeja,
      );
      final p = await _p();
      await p.setString(
        _kEntregados,
        jsonEncode([for (final s in nuevos) s.toJson()]),
      );
    } catch (_) {}
  }

  /// Qué hiciste con cada aviso (`id` → acción e instante).
  static Future<List<AccionBitacora>> bitacora() async {
    try {
      final p = await _p();
      final raw = p.getString(_kBitacora);
      if (raw == null) return const [];
      return [
        for (final j in jsonDecode(raw) as List)
          (
            id: (j as Map)['id'] as int,
            accion: j['a'] as String,
            en: DateTime.parse(j['en'] as String),
          ),
      ];
    } catch (_) {
      return const [];
    }
  }

  static Future<void> anotarAccion(int? id, String accion) async {
    if (id == null) return;
    try {
      final limite = DateTime.now().subtract(_ventanaBandeja);
      final l = [
        for (final b in await bitacora())
          if (b.en.isAfter(limite)) b,
        (id: id, accion: accion, en: DateTime.now()),
      ];
      final p = await _p();
      await p.setString(
        _kBitacora,
        jsonEncode([
          for (final b in l)
            {'id': b.id, 'a': b.accion, 'en': b.en.toUtc().toIso8601String()},
        ]),
      );
    } catch (_) {}
  }
}

/// Una acción sobre un aviso (para la bandeja).
typedef AccionBitacora = ({int id, String accion, DateTime en});

/// Junta lo que ya sonó ([previos] con hora pasada, dentro de [ventana]) con
/// lo programado ahora. Si [reemplazarFuturo], lo futuro de antes se cambia
/// por [nuevos]; si no, [nuevos] se suman (mismo id y hora = uno). Los ids de
/// [soltarFuturos] pierden lo que tenían a futuro. Pura.
List<SolicitudAviso> fusionarEntregados(
  List<SolicitudAviso> previos,
  List<SolicitudAviso> nuevos,
  DateTime ahora, {
  bool reemplazarFuturo = true,
  Set<int> soltarFuturos = const {},
  Duration ventana = const Duration(days: 3),
}) {
  final limite = ahora.subtract(ventana);
  final fuera = <String, SolicitudAviso>{};
  String k(SolicitudAviso s) => '${s.id}@${s.cuando.millisecondsSinceEpoch}';
  for (final s in previos) {
    if (s.cuando.isBefore(limite)) continue;
    final futuro = s.cuando.isAfter(ahora);
    if (futuro && (reemplazarFuturo || soltarFuturos.contains(s.id))) continue;
    fuera[k(s)] = s;
  }
  for (final s in nuevos) {
    fuera[k(s)] = s;
  }
  return fuera.values.toList();
}
