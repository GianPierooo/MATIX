import 'dart:convert';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../../atajos/data/atajos_repository.dart' show AtajosAlmacen;
import '../../atajos/data/atajos_repository.dart' as atajos;
import '../../atajos/domain/atajo.dart' show normalizarFrase;
import '../conversar/asunto.dart';

/// Qué aprendió el asistente sin IA de las correcciones de Gian
/// (docs/Asistente_Sin_IA.md, fase 6). Ver `0110_asistente_alias.sql`.
enum TipoAlias {
  /// Cómo nombra una tarea ("dentsta") → su título ("llamar al dentista").
  termino,

  /// Una hora dicha sin a. m./p. m. ("h5") → 'am' o 'pm'.
  hora,

  /// Una frase que se entendía de dos formas → el comando que eligió.
  empate,
}

class AliasAprendido {
  const AliasAprendido({
    required this.tipo,
    required this.clave,
    required this.valor,
    this.usos = 0,
  });

  final TipoAlias tipo;
  final String clave;
  final String valor;
  final int usos;

  String get id => '${tipo.name}|$clave';

  factory AliasAprendido.fromJson(Map<String, dynamic> j) => AliasAprendido(
    tipo: TipoAlias.values.byName(j['tipo'] as String),
    clave: j['clave'] as String,
    valor: j['valor'] as String,
    usos: (j['usos'] as num?)?.toInt() ?? 0,
  );

  Map<String, dynamic> toJson() => {
    'tipo': tipo.name,
    'clave': clave,
    'valor': valor,
    'usos': usos,
  };

  /// Cómo se cuenta en Ajustes ("Lo que Matix aprendió").
  String describir() => switch (tipo) {
    TipoAlias.termino => '«$clave» es la tarea «$valor»',
    TipoAlias.hora when clave.contains(' ') =>
      'en ${Asunto.de(clave.split(' ').last).plural}, a las ${clave.split(' ').first.substring(1)} es ${valor == 'am' ? 'de la mañana' : 'de la tarde o noche'}',
    TipoAlias.hora =>
      'a las ${clave.substring(1)} es ${valor == 'am' ? 'de la mañana' : 'de la tarde o noche'}',
    TipoAlias.empate when valor.startsWith('tipo:') =>
      '«$clave» va como ${valor.substring(5)}',
    TipoAlias.empate when valor.startsWith('oido:') =>
      'si oigo «${clave.replaceFirst('oi ', '')}», es «${valor.substring(5)}»'
          '${usos < 2 ? ' (visto una vez)' : ''}',
    TipoAlias.empate => '«$clave» → $valor',
  };
}

/// Clave de [TipoAlias.hora] para una hora del reloj (1 a 12).
String claveHora(int h24) => 'h${h24 % 12 == 0 ? 12 : h24 % 12}';

/// Alias y frases no entendidas, offline-first como los atajos
/// ([atajos.AtajosRepository]): el chat consulta la copia local al instante;
/// los cambios se encolan y suben a Supabase cuando hay red. Las frases no
/// entendidas solo se suben (nunca van a logs).
class AprendizajeRepository {
  AprendizajeRepository({
    required AprendizajeRemoto remoto,
    AtajosAlmacen? almacen,
    this.enPausa = _nunca,
  }) : _remoto = remoto,
       _almacen = almacen ?? atajos.AtajosAlmacenPrefs();

  final AprendizajeRemoto _remoto;

  /// Pausó que Matix aprenda de cómo habla: ni usa lo sabido ni aprende. Lo
  /// que ya estaba no se borra. Al llegar core/aprender (rama de BASE) se
  /// conecta en [aprendizajeRepoProvider] con
  /// `estaPausada(AreaAprender.chat)`.
  final bool Function() enPausa;
  static bool _nunca() => false;

  final AtajosAlmacen _almacen;

  static const _kAlias = 'asistente_alias_v1';
  static const _kPendientes = 'asistente_alias_pendientes_v1';
  static const _kNoEntendido = 'asistente_no_entendido_v1';

  /// Frases más largas no se guardan: no son un pedido, son un texto.
  static const largoMaxFrase = 300;

  Map<String, AliasAprendido>? _local;
  List<Map<String, dynamic>> _pendientes = [];
  Map<String, Map<String, dynamic>> _noEntendidas = {};
  bool _sincronizado = false;

  Future<Map<String, AliasAprendido>> _cargar() async {
    final ya = _local;
    if (ya != null) return ya;
    List<dynamic> leer(String? crudo) =>
        crudo == null ? const [] : jsonDecode(crudo) as List;
    final mapa = <String, AliasAprendido>{};
    for (final j in leer(await _almacen.leer(_kAlias))) {
      final a = AliasAprendido.fromJson(Map<String, dynamic>.from(j as Map));
      mapa[a.id] = a;
    }
    _pendientes = [
      for (final j in leer(await _almacen.leer(_kPendientes)))
        Map<String, dynamic>.from(j as Map),
    ];
    _noEntendidas = {
      for (final j in leer(await _almacen.leer(_kNoEntendido)))
        (j as Map)['frase_norm'] as String: Map<String, dynamic>.from(j),
    };
    return _local = mapa;
  }

  Future<void> _persistir() async {
    await _almacen.escribir(
      _kAlias,
      jsonEncode([for (final a in _local!.values) a.toJson()]),
    );
    await _almacen.escribir(_kPendientes, jsonEncode(_pendientes));
    await _almacen.escribir(
      _kNoEntendido,
      jsonEncode(_noEntendidas.values.toList()),
    );
  }

  /// Escrituras y sincronización en fila (igual que los atajos): una bajada
  /// de Supabase no pisa lo que se acaba de aprender.
  Future<void> _fila = Future.value();

  Future<T> _enFila<T>(Future<T> Function() accion) {
    final r = _fila.then((_) => accion());
    _fila = r.then((_) {}, onError: (_) {});
    return r;
  }

  /// El valor aprendido para ([tipo], [clave]) o null. Solo lee la copia
  /// local; la primera vez sincroniza en segundo plano.
  Future<String?> alias(TipoAlias tipo, String clave) async {
    final local = await _cargar();
    if (!_sincronizado) {
      _sincronizado = true;
      // ignore: unawaited_futures
      sincronizar().catchError((_) {});
    }
    return enPausa() ? null : local['${tipo.name}|${_clave(tipo, clave)}']?.valor;
  }

  /// Carga la copia local para poder usar [aliasYa] mientras se escribe.
  Future<void> preparar() async => alias(TipoAlias.hora, 'h1');

  /// Como [alias] pero al instante; null si aún no se cargó ([preparar]).
  String? aliasYa(TipoAlias tipo, String clave) =>
      yaAprendido(tipo, clave)?.valor;

  AliasAprendido? yaAprendido(TipoAlias tipo, String clave) =>
      enPausa() ? null : _local?['${tipo.name}|${_clave(tipo, clave)}'];

  static String _clave(TipoAlias tipo, String clave) =>
      tipo == TipoAlias.hora ? clave : normalizarFrase(clave);

  /// Aprende (o refuerza) un alias. Best-effort: sin red queda en cola.
  /// [suma]: cuánto vale esta vez (enseñarlo hablando vale por dos).
  Future<void> aprender(
    TipoAlias tipo,
    String clave,
    String valor, {
    int suma = 1,
  }) => _enFila(() async {
        final k = _clave(tipo, clave);
        if (k.isEmpty || valor.trim().isEmpty) return;
        // Enseñado a propósito sí se guarda, para cuando quite la pausa.
        if (enPausa() && suma < 2) return;
        final local = await _cargar();
        final previo = local['${tipo.name}|$k'];
        final a = AliasAprendido(
          tipo: tipo,
          clave: k,
          valor: valor,
          usos: previo != null && previo.valor == valor
              ? previo.usos + suma
              : suma,
        );
        local[a.id] = a;
        _encolar({'alias': a.toJson()}, a.id);
        await _persistir();
        await _subirSinRomper();
      });

  /// Clave de la última palabra aprendida; solo en memoria.
  String? ultimaPalabra;

  /// Todo lo que ya está en la copia local, al instante.
  Iterable<AliasAprendido> get yaTodo =>
      enPausa() ? const [] : _local?.values ?? const [];

  /// Lo deshizo: pierde una vez, y sin ninguna se olvida.
  Future<void> bajar(AliasAprendido a) => a.usos <= 1
      ? olvidar(a)
      : _enFila(() async {
          final local = await _cargar();
          final b = AliasAprendido(
            tipo: a.tipo,
            clave: a.clave,
            valor: a.valor,
            usos: (a.usos > 2 ? 2 : a.usos) - 1,
          );
          local[b.id] = b;
          _encolar({'alias': b.toJson()}, b.id);
          await _persistir();
          await _subirSinRomper();
        });

  Future<void> olvidar(AliasAprendido a) => _enFila(() async {
    final local = await _cargar();
    local.remove(a.id);
    _encolar({'borrar': a.toJson()}, a.id);
    await _persistir();
    await _subirSinRomper();
  });

  /// Todo lo aprendido, lo más usado primero. Sin red, la copia local.
  Future<List<AliasAprendido>> listar() async {
    try {
      await sincronizar();
    } catch (_) {}
    return (await _cargar()).values.toList()
      ..sort((a, b) => b.usos.compareTo(a.usos));
  }

  /// Anota una frase que no se entendió (solo en la base, nunca en logs).
  Future<void> anotarNoEntendido(String frase) => _enFila(() async {
    final f = frase.trim();
    final norm = normalizarFrase(f);
    if (norm.isEmpty || f.length > largoMaxFrase) return;
    await _cargar();
    final previo = _noEntendidas[norm];
    _noEntendidas[norm] = {
      'frase': f,
      'frase_norm': norm,
      'veces': ((previo?['veces'] as int?) ?? 0) + 1,
    };
    await _persistir();
    await _subirSinRomper();
  });

  /// Sube lo pendiente y baja los alias de Supabase. Lanza si no hay red.
  Future<void> sincronizar() => _enFila(() async {
    await _cargar();
    await _subir();
    final remotos = await _remoto.listarAlias();
    final mapa = {for (final a in remotos) a.id: a};
    for (final p in _pendientes) {
      _aplicar(p, mapa);
    }
    _local = mapa;
    await _persistir();
  });

  void _encolar(Map<String, dynamic> p, String id) {
    _pendientes
      ..removeWhere((x) => _idDe(x) == id)
      ..add(p);
  }

  static String _idDe(Map<String, dynamic> p) => AliasAprendido.fromJson(
    Map<String, dynamic>.from((p['alias'] ?? p['borrar']) as Map),
  ).id;

  static void _aplicar(
    Map<String, dynamic> p,
    Map<String, AliasAprendido> mapa,
  ) {
    final borrar = p['borrar'] != null;
    final a = AliasAprendido.fromJson(
      Map<String, dynamic>.from((p['alias'] ?? p['borrar']) as Map),
    );
    if (borrar) {
      mapa.remove(a.id);
    } else {
      mapa[a.id] = a;
    }
  }

  Future<void> _subir() async {
    while (_pendientes.isNotEmpty) {
      final p = _pendientes.first;
      final a = AliasAprendido.fromJson(
        Map<String, dynamic>.from((p['alias'] ?? p['borrar']) as Map),
      );
      if (p['borrar'] != null) {
        await _remoto.borrarAlias(a);
      } else {
        await _remoto.upsertAlias(a);
      }
      _pendientes.removeAt(0);
      await _persistir();
    }
    while (_noEntendidas.isNotEmpty) {
      final n = _noEntendidas.values.first;
      await _remoto.anotarNoEntendido(
        n['frase'] as String,
        n['frase_norm'] as String,
        n['veces'] as int,
      );
      _noEntendidas.remove(n['frase_norm']);
      await _persistir();
    }
  }

  Future<void> _subirSinRomper() async {
    try {
      await _subir();
    } catch (_) {
      // Sin red: queda en cola para la próxima.
    }
  }
}

/// Dónde vive lo aprendido en la nube.
abstract class AprendizajeRemoto {
  Future<List<AliasAprendido>> listarAlias();
  Future<void> upsertAlias(AliasAprendido a);
  Future<void> borrarAlias(AliasAprendido a);
  Future<void> anotarNoEntendido(String frase, String fraseNorm, int veces);
}

class AprendizajeRemotoSupabase implements AprendizajeRemoto {
  AprendizajeRemotoSupabase(this._db);
  final SupabaseClient Function() _db;

  static const _tabla = 'asistente_alias';

  @override
  Future<List<AliasAprendido>> listarAlias() async {
    final filas = await _db().from(_tabla).select('tipo, clave, valor, usos');
    return filas.map(AliasAprendido.fromJson).toList(growable: false);
  }

  @override
  Future<void> upsertAlias(AliasAprendido a) =>
      _db().from(_tabla).upsert(a.toJson(), onConflict: 'tipo,clave');

  @override
  Future<void> borrarAlias(AliasAprendido a) =>
      _db().from(_tabla).delete().eq('tipo', a.tipo.name).eq('clave', a.clave);

  @override
  Future<void> anotarNoEntendido(String frase, String fraseNorm, int veces) =>
      _db().rpc(
        'anotar_no_entendido',
        params: {'p_frase': frase, 'p_frase_norm': fraseNorm, 'p_veces': veces},
      );
}
