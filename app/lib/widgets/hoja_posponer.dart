import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/comandos/fechas_es.dart';
import '../core/movimiento.dart';
import '../theme/matix_colors.dart';

/// Hoja "Posponer" (rediseño, fila 5), compartida: la usan Hoy (botón
/// Después) y las notificaciones (acción Posponer). Ofrece 10 minutos,
/// 1 hora, Esta noche, Mañana, El lunes y Elegir; lo que más usas va
/// primero. Devuelve el INSTANTE elegido (UTC) o null si se cerró.
///
/// Uso: `final cuando = await elegirPosponer(context, titulo: t.titulo);`
Future<DateTime?> elegirPosponer(
  BuildContext context, {
  required String titulo,
  DateTime? ahora,
}) async {
  final usos = await _leerUsos();
  if (!context.mounted) return null;
  final pared = ahoraLima(ahora);
  final opciones = ordenarPorUso(opcionesPosponer(pared), usos);
  final elegida = await showModalBottomSheet<OpcionPosponer>(
    context: context,
    showDragHandle: true,
    builder: (_) => _HojaPosponer(titulo: titulo, opciones: opciones),
  );
  if (elegida == null || !context.mounted) return null;

  DateTime? destino = elegida.pared;
  if (elegida.id == OpcionPosponer.idElegir) {
    destino = await _elegirFechaHora(context, pared);
  }
  if (destino == null) return null;
  await _sumarUso(elegida.id);
  return limaAInstante(destino);
}

/// Una opción de la hoja. [pared] es la hora de pared de Lima a la que se
/// pospone; null en "Elegir…".
class OpcionPosponer {
  const OpcionPosponer(this.id, this.nombre, this.pared);

  static const idElegir = 'elegir';

  final String id;
  final String nombre;
  final DateTime? pared;
}

const _dias = ['lun', 'mar', 'mié', 'jue', 'vie', 'sáb', 'dom'];

String _hhmm(DateTime d) =>
    '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';

/// Texto corto de la hora: "18:00" si es hoy, "sáb 9:00" si es otro día.
String etiquetaPosponer(OpcionPosponer o, DateTime ahoraPared) {
  final p = o.pared;
  if (p == null) return 'fecha y hora';
  final mismoDia =
      p.year == ahoraPared.year &&
      p.month == ahoraPared.month &&
      p.day == ahoraPared.day;
  final hora = p.minute == 0 ? '${p.hour}:00' : _hhmm(p);
  return mismoDia ? _hhmm(p) : '${_dias[p.weekday - 1]} $hora';
}

/// Opciones para la hora de pared [ahora] (Lima). Puro, para probarlo.
/// "Esta noche" solo si aún falta para las 20:00; "El lunes" no se repite
/// si mañana ya es lunes.
List<OpcionPosponer> opcionesPosponer(DateTime ahora) {
  final base = DateTime.utc(
    ahora.year,
    ahora.month,
    ahora.day,
    ahora.hour,
    ahora.minute,
  );
  DateTime dia(int mas, int h) =>
      DateTime.utc(ahora.year, ahora.month, ahora.day + mas, h);
  final manana = dia(1, 9);
  final hastaLunes = (DateTime.monday - ahora.weekday + 7) % 7;
  final lunes = dia(hastaLunes == 0 ? 7 : hastaLunes, 9);
  return [
    OpcionPosponer(
      '10min',
      '10 minutos',
      base.add(const Duration(minutes: 10)),
    ),
    OpcionPosponer('1h', '1 hora', base.add(const Duration(hours: 1))),
    if (ahora.hour < 19 || (ahora.hour == 19 && ahora.minute < 30))
      OpcionPosponer('noche', 'Esta noche', dia(0, 20)),
    OpcionPosponer('manana', 'Mañana', manana),
    if (lunes != manana) OpcionPosponer('lunes', 'El lunes', lunes),
    const OpcionPosponer(OpcionPosponer.idElegir, 'Elegir…', null),
  ];
}

/// Lo más usado primero (orden estable); "Elegir…" siempre al final.
List<OpcionPosponer> ordenarPorUso(
  List<OpcionPosponer> opciones,
  Map<String, int> usos,
) {
  final fijas = opciones.where((o) => o.id != OpcionPosponer.idElegir).toList();
  final orden = {for (var i = 0; i < fijas.length; i++) fijas[i].id: i};
  fijas.sort((a, b) {
    final d = (usos[b.id] ?? 0).compareTo(usos[a.id] ?? 0);
    return d != 0 ? d : orden[a.id]!.compareTo(orden[b.id]!);
  });
  return [...fijas, ...opciones.where((o) => o.id == OpcionPosponer.idElegir)];
}

const _kUsos = 'posponer_usos';

Future<Map<String, int>> _leerUsos() async {
  try {
    final p = await SharedPreferences.getInstance();
    final raw = p.getStringList(_kUsos) ?? const <String>[];
    return {
      for (final e in raw)
        if (e.contains('='))
          e.split('=').first: int.tryParse(e.split('=').last) ?? 0,
    };
  } catch (_) {
    return const {};
  }
}

Future<void> _sumarUso(String id) async {
  try {
    final usos = Map<String, int>.from(await _leerUsos());
    usos[id] = (usos[id] ?? 0) + 1;
    final p = await SharedPreferences.getInstance();
    await p.setStringList(_kUsos, [
      for (final e in usos.entries) '${e.key}=${e.value}',
    ]);
  } catch (_) {
    // Solo ordena la hoja; si falla, no importa.
  }
}

Future<DateTime?> _elegirFechaHora(BuildContext context, DateTime pared) async {
  final hoy = DateTime(pared.year, pared.month, pared.day);
  final fecha = await showDatePicker(
    context: context,
    initialDate: hoy.add(const Duration(days: 1)),
    firstDate: hoy,
    lastDate: hoy.add(const Duration(days: 365 * 2)),
  );
  if (fecha == null || !context.mounted) return null;
  final hora = await showTimePicker(
    context: context,
    initialTime: const TimeOfDay(hour: 9, minute: 0),
  );
  if (hora == null) return null;
  return DateTime.utc(
    fecha.year,
    fecha.month,
    fecha.day,
    hora.hour,
    hora.minute,
  );
}

class _HojaPosponer extends StatelessWidget {
  const _HojaPosponer({required this.titulo, required this.opciones});
  final String titulo;
  final List<OpcionPosponer> opciones;

  @override
  Widget build(BuildContext context) {
    final ahora = ahoraLima();
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Posponer',
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w700,
                color: MatixColors.text,
              ),
            ),
            Text(
              titulo,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 14, color: MatixColors.muted),
            ),
            const SizedBox(height: 14),
            GridView.count(
              crossAxisCount: 2,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 8,
              crossAxisSpacing: 8,
              childAspectRatio: 2.6,
              children: [
                for (final o in opciones)
                  Material(
                    color: MatixColors.card,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                      side: BorderSide(color: MatixColors.hairline),
                    ),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: () {
                        Tacto.ligero();
                        Navigator.pop(context, o);
                      },
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              o.nombre,
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                                color: MatixColors.text,
                              ),
                            ),
                            Text(
                              etiquetaPosponer(o, ahora),
                              style: TextStyle(
                                fontSize: 12,
                                color: MatixColors.muted,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              'Matix recuerda lo que más usas y lo pone primero.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12, color: MatixColors.muted),
            ),
          ],
        ),
      ),
    );
  }
}
