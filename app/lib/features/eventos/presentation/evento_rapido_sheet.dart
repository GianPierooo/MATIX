import 'package:matix/core/formatos.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../api/matix_client.dart';
import '../../../theme/matix_colors.dart';
import '../domain/borrador_evento.dart';
import '../domain/recurrencia.dart';
import '../domain/recordatorio_evento.dart';
import '../providers/eventos_providers.dart';
import 'nuevo_evento_screen.dart';

/// Abre la hoja de creación rápida para [dia]. Escribir el título y tocar
/// Guardar basta: la hora sale sola (o del texto: "Dentista mañana 5pm").
/// Con [inicio] (p. ej. al tocar un hueco libre de la Agenda) la hora ya
/// viene puesta, y [duracionMin] ajusta la duración inicial.
Future<void> abrirEventoRapido(
  BuildContext context, {
  DateTime? dia,
  DateTime? inicio,
  int? duracionMin,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => EventoRapidoSheet(
      dia: dia ?? inicio ?? DateTime.now(),
      inicio: inicio,
      duracionMin: duracionMin,
    ),
  );
}

class EventoRapidoSheet extends ConsumerStatefulWidget {
  const EventoRapidoSheet({
    super.key,
    required this.dia,
    this.ahora,
    this.inicio,
    this.duracionMin,
  });

  /// Día en el que se abre (el seleccionado en el calendario).
  final DateTime dia;

  /// Reloj inyectable para tests.
  final DateTime? ahora;

  /// Hora de inicio ya elegida (hueco libre). Si falta, se sugiere una.
  final DateTime? inicio;

  /// Duración inicial en minutos (por defecto 60).
  final int? duracionMin;

  @override
  ConsumerState<EventoRapidoSheet> createState() => _EventoRapidoSheetState();
}

class _EventoRapidoSheetState extends ConsumerState<EventoRapidoSheet> {
  final _titulo = TextEditingController();
  late DateTime _inicio;
  int _duracion = 60;
  bool _avisar = true;
  bool _guardando = false;
  String? _error;

  /// `true` si la fecha la sacamos del texto (se muestra "Entendí…").
  bool _fechaDelTexto = false;

  /// `true` si el usuario tocó la fecha u hora a mano: el texto ya no manda.
  bool _fechaManual = false;

  /// Repetición leída del texto ("cada lunes a las 7"), o null.
  ReglaRecurrencia? _regla;
  String? _repeticion;

  DateTime get _ahora => widget.ahora ?? DateTime.now();

  @override
  void initState() {
    super.initState();
    _inicio = _inicioBase();
    final d = widget.duracionMin;
    if (d != null && d > 0) _duracion = d;
  }

  DateTime _inicioBase() => widget.inicio ?? inicioSugerido(widget.dia, _ahora);

  @override
  void dispose() {
    _titulo.dispose();
    super.dispose();
  }

  void _alEscribir(String texto) {
    if (_fechaManual) return;
    final l = leerTitulo(texto, _ahora);
    setState(() {
      if (l.inicio != null) {
        _inicio = l.inicio!;
        _fechaDelTexto = true;
        // "de 3 a 5" o "por 2 horas": la duración sale del texto.
        final fin = l.fin;
        if (fin != null && fin.isAfter(l.inicio!)) {
          _duracion = fin.difference(l.inicio!).inMinutes;
        }
        _regla = l.regla;
        _repeticion = l.repeticion;
      } else if (_fechaDelTexto) {
        _inicio = _inicioBase();
        _fechaDelTexto = false;
        _regla = null;
        _repeticion = null;
      }
    });
  }

  Future<void> _elegirDia() async {
    final f = await showDatePicker(
      context: context,
      initialDate: _inicio,
      firstDate: DateTime(_ahora.year - 1),
      lastDate: DateTime(_ahora.year + 5),
    );
    if (f == null) return;
    setState(() {
      _inicio = DateTime(f.year, f.month, f.day, _inicio.hour, _inicio.minute);
      _fechaManual = true;
    });
  }

  Future<void> _elegirHora() async {
    final t = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_inicio),
    );
    if (t == null) return;
    setState(() {
      _inicio = DateTime(
        _inicio.year,
        _inicio.month,
        _inicio.day,
        t.hour,
        t.minute,
      );
      _fechaManual = true;
    });
  }

  String get _tituloFinal {
    final texto = _titulo.text.trim();
    return _fechaDelTexto && !_fechaManual
        ? leerTitulo(texto, _ahora).titulo
        : texto;
  }

  Future<void> _guardar() async {
    final titulo = _tituloFinal;
    if (titulo.isEmpty) {
      setState(() => _error = 'Ponle un nombre al evento.');
      return;
    }
    setState(() {
      _guardando = true;
      _error = null;
    });
    try {
      await ref
          .read(eventosRepositoryProvider)
          .crear(
            titulo: titulo,
            iniciaEn: _inicio,
            terminaEn: _inicio.add(Duration(minutes: _duracion)),
            recordatorioOffsetMin: _avisar ? recordatorioPorDefectoMin : null,
            regla: _fechaManual ? null : _regla,
          );
      ref.invalidate(eventosProvider);
      if (!mounted) return;
      final messenger = ScaffoldMessenger.maybeOf(context);
      Navigator.of(context).pop();
      messenger?.showSnackBar(
        SnackBar(
          content: Text(
            'Listo: $titulo, ${fechaYHoraMatix(_inicio, 'EEE d', union: ' a las ')}.',
          ),
        ),
      );
    } on MatixApiException catch (e) {
      setState(() => _error = e.message);
    } catch (e) {
      setState(() => _error = 'No pude guardarlo. Revisa tu conexión.');
    } finally {
      if (mounted) setState(() => _guardando = false);
    }
  }

  void _masOpciones() {
    final nav = Navigator.of(context);
    nav.pop();
    nav.push(
      MaterialPageRoute(
        builder: (_) => NuevoEventoScreen(
          tituloInicial: _tituloFinal,
          inicioInicial: _inicio,
          finInicial: _inicio.add(Duration(minutes: _duracion)),
          // Todo lo que ya se eligió aquí viaja: la repetición leída del
          // texto (si la fecha no se tocó a mano) y el aviso.
          reglaInicial: _fechaManual ? null : _regla,
          sinAvisoInicial: !_avisar,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final fecha = DateFormat("EEE d MMM", 'es').format(_inicio);
    final hora = horaMatix(_inicio);
    final fin = horaMatix(
      _inicio.add(Duration(minutes: _duracion)),
    );
    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        0,
        20,
        16 + MediaQuery.of(context).viewInsets.bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Nuevo evento',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w700,
              color: MatixColors.text,
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _titulo,
            autofocus: true,
            textCapitalization: TextCapitalization.sentences,
            textInputAction: TextInputAction.done,
            onChanged: _alEscribir,
            onSubmitted: (_) => _guardando ? null : _guardar(),
            decoration: const InputDecoration(
              hintText: 'Ej.: Dentista mañana a las 5pm',
            ),
          ),
          if (_fechaDelTexto && !_fechaManual)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                'Entendí: $fecha a las $hora'
                '${_regla != null && !_fechaManual ? ', $_repeticion' : ''}',
                style: TextStyle(fontSize: 12, color: MatixColors.accent),
              ),
            ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  icon: const Icon(Icons.event, size: 18),
                  label: Text(fecha),
                  onPressed: _elegirDia,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  icon: const Icon(Icons.schedule, size: 18),
                  label: Text('$hora – $fin'),
                  onPressed: _elegirHora,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 6,
            runSpacing: 4,
            children: [
              for (final d in duracionesRapidas)
                ChoiceChip(
                  label: Text(etiquetaDuracion(d)),
                  selected: _duracion == d,
                  onSelected: (_) => setState(() => _duracion = d),
                ),
              FilterChip(
                avatar: Icon(
                  _avisar
                      ? Icons.notifications_active_outlined
                      : Icons.notifications_off_outlined,
                  size: 16,
                ),
                label: Text(
                  _avisar
                      ? 'Aviso ${etiquetaRecordatorio(recordatorioPorDefectoMin).toLowerCase()}'
                      : 'Sin aviso',
                ),
                selected: _avisar,
                showCheckmark: false,
                onSelected: (v) => setState(() => _avisar = v),
              ),
            ],
          ),
          if (_error != null) ...[
            const SizedBox(height: 10),
            Text(
              _error!,
              style: TextStyle(color: MatixColors.red, fontSize: 12.5),
            ),
          ],
          const SizedBox(height: 12),
          Row(
            children: [
              TextButton(
                onPressed: _guardando ? null : _masOpciones,
                child: const Text('Más opciones'),
              ),
              const Spacer(),
              FilledButton(
                onPressed: _guardando ? null : _guardar,
                child: _guardando
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          color: Colors.white,
                          strokeWidth: 2.2,
                        ),
                      )
                    : const Text('Guardar'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
