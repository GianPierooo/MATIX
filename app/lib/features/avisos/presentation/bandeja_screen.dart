import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/comandos/fechas_es.dart' show ahoraLima;
import '../../../core/notificaciones/nivel_aviso.dart';
import '../../../core/notificaciones/orden_dia.dart' show AjusteAprendido;
import '../../../core/notificaciones/registro_avisos.dart';
import '../../../core/notificaciones_service.dart';
import '../../../core/movimiento.dart';
import '../../../theme/matix_colors.dart';
import '../../../widgets/estados.dart';
import '../../../widgets/matix_personaje.dart';
import '../../../widgets/refresco_matix.dart';
import '../../hoy/domain/aviso_hoy.dart';
import '../../hoy/providers/avisos_hoy_providers.dart';
import '../../../core/undo_snackbar.dart';
import '../../../core/aprender/aprender_providers.dart';
import '../application/aprender_avisos_app.dart';
import '../domain/aprender_avisos.dart';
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
    final pregunta = ref.watch(preguntaAvisoProvider).valueOrNull;
    // Lo que es solo de Hoy (¿Cómo te fue?) no es un aviso.
    final pendientes = [
      for (final a
          in ref.watch(avisosHoyProvider).valueOrNull ?? const <AvisoHoy>[])
        if (!a.soloHoy) a,
    ]..sort((a, b) => b.prioridad.compareTo(a.prioridad));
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
                    if (pregunta != null)
                      PreguntaAvisoTarjeta(pregunta: pregunta),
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
                      for (final i in b.ayer) _Item(item: i, deAyer: true),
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

/// Color, ícono y texto de cada nivel (nunca solo el color). Colores de los
/// tokens del tema, con contraste medido en claro y oscuro.
({Color color, IconData icono}) estiloNivel(NivelAviso n) => switch (n) {
  NivelAviso.urgente => (color: MatixColors.red, icono: Icons.error_outline),
  NivelAviso.importante => (color: MatixColors.amber, icono: Icons.schedule),
  NivelAviso.normal => (
    color: MatixColors.accent,
    icono: Icons.notifications_none,
  ),
};

/// Ícono y nombre del nivel ("Urgente"), en su color.
class MarcaNivel extends StatelessWidget {
  const MarcaNivel(this.nivel, {super.key, this.apagado = false});
  final NivelAviso nivel;
  final bool apagado;

  @override
  Widget build(BuildContext context) {
    final e = estiloNivel(nivel);
    final c = apagado ? MatixColors.muted : e.color;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(e.icono, size: 16, color: c),
        const SizedBox(width: 4),
        Text(
          nivel.etiqueta,
          style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: c),
        ),
      ],
    );
  }
}

/// Tarjeta con una franja del color del nivel a la izquierda y, si es
/// [destacada], un fondo apenas teñido.
class _TarjetaNivel extends StatelessWidget {
  const _TarjetaNivel({
    required this.nivel,
    required this.child,
    this.destacada = false,
    this.apagada = false,
    this.onTap,
  });
  final NivelAviso nivel;
  final Widget child;
  final bool destacada;
  final bool apagada;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = apagada ? MatixColors.hairline : estiloNivel(nivel).color;
    final fondo = destacada && !apagada
        ? Color.alphaBlend(c.withValues(alpha: 0.08), MatixColors.card)
        : MatixColors.card;
    return Opacity(
      opacity: apagada ? 0.6 : 1,
      child: Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Material(
          color: fondo,
          borderRadius: BorderRadius.circular(16),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(width: destacada ? 5 : 3, color: c),
                  Expanded(child: child),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Botón de la acción principal: lleno, del color del nivel.
class _AccionPrincipal extends StatelessWidget {
  const _AccionPrincipal({
    required this.texto,
    required this.nivel,
    required this.onPressed,
  });
  final String texto;
  final NivelAviso nivel;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final c = estiloNivel(nivel).color;
    return FilledButton(
      style: FilledButton.styleFrom(
        backgroundColor: c,
        foregroundColor: MatixColors.tintaSobre(c),
        minimumSize: const Size(44, 44),
        padding: const EdgeInsets.symmetric(horizontal: 16),
      ),
      onPressed: onPressed,
      child: Text(texto),
    );
  }
}

class _Item extends ConsumerWidget {
  const _Item({required this.item, this.deAyer = false});
  final ItemBandeja item;
  final bool deAyer;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = item.aviso;
    final p = ahoraLima(item.cuando);
    final hora = '${p.hour}:${p.minute.toString().padLeft(2, '0')}';
    final boton = item.boton;
    // Lo ya atendido (y lo de ayer) va discreto: es historial.
    final apagado = item.atendido || deAyer;
    final svc = ref.read(notificacionesServiceProvider);
    return _TarjetaNivel(
      nivel: item.nivel,
      apagada: apagado,
      onTap: s.payload == null
          ? null
          : () async {
              await RegistroAvisos.anotarAccion(s.id, 'abrir');
              if (context.mounted) Navigator.of(context).pop();
              svc.abrirPayload(s.payload);
            },
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 12, 14, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                MarcaNivel(item.nivel, apagado: apagado),
                Expanded(
                  child: Text(
                    '  ${s.canal.nombre} · $hora',
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 12, color: MatixColors.muted),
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
              item.titulo,
              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
            ),
            const SizedBox(height: 2),
            Text(
              item.cuerpo,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: MatixColors.muted),
            ),
            if (boton != null) ...[
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerLeft,
                child: apagado
                    ? TextButton(
                        style: TextButton.styleFrom(
                          minimumSize: const Size(44, 44),
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                        ),
                        onPressed: () async {
                          await svc.atenderBoton(boton.$1, s.id, s.payload);
                          ref.invalidate(bandejaProvider);
                        },
                        child: Text(boton.$2),
                      )
                    : _AccionPrincipal(
                        texto: boton.$2,
                        nivel: item.nivel,
                        onPressed: () async {
                          await svc.atenderBoton(boton.$1, s.id, s.payload);
                          ref.invalidate(bandejaProvider);
                        },
                      ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Un aviso de "Lo importante hoy" (lo mismo que muestra Hoy): su botón
/// funciona aquí y se puede descartar por hoy. Va destacado: es lo que
/// falta hacer.
class _Pendiente extends ConsumerWidget {
  const _Pendiente({required this.aviso});
  final AvisoHoy aviso;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final a = aviso;
    final nivel = nivelDePrioridadHoy(a.prioridad);
    final svc = ref.read(notificacionesServiceProvider);
    void abrir() {
      if (a.ruta == null) return;
      Navigator.of(context).pop();
      svc.abrirPayload(a.ruta);
    }

    return _TarjetaNivel(
      nivel: nivel,
      destacada: true,
      onTap: a.ruta == null ? null : abrir,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 12, 6, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            MarcaNivel(nivel),
            const SizedBox(height: 4),
            Text(
              sinEmojis(a.titulo),
              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
            ),
            if (a.detalle.isNotEmpty) ...[
              const SizedBox(height: 2),
              Text(
                sinEmojis(a.detalle),
                style: TextStyle(color: MatixColors.muted),
              ),
            ],
            const SizedBox(height: 6),
            // Wrap: con letra grande "Quitar por hoy" baja de línea en vez
            // de salirse.
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              children: [
                if (a.accion != null)
                  _AccionPrincipal(
                    texto: a.accion!,
                    nivel: nivel,
                    onPressed: () async {
                      final f = a.alAccionar;
                      if (f == null) {
                        abrir();
                        return;
                      }
                      await f();
                      ref.invalidate(avisosHoyProvider);
                    },
                  ),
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

/// "¿Bajo este aviso?": sale una sola vez por tipo, cuando sonó muchas veces
/// seguidas sin que lo atendieras (ver aprender_avisos.dart). Nunca cambia
/// nada sin que elijas; lo que eliges queda en "Lo que Matix sabe de ti".
class PreguntaAvisoTarjeta extends ConsumerWidget {
  const PreguntaAvisoTarjeta({super.key, required this.pregunta});
  final PreguntaAviso pregunta;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = textoPregunta(pregunta.cuenta, desde: pregunta.desde);
    final svc = ref.read(notificacionesServiceProvider);
    final memoria = ref.read(memoriaAprenderProvider.notifier);

    Future<void> responder(AjusteAprendido? a, String hecho) async {
      await responderPregunta(memoria, svc, pregunta.tipo, a);
      ref.invalidate(preguntaAvisoProvider);
      if (!context.mounted) return;
      if (a == null) {
        mostrarAviso(context, hecho);
        return;
      }
      mostrarSnackbarDeshacer(
        context,
        mensaje: hecho,
        onUndo: (_) => deshacerAjuste(memoria, svc, pregunta.tipo),
      );
    }

    Future<void> otraHora() async {
      final m = pregunta.cuenta.hora ?? 12 * 60;
      final h = await showTimePicker(
        context: context,
        initialTime: TimeOfDay(hour: m ~/ 60, minute: m % 60),
        helpText: '¿A qué hora te sirve?',
      );
      if (h == null) return;
      final a = ajusteAOtraHora(m, h.hour * 60 + h.minute);
      if (a == null) return;
      await responder(a, 'Listo, lo paso a las ${h.format(context)}.');
    }

    return Semantics(
      container: true,
      child: Card(
        margin: const EdgeInsets.only(top: 8),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 8, 6),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                t.titulo,
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 15,
                ),
              ),
              const SizedBox(height: 4),
              Text(t.cuerpo, style: TextStyle(color: MatixColors.muted)),
              const SizedBox(height: 4),
              Wrap(
                spacing: 4,
                children: [
                  TextButton(
                    style: TextButton.styleFrom(
                      minimumSize: const Size(44, 44),
                    ),
                    onPressed: () => responder(
                      const AjusteAprendido(callado: true),
                      'Listo, llegará callado.',
                    ),
                    child: const Text('Sí, callado'),
                  ),
                  TextButton(
                    style: TextButton.styleFrom(
                      minimumSize: const Size(44, 44),
                    ),
                    onPressed: otraHora,
                    child: const Text('A otra hora'),
                  ),
                  TextButton(
                    style: TextButton.styleFrom(
                      minimumSize: const Size(44, 44),
                      foregroundColor: MatixColors.muted,
                    ),
                    onPressed: () => responder(null, 'Va, lo dejo como está.'),
                    child: const Text('No, déjalo'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
