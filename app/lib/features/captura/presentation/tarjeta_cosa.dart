import 'package:flutter/material.dart';

import '../../../core/comandos/fechas_es.dart' show ahoraLima;
import '../../../core/movimiento.dart';
import '../../../theme/area_colors.dart';
import '../../../theme/matix_colors.dart';
import '../../../widgets/captura_linea.dart';
import '../../asistente/entender/confirmar.dart' show cambiarTipo, conDia;
import '../../asistente/entender/cosa.dart';
import '../../asistente/entender/entender.dart' show entender;
import '../../asistente/entender/guardar_cosas.dart';
import '../../asistente/entender/plata_y_metas.dart' show ClaseMeta, conTipo;
import '../../cuerpo/presentation/cuerpo_screen.dart' show colorEntreno;
import '../../finanzas/domain/captura_rapida.dart' show montoDeTexto;
import '../../finanzas/domain/deudas.dart';

/// Nombre, ícono y color de cada tipo de cosa en las tarjetas.
({String nombre, IconData icono, Color color}) aspectoDe(TipoCosa t) =>
    switch (t) {
      TipoCosa.tarea => (
        nombre: 'Tarea',
        icono: Icons.check_circle_outline,
        color: AreaMatix.tareas.fg,
      ),
      TipoCosa.evento => (
        nombre: 'Evento',
        icono: Icons.event_outlined,
        color: AreaMatix.agenda.fg,
      ),
      TipoCosa.gasto => (
        nombre: 'Gasto',
        icono: Icons.payments_outlined,
        color: AreaMatix.finanzas.fg,
      ),
      TipoCosa.ingreso => (
        nombre: 'Ingreso',
        icono: Icons.savings_outlined,
        color: AreaMatix.finanzas.fg,
      ),
      TipoCosa.transferencia => (
        nombre: 'Entre cuentas',
        icono: Icons.swap_horiz,
        color: AreaMatix.finanzas.fg,
      ),
      TipoCosa.deuda => (
        nombre: 'Préstamo',
        icono: Icons.handshake_outlined,
        color: AreaMatix.finanzas.fg,
      ),
      TipoCosa.pago => (
        nombre: 'Pago',
        icono: Icons.event_repeat_outlined,
        color: AreaMatix.finanzas.fg,
      ),
      TipoCosa.meta => (
        nombre: 'Meta',
        icono: Icons.flag_outlined,
        color: AreaMatix.matix.fg,
      ),
      TipoCosa.comida => (
        nombre: 'Comida',
        icono: Icons.restaurant_outlined,
        color: AreaMatix.nutricion.fg,
      ),
      TipoCosa.agua => (
        nombre: 'Agua',
        icono: Icons.water_drop_outlined,
        color: AreaMatix.nutricion.fg,
      ),
      TipoCosa.peso => (
        nombre: 'Peso',
        icono: Icons.monitor_weight_outlined,
        color: AreaMatix.nutricion.fg,
      ),
      TipoCosa.sueno => (
        nombre: 'Sueño',
        icono: Icons.bedtime_outlined,
        color: AreaMatix.matix.fg,
      ),
      TipoCosa.entreno => (
        nombre: 'Entreno',
        icono: Icons.fitness_center_outlined,
        color: colorEntreno,
      ),
      TipoCosa.apunte => (
        nombre: 'Apunte',
        icono: Icons.sticky_note_2_outlined,
        color: AreaMatix.apuntes.fg,
      ),
      TipoCosa.alarma => (
        nombre: 'Alarma',
        icono: Icons.alarm,
        color: AreaMatix.agenda.fg,
      ),
      TipoCosa.pregunta || TipoCosa.orden || TipoCosa.charla => (
        nombre: 'Para Matix',
        icono: Icons.chat_bubble_outline_rounded,
        color: AreaMatix.matix.fg,
      ),
    };

/// Una cosa entendida, antes de guardarla. Se toca para corregirla.
class TarjetaCosa extends StatelessWidget {
  const TarjetaCosa({
    super.key,
    required this.cosa,
    required this.lectura,
    required this.onTocar,
    this.onQuitar,
    this.onComoTarea,
    this.onMeta,
    this.propuesta,
    this.nota,
  });

  final Cosa cosa;
  final LecturaCosa lectura;
  final VoidCallback onTocar;
  final VoidCallback? onQuitar;

  /// No se entendió o es para Matix: guardarla como tarea.
  final VoidCallback? onComoTarea;

  /// Puede ser una meta o una tarea: con esto salen los dos botones.
  final VoidCallback? onMeta;

  /// La hora que Matix le pondrá al guardar: "te propongo 4 pm".
  final String? propuesta;

  /// Aclaración pequeña ("lo que me enseñaste").
  final String? nota;

  @override
  Widget build(BuildContext context) {
    final a = aspectoDe(cosa.tipo);
    final duda = !cosa.segura;
    final falta = lectura.falta;
    final color = duda ? MatixColors.amber : a.color;
    final titulo = switch (cosa.tipo) {
      TipoCosa.deuda ||
      TipoCosa.pregunta ||
      TipoCosa.orden ||
      TipoCosa.charla => cosa.texto,
      _ => cosa.titulo.isEmpty ? cosa.texto : cosa.titulo,
    };
    final detalle =
        falta ??
        (lectura.detalle == titulo || duda && cosa.inicio == null
            ? ''
            : [lectura.detalle, ?propuesta].join(', '));
    return Semantics(
      button: true,
      hint: 'Toca para corregir',
      child: Material(
        color: color.withValues(alpha: MatixColors.esOscuro ? 0.18 : 0.12),
        borderRadius: BorderRadius.circular(14),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () {
            Tacto.ligero();
            onTocar();
          },
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 4, 10),
            child: Row(
              children: [
                Icon(duda ? Icons.help_outline : a.icono, color: color),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        [
                          duda ? 'No lo entendí del todo' : a.nombre,
                          ?nota,
                        ].join(' · '),
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: color,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        titulo,
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: MatixColors.text,
                        ),
                      ),
                      if (detalle.isNotEmpty)
                        Text(
                          cosa.heredado ? '$detalle, ¿va bien?' : detalle,
                          style: TextStyle(
                            fontSize: 13,
                            color: falta != null
                                ? MatixColors.amber
                                : MatixColors.muted,
                          ),
                        ),
                      if (onMeta != null && onComoTarea != null)
                        Wrap(
                          spacing: 8,
                          children: [
                            _Accion('Es una meta', onMeta!),
                            _Accion('Es una tarea', onComoTarea!),
                          ],
                        )
                      else if (onComoTarea != null)
                        _Accion('Guardar como tarea', onComoTarea!),
                    ],
                  ),
                ),
                if (onQuitar != null)
                  IconButton(
                    tooltip: 'Quitar',
                    onPressed: onQuitar,
                    icon: Icon(Icons.close, size: 18, color: MatixColors.muted),
                  )
                else
                  Padding(
                    padding: const EdgeInsets.only(right: 10),
                    child: Icon(
                      Icons.edit_outlined,
                      size: 16,
                      color: MatixColors.muted,
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Accion extends StatelessWidget {
  const _Accion(this.texto, this.onTap);
  final String texto;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 6),
    child: OutlinedButton(
      onPressed: onTap,
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(0, 40),
        padding: const EdgeInsets.symmetric(horizontal: 12),
      ),
      child: Text(texto),
    ),
  );
}

/// Lo que se cambió en la hoja de corregir. [quitar] la saca de la lista.
class CosaCorregida {
  const CosaCorregida(this.cosa) : quitar = false;
  const CosaCorregida.quitar() : cosa = null, quitar = true;
  final Cosa? cosa;
  final bool quitar;
}

/// Vuelve a leer la frase reescrita de [c], manteniendo el tipo elegido.
Cosa Function(String, TipoCosa) releerCosa(Cosa c) => (frase, tipo) {
  final cs = entender(frase, ahoraLima());
  final n = cs.isEmpty ? c.copyWith(texto: frase, titulo: frase) : cs.first;
  return conTipo(n, tipo, ahoraLima()).copyWith(texto: frase, segura: true);
};

/// Tocar una tarjeta: corregir qué es, el texto, el día, la hora o el monto.
Future<CosaCorregida?> corregirCosa(
  BuildContext context,
  Cosa cosa, {
  required Cosa Function(String frase, TipoCosa tipo) releer,
}) => showModalBottomSheet<CosaCorregida>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  backgroundColor: MatixColors.bg,
  shape: const RoundedRectangleBorder(
    borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
  ),
  builder: (_) => _CorregirCosa(cosa: cosa, releer: releer),
);

class _CorregirCosa extends StatefulWidget {
  const _CorregirCosa({required this.cosa, required this.releer});
  final Cosa cosa;

  /// Vuelve a leer una frase reescrita, manteniendo el tipo elegido.
  final Cosa Function(String frase, TipoCosa tipo) releer;

  @override
  State<_CorregirCosa> createState() => _CorregirCosaState();
}

class _CorregirCosaState extends State<_CorregirCosa> {
  late Cosa _c = widget.cosa;
  late final _texto = TextEditingController(text: _textoDe(_c));
  late final _monto = TextEditingController(text: _montoDe(_c));
  late final _persona = TextEditingController(text: _c.orden()?.persona ?? '');
  late var _sentido = _c.orden()?.direccion ?? DireccionDeuda.debo;
  late DateTime? _vence = _venceDe(_c);
  String? _errorMonto;

  bool get _esDeuda => _c.tipo == TipoCosa.deuda;

  /// Lo de plata se corrige sin buscar: monto y día primero.
  bool get _plataPrimero =>
      _esDeuda || _c.tipo == TipoCosa.pago || _c.tipo == TipoCosa.meta;

  static DateTime? _venceDe(Cosa c) {
    if (c.tipo != TipoCosa.deuda) return null;
    final a = ahoraLima();
    return c.orden()?.vence(DateTime.utc(a.year, a.month, a.day));
  }

  static const _tipos = [
    TipoCosa.tarea, TipoCosa.evento, TipoCosa.gasto, TipoCosa.ingreso, //
    TipoCosa.pago, TipoCosa.meta, TipoCosa.transferencia, TipoCosa.deuda,
    TipoCosa.comida, TipoCosa.agua,
    TipoCosa.peso, TipoCosa.sueno, TipoCosa.entreno, TipoCosa.apunte,
    TipoCosa.alarma,
  ];

  /// En estas se edita el nombre; en las demás, la frase entera (de ella
  /// salen las cuentas, la comida, las horas de sueño).
  static bool _porNombre(TipoCosa t) =>
      t == TipoCosa.tarea ||
      t == TipoCosa.evento ||
      t == TipoCosa.pago ||
      t == TipoCosa.meta ||
      t == TipoCosa.apunte ||
      t == TipoCosa.alarma;

  static bool _conMonto(Cosa c) =>
      c.tipo.esPlata ||
      c.tipo == TipoCosa.peso ||
      c.tipo == TipoCosa.pago ||
      c.tipo == TipoCosa.deuda ||
      c.tipo == TipoCosa.meta &&
          (c.meta?.clase ?? ClaseMeta.hito) != ClaseMeta.hito;

  static String _nombreMonto(Cosa c) => c.tipo == TipoCosa.peso
      ? 'Kilos'
      : c.tipo != TipoCosa.meta
      ? 'Monto'
      : switch (c.meta?.clase) {
          ClaseMeta.habito => 'Veces por semana',
          ClaseMeta.numerica => 'Cuánto',
          _ => 'Cuánto juntar',
        };

  static bool _conHora(TipoCosa t) =>
      t == TipoCosa.tarea || t == TipoCosa.evento || t == TipoCosa.alarma;

  static String _textoDe(Cosa c) =>
      _porNombre(c.tipo) && c.titulo.isNotEmpty ? c.titulo : c.texto;

  static String _montoDe(Cosa c) {
    final m = c.tipo == TipoCosa.deuda ? c.orden()?.monto : c.monto;
    if (m == null) return '';
    return m == m.roundToDouble() ? m.toStringAsFixed(0) : m.toStringAsFixed(2);
  }

  @override
  void dispose() {
    _texto.dispose();
    _monto.dispose();
    _persona.dispose();
    super.dispose();
  }

  /// Lo escrito en las cajas, pasado a la cosa.
  Cosa _alDia() {
    var c = _c;
    if (_esDeuda) {
      final o =
          c.orden() ??
          const OrdenDeuda(AccionDeuda.prestamo, DireccionDeuda.debo, '', null);
      return c.copyWith(
        segura: true,
        deuda: o.corregida(
          direccion: _sentido,
          persona: _persona.text,
          monto: _leido ?? o.monto,
          vence: _vence,
        ),
      );
    }
    final t = _texto.text.trim();
    if (t.isNotEmpty && t != _textoDe(c)) {
      if (_porNombre(c.tipo)) {
        c = c.copyWith(titulo: t);
      } else {
        final n = widget.releer(t, c.tipo);
        // El día elegido a mano se queda si la frase nueva no trae otro.
        c = n.inicio == null && c.inicio != null
            ? n.moverA(c.inicio!, conHora: c.conHora)
            : n;
      }
    }
    if (_conMonto(c) && _monto.text.trim() != _montoDe(widget.cosa)) {
      final m = _leido;
      if (m != null) c = c.copyWith(monto: m);
    }
    return c.copyWith(segura: true);
  }

  /// Lo escrito en el monto; "1,500" son mil quinientos.
  double? get _leido {
    final s = _monto.text.trim();
    final m = _c.tipo == TipoCosa.peso
        ? double.tryParse(s.replaceAll(',', '.'))
        : montoDeTexto(s);
    return m != null && m > 0 ? m : null;
  }

  void _listo() {
    // Borrar el monto no puede dejar el de antes sin decirlo.
    if (_conMonto(_c) && _leido == null && _montoDe(_c).isNotEmpty) {
      setState(() => _errorMonto = 'Escribe un número');
      return;
    }
    Navigator.of(context).pop(CosaCorregida(_alDia()));
  }

  void _elegirTipo(TipoCosa t) {
    if (t == _c.tipo) return;
    Tacto.ligero();
    final c = _alDia();
    setState(() {
      _c = cambiarTipo(c, t, ahoraLima());
      _texto.text = _textoDe(_c);
      _monto.text = _montoDe(_c);
      _persona.text = _c.orden()?.persona ?? '';
      _sentido = _c.orden()?.direccion ?? _sentido;
      _vence = _venceDe(_c);
      _errorMonto = null;
    });
  }

  DateTime get _base {
    final a = ahoraLima();
    return (_esDeuda ? _vence : _c.inicio) ??
        DateTime.utc(a.year, a.month, a.day);
  }

  Future<void> _dia() async {
    final b = _base, a = ahoraLima();
    final pasado = _c.tipo.esPasado && !_esDeuda;
    final hoy = DateTime(a.year, a.month, a.day);
    var ini = DateTime(b.year, b.month, b.day);
    final desde = pasado ? DateTime(a.year - 2) : hoy;
    final hasta = pasado ? hoy : DateTime(a.year + 3);
    if (ini.isBefore(desde)) ini = desde;
    if (ini.isAfter(hasta)) ini = hasta;
    final f = await showDatePicker(
      context: context,
      initialDate: ini,
      firstDate: desde,
      lastDate: hasta,
    );
    if (f == null || !mounted) return;
    setState(() {
      if (_esDeuda) {
        _vence = f;
      } else {
        _c = conDia(_c, DateTime.utc(f.year, f.month, f.day, b.hour, b.minute));
      }
    });
  }

  Future<void> _hora() async {
    final b = _base;
    final h = await showTimePicker(
      context: context,
      initialTime: _c.conHora
          ? TimeOfDay(hour: b.hour, minute: b.minute)
          : const TimeOfDay(hour: 9, minute: 0),
    );
    if (h == null || !mounted) return;
    setState(
      () => _c = _c.moverA(
        DateTime.utc(b.year, b.month, b.day, h.hour, h.minute),
        conHora: true,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final i = _esDeuda ? _vence : _c.inicio;
    final tipos = Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final t in _tipos)
          ChoiceChip(
            avatar: Icon(
              aspectoDe(t).icono,
              size: 16,
              color: aspectoDe(t).color,
            ),
            showCheckmark: false,
            label: Text(aspectoDe(t).nombre),
            selected: _c.tipo == t,
            onSelected: (_) => _elegirTipo(t),
          ),
      ],
    );
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '¿Qué corregimos?',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: MatixColors.text,
              ),
            ),
            const SizedBox(height: 12),
            if (!_plataPrimero) ...[tipos, const SizedBox(height: 14)],
            if (_esDeuda) ...[
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final (d, t) in const [
                    (DireccionDeuda.debo, 'Yo debo'),
                    (DireccionDeuda.meDeben, 'Me deben'),
                  ])
                    ChoiceChip(
                      label: Text(t),
                      selected: _sentido == d,
                      onSelected: (_) => setState(() => _sentido = d),
                    ),
                ],
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _persona,
                textCapitalization: TextCapitalization.words,
                decoration: InputDecoration(
                  labelText: _sentido == DireccionDeuda.debo
                      ? '¿A quién le debes?'
                      : '¿Quién te debe?',
                ),
              ),
            ] else
              TextField(
                controller: _texto,
                minLines: 1,
                maxLines: 3,
                textCapitalization: TextCapitalization.sentences,
                decoration: InputDecoration(
                  labelText: _porNombre(_c.tipo) ? 'Nombre' : 'Lo que dijiste',
                ),
              ),
            if (_conMonto(_c)) ...[
              const SizedBox(height: 10),
              TextField(
                controller: _monto,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                onChanged: (_) {
                  if (_errorMonto != null) setState(() => _errorMonto = null);
                },
                decoration: InputDecoration(
                  labelText: _nombreMonto(_c),
                  errorText: _errorMonto,
                ),
              ),
            ],
            if (_c.tipo != TipoCosa.apunte && _c.tipo != TipoCosa.sueno) ...[
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  EtiquetaToque(
                    texto: i == null
                        ? (_c.tipo.esPasado && !_esDeuda ? 'Hoy' : 'Ponle día')
                        : etiquetaDia(i, ahoraLima()),
                    fondo: MatixColors.green.withValues(alpha: 0.14),
                    color: MatixColors.green,
                    onTap: _dia,
                  ),
                  // Una deuda o una meta pueden no tener día.
                  if (i != null && (_esDeuda || _c.tipo == TipoCosa.meta))
                    EtiquetaToque(
                      texto: 'Sin día',
                      fondo: MatixColors.card,
                      color: MatixColors.muted,
                      onTap: () => setState(() {
                        _vence = null;
                        if (!_esDeuda) _c = _c.copyWith(sinFecha: true);
                      }),
                    ),
                  if (_conHora(_c.tipo))
                    EtiquetaToque(
                      texto: i != null && _c.conHora
                          ? etiquetaHora(i)
                          : 'Ponle hora',
                      fondo: MatixColors.accent.withValues(alpha: 0.12),
                      color: MatixColors.accent,
                      onTap: _hora,
                    ),
                ],
              ),
            ],
            if (_plataPrimero) ...[
              const SizedBox(height: 16),
              Text(
                '¿Era otra cosa?',
                style: TextStyle(fontSize: 13, color: MatixColors.muted),
              ),
              const SizedBox(height: 8),
              tipos,
            ],
            const SizedBox(height: 18),
            Row(
              children: [
                TextButton(
                  onPressed: () =>
                      Navigator.of(context).pop(const CosaCorregida.quitar()),
                  child: const Text('Quitar'),
                ),
                const Spacer(),
                FilledButton(onPressed: _listo, child: const Text('Listo')),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
