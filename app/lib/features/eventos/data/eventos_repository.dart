// ignore_for_file: use_null_aware_elements

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../api/matix_client.dart';
import '../../../core/notificaciones_service.dart';
import '../../universidad/data/supabase_errores.dart';
import '../domain/evento.dart';
import '../domain/recordatorio_evento.dart';
import '../domain/recurrencia.dart';

/// Qué parte de una serie recurrente toca una edición o un borrado (estilo
/// Google Calendar). En un evento suelto da igual: siempre es el evento.
enum AlcanceSerie {
  /// La regla entera (todas las ocurrencias).
  todaSerie('toda_serie'),

  /// Solo la ocurrencia de esa fecha (queda como excepción de la serie).
  soloEsta('solo_esta'),

  /// Esa ocurrencia y las siguientes (la serie se corta el día anterior).
  estaYFuturas('esta_y_futuras');

  const AlcanceSerie(this.clave);

  /// Valor que entienden la RPC y el cerebro.
  final String clave;
}

/// `YYYY-MM-DD` del día local de [d] (la fecha de una ocurrencia).
String fechaIso(DateTime d) {
  final l = d.toLocal();
  return '${l.year.toString().padLeft(4, '0')}-'
      '${l.month.toString().padLeft(2, '0')}-'
      '${l.day.toString().padLeft(2, '0')}';
}

/// Eventos del calendario. Dos implementaciones detrás del flag
/// `MatixConfig.usaSupabase('calendario')` (ver
/// `docs/Guia_Repos_Supabase.md`); la UI no cambia.
///
/// Los recordatorios de evento los manda el servidor por push (FCM): las
/// alarmas locales no disparan en los OEM que matan el segundo plano. Aquí
/// solo se cancelan las alarmas locales de versiones viejas de la app.
abstract class EventosRepository {
  EventosRepository(this._notif);
  final NotificacionesService _notif;

  /// Se llama tras cada cambio guardado (crear, editar, borrar, restaurar),
  /// venga de la UI o de un comando: es el gancho del empuje a Google.
  void Function()? alCambiar;

  void _avisarCambio() {
    try {
      alCambiar?.call();
    } catch (e) {
      debugPrint('Empuje a Google: efecto ignorado por error: $e');
    }
  }

  Future<List<Evento>> listar();
  Future<List<Evento>> listarPapelera();
  Future<Evento> obtener(String id);

  Future<Evento> crear({
    required String titulo,
    String? descripcion,
    required DateTime iniciaEn,
    DateTime? terminaEn,
    bool todoElDia = false,
    String? ubicacion,
    String? cursoId,
    String? proyectoId,
    String? color,
    int? recordatorioOffsetMin,
    ReglaRecurrencia? regla,
  });

  /// Edita el evento. En una serie, [alcance] decide qué se toca y [fecha]
  /// es el día de la ocurrencia elegida. Devuelve la fila resultante (con
  /// "solo esta" o "esta y futuras" es la fila NUEVA).
  Future<Evento> actualizar(
    String id,
    Map<String, dynamic> cambios, {
    AlcanceSerie alcance = AlcanceSerie.todaSerie,
    DateTime? fecha,
  });

  /// Borrado suave (papelera). En una serie, "solo esta" excluye esa fecha y
  /// "esta y futuras" corta la serie; ninguno de los dos va a la papelera.
  Future<void> borrar(
    String id, {
    AlcanceSerie alcance = AlcanceSerie.todaSerie,
    DateTime? fecha,
  });

  Future<Evento> restaurar(String id);
  Future<void> borrarPermanente(String id);

  /// Fila de un evento nuevo. Pura (testeable). El offset es la fuente de
  /// verdad; `recordar_en` se deriva como espejo absoluto (inicia − offset)
  /// para el job de recordatorios.
  static Map<String, dynamic> filaNueva({
    required String titulo,
    String? descripcion,
    required DateTime iniciaEn,
    DateTime? terminaEn,
    bool todoElDia = false,
    String? ubicacion,
    String? cursoId,
    String? proyectoId,
    String? color,
    int? recordatorioOffsetMin,
    ReglaRecurrencia? regla,
  }) {
    final recordarEn = momentoRecordatorio(iniciaEn, recordatorioOffsetMin);
    return <String, dynamic>{
      'titulo': titulo,
      'inicia_en': iniciaEn.toUtc().toIso8601String(),
      'todo_el_dia': todoElDia,
      if (descripcion != null && descripcion.isNotEmpty)
        'descripcion': descripcion,
      if (terminaEn != null) 'termina_en': terminaEn.toUtc().toIso8601String(),
      if (ubicacion != null && ubicacion.isNotEmpty) 'ubicacion': ubicacion,
      if (cursoId != null) 'curso_id': cursoId,
      if (proyectoId != null) 'proyecto_id': proyectoId,
      if (color != null) 'color': color,
      if (recordatorioOffsetMin != null)
        'recordatorio_offset_min': recordatorioOffsetMin,
      if (recordarEn != null) 'recordar_en': recordarEn.toUtc().toIso8601String(),
      if (regla != null) ...regla.toJson(),
    };
  }

  /// Reagenda la ventana móvil de recordatorios de toda la app: una pasada
  /// por cada evento. Best-effort — un fallo en uno no corta a los demás ni
  /// propaga.
  Future<void> refrescarVentanaRecordatorios() async {
    try {
      final todos = await listar();
      for (final e in todos) {
        try {
          await limpiarAlarmasLocales(e.id);
        } catch (_) {
          // Un evento problemático no debe impedir refrescar el resto.
        }
      }
    } catch (_) {
      // Sin red: la próxima apertura reintenta.
    }
  }

  /// Cancela todos los ids que el evento pudo agendar en la ventana (id base
  /// del evento + un id por día). Determinista por `(id, día)`. Nunca lanza:
  /// crear/editar/borrar un evento debe completarse igual.
  Future<void> limpiarAlarmasLocales(String id) async {
    try {
      final ids = idsCancelacionVentana(eventoId: id, ahora: DateTime.now());
      for (final nid in ids) {
        await _notif.cancelar(nid);
      }
    } catch (e) {
      debugPrint('Notif (eventos): efecto ignorado por error: $e');
    }
  }
}

/// Implementación vieja: endpoints `/api/v1/eventos` del cerebro.
class EventosRepositoryCerebro extends EventosRepository {
  EventosRepositoryCerebro(this._client, NotificacionesService notif)
      : super(notif);
  final MatixClient _client;

  List<Evento> _lista(List<dynamic> raw) => raw
      .cast<Map<String, dynamic>>()
      .map(Evento.fromJson)
      .toList(growable: false);

  String _query(AlcanceSerie alcance, DateTime? fecha) =>
      alcance == AlcanceSerie.todaSerie
          ? ''
          : '?alcance=${alcance.clave}'
              '${fecha != null ? '&ocurrencia_fecha=${fechaIso(fecha)}' : ''}';

  @override
  Future<List<Evento>> listar() async =>
      _lista(await _client.getList('/api/v1/eventos'));

  @override
  Future<List<Evento>> listarPapelera() async =>
      _lista(await _client.getList('/api/v1/eventos?papelera=true'));

  @override
  Future<Evento> obtener(String id) async =>
      Evento.fromJson(await _client.getOne('/api/v1/eventos/$id'));

  @override
  Future<Evento> crear({
    required String titulo,
    String? descripcion,
    required DateTime iniciaEn,
    DateTime? terminaEn,
    bool todoElDia = false,
    String? ubicacion,
    String? cursoId,
    String? proyectoId,
    String? color,
    int? recordatorioOffsetMin,
    ReglaRecurrencia? regla,
  }) async {
    final body = EventosRepository.filaNueva(
      titulo: titulo,
      descripcion: descripcion,
      iniciaEn: iniciaEn,
      terminaEn: terminaEn,
      todoElDia: todoElDia,
      ubicacion: ubicacion,
      cursoId: cursoId,
      proyectoId: proyectoId,
      color: color,
      recordatorioOffsetMin: recordatorioOffsetMin,
      regla: regla,
    );
    final e = Evento.fromJson(await _client.post('/api/v1/eventos', body));
    await limpiarAlarmasLocales(e.id);
    return e;
  }

  @override
  Future<Evento> actualizar(
    String id,
    Map<String, dynamic> cambios, {
    AlcanceSerie alcance = AlcanceSerie.todaSerie,
    DateTime? fecha,
  }) async {
    final j = await _client.patch(
      '/api/v1/eventos/$id${_query(alcance, fecha)}',
      cambios,
    );
    final e = Evento.fromJson(j);
    await limpiarAlarmasLocales(e.id);
    return e;
  }

  @override
  Future<void> borrar(
    String id, {
    AlcanceSerie alcance = AlcanceSerie.todaSerie,
    DateTime? fecha,
  }) async {
    await _client.delete('/api/v1/eventos/$id${_query(alcance, fecha)}');
    await limpiarAlarmasLocales(id);
  }

  @override
  Future<Evento> restaurar(String id) async {
    final e = Evento.fromJson(
      await _client.post('/api/v1/eventos/$id/restaurar', const {}),
    );
    await limpiarAlarmasLocales(e.id);
    return e;
  }

  @override
  Future<void> borrarPermanente(String id) async {
    await _client.delete('/api/v1/eventos/$id/permanente');
    await limpiarAlarmasLocales(id);
  }
}

/// Implementación nueva: tabla `eventos` + RPCs de
/// `supabase/migrations/0063_eventos_rpc.sql` (los alcances de serie, la
/// papelera y su validación viven en la base).
class EventosRepositorySupabase extends EventosRepository {
  /// Recibe el cliente PEREZOSO: el repo se crea al arrancar la app
  /// (`refrescarVentanaRecordatorios`) y un build sin Supabase no debe
  /// reventar al construirlo (ver `docs/Guia_Repos_Supabase.md`).
  EventosRepositorySupabase(this._cliente, NotificacionesService notif)
      : super(notif);
  final SupabaseClient Function() _cliente;
  SupabaseClient get _db => _cliente();

  /// Parámetros de la RPC `editar_evento`. Pura (testeable).
  static Map<String, dynamic> paramsEditar(
    String id,
    Map<String, dynamic> cambios,
    AlcanceSerie alcance,
    DateTime? fecha,
  ) =>
      {
        'p_id': id,
        'p_cambios': cambios,
        'p_alcance': alcance.clave,
        'p_fecha': fecha == null ? null : fechaIso(fecha),
      };

  /// Parámetros de la RPC `eliminar_evento`. Pura (testeable).
  static Map<String, dynamic> paramsEliminar(
    String id,
    AlcanceSerie alcance,
    DateTime? fecha,
  ) =>
      {
        'p_id': id,
        'p_alcance': alcance.clave,
        'p_fecha': fecha == null ? null : fechaIso(fecha),
      };

  @override
  Future<List<Evento>> listar() => errorLegibleEventos(() async {
        final filas = await _db
            .from('eventos')
            .select()
            .isFilter('eliminado_en', null)
            .order('inicia_en');
        return filas.map(Evento.fromJson).toList(growable: false);
      });

  @override
  Future<List<Evento>> listarPapelera() => errorLegibleEventos(() async {
        final filas = await _db
            .from('eventos')
            .select()
            .not('eliminado_en', 'is', null)
            .order('eliminado_en', ascending: false);
        return filas.map(Evento.fromJson).toList(growable: false);
      });

  @override
  Future<Evento> obtener(String id) => errorLegibleEventos(() async {
        final j = await _db.from('eventos').select().eq('id', id).single();
        return Evento.fromJson(j);
      });

  @override
  Future<Evento> crear({
    required String titulo,
    String? descripcion,
    required DateTime iniciaEn,
    DateTime? terminaEn,
    bool todoElDia = false,
    String? ubicacion,
    String? cursoId,
    String? proyectoId,
    String? color,
    int? recordatorioOffsetMin,
    ReglaRecurrencia? regla,
  }) async {
    final fila = EventosRepository.filaNueva(
      titulo: titulo,
      descripcion: descripcion,
      iniciaEn: iniciaEn,
      terminaEn: terminaEn,
      todoElDia: todoElDia,
      ubicacion: ubicacion,
      cursoId: cursoId,
      proyectoId: proyectoId,
      color: color,
      recordatorioOffsetMin: recordatorioOffsetMin,
      regla: regla,
    );
    final e = await errorLegibleEventos(() async => Evento.fromJson(
          await _db.from('eventos').insert(fila).select().single(),
        ));
    await limpiarAlarmasLocales(e.id);
    _avisarCambio();
    return e;
  }

  @override
  Future<Evento> actualizar(
    String id,
    Map<String, dynamic> cambios, {
    AlcanceSerie alcance = AlcanceSerie.todaSerie,
    DateTime? fecha,
  }) async {
    final res = await errorLegibleEventos(() async => _db.rpc(
          'editar_evento',
          params: paramsEditar(id, cambios, alcance, fecha),
        ));
    final e = Evento.fromJson(
      ((res as Map)['evento'] as Map).cast<String, dynamic>(),
    );
    await limpiarAlarmasLocales(id);
    _avisarCambio();
    return e;
  }

  @override
  Future<void> borrar(
    String id, {
    AlcanceSerie alcance = AlcanceSerie.todaSerie,
    DateTime? fecha,
  }) async {
    await errorLegibleEventos(() async => _db.rpc(
          'eliminar_evento',
          params: paramsEliminar(id, alcance, fecha),
        ));
    await limpiarAlarmasLocales(id);
    _avisarCambio();
  }

  @override
  Future<Evento> restaurar(String id) async {
    final res = await errorLegibleEventos(
      () async => _db.rpc('restaurar_evento', params: {'p_id': id}),
    );
    final e = Evento.fromJson((res as Map).cast<String, dynamic>());
    await limpiarAlarmasLocales(e.id);
    _avisarCambio();
    return e;
  }

  @override
  Future<void> borrarPermanente(String id) async {
    await errorLegibleEventos(
      // Solo lo que sigue en la papelera: si alguien lo recuperó mientras
      // la pantalla estaba abierta, no se borra un evento vivo.
      () async => _db
          .from('eventos')
          .delete()
          .eq('id', id)
          .not('eliminado_en', 'is', null),
    );
    await limpiarAlarmasLocales(id);
    _avisarCambio();
  }
}

/// Traduce los errores de las RPC de eventos: lanzan `PT400` / `PT404` con
/// el mensaje ya en español; el resto pasa por el traductor común. Pura.
MatixApiException traducirErrorEventos(PostgrestException e) {
  final code = e.code ?? '';
  if (code.startsWith('PT')) {
    final status = int.tryParse(code.substring(2));
    if (status != null) return MatixApiException(status, e.message);
  }
  return traducirPostgrest(e);
}

/// Ejecuta [op] convirtiendo los errores de Supabase en [MatixApiException],
/// que la UI ya sabe mostrar.
Future<T> errorLegibleEventos<T>(Future<T> Function() op) async {
  try {
    return await op();
  } on PostgrestException catch (e) {
    throw traducirErrorEventos(e);
  }
}
