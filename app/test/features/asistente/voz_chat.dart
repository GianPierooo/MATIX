// Corre una frase por el chat completo con repos en memoria y mira QUÉ quedó
// guardado. Sirve para medir igual el motor de antes y el de ahora.
import 'package:matix/core/comandos/fechas_es.dart' as fechas;
import 'package:matix/features/agenda/application/comandos_agenda.dart';
import 'package:matix/features/asistente/aprendizaje/aprendizaje_repository.dart';
import 'package:matix/features/asistente/consultas/consultas_datos.dart';
import 'package:matix/features/asistente/registro/comando_matix.dart';
import 'package:matix/features/asistente/utilidades/utilidades_asistente.dart';
import 'package:matix/core/notificaciones/plan_avisos.dart';
import 'package:matix/features/finanzas/application/avisos_programados.dart';
import 'package:matix/features/finanzas/application/finanzas_chat.dart';
import 'package:matix/features/finanzas/domain/deudas.dart';
import 'package:matix/features/asistente/entender/entender.dart';
import 'package:matix/features/finanzas/domain/movimiento.dart';
import 'package:matix/features/finanzas/domain/planificacion.dart' show Frecuencia;
import 'package:matix/features/matix/data/matix_chat_local.dart';
import 'package:matix/features/nutricion/application/nutricion_chat.dart';
import 'package:matix/features/nutricion/domain/comandos_nutricion.dart';
import 'package:matix/features/asistente/conversar/conversador.dart';
import 'package:matix/features/asistente/conversar/habitos.dart';
import 'package:matix/features/asistente/conversar/habitos_repository.dart';
import 'package:matix/features/atajos/data/atajos_repository.dart'
    show AtajosAlmacen;
import 'package:matix/features/planificador/domain/disponibilidad.dart';
import 'package:matix/widgets/captura_linea.dart' show tieneHora;

import 'package:matix/features/asistente/consultas/comandos_charla.dart';
import 'package:matix/features/asistente/entender/guardar_cosas.dart';
import 'package:matix/features/asistente/entender/por_confirmar.dart';
import 'package:matix/features/asistente/entender/ruido.dart' show NombresPropios;
import 'package:matix/features/ejercicio/data/ejercicio_repository.dart';
import 'package:matix/features/ejercicio/domain/sesion.dart';
import 'package:matix/features/finanzas/domain/catalogo_finanzas.dart';
import 'package:matix/features/matix/data/matix_chat_repository.dart';
import 'package:matix/features/asistente/habitos/habitos_voz.dart';
import 'package:matix/features/metas/data/metas_repository.dart';
import 'package:matix/features/metas/domain/meta.dart';
import 'package:matix/features/sueno/data/sueno_repository.dart';
import 'package:matix/features/sueno/domain/registro_sueno.dart';
import 'package:flutter_test/flutter_test.dart' show Fake;

import '../agenda/comandos_agenda_test.dart' show MemEventos;
import 'fakes_asistente.dart';
import 'voz_medidor.dart';

/// El catálogo de prueba con más cuentas, como las tendría Gian.
class CuentasVoz extends MemCat {
  static const categorias = [
    CategoriaFin(id: 'comida', nombre: 'Comida', tipo: TipoMovimiento.gasto),
    CategoriaFin(
      id: 'almuerzo',
      nombre: 'Almuerzo',
      tipo: TipoMovimiento.gasto,
      padreId: 'comida',
    ),
    CategoriaFin(id: 'otros', nombre: 'Otros', tipo: TipoMovimiento.gasto),
    CategoriaFin(id: 'sueldo', nombre: 'Sueldo', tipo: TipoMovimiento.ingreso),
  ];
  @override
  Future<List<Cuenta>> listarCuentas() async => const [
    Cuenta(id: 'yape', nombre: 'Yape', tipo: TipoCuenta.billetera),
    Cuenta(id: 'bcp', nombre: 'BCP', tipo: TipoCuenta.banco),
    Cuenta(id: 'interbank', nombre: 'Interbank', tipo: TipoCuenta.banco),
    Cuenta(id: 'sueldo', nombre: 'Sueldo', tipo: TipoCuenta.banco),
    Cuenta(id: 'ahorros', nombre: 'Ahorros', tipo: TipoCuenta.banco),
    Cuenta(id: 'efectivo', nombre: 'Efectivo', tipo: TipoCuenta.efectivo),
  ];
}

class MemSueno extends Fake implements SuenoRepository {
  final lista = <DateTime, NocheSueno>{};
  @override
  Future<NocheSueno?> noche(DateTime n) async => lista[n];
  @override
  Future<void> guardar(NocheSueno n) async => lista[n.noche] = n;
  @override
  Future<void> borrar(DateTime n) async => lista.remove(n);
}

class MemEjercicio extends Fake implements EjercicioRepository {
  final lista = <Sesion>[];
  var _n = 0;
  @override
  Future<Sesion> guardarSesion(Sesion s) async {
    final con = Sesion(
      id: 's${_n++}',
      titulo: s.titulo,
      dia: s.dia,
      minutos: s.minutos,
      notas: s.notas,
    );
    lista.add(con);
    return con;
  }

  @override
  Future<void> borrarSesion(String id) async =>
      lista.removeWhere((s) => s.id == id);
}

final ahoraBanco = DateTime.utc(2026, 12, 17, 10);

class MemAlmacen implements AtajosAlmacen {
  final m = <String, String>{};
  @override
  Future<String?> leer(String clave) async => m[clave];
  @override
  Future<void> escribir(String clave, String valor) async => m[clave] = valor;
}

class MemHabitos implements HabitosRemoto {
  final m = <String, Habito>{};
  @override
  Future<List<Habito>> listar(DateTime desde) async => m.values.toList();
  @override
  Future<void> subir(List<Habito> filas) async =>
      m.addAll({for (final f in filas) f.id: f});
  @override
  Future<void> borrar(List<String> ids) async => ids.forEach(m.remove);
}

class MemAprendizaje extends Fake implements AprendizajeRemoto {
  final m = <String, AliasAprendido>{};
  @override
  Future<List<AliasAprendido>> listarAlias() async => m.values.toList();
  @override
  Future<void> upsertAlias(AliasAprendido a) async => m[a.id] = a;
  @override
  Future<void> borrarAlias(AliasAprendido a) async => m.remove(a.id);
  @override
  Future<void> anotarNoEntendido(String f, String n, int veces) async {}
}

/// Hábitos diarios de prueba: qué marcó, a qué hora avisan y qué abrió.
class HabitosDia extends Fake implements MetasGeneralesRepository {
  static const _suyos = [
    ('ingles', 'Inglés, 10 minutos al día', '5 frases', 21 * 60),
    ('leer', 'Leer 20 minutos', '1 página', 22 * 60),
    ('meditar', 'Meditar', null, 7 * 60),
    ('estirar', 'Estirar', '2 minutos', null),
  ];
  final _marcas = <String, AvanceMeta>{};
  final horas = <String, String>{};
  String? abierto;
  int _n = 0;

  List<({String clave, String dia, bool minimo})> get hechos => [
    for (final a in _marcas.values)
      (clave: a.metaId, dia: diaIso(a.fecha), minimo: a.nota == 'Lo mínimo'),
  ];

  @override
  Future<List<MetaCompleta>> listar() async => [
    for (final (id, t, min, aviso) in _suyos)
      MetaCompleta(
        Meta(
          id: id,
          titulo: t,
          tipo: TipoMeta.habito,
          inicio: DateTime.utc(2026, 12, 1),
          clave: id == 'ingles' ? id : null,
          versionMinima: min,
          avisoMinuto: minutoDesdeHora(horas[id]) ?? aviso,
        ),
        [for (final a in _marcas.values) if (a.metaId == id) a],
        const [],
      ),
  ];

  @override
  Future<String> registrarAvance(String metaId, {required DateTime dia, double cantidad = 1, String? nota}) async {
    final id = 'av${++_n}';
    _marcas[id] = AvanceMeta(id: id, metaId: metaId, fecha: dia, nota: nota);
    return id;
  }

  @override
  Future<void> borrarAvance(String id) async => _marcas.remove(id);

  @override
  Future<void> actualizar(String id, Map<String, dynamic> cambios) async {
    final h = cambios['aviso_hora'] as String?;
    final antes = _suyos.firstWhere((s) => s.$1 == id).$4;
    if (h == null || minutoDesdeHora(h) == antes) {
      horas.remove(id);
    } else {
      horas[id] = h;
    }
  }
}

class MundoVoz {
  /// [nuevo] false mide el chat como era antes de separar por significado.
  /// [conversa] pregunta lo que falta tras guardar.
  MundoVoz({
    List<ComandoMatix> extra = const [],
    bool nuevo = true,
    bool conversa = false,
    DateTime Function()? reloj,
    AtajosAlmacen? almacen,
    bool conFijos = true,
    this.confirma = false,
    ConfirmacionPendiente? tarjeta,
    AprendizajeRepository? aprende,
    this.suyos = const NombresPropios(),
  }) : plan = MemPlan(conFijos: conFijos) {
    almacen ??= MemAlmacen();
    habitos = HabitosRepository(
      remoto: MemHabitos(),
      almacen: almacen,
      reloj: () => fechas.limaAInstante((reloj ?? () => ahoraBanco)()),
    );
    aprendizaje = !conversa
        ? null
        : aprende ??
              AprendizajeRepository(
                remoto: MemAprendizaje(),
                almacen: almacen,
              );
    charla = !conversa
        ? null
        : Conversador(
            tareas: tareas,
            eventos: eventos,
            habitos: habitos,
            aprendizaje: aprendizaje,
            almacen: almacen,
            categorias: () async => {'c1': 'Universidad', 'c2': 'Casa'},
            agenda: () async => AgendaLibre(
              disponibilidad: DisponibilidadSemanal.porDefecto,
              eventos: await eventos.listar(),
              tareas: await tareas.listar(),
            ),
          );
    final plata = FinanzasChat(
      movimientos: movs,
      catalogo: CuentasVoz(),
      planificacion: plan,
      deudas: deudas,
      hoy: () => DateTime(2026, 12, 17),
    );
    this.tarjeta =
        tarjeta ?? ConfirmacionPendiente(almacen: almacen);
    chat = MatixChatLocal(
      porConfirmar: this.tarjeta,
      confirmar: () async => confirma,
      conversador: charla,
      aprendizaje: aprendizaje,
      guardador: !nuevo
          ? null
          : GuardadorCosas(
              proponer: charla == null
                  ? null
                  : (c) => charla!.horasPara(c, (reloj ?? () => ahoraBanco)()),
              tareas: tareas,
              eventos: eventos,
              movimientos: movs,
              nutricion: nutri,
              reloj: () => ahoraBanco,
              crearApunte: (t) async {
                apuntes.add(t);
                return ('a${apuntes.length}', () async => apuntes.remove(t));
              },
              sueno: sueno,
              planificacion: plan,
              ejercicio: ejercicio,
              ponerAlarma: (h, m) async {
                final hoy = DateTime.utc(2026, 12, 17, h, m);
                alarmas.add(
                  hoy.isAfter(ahoraBanco)
                      ? hoy
                      : hoy.add(const Duration(days: 1)),
                );
                return true;
              },
              abrirReloj: () async {
                if (hayReloj) habitosDia.abierto = 'reloj';
                return hayReloj;
              },
              deudaPorFrase: plata.anotarDeuda,
              metasCompra: metasCompra,
              metas: () => metas,
              avisarPago: (p) async => avisosPago[p.id] = [
                for (final s in solicitudesPago(
                  pagoAvisoDe(p),
                  fechas.limaAInstante(ahoraBanco),
                ))
                  fechas.ahoraLima(s.cuando),
              ],
              quitarAvisosPago: (id) async => avisosPago.remove(id),
            ),
      habitosVoz: HabitosVoz(metas: habitosDia.listar, repo: () => habitosDia),
      datosAreas: () async => DatosAreas(
        arbol: ArbolCategorias(await CuentasVoz().listarCategorias()),
        cuentas: await CuentasVoz().listarCuentas(),
        movimientos: movs.lista,
        programados: await plan.listarProgramados(),
        alimentos: nutri.cat,
        noches: sueno.lista.values.toList(),
        deudas: deudas.lista,
        nombres: suyos.cosas,
        personas: suyos.personas,
      ),
      tareas: tareas,
      reloj: reloj ?? () => ahoraBanco,
      crearApunte: (t) async {
        apuntes.add(t);
        return 'a1';
      },
      extensiones: [
        plata,
        NutricionChat(
          repo: nutri,
          relojUtc: () => DateTime.utc(2026, 12, 17, 15),
        ),
      ],
      comandos: [
        ...extra,
        if (nuevo)
          ...ComandosCharla(
            disponible: () => null,
            pesos: nutri.pesos,
          ).comandos(),
        ...ComandosAgenda(eventos: eventos).comandos(),
        ...ConsultasDatos(
          tareas: tareas.listar,
          eventos: eventos.listar,
          noches: (d) async => [],
          sesiones: (d, h) async => [],
          metas: () async => [],
          comidas: nutri.registrosEntre,
        ).comandos(),
        ...UtilidadesAsistente(obtener: (_) async => null).comandos(),
      ],
    );
  }

  final NombresPropios suyos;
  final bool confirma;
  late final ConfirmacionPendiente tarjeta;
  final tareas = MemTareas();
  final movs = MemMovs();
  final deudas = MemDeudas();
  final nutri = MemNutricion();
  final eventos = MemEventos();
  final apuntes = <String>[];
  final sueno = MemSueno();
  final MemPlan plan;
  final metasCompra = MemMetasCompra();
  final metas = MemMetas();

  /// Cuándo sonaría cada pago por hacer (hora de Lima).
  final avisosPago = <String, List<DateTime>>{};
  final ejercicio = MemEjercicio();
  final alarmas = <DateTime>[];

  /// En el iPhone no se puede abrir el Reloj.
  bool hayReloj = true;
  final habitosDia = HabitosDia();
  late final MatixChatLocal chat;
  late final Conversador? charla;
  late final HabitosRepository habitos;
  late final AprendizajeRepository? aprendizaje;

  late ChatTurno ultimo;
  static final _arbol = ArbolCategorias(CuentasVoz.categorias);

  /// Lo que quedó guardado o contestado tras [frase].
  /// [acepta]: si sale la tarjeta, la guarda tal cual.
  Future<List<Obtenida>> correr(String frase, {bool acepta = false}) async {
    ultimo = await chat.enviar(historial: const [], mensaje: frase);
    return recoger(frase, acepta: acepta);
  }

  /// Lo que hay guardado ahora; [frase] es lo último que dijo.
  Future<List<Obtenida>> recoger(String frase, {bool acepta = false}) async {
    if (acepta && (tarjeta.actual?.marcadas.isNotEmpty ?? false)) {
      await chat.enviar(historial: const [], mensaje: MatixChatLocal.guardarTarjeta);
    }
    final out = <Obtenida>[];
    for (final t in await tareas.listar()) {
      final p = t.venceEn == null ? null : fechas.ahoraLima(t.venceEn!);
      out.add(
        Obtenida(
          // Una alarma para otro día queda como aviso a esa hora.
          t.titulo == 'Levantarme' ? 'alarma' : 'tarea',
          // "En la tarde" va en la nota: también quedó guardado.
          '${t.titulo} ${t.nota ?? ''}'.trim(),
          inicio: p,
          conHora: p != null && tieneHora(p),
          repite: t.repeticion != null,
        ),
      );
    }
    for (final e in await eventos.listar()) {
      final p = fechas.ahoraLima(e.iniciaEn);
      out.add(
        Obtenida(
          e.titulo == 'Levantarme' ? 'alarma' : 'evento',
          '${e.titulo} ${e.ubicacion ?? ''}',
          inicio: p,
          conHora: !e.todoElDia,
          repite: e.regla != null,
        ),
      );
    }
    for (final m in movs.lista) {
      out.add(
        Obtenida(
          switch (m.tipo) {
            TipoMovimiento.gasto => 'gasto',
            TipoMovimiento.ingreso => 'ingreso',
            _ => 'transferencia',
          },
          // La cuenta y la categoría también guardan contenido.
          '${m.nota} ${m.categoria} ${_arbol.nombreCompleto(m.categoriaId)} '
          '${m.cuentaId} ${m.cuentaDestinoId}',
          inicio: m.fecha,
          monto: m.monto,
        ),
      );
    }
    for (final d in deudas.lista) {
      final lado = d.direccion == DireccionDeuda.meDeben ? 'me deben' : 'debo';
      out.add(
        Obtenida(
          'deuda',
          '$lado ${d.persona} ${d.nota}',
          inicio: d.fecha,
          monto: d.monto,
        ),
      );
    }
    for (final p in plan.nuevos.values) {
      out.add(
        Obtenida(
          'pago',
          'pagar ${p.nombre}',
          inicio: p.proximaFecha,
          monto: p.monto,
          repite: p.frecuencia != Frecuencia.unica,
        ),
      );
    }
    // El pago que ya existía o al que le falta el monto.
    if (RegExp(r'¿Cuánto (?:le )?pagas|Ya tenías').hasMatch(ultimo.respuesta) &&
        plan.nuevos.isEmpty) {
      for (final c in entender(frase, ahoraBanco)) {
        if (c.tipo != TipoCosa.pago) continue;
        out.add(
          Obtenida(
            'pago',
            'pagar ${c.titulo}',
            inicio: c.dia,
            monto: c.monto,
            repite: c.pago?.repite != null,
            sinGuardar: true,
          ),
        );
      }
    }
    // Falta saber quién: lo pregunta, no lo da por guardado.
    final falta = RegExp(
      r'Todavía no lo anoté: ¿(a quién le debes|quién te debe) S/ ([\d.,]+)\?',
    ).firstMatch(ultimo.respuesta);
    if (falta != null) {
      out.add(
        Obtenida(
          'deuda',
          '${falta[1]!.startsWith('a') ? 'debo' : 'me deben'} $frase',
          monto: double.parse(falta[2]!.replaceAll(',', '')),
          sinGuardar: true,
        ),
      );
    }
    for (final a in apuntes) {
      out.add(Obtenida('apunte', a));
    }
    for (final a in alarmas) {
      out.add(Obtenida('alarma', frase, inicio: a, conHora: true));
    }
    for (final n in sueno.lista.values) {
      out.add(
        Obtenida(
          'sueno',
          frase,
          inicio: fechas.ahoraLima(n.acostado!),
          conHora: true,
        ),
      );
    }
    for (final s in ejercicio.lista) {
      out.add(Obtenida('entreno', '${s.titulo} ${s.notas}', inicio: s.dia));
    }
    for (final a in nutri.agua) {
      out.add(Obtenida('agua', '${a.ml}'));
    }
    for (final p in nutri.pesosG.entries) {
      out.add(Obtenida('peso', '${p.value}', inicio: p.key));
    }
    if (!chat.registro.despachados.contains('comida_registrar')) {
      // Una por comida del día; lo que faltó en el catálogo se dice aparte.
      final dichas = {
        for (final x in nutri.registros)
          '${fechas.ahoraLima(x.comidoEn).day} ${x.comida}': fechas.ahoraLima(
            x.comidoEn,
          ),
      };
      for (final d in dichas.values) {
        out.add(Obtenida('comida', frase, inicio: d, sinGuardar: true));
      }
    }
    // Lo que entendió pero le falta un dato lo dice y lo pregunta: no se
    // perdió (el banco mide entender; el catálogo de prueba tiene 6 comidas).
    final r = ultimo.respuesta;
    for (final m in RegExp(r'[Nn]o encontré «([^»]+)»').allMatches(r)) {
      if (!chat.registro.despachados.contains('comida_registrar') &&
          (r.contains('catálogo') || r.contains('búscalo en Registrar')) &&
          nutri.registros.isEmpty) {
        out.add(Obtenida('comida', m[1]!, sinGuardar: true));
      }
    }
    for (final m in RegExp(
      'Todavía no guardé «([^»]+)»: me falta una cuenta',
    ).allMatches(r)) {
      out.add(
        Obtenida(
          'transferencia',
          m[1]!,
          monto: double.parse(RegExp(r'\d+(?:\.\d+)?').firstMatch(m[1]!)![0]!),
        ),
      );
    }
    if (r.contains('e qué hora a qué hora dormiste') ||
        r.contains('Sueño solo guarda noches')) {
      out.add(Obtenida('sueno', frase, sinGuardar: true));
    }
    if (RegExp(
      r'De nada|Te leo|^Hola|Lamento que|Dímelo como te salga',
    ).hasMatch(r)) {
      out.add(Obtenida('charla', frase));
    }
    for (final n in chat.registro.despachados) {
      // La comida que no está en el catálogo de prueba pregunta cuál es: se
      // cuenta como entendida (es lo mismo antes y después).
      if (n == 'comida_registrar') {
        final d = detectarNutricion(frase);
        out.add(
          Obtenida(
            'comida',
            d is OrdenComer
                ? '${d.items.map((i) => i.consulta).join(' ')} $frase'
                : frase,
            sinGuardar: true,
          ),
        );
      } else if (n == 'saludo' || n == 'dar_motivacion') {
        out.add(Obtenida('charla', frase));
      } else if (n.startsWith('consultar_') ||
          n == 'comida_responder' ||
          const {
            'cuando_es', 'estoy_libre', 'comida_consultar', 'plata_consultar',
            'plata_por_pagar', 'plata_cierre_mes', 'decir_hora', 'decir_fecha',
            'dia_cae', 'dias_faltan', 'calcular', 'convertir', 'clima',
            'tipo_cambio', 'wikipedia', //
          }.contains(n)) {
        out.add(Obtenida('pregunta', frase));
      } else if (RegExp(
        '^(?:completar|reabrir|mover|borrar|restaurar|cancelar|duracion)_|'
        '^tareas?_|plata_borrar',
      ).hasMatch(n)) {
        out.add(Obtenida('orden', frase));
      }
    }
    return out;
  }
}
