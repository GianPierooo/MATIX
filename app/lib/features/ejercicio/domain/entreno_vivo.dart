/// El entreno en vivo: qué ejercicio va, qué serie (X de N), lo registrado y
/// el descanso en curso. Inmutable y puro: la pantalla solo guarda el estado
/// y llama a estas transiciones.
library;

import 'rutina.dart';
import 'sesion.dart';
import 'temporizador.dart';

class EntrenoVivo {
  const EntrenoVivo({
    required this.titulo,
    required this.ejercicios,
    required this.inicio,
    this.rutinaId,
    this.indice = 0,
    this.serie = 1,
    this.registros = const [],
    this.descanso,
  });

  factory EntrenoVivo.empezar(
    String titulo,
    List<EjercicioRutina> ejercicios,
    DateTime ahora, {
    String? rutinaId,
  }) => EntrenoVivo(
    titulo: titulo,
    ejercicios: ejercicios,
    inicio: ahora,
    rutinaId: rutinaId,
  );

  final String titulo;
  final String? rutinaId;
  final List<EjercicioRutina> ejercicios;
  final DateTime inicio;
  final int indice;

  /// Serie en curso, desde 1.
  final int serie;
  final List<SerieRegistrada> registros;
  final Descanso? descanso;

  bool get terminado => indice >= ejercicios.length;

  EjercicioRutina? get actual => terminado ? null : ejercicios[indice];

  EjercicioRutina? get siguiente =>
      indice + 1 < ejercicios.length ? ejercicios[indice + 1] : null;

  int get totalSeries => ejercicios.fold(0, (s, e) => s + e.series);

  int get seriesHechas => registros.length;

  double get progreso => totalSeries == 0 ? 1 : seriesHechas / totalSeries;

  /// "Serie 2 de 4".
  String get textoSerie =>
      actual == null ? 'Listo' : 'Serie $serie de ${actual!.series}';

  EntrenoVivo _copy({
    List<EjercicioRutina>? ejercicios,
    int? indice,
    int? serie,
    List<SerieRegistrada>? registros,
    Descanso? descanso,
    bool sinDescanso = false,
  }) => EntrenoVivo(
    titulo: titulo,
    rutinaId: rutinaId,
    ejercicios: ejercicios ?? this.ejercicios,
    inicio: inicio,
    indice: indice ?? this.indice,
    serie: serie ?? this.serie,
    registros: registros ?? this.registros,
    descanso: sinDescanso ? null : (descanso ?? this.descanso),
  );

  /// Registra la serie en curso y avanza. Arranca el descanso del ejercicio
  /// salvo tras la última serie del entreno.
  EntrenoVivo registrar(
    DateTime ahora, {
    int? reps,
    int? segundos,
    double? lastreKg,
  }) {
    final e = actual;
    if (e == null) return this;
    final r = SerieRegistrada(
      ejercicio: e.nombre,
      progresion: e.progresion,
      nivel: e.nivel,
      orden: indice,
      serie: serie,
      reps: e.tipo == TipoEjercicio.tiempo ? null : reps,
      segundos: e.tipo == TipoEjercicio.tiempo ? segundos : null,
      lastreKg: lastreKg != null && lastreKg > 0 ? lastreKg : null,
    );
    final ultimaDelEj = serie >= e.series;
    final nuevoIndice = ultimaDelEj ? indice + 1 : indice;
    final nuevaSerie = ultimaDelEj ? 1 : serie + 1;
    final fin = nuevoIndice >= ejercicios.length;
    return _copy(
      indice: nuevoIndice,
      serie: nuevaSerie,
      registros: [...registros, r],
      descanso: fin || e.descansoSeg <= 0
          ? null
          : Descanso(
              inicio: ahora,
              duracion: Duration(seconds: e.descansoSeg),
            ),
      sinDescanso: fin || e.descansoSeg <= 0,
    );
  }

  /// Salta lo que queda del ejercicio actual (sin registrar).
  EntrenoVivo saltarEjercicio() =>
      terminado ? this : _copy(indice: indice + 1, serie: 1, sinDescanso: true);

  /// Cambia el ejercicio en curso por otro (una alternativa): las series
  /// que faltan son del nuevo; lo ya registrado queda con su nombre.
  EntrenoVivo cambiarActual(EjercicioRutina nuevo) {
    if (terminado) return this;
    final lista = [...ejercicios]..[indice] = nuevo;
    return _copy(ejercicios: lista);
  }

  /// Corta el descanso.
  EntrenoVivo sinDescanso() => _copy(sinDescanso: true);

  EntrenoVivo ajustarDescanso(DateTime ahora, int segundos) => descanso == null
      ? this
      : _copy(descanso: descanso!.ajustar(ahora, segundos));

  /// Deshace la última serie registrada: vuelve a esa serie.
  EntrenoVivo deshacer() {
    if (registros.isEmpty) return this;
    final u = registros.last;
    return _copy(
      indice: u.orden,
      serie: u.serie,
      registros: registros.sublist(0, registros.length - 1),
      sinDescanso: true,
    );
  }

  /// Marca cuánto costó la última serie (RIR: las que te sobraban).
  EntrenoVivo marcarEsfuerzo(int? rir) {
    if (registros.isEmpty) return this;
    return _copy(
      registros: [
        ...registros.sublist(0, registros.length - 1),
        registros.last.conRir(rir),
      ],
    );
  }

  /// Termina ya (se guarda lo registrado).
  EntrenoVivo terminar() =>
      _copy(indice: ejercicios.length, serie: 1, sinDescanso: true);

  /// La sesión para guardar.
  Sesion aSesion(DateTime ahora, DateTime diaLima) => Sesion(
    tipo: TipoSesion.calistenia,
    titulo: titulo,
    rutinaId: rutinaId,
    dia: diaLima,
    inicio: inicio,
    fin: ahora,
    minutos: ahora.difference(inicio).inMinutes,
    series: registros,
  );
}

/// El número con el que arranca el contador de una serie: lo de la última
/// vez en esa misma serie, si no la última serie que hizo, si no la meta.
int valorInicial(
  EjercicioRutina e,
  int serie,
  List<SerieRegistrada> ultimaVez,
) {
  int? de(SerieRegistrada s) =>
      e.tipo == TipoEjercicio.tiempo ? s.segundos : s.reps;
  for (final s in ultimaVez) {
    if (s.serie == serie && de(s) != null) return de(s)!;
  }
  for (final s in ultimaVez.reversed) {
    if (de(s) != null) return de(s)!;
  }
  return e.tipo == TipoEjercicio.tiempo ? e.segundos : e.repsMax;
}
