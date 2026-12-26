import 'dart:async';

import '../../../widgets/estados.dart' show Esqueleto;
import 'package:flutter/material.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:permission_handler/permission_handler.dart'
    show openAppSettings;

import '../../../core/notificaciones_service.dart';
import '../../../core/plataforma.dart';
import '../../../theme/matix_colors.dart';
import '../../push/application/entrega_background_service.dart';
import '../../../core/permisos_nativos.dart';
import '../../nutricion/application/recordatorios_nutricion.dart'
    show aplicarRecordatorioPeso;
import '../avisos_locales.dart';
import '../domain/ejemplos_aviso.dart';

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
  bool _pruebaEnviada = false;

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
        exactas = await ref.read(permisosNativosProvider).puedeAlarmasExactas();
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
      await ref.read(permisosNativosProvider).pedirAlarmasExactas();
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
    if (mounted && _permisos?.bateria == false) await _guiaHonor();
  }

  /// Honor y Huawei cierran las apps en segundo plano aunque tengan el
  /// permiso de batería: hay que dejar a Matix "gestionar manualmente".
  Future<void> _guiaHonor() => showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    builder: (ctx) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Si tienes un Honor o Huawei',
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w700,
                color: MatixColors.text,
              ),
            ),
            const SizedBox(height: 10),
            for (final paso in kPasosHonor)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                  paso,
                  style: TextStyle(fontSize: 14, color: MatixColors.text),
                ),
              ),
            const SizedBox(height: 6),
            Text(
              'Así el teléfono no duerme a Matix y los avisos llegan a su hora.',
              style: TextStyle(fontSize: 13, color: MatixColors.muted),
            ),
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: () {
                  Navigator.of(ctx).pop();
                  unawaited(openAppSettings());
                },
                child: const Text('Abrir los ajustes de Matix'),
              ),
            ),
          ],
        ),
      ),
    ),
  );

  Future<void> _elegirAntesEvento(int actual) async {
    final elegido = await showModalBottomSheet<int>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final m in kOpcionesAntesEvento)
              ListTile(
                title: Text(textoAntesEvento(m)),
                trailing: m == actual
                    ? Icon(Icons.check, color: MatixColors.accent)
                    : null,
                onTap: () => Navigator.of(ctx).pop(m),
              ),
          ],
        ),
      ),
    );
    if (elegido == null || !mounted) return;
    final p = ref.read(avisosLocalesProvider);
    unawaited(
      ref
          .read(avisosLocalesProvider.notifier)
          .cambiar(p.copyWith(antesEvento: elegido)),
    );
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
    if (mounted) setState(() => _pruebaEnviada = true);
  }

  /// Manda el ejemplo de verdad, en su canal (sin botones: no hay nada real
  /// que marcar).
  Future<void> _mandarEjemplo(EjemploAviso e, int i) async {
    final svc = ref.read(notificacionesServiceProvider);
    await svc.pedirPermisos();
    await svc.mostrarAhora(
      id: 990100 + i,
      titulo: e.titulo,
      cuerpo: e.cuerpo,
      canal: e.canal,
      lineas: e.lineas,
    );
    if (mounted) _snack('Enviada. Mira tus notificaciones.');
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
            onGuiaHonor: _guiaHonor,
          ),
          const _Titulo('QUÉ TE AVISO'),
          _Grupo([
            _Interruptor(
              titulo: 'Recordatorios',
              sub: 'Tareas y cosas con hora',
              valor: p.recordatorios,
              onCambio: (v) => cambiar(p.copyWith(recordatorios: v)),
            ),
            _Interruptor(
              titulo: 'Resumen de la mañana',
              sub:
                  'A las ${p.horaManana}, con lo que tienes ese día. '
                  'Toca para cambiar la hora',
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
              sub: 'A las ${p.horaCierre}, un aviso suave para cerrar la noche',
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
              sub: 'Juntas en un solo aviso, a las ${p.horaVencidas}',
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
              sub: 'Los domingos a las 19:00, con el avance de tus metas',
              valor: p.semana,
              onCambio: (v) => cambiar(p.copyWith(semana: v)),
            ),
            _Interruptor(
              titulo: 'Metas',
              sub: 'La que va más atrasada, en el resumen de la mañana',
              valor: p.metas,
              onCambio: (v) => cambiar(p.copyWith(metas: v)),
            ),
          ]),
          const _Titulo('FINANZAS'),
          _Grupo([
            _Interruptor(
              titulo: 'Pagos',
              sub:
                  'Antes, el día que vence y si se pasó. Ya pagué te pregunta '
                  'antes de anotar',
              valor: p.pagos,
              onCambio: (v) => cambiar(p.copyWith(pagos: v)),
            ),
            _Interruptor(
              titulo: 'Mostrar montos en los avisos',
              sub:
                  'Apagado, la pantalla bloqueada dice Paga Luz hoy sin el '
                  'monto, y las deudas sin el nombre. En Matix se ve todo',
              valor: p.montosEnAvisos,
              onCambio: (v) => cambiar(p.copyWith(montosEnAvisos: v)),
            ),
            _Interruptor(
              titulo: 'Topes de gasto',
              sub: 'Cuando llegas al 80% y al 100% de un tope',
              valor: p.finanzas,
              onCambio: (v) => cambiar(p.copyWith(finanzas: v)),
            ),
          ]),
          const _Titulo('NUTRICIÓN'),
          _Grupo([
            _Interruptor(
              titulo: 'Agua y comidas',
              sub:
                  'Los que encendiste en Nutrición. Sin sonido, y no te '
                  'avisa de lo que ya anotaste',
              valor: p.nutricion,
              onCambio: (v) => cambiar(p.copyWith(nutricion: v)),
            ),
            _Interruptor(
              titulo: 'Pesarme',
              sub: 'Los lunes a las 7:30, en ayunas',
              valor: p.pesarte,
              onCambio: (v) {
                cambiar(p.copyWith(pesarte: v));
                unawaited(
                  aplicarRecordatorioPeso(
                    ref.read(notificacionesServiceProvider),
                    activo: v,
                  ),
                );
              },
            ),
          ]),
          const _Titulo('CUERPO'),
          _Grupo([
            _Interruptor(
              titulo: 'Ejercicio',
              sub: 'Hoy toca entreno, fin del descanso y campana de rounds',
              valor: p.ejercicio,
              onCambio: (v) => cambiar(p.copyWith(ejercicio: v)),
            ),
            _Interruptor(
              titulo: 'Sueño',
              sub:
                  'Hora de dormir. Mientras duermes, nada más suena (la '
                  'alarma sí)',
              valor: p.sueno,
              onCambio: (v) => cambiar(p.copyWith(sueno: v)),
            ),
          ]),
          const _Titulo('OTROS'),
          _Grupo([
            _Fila(
              titulo: 'Avisarme antes de un evento',
              sub: 'Si el evento no trae su propio recordatorio',
              valor: textoAntesEvento(p.antesEvento),
              onTap: () => _elegirAntesEvento(p.antesEvento),
            ),
          ]),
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
          const _Titulo('ASÍ SE VEN'),
          Text(
            'Nunca más de unos pocos por día de cada tipo, y si caen varios '
            'a la misma hora, llegan juntos. Toca uno para recibirlo.',
            style: TextStyle(fontSize: 12, color: MatixColors.muted),
          ),
          const SizedBox(height: 8),
          for (final (i, e) in ejemplosAviso(DateTime.now()).indexed)
            _VistaPrevia(
              ejemplo: e,
              encendido: e.canal.encendidoEn(p),
              onTap: () => _mandarEjemplo(e, i),
            ),
          const _Titulo('PROBAR'),
          _Grupo([
            _Fila(
              titulo: _pruebaEnviada
                  ? 'Enviada. ¿Te llegó?'
                  : 'Enviar notificación de prueba',
              sub: _pruebaEnviada
                  ? 'Si no llegó, arregla lo que está en rojo arriba'
                  : null,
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
    required this.onGuiaHonor,
  });
  final EstadoPermisosNotif? estado;
  final VoidCallback onNotificaciones;
  final VoidCallback onExactas;
  final VoidCallback onBateria;
  final VoidCallback onGuiaHonor;

  @override
  Widget build(BuildContext context) {
    final e = estado;
    if (e == null) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 12),
        child: Esqueleto(filas: 3, alto: 52, dentro: true),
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
      if (esAndroid)
        _Fila(
          titulo: 'Si tienes un Honor o Huawei',
          sub: 'Un paso más para que no te duerman los avisos',
          onTap: onGuiaHonor,
        ),
    ];
    final (texto, arreglar) = bannerPermisos(e);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 8),
        _Banner(
          texto: texto,
          bien: arreglar == null,
          onArreglar: switch (arreglar) {
            ArreglarPermiso.notificaciones => onNotificaciones,
            ArreglarPermiso.exactas => onExactas,
            ArreglarPermiso.bateria => onBateria,
            null => null,
          },
        ),
        const _Titulo('PERMISOS'),
        _Grupo(filas),
      ],
    );
  }
}

class _Banner extends StatelessWidget {
  const _Banner({required this.texto, required this.bien, this.onArreglar});
  final String texto;
  final bool bien;
  final VoidCallback? onArreglar;

  @override
  Widget build(BuildContext context) {
    final color = bien ? MatixColors.green : MatixColors.red;
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              texto,
              style: TextStyle(fontSize: 14, color: MatixColors.text),
            ),
          ),
          if (onArreglar != null)
            TextButton(onPressed: onArreglar, child: const Text('Arreglar')),
        ],
      ),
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

/// Opciones de "Avisarme antes de un evento" (minutos; 0 = no avisar).
const kOpcionesAntesEvento = [0, 5, 10, 15, 30, 60];

String textoAntesEvento(int m) => switch (m) {
  <= 0 => 'No avisar',
  60 => '1 hora',
  _ => '$m min',
};

/// Pasos para Honor y Huawei (Ajustes del teléfono).
const kPasosHonor = [
  '1. Abre Ajustes y entra a Batería.',
  '2. Toca Inicio de aplicaciones y busca Matix.',
  '3. Apaga Gestionar automáticamente.',
  '4. Deja prendidos Inicio automático, Inicio secundario y Ejecutar en '
      'segundo plano.',
];

enum ArreglarPermiso { notificaciones, exactas, bateria }

/// El aviso de arriba de la pantalla: lo más grave que falta, o que todo
/// está listo. Puro.
(String, ArreglarPermiso?) bannerPermisos(EstadoPermisosNotif e) {
  if (e.notificaciones == false) {
    return (
      'Las notificaciones de Matix están apagadas. Así no te puedo avisar.',
      ArreglarPermiso.notificaciones,
    );
  }
  if (e.alarmasExactas == false) {
    return (
      'Android no deja avisos a la hora exacta. Así se pueden atrasar.',
      ArreglarPermiso.exactas,
    );
  }
  if (e.bateria == false) {
    return (
      'El ahorro de batería puede dormir a Matix y perder avisos.',
      ArreglarPermiso.bateria,
    );
  }
  return ('Todo listo: Matix puede avisarte a la hora exacta.', null);
}

/// Una notificación de ejemplo, dibujada como se ve en el teléfono.
class _VistaPrevia extends StatelessWidget {
  const _VistaPrevia({
    required this.ejemplo,
    required this.encendido,
    required this.onTap,
  });
  final EjemploAviso ejemplo;
  final bool encendido;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final e = ejemplo;
    final lineas = e.lineas;
    return Opacity(
      opacity: encendido ? 1 : 0.5,
      child: Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Material(
          color: MatixColors.card,
          borderRadius: BorderRadius.circular(18),
          child: InkWell(
            borderRadius: BorderRadius.circular(18),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        Icons.notifications_rounded,
                        size: 14,
                        color: MatixColors.accent,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          'Matix · ${e.canal.nombre}'
                          '${encendido ? '' : ' · apagado'}',
                          style: TextStyle(
                            fontSize: 12,
                            color: MatixColors.muted,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    e.titulo,
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 15,
                    ),
                  ),
                  const SizedBox(height: 2),
                  if (lineas != null && lineas.length > 1)
                    for (final l in lineas)
                      Text(
                        l,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: MatixColors.muted),
                      )
                  else
                    Text(e.cuerpo, style: TextStyle(color: MatixColors.muted)),
                  if (e.botones.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 18,
                      children: [
                        for (final b in e.botones)
                          Text(
                            b,
                            style: TextStyle(
                              color: MatixColors.accent,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                      ],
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
