import '../../../core/comandos/fechas_ampliadas.dart';
import '../../finanzas/domain/deudas.dart' show OrdenDeuda, detectarDeuda;
import 'momentos.dart';
import 'plata_y_metas.dart' show MetaDicha, PagoDicho;

/// Qué es cada cosa que se dijo.
enum TipoCosa {
  tarea,
  evento,
  gasto,
  ingreso,
  transferencia,
  deuda,

  /// Algo por pagar: "mañana pago 80 de internet".
  pago,
  meta,
  comida,
  agua,
  peso,
  sueno,
  entreno,
  apunte,
  alarma,
  pregunta,
  orden,
  charla;

  bool get esPlata => this == gasto || this == ingreso || this == transferencia;

  /// Ya ocurrió: su fecha mira hacia atrás.
  bool get esPasado =>
      esPlata ||
      this == deuda ||
      this == comida ||
      this == agua ||
      this == peso ||
      this == sueno ||
      this == entreno;
}

/// Una cosa entendida dentro de lo que se dijo. "gasté 25 en taxi, reunión
/// con Ana el viernes 4pm y comprar pan" son tres.
class Cosa {
  const Cosa({
    required this.tipo,
    required this.texto,
    required this.titulo,
    this.inicio,
    this.conHora = false,
    this.fin,
    this.alternativa,
    this.recurrencia,
    this.monto,
    this.heredado = false,
    this.segura = true,
    this.anual = false,
    this.noVa,
    this.franja,
    this.noAntes,
    this.dudaHora = false,
    this.momento,
    this.pago,
    this.meta,
    this.deuda,
  });

  /// La deuda corregida a mano; null = la que dice [texto].
  final OrdenDeuda? deuda;

  OrdenDeuda? orden([double? tipoCambio]) =>
      deuda ?? detectarDeuda(texto, tipoCambio: tipoCambio);

  /// Cómo se paga; el monto y el día que valen son los de la cosa.
  final PagoDicho? pago;

  /// Qué meta es; la cantidad y el límite que valen son los de la cosa.
  final MetaDicha? meta;

  /// "saliendo del trabajo": la hora la pone la agenda al guardar.
  final MomentoDicho? momento;

  /// "a las 7" sin pista de si es de mañana o de noche: hay que preguntar.
  final bool dudaHora;

  /// "mañana en la tarde": 'mañana', 'tarde' o 'noche' cuando no dijo hora.
  final String? franja;

  /// "esta semana no puedo": primer día (de Lima) en que sí podría.
  final DateTime? noAntes;

  /// "no hay clase": lo que se puede pedir para quitarla de la agenda.
  final String? noVa;

  final TipoCosa tipo;

  /// El trozo, ya completo por sí solo: "8 en pasaje" llega como "gasté 8 en
  /// pasaje". Es lo que leen los parsers de cada área.
  final String texto;

  /// Título limpio (sin fecha ni "recuérdame").
  final String titulo;

  /// Hora de pared de Lima. Para dormir: cuándo se acostó.
  final DateTime? inicio;

  /// Si dijo una hora (sin ella, [inicio] solo vale por el día).
  final bool conHora;

  /// Fin del rango. Para dormir: cuándo se despertó.
  final DateTime? fin;

  /// La otra lectura de "a las 7" (a. m. o p. m.).
  final DateTime? alternativa;
  final RecurrenciaLeida? recurrencia;
  final double? monto;

  /// El día vino de otra parte de la frase ("mañana dentista a las 5 y
  /// comprar pan"): se muestra para que lo confirme.
  final bool heredado;

  /// false = no calzó con nada claro; se ofrece como tarea.
  final bool segura;

  /// Se repite cada año (cumpleaños).
  final bool anual;

  Cosa copyWith({
    TipoCosa? tipo,
    String? texto,
    String? titulo,
    DateTime? inicio,
    bool? conHora,
    double? monto,
    bool? segura,
    DateTime? noAntes,
    bool sinFin = false,
    bool sinAlternativa = false,
    bool sinFecha = false,
    bool sinRecurrencia = false,
    bool? dudaHora,
    MomentoDicho? momento,
    bool sinMomento = false,
    MetaDicha? meta,
    PagoDicho? pago,
    RecurrenciaLeida? recurrencia,
    OrdenDeuda? deuda,
    bool? heredado,
  }) => Cosa(
    deuda: deuda ?? this.deuda,
    tipo: tipo ?? this.tipo,
    texto: texto ?? this.texto,
    titulo: titulo ?? this.titulo,
    inicio: sinFecha ? null : inicio ?? this.inicio,
    conHora: conHora ?? this.conHora,
    fin: sinFin ? null : fin,
    alternativa: sinAlternativa ? null : alternativa,
    recurrencia: sinRecurrencia ? null : recurrencia ?? this.recurrencia,
    monto: monto ?? this.monto,
    heredado: heredado ?? this.heredado,
    segura: segura ?? this.segura,
    anual: anual,
    noVa: noVa,
    franja: sinFecha || sinMomento || (conHora ?? this.conHora)
        ? null
        : franja,
    noAntes: noAntes ?? this.noAntes,
    momento: sinMomento ? null : momento ?? this.momento,
    dudaHora: !sinFecha && !sinAlternativa && (dudaHora ?? this.dudaHora),
    pago: pago ?? this.pago,
    meta: meta ?? this.meta,
  );

  /// Cambia el día u hora a mano: el fin de un rango se corre igual y ya no
  /// hay otra lectura que ofrecer.
  Cosa moverA(DateTime nuevo, {required bool conHora}) => Cosa(
    deuda: deuda,
    tipo: tipo,
    texto: texto,
    titulo: titulo,
    inicio: nuevo,
    conHora: conHora,
    fin: fin == null || inicio == null
        ? null
        : nuevo.add(fin!.difference(inicio!)),
    recurrencia: recurrencia,
    monto: monto,
    segura: segura,
    anual: anual,
    franja: conHora ? null : franja,
    pago: pago,
    meta: meta,
  );

  /// La otra lectura de la hora ("a las 7" de la noche en vez de la mañana);
  /// la de antes queda como alternativa.
  Cosa conLaOtra() {
    final otra = alternativa, i = inicio;
    if (otra == null || i == null) return this;
    return Cosa(
      tipo: tipo,
      texto: texto,
      titulo: titulo,
      inicio: otra,
      conHora: conHora,
      fin: fin?.add(otra.difference(i)),
      alternativa: i,
      recurrencia: recurrencia,
      monto: monto,
      heredado: heredado,
      segura: segura,
      anual: anual,
    );
  }

  /// Dijo una parte del día y ninguna hora: se le propone una al guardar.
  bool get pideHora =>
      (tipo == TipoCosa.tarea || tipo == TipoCosa.evento) &&
      inicio != null &&
      !conHora &&
      fin == null &&
      noAntes == null &&
      (franja != null || momento != null);

  DateTime? get dia => inicio == null
      ? null
      : DateTime.utc(inicio!.year, inicio!.month, inicio!.day);

  @override
  String toString() =>
      'Cosa(${tipo.name}, "$titulo", $inicio${conHora ? '' : ' sin hora'}, '
      '$monto, <$texto>)';
}
