import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:permission_handler/permission_handler.dart'
    show openAppSettings;

import '../../../core/notificaciones_service.dart';
import '../../../core/plataforma.dart';
import '../../../theme/matix_colors.dart';
import '../../push/application/entrega_background_service.dart';
import '../../wakeword/providers/wakeword_providers.dart';
import '../avisos_locales.dart';

/// Más > Notificaciones: qué te avisa Matix, a qué hora, horas de silencio,
/// el estado de los permisos (con botón para arreglarlos) y una prueba.
/// Todo es local: el teléfono avisa aunque no haya internet ni servidor.
class NotificacionesScreen extends ConsumerStatefulWidget {
  const NotificacionesScreen({super.key});

  @override
  ConsumerState<NotificacionesScreen> createState() =>
      _NotificacionesScreenState();
}

class _NotificacionesScreenState extends ConsumerState<NotificacionesScreen>
    with WidgetsBindingObserver {
  EstadoPermisosNotif? _permisos;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_leerPermisos());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    // Volviste de los ajustes del sistema: relee los permisos.
    if (s == AppLifecycleState.resumed) unawaited(_leerPermisos());
  }

  Future<void> _leerPermisos() async {
    final e = await ref.read(notificacionesServiceProvider).estadoPermisos();
    bool? exactas = e.alarmasExactas;
    if (esAndroid) {
      try {
        exactas = await ref
            .read(wakeWordBgServiceProvider)
            .puedeAlarmasExactas();
      } catch (_) {}
    }
    if (!mounted) return;
    setState(
      () => _permisos = EstadoPermisosNotif(
        notificaciones: e.notificaciones,
        alarmasExactas: exactas,
        bateria: e.bateria,
      ),
    );
  }

  Future<void> _arreglarNotificaciones() async {
    final ok = await ref.read(notificacionesServiceProvider).pedirPermisos();
    // Si ya lo negaste antes, el sistema no vuelve a preguntar: a Ajustes.
    if (!ok) await openAppSettings();
    await _leerPermisos();
  }

  Future<void> _arreglarExactas() async {
    try {
      await ref.read(wakeWordBgServiceProvider).pedirAlarmasExactas();
    } catch (_) {
      await ref
          .read(notificacionesServiceProvider)
          .pedirPermisoAlarmasExactas();
    }
    await _leerPermisos();
  }

  Future<void> _arreglarBateria() async {
    await ref.read(entregaBackgroundServiceProvider).pedirExencion();
    await _leerPermisos();
  }

  void _snack(String t) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(t)));
  }

  Future<void> _probarAhora() async {
    final svc = ref.read(notificacionesServiceProvider);
    await svc.pedirPermisos();
    await svc.mostrarAhora(
      id: 990001,
      titulo: 'Prueba de Matix',
      cuerpo:
          'Si ves esto, las notificaciones funcionan. Prueba el botón '
          'Posponer: te la vuelvo a mandar.',
      payload: 'hoy',
      acciones: AccionesAviso.posponer,
    );
    await _leerPermisos();
    if (mounted) _snack('Listo, revisa tu barra de notificaciones.');
  }

  Future<void> _probarEnUnMinuto() async {
    final svc = ref.read(notificacionesServiceProvider);
    await svc.pedirPermisos();
    final ok = await svc.programar(
      id: 990002,
      titulo: 'Prueba programada',
      cuerpo: 'Si ves esto, los avisos a una hora llegan bien.',
      cuando: DateTime.now().add(const Duration(minutes: 1)),
      exacto: true,
      payload: 'hoy',
    );
    if (!mounted) return;
    _snack(
      ok
          ? 'Te llega en 1 minuto. Bloquea el teléfono y espera.'
          : 'No pude programarla. Revisa los permisos de arriba.',
    );
  }

  Future<void> _hora(HoraDia actual, void Function(HoraDia) listo) async {
    final t = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: actual.hora, minute: actual.minuto),
    );
    if (t != null) listo(HoraDia(t.hour, t.minute));
  }

  @override
  Widget build(BuildContext context) {
    final p = ref.watch(avisosLocalesProvider);
    final n = ref.read(avisosLocalesProvider.notifier);
    void cambiar(PreferenciasNotif nuevo) => unawaited(n.cambiar(nuevo));

    return Scaffold(
      appBar: AppBar(title: const Text('Notificaciones')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 40),
        children: [
          _Permisos(
            estado: _permisos,
            onNotificaciones: _arreglarNotificaciones,
            onExactas: _arreglarExactas,
            onBateria: _arreglarBateria,
          ),
          const _Titulo('QUÉ TE AVISO'),
          _Grupo([
            _Interruptor(
              titulo: 'Recordatorios',
              sub: 'Tareas y eventos, a la hora que pongas en cada uno',
              valor: p.recordatorios,
              onCambio: (v) => cambiar(p.copyWith(recordatorios: v)),
            ),
            _Interruptor(
              titulo: 'Resumen de la mañana',
              sub: 'A las ${p.horaManana}, con lo que tienes ese día',
              valor: p.manana,
              onCambio: (v) => cambiar(p.copyWith(manana: v)),
              onTap: () => _hora(
                p.horaManana,
                (h) => cambiar(
                  p.copyWith(mananaHora: h.hora, mananaMin: h.minuto),
                ),
              ),
            ),
            _Interruptor(
              titulo: 'Cierre del día',
              sub: 'A las ${p.horaCierre}, un aviso suave para cerrar',
              valor: p.cierre,
              onCambio: (v) => cambiar(p.copyWith(cierre: v)),
              onTap: () => _hora(
                p.horaCierre,
                (h) => cambiar(
                  p.copyWith(cierreHora: h.hora, cierreMin: h.minuto),
                ),
              ),
            ),
            _Interruptor(
              titulo: 'Atrasadas',
              sub:
                  'Un solo aviso a las ${p.horaVencidas}, con todo lo que '
                  'se quedó atrás',
              valor: p.vencidas,
              onCambio: (v) => cambiar(p.copyWith(vencidas: v)),
              onTap: () => _hora(
                p.horaVencidas,
                (h) => cambiar(
                  p.copyWith(vencidasHora: h.hora, vencidasMin: h.minuto),
                ),
              ),
            ),
            _Interruptor(
              titulo: 'Tu semana',
              sub: 'Los domingos a las 19:00',
              valor: p.semana,
              onCambio: (v) => cambiar(p.copyWith(semana: v)),
            ),
            _Interruptor(
              titulo: 'Finanzas',
              sub: 'Pagos programados y presupuestos',
              valor: p.finanzas,
              onCambio: (v) => cambiar(p.copyWith(finanzas: v)),
            ),
            _Interruptor(
              titulo: 'Nutrición',
              sub: 'Comidas y agua, sin sonido (se activan en tu perfil)',
              valor: p.nutricion,
              onCambio: (v) => cambiar(p.copyWith(nutricion: v)),
            ),
          ]),
          const SizedBox(height: 6),
          Text(
            'Toca la hora para cambiarla.',
            style: TextStyle(fontSize: 12, color: MatixColors.muted),
          ),
          const _Titulo('HORAS DE SILENCIO'),
          _Grupo([
            _Interruptor(
              titulo: 'Silencio de noche',
              sub:
                  'De ${p.silencioDesde} a ${p.silencioHasta}. Lo que pusiste '
                  'a una hora sí suena.',
              valor: p.silencio,
              onCambio: (v) => cambiar(p.copyWith(silencio: v)),
            ),
            _Fila(
              titulo: 'Desde',
              valor: '${p.silencioDesde}',
              onTap: () => _hora(
                p.silencioDesde,
                (h) => cambiar(
                  p.copyWith(
                    silencioDesdeHora: h.hora,
                    silencioDesdeMin: h.minuto,
                  ),
                ),
              ),
            ),
            _Fila(
              titulo: 'Hasta',
              valor: '${p.silencioHasta}',
              onTap: () => _hora(
                p.silencioHasta,
                (h) => cambiar(
                  p.copyWith(
                    silencioHastaHora: h.hora,
                    silencioHastaMin: h.minuto,
                  ),
                ),
              ),
            ),
          ]),
          const SizedBox(height: 6),
          Text(
            'En silencio, las atrasadas y Finanzas esperan a que termine; '
            'comidas y agua se saltan.',
            style: TextStyle(fontSize: 12, color: MatixColors.muted),
          ),
          const _Titulo('PROBAR'),
          _Grupo([
            _Fila(
              titulo: 'Enviar notificación de prueba',
              acento: true,
              onTap: _probarAhora,
            ),
            _Fila(
              titulo: 'Probar en 1 minuto',
              sub: 'Para ver que los avisos a una hora llegan',
              onTap: _probarEnUnMinuto,
            ),
          ]),
          if (esAndroid) ...[
            const SizedBox(height: 10),
            Text(
              'Puedes silenciar un tipo también desde los ajustes del '
              'teléfono: cada uno tiene su propio canal.',
              style: TextStyle(fontSize: 12, color: MatixColors.muted),
            ),
          ],
        ],
      ),
    );
  }
}

class _Permisos extends StatelessWidget {
  const _Permisos({
    required this.estado,
    required this.onNotificaciones,
    required this.onExactas,
    required this.onBateria,
  });
  final EstadoPermisosNotif? estado;
  final VoidCallback onNotificaciones;
  final VoidCallback onExactas;
  final VoidCallback onBateria;

  @override
  Widget build(BuildContext context) {
    final e = estado;
    if (e == null) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 24),
        child: Center(child: CircularProgressIndicator()),
      );
    }
    final filas = <Widget>[
      _FilaPermiso(
        titulo: 'Mostrar notificaciones',
        ok: e.notificaciones,
        malo: 'Matix no puede avisarte',
        onArreglar: onNotificaciones,
      ),
      if (esAndroid)
        _FilaPermiso(
          titulo: 'Alarmas a la hora exacta',
          ok: e.alarmasExactas,
          malo: 'Los avisos pueden llegar con minutos de retraso',
          onArreglar: onExactas,
        ),
      if (esAndroid)
        _FilaPermiso(
          titulo: 'Batería sin restricciones',
          ok: e.bateria,
          malo: 'El teléfono puede dormir a Matix y perder avisos',
          onArreglar: onBateria,
        ),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const _Titulo('PERMISOS'),
        _Grupo(filas),
        const SizedBox(height: 6),
        Text(
          e.todoBien
              ? 'Todo listo: los avisos llegan aunque la app esté cerrada.'
              : 'Arregla lo que está en rojo para que no se pierda ningún aviso.',
          style: TextStyle(fontSize: 12, color: MatixColors.muted),
        ),
      ],
    );
  }
}

class _FilaPermiso extends StatelessWidget {
  const _FilaPermiso({
    required this.titulo,
    required this.ok,
    required this.malo,
    required this.onArreglar,
  });
  final String titulo;
  final bool? ok;
  final String malo;
  final VoidCallback onArreglar;

  @override
  Widget build(BuildContext context) {
    final bien = ok != false;
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
      child: Row(
        children: [
          Container(
            width: 10,
            height: 10,
            decoration: BoxDecoration(
              color: bien ? MatixColors.green : MatixColors.red,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  titulo,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: MatixColors.text,
                  ),
                ),
                Text(
                  bien ? (ok == null ? 'No se pudo revisar' : 'Listo') : malo,
                  style: TextStyle(fontSize: 13, color: MatixColors.muted),
                ),
              ],
            ),
          ),
          if (!bien)
            TextButton(onPressed: onArreglar, child: const Text('Arreglar')),
        ],
      ),
    );
  }
}

class _Titulo extends StatelessWidget {
  const _Titulo(this.t);
  final String t;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 20, bottom: 8),
    child: Text(
      t,
      style: TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w600,
        letterSpacing: 0.6,
        color: MatixColors.muted,
      ),
    ),
  );
}

class _Grupo extends StatelessWidget {
  const _Grupo(this.hijos);
  final List<Widget> hijos;
  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(
      color: MatixColors.card,
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: MatixColors.hairline),
    ),
    clipBehavior: Clip.antiAlias,
    child: Column(
      children: [
        for (var i = 0; i < hijos.length; i++) ...[
          if (i > 0) Divider(height: 1, color: MatixColors.hairline),
          hijos[i],
        ],
      ],
    ),
  );
}

class _Fila extends StatelessWidget {
  const _Fila({
    required this.titulo,
    this.sub,
    this.valor,
    this.onTap,
    this.acento = false,
  });
  final String titulo;
  final String? sub;
  final String? valor;
  final VoidCallback? onTap;
  final bool acento;
  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  titulo,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: acento ? MatixColors.accent : MatixColors.text,
                  ),
                ),
                if (sub != null)
                  Text(
                    sub!,
                    style: TextStyle(fontSize: 13, color: MatixColors.muted),
                  ),
              ],
            ),
          ),
          if (valor != null)
            Text(
              valor!,
              style: TextStyle(fontSize: 15, color: MatixColors.muted),
            ),
        ],
      ),
    ),
  );
}

class _Interruptor extends StatelessWidget {
  const _Interruptor({
    required this.titulo,
    required this.sub,
    required this.valor,
    required this.onCambio,
    this.onTap,
  });
  final String titulo;
  final String sub;
  final bool valor;
  final ValueChanged<bool> onCambio;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    child: Padding(
      padding: const EdgeInsets.fromLTRB(14, 6, 8, 6),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  titulo,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: MatixColors.text,
                  ),
                ),
                Text(
                  sub,
                  style: TextStyle(fontSize: 13, color: MatixColors.muted),
                ),
              ],
            ),
          ),
          Switch(value: valor, onChanged: onCambio),
        ],
      ),
    ),
  );
}
