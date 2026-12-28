import 'package:supabase_flutter/supabase_flutter.dart';

import '../../metas/domain/meta.dart' show diaDesdeIso, diaIso;
import '../domain/repaso.dart';

enum TipoPractica { repaso, repetir, minuto, escuchar }

class Practica {
  const Practica({
    required this.id,
    required this.dia,
    required this.tipo,
    this.cuenta = 0,
    this.tema,
    this.notas,
    this.archivo,
  });
  final String id;
  final DateTime dia;
  final TipoPractica tipo;

  /// Frases, palabras entendidas o segundos, según el tipo.
  final int cuenta;
  final String? tema;
  final String? notas;

  /// Nombre del audio en ESTE teléfono (no se sube).
  final String? archivo;

  factory Practica.fromJson(Map<String, dynamic> j) => Practica(
    id: j['id'] as String,
    dia: diaDesdeIso(j['dia']) ?? DateTime.utc(2026),
    tipo: TipoPractica.values.asNameMap()[j['tipo']] ?? TipoPractica.repaso,
    cuenta: (j['cuenta'] as num?)?.toInt() ?? 0,
    tema: j['tema'] as String?,
    notas: j['notas'] as String?,
    archivo: j['archivo'] as String?,
  );
}

class Fuente {
  const Fuente({
    required this.id,
    required this.titulo,
    this.enlace,
    this.veces = 0,
    this.entendi,
  });
  final String id;
  final String titulo;
  final String? enlace;
  final int veces;
  final int? entendi;

  factory Fuente.fromJson(Map<String, dynamic> j) => Fuente(
    id: j['id'] as String,
    titulo: j['titulo'] as String? ?? '',
    enlace: j['enlace'] as String?,
    veces: (j['veces'] as num?)?.toInt() ?? 0,
    entendi: (j['entendi'] as num?)?.toInt(),
  );
}

/// Lo que guarda la sección de inglés (0125_idiomas_y_habitos.sql).
abstract class IdiomasRepository {
  Future<List<Tarjeta>> tarjetas();
  Future<void> guardarTarjeta(Tarjeta t);
  Future<void> agregarFrase(String es, String texto, DateTime hoy);
  Future<void> borrarFrase(String id);

  Future<List<Practica>> practicas();
  Future<void> anotarPractica(
    TipoPractica tipo,
    DateTime hoy, {
    int cuenta = 0,
    String? tema,
    String? notas,
    String? archivo,
  });
  Future<void> borrarPractica(String id);

  Future<List<Fuente>> fuentes();
  Future<void> agregarFuente(String titulo, String? enlace);
  Future<void> marcarEscuchada(Fuente f, int entendi, DateTime hoy);
  Future<void> borrarFuente(String id);
}

class IdiomasRepositorySupabase implements IdiomasRepository {
  IdiomasRepositorySupabase(this._db);
  final SupabaseClient _db;
  static const _idioma = 'en';

  @override
  Future<List<Tarjeta>> tarjetas() async {
    final f = await _db
        .from('idioma_tarjetas')
        .select()
        .eq('idioma', _idioma)
        .order('creado_en');
    return f.map(Tarjeta.desdeFila).nonNulls.toList();
  }

  @override
  Future<void> guardarTarjeta(Tarjeta t) async {
    if (t.clave != null) {
      // Repetir el envío no la duplica: hay una fila por frase del curso.
      await _db.from('idioma_tarjetas').upsert({
        'idioma': _idioma,
        'clave': t.clave,
        'empezada': diaIso(t.empezada),
        ...t.cambios,
      }, onConflict: 'idioma,clave');
    } else {
      await _db.from('idioma_tarjetas').update(t.cambios).eq('id', t.id!);
    }
  }

  @override
  Future<void> agregarFrase(String es, String texto, DateTime hoy) =>
      _db.from('idioma_tarjetas').insert({
        'idioma': _idioma,
        'es': es.trim(),
        'texto': texto.trim(),
        'toca': diaIso(hoy),
        'empezada': diaIso(hoy),
      });

  @override
  Future<void> borrarFrase(String id) =>
      _db.from('idioma_tarjetas').delete().eq('id', id);

  @override
  Future<List<Practica>> practicas() async {
    final f = await _db
        .from('idioma_practicas')
        .select()
        .eq('idioma', _idioma)
        .order('creado_en', ascending: false)
        .limit(400);
    return f.map(Practica.fromJson).toList();
  }

  @override
  Future<void> anotarPractica(
    TipoPractica tipo,
    DateTime hoy, {
    int cuenta = 0,
    String? tema,
    String? notas,
    String? archivo,
  }) => _db.from('idioma_practicas').insert({
    'idioma': _idioma,
    'dia': diaIso(hoy),
    'tipo': tipo.name,
    'cuenta': cuenta,
    'tema': tema,
    'notas': notas,
    'archivo': archivo,
  });

  @override
  Future<void> borrarPractica(String id) =>
      _db.from('idioma_practicas').delete().eq('id', id);

  @override
  Future<List<Fuente>> fuentes() async {
    final f = await _db
        .from('idioma_fuentes')
        .select()
        .eq('idioma', _idioma)
        .order('ultima', ascending: false, nullsFirst: true)
        .order('creado_en', ascending: false);
    return f.map(Fuente.fromJson).toList();
  }

  @override
  Future<void> agregarFuente(String titulo, String? enlace) => _db
      .from('idioma_fuentes')
      .insert({'idioma': _idioma, 'titulo': titulo.trim(), 'enlace': enlace});

  @override
  Future<void> marcarEscuchada(Fuente f, int entendi, DateTime hoy) => _db
      .from('idioma_fuentes')
      .update({'veces': f.veces + 1, 'entendi': entendi, 'ultima': diaIso(hoy)})
      .eq('id', f.id);

  @override
  Future<void> borrarFuente(String id) =>
      _db.from('idioma_fuentes').delete().eq('id', id);
}
