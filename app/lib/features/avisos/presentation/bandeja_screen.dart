import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/comandos/fechas_es.dart' show ahoraLima;
import '../../../core/notificaciones/registro_avisos.dart';
import '../../../core/notificaciones_service.dart';
import '../../../core/movimiento.dart';
import '../../../theme/matix_colors.dart';
import '../../../widgets/estados.dart';
import '../../../widgets/matix_personaje.dart';
import '../../../widgets/refresco_matix.dart';
import '../../hoy/domain/aviso_hoy.dart';
import '../../hoy/providers/avisos_hoy_providers.dart';
import '../domain/bandeja.dart';
import 'notificaciones_screen.dart';

/// La bandeja de lo que se armó: carga lo entregado, la bitácora y lo que
/// sigue en la barra.
final bandejaProvider = FutureProvider.autoDispose<Bandeja>((ref) async {
  final svc = ref.read(notificacionesServiceProvider);
  return armarBandeja(
    entregados: await RegistroAvisos.entregados(),
    bitacora: await RegistroAvisos.bitacora(),
    activas: await svc.activas(),
    ahora: DateTime.now(),
  );
});

/// Bandeja de avisos (campana de Hoy): lo que Matix te avisó hoy y ayer,
/// con su botón todavía tocable y lo que descartaste.
class BandejaAvisosScreen extends ConsumerWidget {
  const BandejaAvisosScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(bandejaProvider);
    // Lo que es solo de Hoy (¿Cómo te fue?) no es un aviso.
    final pendientes = [
      for (final a
          in ref.watch(avisosHoyProvider).valueOrNull ?? const <AvisoHoy>[])
        if (!a.soloHoy) a,
    ];
    return Scaffold(
      appBar: AppBar(
        title: const Text('Avisos'),
        actions: [
          IconButton(
            tooltip: 'Ajustes de notificaciones',
            icon: const Icon(Icons.tune),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const NotificacionesScreen()),
            ),
          ),
        ],
      ),
      body: async.when(
        loading: () => const Padding(
          padding: EdgeInsets.fromLTRB(16, 16, 16, 0),
          child: Esqueleto(filas: 6, alto: 72),
        ),
        error: (_, _) => _Mensaje(
          texto: 'No pude leer tus avisos.',
          accion: 'Reintentar',
          onTap: () => ref.invalidate(bandejaProvider),
        ),
        data: (b) => b.vacia && pendientes.isEmpty
            ? const EstadoVacio(
                gesto: GestoMatix.feliz,
                texto: 'Hoy y ayer no te avisé nada. Todo tranquilo.',
              )
            : RefrescoMatix(
                onRefresh: () async => ref.invalidate(bandejaProvider),
                child: ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                  children: _escalonar([
                    if (pendientes.isNotEmpty) ...[
                      const _Seccion('PENDIENTE HOY'),
                      for (final a in pendientes) _Pendiente(aviso: a),
                    ],
                    if (b.hoy.isNotEmpty) ...[
                      const _Seccion('HOY'),
                      for (final i in b.hoy) _Item(item: i),
                    ],
                    if (b.ayer.isNotEmpty) ...[
                      const _Seccion('AYER'),
                      for (final i in b.ayer) _Item(item: i),
                    ],
                  ]),
                ),
              ),
      ),
    );
  }
}

/// Hace entrar las filas de la bandeja una tras otra (el escalón se corta
/// solo a partir de la novena).
List<Widget> _escalonar(List<Widget> filas) => [
  for (var i = 0; i < filas.length; i++) Aparecer(orden: i, child: filas[i]),
];

class _Seccion extends StatelessWidget {
  const _Seccion(this.texto);
  final String texto;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 16, 4, 8),
    child: Text(
      texto,
      style: TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w700,
        letterSpacing: 0.8,
        color: MatixColors.muted,
      ),
    ),
  );
}

class _Item extends ConsumerWidget {
  const _Item({required this.item});
  final ItemBandeja item;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = item.aviso;
    final p = ahoraLima(item.cuando);
    final hora = '${p.hour}:${p.minute.toString().padLeft(2, '0')}';
    final boton = item.boton;
    final apagado =
        item.estado == EstadoBandeja.descartado ||
        item.estado == EstadoBandeja.hecho;
    final svc = ref.read(notificacionesServiceProvider);
    return Opacity(
      opacity: apagado ? 0.6 : 1,
      child: Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Material(
          color: MatixColors.card,
          borderRadius: BorderRadius.circular(16),
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: s.payload == null
                ? null
                : () async {
                    await RegistroAvisos.anotarAccion(s.id, 'abrir');
                    if (context.mounted) Navigator.of(context).pop();
                    svc.abrirPayload(s.payload);
                  },
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          '${s.canal.nombre} · $hora',
                          style: TextStyle(
                            fontSize: 12,
                            color: MatixColors.muted,
                          ),
                        ),
                      ),
                      Text(
                        item.estado.etiqueta,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: item.estado == EstadoBandeja.sinVer
                              ? MatixColors.accent
                              : MatixColors.muted,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    s.titulo,
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 15,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    s.cuerpo,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: MatixColors.muted),
                  ),
                  if (boton != null) ...[
                    const SizedBox(height: 6),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton(
                        style: TextButton.styleFrom(
                          minimumSize: const Size(44, 44),
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                        ),
                        onPressed: () async {
                          await svc.atenderBoton(boton.$1, s.id, s.payload);
                          ref.invalidate(bandejaProvider);
                        },
                        child: Text(boton.$2),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Un aviso de "Lo importante hoy" (lo mismo que muestra Hoy): su botón
/// funciona aquí y se puede descartar por hoy.
class _Pendiente extends ConsumerWidget {
  const _Pendiente({required this.aviso});
  final AvisoHoy aviso;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final a = aviso;
    final svc = ref.read(notificacionesServiceProvider);
    void abrir() {
      if (a.ruta == null) return;
      Navigator.of(context).pop();
      svc.abrirPayload(a.ruta);
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: MatixColors.card,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: a.ruta == null ? null : abrir,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 6, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  a.titulo,
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 15,
                  ),
                ),
                if (a.detalle.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(a.detalle, style: TextStyle(color: MatixColors.muted)),
                ],
                Row(
                  children: [
                    if (a.accion != null)
                      TextButton(
                        style: TextButton.styleFrom(
                          minimumSize: const Size(44, 44),
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                        ),
                        onPressed: () async {
                          final f = a.alAccionar;
                          if (f == null) {
                            abrir();
                            return;
                          }
                          await f();
                          ref.invalidate(avisosHoyProvider);
                        },
                        child: Text(a.accion!),
                      ),
                    const Spacer(),
                    if (a.descartable)
                      TextButton(
                        style: TextButton.styleFrom(
                          minimumSize: const Size(44, 44),
                          foregroundColor: MatixColors.muted,
                        ),
                        onPressed: () => ref
                            .read(descartadosHoyProvider.notifier)
                            .descartar(a.id),
                        child: const Text('Quitar por hoy'),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Mensaje extends StatelessWidget {
  const _Mensaje({required this.texto, this.accion, this.onTap});
  final String texto;
  final String? accion;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            texto,
            textAlign: TextAlign.center,
            style: TextStyle(color: MatixColors.muted),
          ),
          if (accion != null)
            TextButton(onPressed: onTap, child: Text(accion!)),
        ],
      ),
    ),
  );
}
