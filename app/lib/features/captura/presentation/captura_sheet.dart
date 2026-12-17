import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../config.dart';
import '../../../core/areas_visibles.dart';
import '../../../widgets/chat_pronto.dart';
import '../../cuerpo/presentation/cuerpo_screen.dart' show colorEntreno;
import '../../ejercicio/presentation/entreno_rapido_sheet.dart';
import '../../../core/comandos/fechas_es.dart';
import '../../../core/hub_refresh.dart';
import '../../../theme/area_colors.dart';
import '../../../theme/matix_colors.dart';
import '../../../core/movimiento.dart';
import '../../../widgets/captura_linea.dart';
import '../../../widgets/matix_personaje.dart';
import '../../apuntes/providers/apuntes_providers.dart';
import '../../atajos/domain/atajo.dart';
import '../../atajos/providers/atajos_providers.dart';
import '../../eventos/domain/borrador_evento.dart';
import '../../eventos/providers/eventos_providers.dart';
import '../../finanzas/application/registro_rapido.dart';
import '../../finanzas/domain/captura_rapida.dart';
import '../../finanzas/domain/catalogo_finanzas.dart';
import '../../finanzas/domain/movimiento.dart';
import '../../finanzas/presentation/captura_rapida_finanzas.dart' as fin;
import '../../finanzas/presentation/formato_finanzas.dart';
import '../../finanzas/providers/movimientos_providers.dart';
import '../../matix/data/dictado_nativo_service.dart';
import '../../nutricion/domain/alimento.dart';
import '../../nutricion/domain/comandos_nutricion.dart';
import '../../nutricion/domain/registro.dart';
import '../../nutricion/presentation/acciones_nutricion.dart';
import '../../nutricion/providers/nutricion_providers.dart';
import '../../tareas/domain/captura_tarea.dart';
import '../../tareas/domain/ordenes_tareas.dart';
import '../../tareas/providers/tareas_providers.dart';
import '../domain/clasificar_captura.dart';
import '../../finanzas/application/tipo_cambio.dart';

/// Abre la hoja de anotar del botón Matix: UNA caja, vista previa del área
/// antes de guardar, chips para cambiar de área y deshacer al guardar.
///
/// [tipo] la abre ya puesta en un área (los atajos del widget Anotar) y
/// [dictar] la abre escuchando (el botón Voz).
Future<void> abrirCaptura(
  BuildContext context, {
  TipoCaptura? tipo,
  bool dictar = false,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: MatixColors.bg,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (_) => CapturaSheet(
      messenger: ScaffoldMessenger.of(context),
      tipoInicial: tipo,
      dictarAlAbrir: dictar,
    ),
  );
}

AreaMatix areaDe(TipoCaptura t) => switch (t) {
  TipoCaptura.tarea => AreaMatix.tareas,
  TipoCaptura.evento => AreaMatix.agenda,
  TipoCaptura.gasto => AreaMatix.finanzas,
  TipoCaptura.comida || TipoCaptura.agua => AreaMatix.nutricion,
  TipoCaptura.apunte => AreaMatix.apuntes,
};

IconData iconoDe(TipoCaptura t) => switch (t) {
  TipoCaptura.tarea => Icons.check_circle_outline,
  TipoCaptura.evento => Icons.event_outlined,
  TipoCaptura.gasto => Icons.payments_outlined,
  TipoCaptura.comida => Icons.restaurant_outlined,
  TipoCaptura.agua => Icons.water_drop_outlined,
  TipoCaptura.apunte => Icons.sticky_note_2_outlined,
};

/// Lo que se va a guardar, ya leído.
class _Vista {
  const _Vista(this.tipo, this.linea, {this.lista = true});
  final TipoCaptura tipo;

  /// Vista previa: "Gasto S/ 15.00 en Comida, con Yape, hoy".
  final String linea;

  /// false si falta algo (monto, fecha): el botón Guardar se apaga.
  final bool lista;
}

class CapturaSheet extends ConsumerStatefulWidget {
  const CapturaSheet({
    super.key,
    required this.messenger,
    this.tipoInicial,
    this.dictarAlAbrir = false,
  });

  /// Para mostrar "Deshacer" cuando la hoja ya se cerró.
  final ScaffoldMessengerState messenger;

  /// Área elegida de entrada (como tocar su chip).
  final TipoCaptura? tipoInicial;

  /// Empieza escuchando apenas se abre.
  final bool dictarAlAbrir;

  @override
  ConsumerState<CapturaSheet> createState() => _CapturaSheetState();
}

class _CapturaSheetState extends ConsumerState<CapturaSheet> {
  final _ctrl = TextEditingController();
  final _dictado = DictadoNativoService();
  TipoCaptura? _forzado;
  Atajo? _atajo;
  Timer? _debounce;
  List<Alimento> _catalogo = const [];
  bool _guardando = false;
  bool _escuchando = false;

  // Etiquetas de tarea (día, hora, aviso): lo que el usuario cambió tocando.
  /// Día/hora elegidos a mano (pared de Lima); manda sobre el texto.
  DateTime? _manual;
  bool _aviso = true;
  bool _usarAlternativa = false;
  DateTime? _venceLeido;

  @override
  void initState() {
    super.initState();
    _forzado = widget.tipoInicial;
    _ctrl.addListener(_alCambiar);
    if (widget.dictarAlAbrir) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _dictar();
      });
    }
    // Lo que necesitan los parsers, en segundo plano.
    ref.read(catalogoNutricionProvider.future).then((c) {
      if (mounted) setState(() => _catalogo = c);
    }, onError: (_) {});
    ref.read(cuentasFinProvider.future).ignore();
    ref.read(categoriasFinProvider.future).ignore();
    ref.read(movimientosListProvider.future).ignore();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _ctrl.dispose();
    _dictado.detener().ignore();
    super.dispose();
  }

  void _alCambiar() {
    final vence = interpretarCaptura(_texto, DateTime.now()).venceEn;
    setState(() {
      // Si el texto trae otra fecha, manda el texto.
      if (vence != _venceLeido) {
        _manual = null;
        _usarAlternativa = false;
      }
      _venceLeido = vence;
    });
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 250), _buscarAtajo);
  }

  Future<void> _buscarAtajo() async {
    final t = _ctrl.text.trim();
    Atajo? a;
    if (t.isNotEmpty) {
      try {
        a = await ref.read(atajosRepoProvider).buscar(t);
      } catch (_) {}
    }
    if (mounted && a?.frase != _atajo?.frase) setState(() => _atajo = a);
  }

  // ── Lectura ────────────────────────────────────────────────────────────

  /// El texto que se interpreta: el de la caja, o la frase del atajo
  /// aprendido si la caja calza con uno.
  String get _texto {
    final a = _atajo;
    if (a != null && a.comando != Atajo.cmdCrearApunte) {
      final p = (a.parametros['frase'] ?? a.parametros['titulo'] ?? '')
          .toString();
      if (p.isNotEmpty) return p;
    }
    return _ctrl.text.trim();
  }

  /// Lectura de tarea con la alternativa AM/PM si el usuario la eligió.
  CapturaTarea _lecturaTarea(String texto) {
    final c = interpretarCaptura(texto, DateTime.now());
    return _usarAlternativa && c.alternativa != null ? c.alternativa! : c;
  }

  /// Plazo de la tarea en hora de pared de Lima, o null si no hay fecha.
  DateTime? _plazoTarea(String texto) {
    if (_manual != null) return _manual;
    final v = _lecturaTarea(texto).venceEn;
    return v == null ? null : ahoraLima(v);
  }

  Future<void> _cambiarDia() async {
    final ahora = ahoraLima();
    final base =
        _plazoTarea(_texto) ??
        DateTime.utc(ahora.year, ahora.month, ahora.day, 23, 59);
    final f = await showDatePicker(
      context: context,
      initialDate: DateTime(base.year, base.month, base.day),
      firstDate: DateTime(ahora.year, ahora.month, ahora.day),
      lastDate: DateTime(ahora.year + 2),
    );
    if (f == null || !mounted) return;
    Tacto.ligero();
    setState(
      () => _manual = DateTime.utc(
        f.year,
        f.month,
        f.day,
        base.hour,
        base.minute,
      ),
    );
  }

  Future<void> _cambiarHora() async {
    final ahora = ahoraLima();
    final base =
        _plazoTarea(_texto) ??
        DateTime.utc(ahora.year, ahora.month, ahora.day, 23, 59);
    final h = await showTimePicker(
      context: context,
      initialTime: tieneHora(base)
          ? TimeOfDay(hour: base.hour, minute: base.minute)
          : const TimeOfDay(hour: 9, minute: 0),
    );
    if (h == null || !mounted) return;
    Tacto.ligero();
    setState(
      () => _manual = DateTime.utc(
        base.year,
        base.month,
        base.day,
        h.hour,
        h.minute,
      ),
    );
  }

  ArbolCategorias get _arbol => ref.read(arbolCategoriasProvider);
  List<Cuenta> get _cuentas => ref.read(cuentasFinProvider).valueOrNull ?? [];
  List<Movimiento> get _historial =>
      ref.read(movimientosListProvider).valueOrNull ?? [];

  BorradorMovimiento? _movimiento(String texto, {required bool forzado}) =>
      parsearMovimiento(
        texto,
        arbol: _arbol,
        cuentas: _cuentas,
        hoy: fin.hoyLima(),
        exigirVerbo: !forzado,
        historial: _historial,
      );

  TipoCaptura _tipoAuto(String texto) {
    final a = _atajo;
    if (a?.comando == Atajo.cmdCrearApunte) return TipoCaptura.apunte;
    if (a?.comando == Atajo.cmdCrearTarea) return TipoCaptura.tarea;
    final cap = interpretarCaptura(texto, DateTime.now());
    return tipoSugerido(
      texto,
      nutricion: detectarNutricion(texto),
      hayMovimiento: _movimiento(texto, forzado: false) != null,
      conHora: cap.venceEn != null && mencionaHora(texto),
    );
  }

  _Vista? _vista() {
    final texto = _texto;
    if (texto.isEmpty) return null;
    final tipo = _forzado ?? _tipoAuto(texto);
    final ahora = DateTime.now();
    switch (tipo) {
      case TipoCaptura.tarea:
        final c = _lecturaTarea(texto);
        final plazo = _plazoTarea(texto);
        final cuando = plazo == null
            ? 'sin fecha'
            : fraseFecha(plazo, ahoraLima());
        return _Vista(tipo, '${c.titulo} · $cuando');
      case TipoCaptura.evento:
        final c = interpretarCaptura(texto, ahora);
        if (c.venceEn == null) {
          return const _Vista(
            TipoCaptura.evento,
            'Dime cuándo: «mañana a las 5pm»',
            lista: false,
          );
        }
        final ini = c.venceEn!;
        final fin = ini.add(const Duration(hours: 1));
        String h(DateTime d) => DateFormat('HH:mm').format(ahoraLima(d));
        final dia = DateFormat("EEE d 'de' MMM", 'es').format(ahoraLima(ini));
        return _Vista(tipo, '${c.titulo} · $dia · ${h(ini)} a ${h(fin)}');
      case TipoCaptura.gasto:
        final b = _movimiento(texto, forzado: true);
        final l = b == null
            ? null
            : completarBorrador(b, arbol: _arbol, historial: _historial);
        if (l == null) {
          return const _Vista(
            TipoCaptura.gasto,
            'Dime el monto: «15 almuerzo con yape»',
            lista: false,
          );
        }
        final d = describirListo(
          l,
          arbol: _arbol,
          cuentas: _cuentas,
          hoy: fin.hoyLima(),
          soles: montoSoles,
        );
        return _Vista(tipo, d[0].toUpperCase() + d.substring(1));
      case TipoCaptura.comida:
        final r = _resolverComida(texto);
        final comida = r.$1;
        final items = r.$2;
        if (items == null) {
          return _Vista(tipo, '${comida.etiqueta} · lo eliges en Registrar');
        }
        final kcal = items
            .fold<double>(
              0,
              (a, i) =>
                  a + i.alimento.macrosPara(i.porcion.gramos * i.cantidad).kcal,
            )
            .round();
        final nombres = items.map((i) => i.alimento.nombre).join(', ');
        return _Vista(tipo, '${comida.etiqueta} · $nombres · $kcal kcal');
      case TipoCaptura.agua:
        final ml = _mlAgua(texto);
        final vaso = _vasoMl;
        final vasos = (ml / vaso);
        final v = vasos == vasos.roundToDouble()
            ? vasos.round().toString()
            : vasos.toStringAsFixed(1);
        return _Vista(tipo, '$v ${v == '1' ? 'vaso' : 'vasos'} ($ml ml)');
      case TipoCaptura.apunte:
        final t = _tituloApunte(texto);
        return _Vista(tipo, t);
    }
  }

  int get _vasoMl =>
      ref.read(perfilNutricionProvider).valueOrNull?.vasoMl ?? 250;

  int _mlAgua(String texto) {
    final o = detectarNutricion(texto);
    if (o is OrdenAgua) {
      return o.ml ?? ((o.vasos ?? 1) * _vasoMl).round();
    }
    return _vasoMl;
  }

  String _tituloApunte(String texto) {
    final a = _atajo;
    if (a != null && a.comando == Atajo.cmdCrearApunte) {
      final t = (a.parametros['titulo'] ?? '').toString();
      if (t.isNotEmpty) return t;
    }
    return textoDeApunte(texto) ?? texto;
  }

  /// La comida y sus ítems ya encontrados en el catálogo, o null si algún
  /// ítem es dudoso o no está (entonces se elige en Registrar).
  (Comida, List<ItemResuelto>?) _resolverComida(String texto) {
    final o = detectarNutricion(texto);
    final comida =
        (o is OrdenComer ? o.comida : null) ?? comidaPorHora(ahoraLima());
    List<ItemDicho> dichos;
    if (o is OrdenComer && !o.mismoQueAyer) {
      dichos = o.items;
    } else {
      final i = itemDeTexto(texto);
      dichos = i == null ? const [] : [i];
    }
    if (dichos.isEmpty || _catalogo.isEmpty) return (comida, null);
    final out = <ItemResuelto>[];
    for (final d in dichos) {
      final r = resolverItem(d, _catalogo);
      if (r is! Resuelto) return (comida, null);
      out.addAll(r.items);
    }
    return (comida, out);
  }

  // ── Guardar ────────────────────────────────────────────────────────────

  Future<void> _guardar() async {
    final v = _vista();
    if (v == null || !v.lista || _guardando) return;
    setState(() => _guardando = true);
    final texto = _texto;
    try {
      final r = await _guardarComo(v.tipo, texto);
      final a = _atajo;
      if (a != null) ref.read(atajosRepoProvider).marcarUso(a).ignore();
      if (!mounted) return;
      Navigator.of(context).pop();
      if (r != null) _avisar(r.$1, r.$2);
    } catch (_) {
      if (!mounted) return;
      setState(() => _guardando = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No pude guardarlo. Revisa tu conexión.')),
      );
    }
  }

  void _avisar(String mensaje, Future<void> Function() deshacer) {
    widget.messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(mensaje),
          duration: const Duration(seconds: 5),
          action: SnackBarAction(
            label: 'Deshacer',
            onPressed: () => deshacer().catchError((_) {}),
          ),
        ),
      );
  }

  /// Guarda y devuelve (mensaje, deshacer), o null si se delegó a otra
  /// pantalla (Registrar comida).
  Future<(String, Future<void> Function())?> _guardarComo(
    TipoCaptura tipo,
    String texto,
  ) async {
    final ahora = DateTime.now();
    // El "Deshacer" corre con la hoja ya cerrada: su `ref` ya no sirve
    // ("Cannot use ref after the widget was disposed"). Se refresca con el
    // contenedor de la app, que vive siempre.
    final cont = ProviderScope.containerOf(context, listen: false);
    final refrescarHub = invalidadorHub(context);
    switch (tipo) {
      case TipoCaptura.tarea:
        final c = _lecturaTarea(texto);
        final plazo = _plazoTarea(texto);
        final vence = plazo == null ? null : limaAInstante(plazo);
        final recordar = vence != null && _aviso && tieneHora(plazo!)
            ? vence.subtract(const Duration(minutes: kAvisoMinutos))
            : null;
        final repo = ref.read(tareasRepositoryProvider);
        final t = await repo.crear(
          titulo: c.titulo,
          venceEn: vence,
          recordarEn: recordar,
        );
        Tacto.exito();
        invalidarHub(ref);
        return (
          'Tarea anotada: ${c.titulo}',
          () async {
            await repo.borrar(t.id);
            refrescarHub();
          },
        );
      case TipoCaptura.evento:
        final c = interpretarCaptura(texto, ahora);
        final repo = ref.read(eventosRepositoryProvider);
        final ini = c.venceEn!;
        final e = await repo.crear(
          titulo: leerTitulo(c.titulo, ahora).titulo,
          iniciaEn: ini,
          terminaEn: ini.add(const Duration(hours: 1)),
          recordatorioOffsetMin: recordatorioPorDefectoMin,
        );
        ref.invalidate(eventosProvider);
        return (
          'Evento agendado: ${e.titulo}',
          () async {
            await repo.borrar(e.id);
            cont.invalidate(eventosProvider);
          },
        );
      case TipoCaptura.gasto:
        final b = _movimiento(texto, forzado: true)!;
        final l = completarBorrador(b, arbol: _arbol, historial: _historial)!;
        final repo = ref.read(movimientosRepoProvider);
        final m = await guardarListo(
          repo,
          l,
          cuentas: _cuentas,
          tipoCambio: ref.read(tipoCambioProvider).valor,
        );
        ref.invalidate(movimientosListProvider);
        return (
          '${l.tipo.esIngreso ? 'Ingreso' : 'Gasto'} anotado: '
              '${montoMoneda(l.monto, monedaDeListo(l, _cuentas))}',
          () async {
            await repo.borrar(m.id);
            cont.invalidate(movimientosListProvider);
          },
        );
      case TipoCaptura.comida:
        final r = _resolverComida(texto);
        final dia = hoyLima();
        if (r.$2 == null) {
          // Dudoso o fuera del catálogo: que lo elija en Registrar.
          final ctx = Navigator.of(context).context;
          Navigator.of(context).pop();
          if (ctx.mounted) {
            await registrarComida(ctx, ref, dia: dia, comida: r.$1);
          }
          return null;
        }
        final repo = ref.read(nutricionRepoProvider);
        final filas = [
          for (final i in r.$2!)
            filaRegistroDesdeAlimento(
              alimento: i.alimento,
              porcion: i.porcion,
              cantidad: i.cantidad,
              comida: r.$1,
              comidoEn: instanteParaRegistro(r.$1, dia, ahora.toUtc()),
            ),
        ];
        final rs = await repo.insertarRegistros(filas);
        refrescarDia(ref, dia);
        return (
          'Anotado en ${r.$1.etiqueta.toLowerCase()}',
          () async {
            await repo.borrarRegistros([for (final x in rs) x.id]);
            _refrescarDiaEn(cont, dia);
          },
        );
      case TipoCaptura.agua:
        final dia = hoyLima();
        final repo = ref.read(nutricionRepoProvider);
        final ml = _mlAgua(texto);
        final a = await repo.agregarAgua(
          ml,
          instanteParaRegistro(Comida.snack, dia, ahora.toUtc()),
        );
        refrescarDia(ref, dia);
        return (
          'Sumé $ml ml de agua',
          () async {
            await repo.borrarAgua(a.id);
            _refrescarDiaEn(cont, dia);
          },
        );
      case TipoCaptura.apunte:
        final repo = ref.read(apuntesRepoProvider);
        final ap = await repo.crear(titulo: _tituloApunte(texto));
        ref.invalidate(apuntesListProvider);
        return (
          'Apunte guardado',
          () async {
            await repo.borrar(ap.id);
            cont.invalidate(apuntesListProvider);
          },
        );
    }
  }

  /// Lo mismo que `refrescarDia` de Nutrición, sobre el contenedor.
  static void _refrescarDiaEn(ProviderContainer cont, DateTime dia) {
    cont.invalidate(resumenDiaProvider(soloDia(dia)));
    cont.invalidate(historialNutricionProvider);
    cont.invalidate(notaDiaProvider(soloDia(dia)));
  }

  Future<void> _dictar() async {
    if (_escuchando) {
      await _dictado.detener();
      return;
    }
    setState(() => _escuchando = true);
    final t = await _dictado.escuchar();
    if (!mounted) return;
    setState(() => _escuchando = false);
    if (t.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('No te escuché. Prueba otra vez o escríbelo.'),
        ),
      );
      return;
    }
    final previo = _ctrl.text.trim();
    _ctrl.text = previo.isEmpty ? t.trim() : '$previo ${t.trim()}';
    _ctrl.selection = TextSelection.collapsed(offset: _ctrl.text.length);
  }

  // ── UI ─────────────────────────────────────────────────────────────────

  void _usarEjemplo(String e) {
    _ctrl.text = e;
    _ctrl.selection = TextSelection.collapsed(offset: e.length);
  }

  /// Día, hora y aviso de la tarea como etiquetas tocables.
  Widget _etiquetasTarea() {
    final texto = _texto;
    final plazo = _plazoTarea(texto);
    final ahora = ahoraLima();
    final alt = interpretarCaptura(texto, DateTime.now()).alternativa;
    final conHora = plazo != null && tieneHora(plazo);
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: AnimatedSize(
        duration: duracionMov(context, MovMatix.corta),
        alignment: Alignment.topLeft,
        child: Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            if (plazo != null)
              EtiquetaToque(
                texto: etiquetaDia(plazo, ahora),
                fondo: MatixColors.green.withValues(alpha: 0.14),
                color: MatixColors.green,
                onTap: _cambiarDia,
              ),
            if (conHora)
              EtiquetaToque(
                texto: etiquetaHora(plazo),
                fondo: MatixColors.accent.withValues(alpha: 0.12),
                color: MatixColors.accent,
                onTap: _cambiarHora,
              )
            else
              EtiquetaToque(
                texto: plazo == null ? 'Ponle día' : 'Ponle hora',
                fondo: MatixColors.card,
                color: MatixColors.muted,
                onTap: plazo == null ? _cambiarDia : _cambiarHora,
              ),
            if (conHora)
              EtiquetaToque(
                texto: _aviso ? 'Aviso $kAvisoMinutos min antes' : 'Sin aviso',
                fondo: _aviso
                    ? MatixColors.amber.withValues(alpha: 0.16)
                    : MatixColors.card,
                color: _aviso ? MatixColors.amber : MatixColors.muted,
                onTap: () {
                  Tacto.ligero();
                  setState(() => _aviso = !_aviso);
                },
              ),
            if (alt != null && _manual == null)
              EtiquetaToque(
                texto: _usarAlternativa
                    ? 'Mejor como antes'
                    : (ahoraLima(alt.venceEn!).hour < 12
                          ? '¿De la mañana?'
                          : '¿De la tarde?'),
                fondo: MatixColors.card,
                color: MatixColors.muted,
                onTap: () =>
                    setState(() => _usarAlternativa = !_usarAlternativa),
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final v = _vista();
    final tipoActivo = v?.tipo ?? _forzado;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: MatixColors.hairline,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                const MatixPersonaje(gesto: GestoMatix.piensa, size: 44),
                const SizedBox(width: 10),
                Text(
                  '¿Qué anotamos?',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                    color: MatixColors.text,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Container(
              decoration: BoxDecoration(
                color: MatixColors.card,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: MatixColors.hairline),
              ),
              padding: const EdgeInsets.fromLTRB(14, 4, 4, 4),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _ctrl,
                      autofocus: true,
                      minLines: 1,
                      maxLines: 4,
                      textCapitalization: TextCapitalization.sentences,
                      textInputAction: TextInputAction.done,
                      onSubmitted: (_) => _guardar(),
                      style: TextStyle(fontSize: 16, color: MatixColors.text),
                      decoration: InputDecoration(
                        hintText: 'Gasté 15 en almuerzo, dentista mañana 5pm…',
                        hintStyle: TextStyle(color: MatixColors.muted),
                        border: InputBorder.none,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: _escuchando ? 'Dejar de escuchar' : 'Dictar',
                    onPressed: _dictar,
                    icon: Icon(
                      _escuchando ? Icons.stop_circle_outlined : Icons.mic_none,
                      color: _escuchando
                          ? MatixColors.purple
                          : MatixColors.muted,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            AnimatedSwitcher(
              duration: duracionMov(context, MovMatix.corta),
              child: v == null
                  ? _Ejemplos(onElegir: _usarEjemplo)
                  : _VistaPrevia(
                      key: ValueKey(v.tipo),
                      vista: v,
                      porAtajo: _atajo != null,
                    ),
            ),
            if (v?.tipo == TipoCaptura.tarea) _etiquetasTarea(),
            const SizedBox(height: 12),
            // Boceto fila 7: tipos en cuadrícula de 4, Entreno incluido.
            LayoutBuilder(
              builder: (context, c) {
                final ancho = (c.maxWidth - 3 * 10) / 4;
                return Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    for (final t in TipoCaptura.values)
                      if (!ref.watch(areasOcultasProvider).contains(areaDe(t)))
                        _TipoTile(
                          ancho: ancho,
                          icono: iconoDe(t),
                          color: areaDe(t).fg,
                          texto: t.etiqueta,
                          elegido: tipoActivo == t,
                          onTap: () => setState(
                            () => _forzado = _forzado == t ? null : t,
                          ),
                        ),
                    // Entreno: no es texto, abre el registro rápido de
                    // EJERCICIO.
                    _TipoTile(
                      ancho: ancho,
                      icono: Icons.fitness_center_outlined,
                      color: colorEntreno,
                      texto: 'Entreno',
                      elegido: false,
                      onTap: () {
                        final nav = Navigator.of(context);
                        final raiz = nav.context;
                        nav.pop();
                        mostrarEntrenoRapido(raiz);
                      },
                    ),
                  ],
                );
              },
            ),
            if (_forzado != null)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  'Lo elegiste tú. Toca el chip otra vez para que Matix decida.',
                  style: TextStyle(fontSize: 12, color: MatixColors.muted),
                ),
              ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              height: 50,
              child: FilledButton(
                onPressed: v != null && v.lista && !_guardando
                    ? _guardar
                    : null,
                style: FilledButton.styleFrom(
                  backgroundColor: MatixColors.purple,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                child: _guardando
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.2,
                          color: Colors.white,
                        ),
                      )
                    : Text(
                        v == null
                            ? 'Guardar'
                            : 'Guardar ${v.tipo.etiqueta.toLowerCase()}',
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
              ),
            ),
            if (!MatixConfig.chatIaActivo) ...[
              const SizedBox(height: 10),
              const FilaChatPronto(),
            ],
          ],
        ),
      ),
    );
  }
}

/// Con la caja vacía: ejemplos de cada tipo que se tocan para probar.
class _Ejemplos extends StatelessWidget {
  const _Ejemplos({required this.onElegir});
  final ValueChanged<String> onElegir;

  static const _lista = [
    'Pagar la luz mañana 5pm',
    'Gasté 15 en almuerzo con yape',
    'Dentista el lunes a las 10am',
    '2 vasos de agua',
    'Idea: app de recetas',
  ];

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Escribe como hablas. Matix entiende fechas, montos y comidas sin '
          'internet; lo que reconoce lo puedes tocar para cambiarlo.',
          style: TextStyle(fontSize: 13, color: MatixColors.muted, height: 1.4),
        ),
        const SizedBox(height: 10),
        Text(
          'PRUEBA CON',
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            letterSpacing: 0.6,
            color: MatixColors.muted,
          ),
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final e in _lista)
              ActionChip(label: Text(e), onPressed: () => onElegir(e)),
          ],
        ),
      ],
    );
  }
}

class _VistaPrevia extends StatelessWidget {
  const _VistaPrevia({super.key, required this.vista, required this.porAtajo});
  final _Vista vista;
  final bool porAtajo;

  @override
  Widget build(BuildContext context) {
    final area = areaDe(vista.tipo);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: area.bg,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          Icon(iconoDe(vista.tipo), color: area.fg),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  porAtajo
                      ? '${vista.tipo.etiqueta} · lo que me enseñaste'
                      : vista.tipo.etiqueta,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: area.fg,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  vista.linea,
                  style: TextStyle(fontSize: 14, color: MatixColors.text),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Un tipo de la hoja "¿Qué anotamos?": cuadro de 78 px con su ícono teñido.
class _TipoTile extends StatelessWidget {
  const _TipoTile({
    required this.ancho,
    required this.icono,
    required this.color,
    required this.texto,
    required this.elegido,
    required this.onTap,
  });
  final double ancho;
  final IconData icono;
  final Color color;
  final String texto;
  final bool elegido;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final d = duracionMov(context, MovMatix.corta);
    return Semantics(
      button: true,
      selected: elegido,
      child: AnimatedScale(
        scale: elegido ? 1.04 : 1,
        duration: d,
        curve: MovMatix.resorte,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: () {
              Tacto.ligero();
              onTap();
            },
            child: AnimatedContainer(
              duration: d,
              width: ancho,
              height: 78,
              decoration: BoxDecoration(
                color: elegido
                    ? MatixColors.purple.withValues(alpha: 0.12)
                    : MatixColors.card,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: elegido ? MatixColors.purple : MatixColors.hairline,
                  width: elegido ? 1.5 : 1,
                ),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Container(
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(
                      color: color.withValues(
                        alpha: MatixColors.esOscuro ? 0.22 : 0.14,
                      ),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(icono, size: 18, color: color),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    texto,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: MatixColors.text,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
