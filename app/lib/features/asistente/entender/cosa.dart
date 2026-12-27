import '../../../core/comandos/fechas_ampliadas.dart';
import '../../finanzas/domain/deudas.dart' show AccionDeuda, DireccionDeuda, OrdenDeuda, detectarDeuda;
import '../../finanzas/presentation/formato_finanzas.dart' show montoMoneda;
import '../../finanzas/domain/moneda.dart' show Moneda;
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

/// Plata entre varios que dijo sin decir cuánto le toca a cada quien. Mientras
/// una cosa lo lleve no se guarda: se pregunta.
class Reparto {
  const Reparto({
    required this.total,
    this.personas = const [],
    this.debo = false,
    this.conmigo = false,
    this.pagado = false,
    this.entero = false,
    this.abono = false,
    this.cadaCual = false,
    this.dolares = false,
    this.acreedor = '',
    this.entre,
    this.gasto,
    this.nota = '',
    this.dia,
    this.plazo,
  });

  /// El monto que dijo.
  final double total;

  /// Quiénes le deben (o a quiénes debe). Vacía si no dijo los nombres.
  final List<String> personas;
  final bool debo;

  /// Él también entra en el reparto: "entre Ana y yo", "somos tres".
  final bool conmigo;

  /// Ya pagó la cuenta de todos: lo suyo es un gasto.
  final bool pagado;

  /// El gasto se anota entero aunque le deban una parte.
  final bool entero;

  /// No es una deuda nueva: devolvieron, o devolvió, parte de la que había.
  final bool abono;

  /// Dijo cuánto le debe cada uno, no tiene que sumar lo que pagó.
  final bool cadaCual;

  /// El total y las partes van en dólares.
  final bool dolares;

  String dinero(double v) => montoMoneda(v, dolares ? Moneda.usd : Moneda.pen);

  /// A quién le deben entre varios.
  final String acreedor;

  /// Entre cuántos, si se sabe.
  final int? entre;
  final Cosa? gasto;
  final String nota;
  final String? dia;
  final String? plazo;

  /// Cuántos le deben, contando los que no nombró.
  int get _otros => personas.isNotEmpty ? personas.length : (entre ?? 2) - 1;

  static double _c(double v) => (v * 100).round() / 100;

  List<double>? get iguales {
    final e = entre;
    if (e == null) return null;
    final p = _c(total / e);
    if (conmigo && !pagado) return [p];
    if (personas.isEmpty) return [_c(p * (e - 1))];
    return [
      for (var i = 0; i < personas.length; i++)
        // El céntimo que no se puede partir va en el primero.
        i == 0 && !conmigo ? _c(total - p * (e - 1)) : p,
    ];
  }

  /// [v] de cada uno. null si no cabe en lo que pagó.
  List<double>? cada(double v) {
    if (conmigo && !pagado) return v <= total ? [v] : null;
    if (pagado && v * _otros > total + .02) return null;
    return personas.isEmpty
        ? [_c(v * _otros)]
        : [for (final _ in personas) v];
  }

  /// Lo que deben los demás si a él le tocan [mio].
  List<double>? quitando(double mio) {
    final resto = _c(total - mio);
    if (resto < 0) return null;
    if (personas.length < 2) return [resto];
    // Entre varios y sin decir cuánto cada uno, tampoco se adivina.
    return null;
  }

  /// Lo que se ofrece de un toque.
  List<({String etiqueta, List<double> partes})> get opciones {
    final a = conmigo || !debo || abono ? '' : 'a ';
    final i = iguales;
    if (pagado) {
      return [
        if (i != null)
          (
            etiqueta: '${dinero(_c(total / entre!))} cada uno',
            partes: i,
          ),
        (
          etiqueta: 'Nadie me debe',
          partes: [for (var k = 0; k < (personas.isEmpty ? 1 : personas.length); k++) 0],
        ),
      ];
    }
    if (conmigo) {
      return [
        if (i != null) (etiqueta: 'Me tocan ${dinero(i.single)}', partes: i),
        (etiqueta: 'Debo los ${dinero(total)}', partes: [total]),
      ];
    }
    return [
      (etiqueta: '${dinero(_c(total / personas.length))} ${a}cada uno', partes: i!),
      (
        etiqueta: '${dinero(total)} ${a}cada uno',
        partes: [for (final _ in personas) total],
      ),
    ];
  }

  Reparto con({String? nota, String? dia, DateTime? vence, int? entre, bool? dolares}) => Reparto(
    total: total,
    personas: personas,
    debo: debo,
    conmigo: conmigo,
    pagado: pagado,
    entero: entero,
    abono: abono,
    cadaCual: cadaCual,
    dolares: dolares ?? this.dolares,
    acreedor: acreedor,
    entre: entre ?? this.entre,
    gasto: gasto,
    nota: nota ?? this.nota,
    dia: dia ?? this.dia,
    plazo: vence == null
        ? plazo
        : const OrdenDeuda(AccionDeuda.prestamo, DireccionDeuda.debo, '', null)
              .corregida(
                direccion: DireccionDeuda.debo,
                persona: '',
                monto: null,
                vence: vence,
              )
              .plazo,
  );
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
    this.reparto,
  });

  /// Falta decir cómo se reparte. Corregir la deuda a mano lo resuelve.
  final Reparto? reparto;

  /// La deuda corregida a mano; null = la que dice [texto].
  final OrdenDeuda? deuda;

  OrdenDeuda? orden([double? tipoCambio]) =>
      deuda?.alCambio(tipoCambio) ?? detectarDeuda(texto, tipoCambio: tipoCambio);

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
    reparto: deuda == null && (tipo ?? this.tipo) == this.tipo ? reparto : null,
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
    reparto: reparto,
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
