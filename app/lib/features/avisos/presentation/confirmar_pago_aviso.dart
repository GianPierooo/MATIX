/// "Ya pagué" desde un aviso: Matix abre y pregunta antes de anotar plata.
/// Nunca se registra un pago sin que lo confirmes aquí.
library;

import 'package:flutter/material.dart';

import '../../../core/notificaciones/plan_avisos.dart';

/// Lo que dice la confirmación. Pura.
({String titulo, String cuerpo, String si}) textoConfirmarPago(
  PagoAviso? p,
  String? fechaIso,
) {
  final fecha = fechaIso == null ? null : DateTime.tryParse(fechaIso);
  final del = fecha == null ? '' : ', del ${diaDeMes(fecha)}';
  if (p == null) {
    return (
      titulo: '¿Ya hiciste este pago?',
      cuerpo: 'Si dices que sí, lo anoto en Plata como hecho$del.',
      si: 'Sí, ya está',
    );
  }
  if (p.esIngreso) {
    return (
      titulo: '¿Ya recibiste ${p.nombre}?',
      cuerpo: '${soles(p.monto)}$del. Lo anoto en Plata como recibido.',
      si: 'Sí, ya llegó',
    );
  }
  return (
    titulo: '¿Ya pagaste ${p.nombre}?',
    cuerpo: '${soles(p.monto)}$del. Lo anoto en Plata como pagado.',
    si: 'Sí, ya pagué',
  );
}

/// Pregunta y, si dices que sí, llama a [registrar]. `true` si se anotó.
Future<bool> confirmarPagoDeAviso(
  BuildContext context, {
  required String? payload,
  required Future<List<PagoAviso>> Function() pagos,
  required Future<void> Function() registrar,
}) async {
  final dato = pagoDePayload(payload);
  if (dato == null) return false;
  PagoAviso? pago;
  try {
    pago = (await pagos()).where((p) => p.id == dato.$1).firstOrNull;
  } catch (_) {}
  if (!context.mounted) return false;
  final t = textoConfirmarPago(pago, dato.$2);
  final si = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(t.titulo),
      content: Text(t.cuerpo),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(false),
          child: const Text('Todavía no'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(ctx).pop(true),
          child: Text(t.si),
        ),
      ],
    ),
  );
  if (si != true) return false;
  await registrar();
  return true;
}
