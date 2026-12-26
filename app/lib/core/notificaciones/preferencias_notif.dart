/// Preferencias de notificaciones de Matix (Más > Notificaciones).
///
/// Todo se guarda en el teléfono (SharedPreferences, clave [kClavePrefsNotif])
/// como una lista de strings, para que el isolate de fondo que atiende los
/// botones de la notificación pueda leerlas sin Riverpod. Las horas son de
/// pared en Lima. PURO: sin plugins, testeable.
library;

/// Clave de SharedPreferences. Es la misma que usaba `AvisosLocales` (los 6 o
/// 7 primeros campos conservan su orden), así no se pierde lo ya elegido.
const kClavePrefsNotif = 'matix.avisos_locales';

/// Una hora del día (hora de pared de Lima).
class HoraDia {
  const HoraDia(this.hora, this.minuto);
  final int hora;
  final int minuto;

  int get enMinutos => hora * 60 + minuto;

  @override
  String toString() => '$hora:${minuto.toString().padLeft(2, '0')}';

  @override
  bool operator ==(Object other) =>
      other is HoraDia && other.hora == hora && other.minuto == minuto;

  @override
  int get hashCode => Object.hash(hora, minuto);
}

class PreferenciasNotif {
  const PreferenciasNotif({
    this.manana = true,
    this.mananaHora = 7,
    this.mananaMin = 0,
    this.cierre = true,
    this.cierreHora = 22,
    this.cierreMin = 0,
    this.semana = true,
    this.recordatorios = true,
    this.vencidas = true,
    this.vencidasHora = 17,
    this.vencidasMin = 0,
    this.finanzas = true,
    this.nutricion = true,
    this.silencio = true,
    this.silencioDesdeHora = 23,
    this.silencioDesdeMin = 0,
    this.silencioHastaHora = 6,
    this.silencioHastaMin = 30,
    this.antesEvento = 15,
    this.pagos = true,
    this.metas = true,
    this.pesarte = false,
    this.ejercicio = true,
    this.sueno = true,
    this.montosEnAvisos = false,
  });

  /// Resumen de la mañana.
  final bool manana;
  final int mananaHora;
  final int mananaMin;

  /// Aviso suave para cerrar el día.
  final bool cierre;
  final int cierreHora;
  final int cierreMin;

  /// Tu semana: el domingo a las 7 p. m.
  final bool semana;

  /// Recordatorios de tareas, eventos y evaluaciones (la hora la pone cada
  /// item).
  final bool recordatorios;

  /// Una sola notificación al día con lo que se quedó atrasado.
  final bool vencidas;
  final int vencidasHora;
  final int vencidasMin;

  /// Pagos programados y presupuestos.
  final bool finanzas;

  /// Comidas y agua.
  final bool nutricion;

  /// Horas de silencio: los avisos automáticos (vencidas, finanzas,
  /// nutrición, Tu semana) no suenan dentro de esta franja. Lo que tú pusiste
  /// a una hora exacta (recordatorios, resumen, cierre) sí suena.
  final bool silencio;
  final int silencioDesdeHora;
  final int silencioDesdeMin;
  final int silencioHastaHora;
  final int silencioHastaMin;

  /// Minutos antes de un evento con hora para avisarte, cuando el evento no
  /// trae su propio recordatorio. 0 = no avisar.
  final int antesEvento;

  /// Pagos programados: antes, el día y si se pasó (con "Ya pagué").
  final bool pagos;

  /// Metas: la más atrasada en el resumen y el avance del domingo.
  final bool metas;

  /// Nutrición: recordarme pesarme el lunes a las 7:30.
  final bool pesarte;

  /// Entreno: hoy toca, fin del descanso y campana de rounds.
  final bool ejercicio;

  /// Hora de dormir y rutina de la noche (la alarma va aparte).
  final bool sueno;

  /// Montos y a quién le debes en la notificación. Apagado (de fábrica), la
  /// pantalla bloqueada dice "Paga Luz hoy" sin el monto, y las deudas sin
  /// el nombre; dentro de Matix se ve todo.
  final bool montosEnAvisos;

  HoraDia get horaManana => HoraDia(mananaHora, mananaMin);
  HoraDia get horaCierre => HoraDia(cierreHora, cierreMin);
  HoraDia get horaVencidas => HoraDia(vencidasHora, vencidasMin);
  HoraDia get silencioDesde => HoraDia(silencioDesdeHora, silencioDesdeMin);
  HoraDia get silencioHasta => HoraDia(silencioHastaHora, silencioHastaMin);

  PreferenciasNotif copyWith({
    bool? manana,
    int? mananaHora,
    int? mananaMin,
    bool? cierre,
    int? cierreHora,
    int? cierreMin,
    bool? semana,
    bool? recordatorios,
    bool? vencidas,
    int? vencidasHora,
    int? vencidasMin,
    bool? finanzas,
    bool? nutricion,
    bool? silencio,
    int? silencioDesdeHora,
    int? silencioDesdeMin,
    int? silencioHastaHora,
    int? silencioHastaMin,
    int? antesEvento,
    bool? pagos,
    bool? metas,
    bool? pesarte,
    bool? ejercicio,
    bool? sueno,
    bool? montosEnAvisos,
  }) => PreferenciasNotif(
    manana: manana ?? this.manana,
    mananaHora: mananaHora ?? this.mananaHora,
    mananaMin: mananaMin ?? this.mananaMin,
    cierre: cierre ?? this.cierre,
    cierreHora: cierreHora ?? this.cierreHora,
    cierreMin: cierreMin ?? this.cierreMin,
    semana: semana ?? this.semana,
    recordatorios: recordatorios ?? this.recordatorios,
    vencidas: vencidas ?? this.vencidas,
    vencidasHora: vencidasHora ?? this.vencidasHora,
    vencidasMin: vencidasMin ?? this.vencidasMin,
    finanzas: finanzas ?? this.finanzas,
    nutricion: nutricion ?? this.nutricion,
    silencio: silencio ?? this.silencio,
    silencioDesdeHora: silencioDesdeHora ?? this.silencioDesdeHora,
    silencioDesdeMin: silencioDesdeMin ?? this.silencioDesdeMin,
    silencioHastaHora: silencioHastaHora ?? this.silencioHastaHora,
    silencioHastaMin: silencioHastaMin ?? this.silencioHastaMin,
    antesEvento: antesEvento ?? this.antesEvento,
    pagos: pagos ?? this.pagos,
    metas: metas ?? this.metas,
    pesarte: pesarte ?? this.pesarte,
    ejercicio: ejercicio ?? this.ejercicio,
    sueno: sueno ?? this.sueno,
    montosEnAvisos: montosEnAvisos ?? this.montosEnAvisos,
  );

  /// Serializa en el orden histórico (los 7 primeros son los de
  /// `AvisosLocales`).
  List<String> aLista() {
    String b(bool v) => v ? '1' : '0';
    return [
      b(manana),
      '$mananaHora',
      '$mananaMin',
      b(cierre),
      '$cierreHora',
      '$cierreMin',
      b(semana),
      b(recordatorios),
      b(vencidas),
      '$vencidasHora',
      '$vencidasMin',
      b(finanzas),
      b(nutricion),
      b(silencio),
      '$silencioDesdeHora',
      '$silencioDesdeMin',
      '$silencioHastaHora',
      '$silencioHastaMin',
      '$antesEvento',
      b(pagos),
      b(metas),
      b(pesarte),
      b(ejercicio),
      b(sueno),
      b(montosEnAvisos),
    ];
  }

  /// Lee lo guardado. Acepta listas viejas (6 o 7 campos) y completa con los
  /// valores de fábrica; ante basura devuelve los de fábrica.
  static PreferenciasNotif deLista(List<String>? l) {
    const f = PreferenciasNotif();
    if (l == null || l.length < 6) return f;
    try {
      bool b(int i, bool d) => i < l.length ? l[i] == '1' : d;
      int n(int i, int d) => i < l.length ? int.parse(l[i]) : d;
      return PreferenciasNotif(
        manana: b(0, f.manana),
        mananaHora: n(1, f.mananaHora),
        mananaMin: n(2, f.mananaMin),
        cierre: b(3, f.cierre),
        cierreHora: n(4, f.cierreHora),
        cierreMin: n(5, f.cierreMin),
        semana: b(6, f.semana),
        recordatorios: b(7, f.recordatorios),
        vencidas: b(8, f.vencidas),
        vencidasHora: n(9, f.vencidasHora),
        vencidasMin: n(10, f.vencidasMin),
        finanzas: b(11, f.finanzas),
        nutricion: b(12, f.nutricion),
        silencio: b(13, f.silencio),
        silencioDesdeHora: n(14, f.silencioDesdeHora),
        silencioDesdeMin: n(15, f.silencioDesdeMin),
        silencioHastaHora: n(16, f.silencioHastaHora),
        silencioHastaMin: n(17, f.silencioHastaMin),
        antesEvento: n(18, f.antesEvento),
        pagos: b(19, f.pagos),
        metas: b(20, f.metas),
        pesarte: b(21, f.pesarte),
        ejercicio: b(22, f.ejercicio),
        sueno: b(23, f.sueno),
        montosEnAvisos: b(24, f.montosEnAvisos),
      );
    } catch (_) {
      return f;
    }
  }
}

/// `9:05` → "9:05". Se mantiene el nombre viejo para las pantallas.
String horaAviso(int h, int m) => '$h:${m.toString().padLeft(2, '0')}';
