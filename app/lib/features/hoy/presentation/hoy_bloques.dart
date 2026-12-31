/// Bloques de la nueva Hoy (docs/Revision_Apartados.md §1): la franja
/// "Lo importante hoy" y "Tu día en números".
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/formatos.dart';
import '../../../core/areas_visibles.dart';
import '../../../core/movimiento.dart';
import '../../../core/notificaciones_service.dart';
import '../../../core/undo_snackbar.dart';
import '../../../theme/area_colors.dart';
import '../../../theme/matix_colors.dart';
import '../../../widgets/animados.dart';
import '../../avisos/presentation/bandeja_screen.dart';
import '../../cuerpo/presentation/cuerpo_screen.dart';
import '../../ejercicio/providers/ejercicio_providers.dart';
import '../domain/hoy.dart' show gastadoHoy;
import '../../finanzas/presentation/finanzas_screen.dart';
import '../../finanzas/presentation/formato_finanzas.dart';
import '../../finanzas/providers/movimientos_providers.dart';
import '../../nutricion/presentation/acciones_nutricion.dart';
import '../../nutricion/providers/nutricion_providers.dart';
import '../domain/aviso_hoy.dart';
import '../providers/avisos_hoy_providers.dart';

/// Color e ícono de cada área de aviso.
extension AreaAvisoEstilo on AreaAviso {
  Color get color => switch (this) {
    AreaAviso.tareas || AreaAviso.agenda => AreaMatix.tareas.fg,
    AreaAviso.plata => AreaMatix.finanzas.fg,
    AreaAviso.comida => AreaMatix.nutricion.fg,
    AreaAviso.entreno => colorEntreno,
    AreaAviso.sueno => MatixColors.purple,
    AreaAviso.metas => MatixColors.moradoFuerte,
  };

  IconData get icono => switch (this) {
    AreaAviso.tareas => Icons.check_circle_outline,
    AreaAviso.agenda => Icons.calendar_today_outlined,
    AreaAviso.plata => Icons.account_balance_wallet_outlined,
    AreaAviso.comida => Icons.restaurant_outlined,
    AreaAviso.entreno => Icons.fitness_center_outlined,
    AreaAviso.sueno => Icons.bedtime_outlined,
    AreaAviso.metas => Icons.flag_outlined,
  };
}

BoxDecoration _cajaSuave() => BoxDecoration(
  color: MatixColors.card,
  borderRadius: BorderRadius.circular(16),
  border: Border.all(color: MatixColors.hairline),
  boxShadow: MatixColors.esOscuro
      ? null
      : [
          BoxShadow(
            color: MatixColors.shadowSoft,
            blurRadius: 14,
            offset: const Offset(0, 4),
          ),
        ],
);

/// Corre la acción de un aviso: la del área (devuelve si salió bien), o
/// abrir su ruta (devuelve null: no hay "hecho" que mostrar).
Future<bool?> accionarAviso(
  BuildContext context,
  WidgetRef ref,
  AvisoHoy a,
) async {
  Tacto.ligero();
  final f = a.alAccionar;
  if (f == null) {
    ref.read(notificacionesServiceProvider).abrirPayload(a.ruta ?? 'hoy');
    return null;
  }
  try {
    await f();
    Tacto.exito();
    return true;
  } catch (_) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No pude hacerlo. Intenta de nuevo.')),
      );
    }
    return false;
  }
}

/// "Lo importante hoy": hasta 3 avisos con acción en un toque (boceto
/// fila 7). Si no hay ninguno, no ocupa lugar.
class LoImportanteHoy extends ConsumerWidget {
  const LoImportanteHoy({super.key, this.sinEvento});

  /// Id del evento que ya muestra la tarjeta AHORA: su aviso no se repite.
  final String? sinEvento;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Filtra también aquí: el descarte es inmediato (el Dismissible debe
    // salir del árbol ya), mientras la lista completa se recalcula.
    final fuera = ref.watch(descartadosHoyProvider).valueOrNull ?? const {};
    final avisos = [
      for (final a in ref.watch(avisosHoyProvider).valueOrNull ?? const [])
        if (!(a.descartable && fuera.contains(a.id)) &&
            !esAvisoDelEvento(a, sinEvento))
          a,
    ];
    if (avisos.isEmpty) return const SizedBox.shrink();
    final visibles = avisos.take(kMaxAvisosHoy).toList();
    final mas = avisos.length - visibles.length;
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: AnimatedSize(
        duration: duracionMov(context, MovMatix.media),
        curve: MovMatix.curva,
        alignment: Alignment.topCenter,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(bottom: 8, left: 2),
              child: Text(
                'LO IMPORTANTE HOY',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 0.6,
                  color: MatixColors.muted,
                ),
              ),
            ),
            for (final (i, a) in visibles.indexed)
              Aparecer(
                key: ValueKey(a.id),
                orden: i,
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: _FilaAviso(aviso: a),
                ),
              ),
            if (mas > 0)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => const BandejaAvisosScreen(),
                    ),
                  ),
                  style: TextButton.styleFrom(
                    minimumSize: const Size(44, 40),
                    foregroundColor: MatixColors.accent,
                  ),
                  child: Text(
                    mas == 1 ? 'y 1 más' : 'y $mas más',
                    style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Un aviso: franja teñida con su color, puntito, título y detalle, y el
/// botón blanco con la acción. Al hacerla, se pone verde con "Hecho" un
/// momento y luego se va.
class _FilaAviso extends ConsumerStatefulWidget {
  const _FilaAviso({required this.aviso});
  final AvisoHoy aviso;

  @override
  ConsumerState<_FilaAviso> createState() => _FilaAvisoState();
}

class _FilaAvisoState extends ConsumerState<_FilaAviso> {
  bool _hecho = false;
  bool _corriendo = false;

  Future<void> _accionar() async {
    if (_hecho || _corriendo) return;
    // La fila puede irse (o sales de Hoy) antes de que acabe el "Hecho".
    final app = ProviderScope.containerOf(context, listen: false);
    setState(() => _corriendo = true);
    final ok = await accionarAviso(context, ref, widget.aviso);
    if (!mounted) return;
    setState(() {
      _corriendo = false;
      _hecho = ok == true;
    });
    if (ok == true) {
      await Future<void>.delayed(
        duracionMov(context, const Duration(milliseconds: 1100)),
      );
      app.invalidate(avisosHoyProvider);
    }
  }

  @override
  Widget build(BuildContext context) {
    final a = widget.aviso;
    final c = _hecho ? MatixColors.green : a.area.color;
    final d = duracionMov(context, MovMatix.media);
    final fila = AnimatedContainer(
      duration: d,
      curve: MovMatix.curva,
      decoration: BoxDecoration(
        color: c.withValues(alpha: MatixColors.esOscuro ? 0.18 : 0.10),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: () {
            Tacto.ligero();
            ref
                .read(notificacionesServiceProvider)
                .abrirPayload(a.ruta ?? 'hoy');
          },
          child: Container(
            constraints: const BoxConstraints(minHeight: 58),
            padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
            child: Row(
              children: [
                AnimatedContainer(
                  duration: d,
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: c,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        a.titulo,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: MatixColors.text,
                        ),
                      ),
                      if (a.detalle.isNotEmpty)
                        Text(
                          a.detalle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12,
                            color: MatixColors.muted,
                          ),
                        ),
                    ],
                  ),
                ),
                if (a.accion != null) ...[
                  const SizedBox(width: 8),
                  _BotonAviso(
                    texto: _hecho ? 'Hecho' : a.accion!,
                    color: c,
                    hecho: _hecho,
                    corriendo: _corriendo,
                    onTap: _accionar,
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
    if (!a.descartable || _hecho) return fila;
    return Dismissible(
      key: ValueKey('descartar:${a.id}'),
      direction: DismissDirection.endToStart,
      background: Container(
        decoration: BoxDecoration(
          color: MatixColors.hairline,
          borderRadius: BorderRadius.circular(14),
        ),
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 18),
        child: Text(
          'Por hoy no',
          style: TextStyle(fontSize: 13, color: MatixColors.muted),
        ),
      ),
      onDismissed: (_) {
        unawaited(ref.read(descartadosHoyProvider.notifier).descartar(a.id));
        mostrarSnackbarDeshacer(
          context,
          mensaje: 'Listo, hoy no te lo muestro.',
          onUndo: (app) =>
              app.read(descartadosHoyProvider.notifier).deshacer(a.id),
        );
      },
      child: fila,
    );
  }
}

class _BotonAviso extends StatelessWidget {
  const _BotonAviso({
    required this.texto,
    required this.color,
    required this.hecho,
    required this.corriendo,
    required this.onTap,
  });
  final String texto;
  final Color color;
  final bool hecho;
  final bool corriendo;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final d = duracionMov(context, MovMatix.corta);
    final tinta = MatixColors.esOscuro
        ? Color.lerp(color, Colors.white, 0.35)!
        : Color.lerp(color, Colors.black, 0.15)!;
    return Material(
      color: MatixColors.card,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 40, minWidth: 44),
          padding: const EdgeInsets.symmetric(horizontal: 11),
          alignment: Alignment.center,
          child: AnimatedSwitcher(
            duration: d,
            transitionBuilder: (c, a) => ScaleTransition(
              scale: Tween<double>(
                begin: 0.6,
                end: 1,
              ).animate(CurvedAnimation(parent: a, curve: MovMatix.resorte)),
              child: FadeTransition(opacity: a, child: c),
            ),
            child: corriendo
                ? SizedBox(
                    key: const ValueKey('cargando'),
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: tinta,
                    ),
                  )
                : Row(
                    key: ValueKey(texto),
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (hecho) ...[
                        Icon(Icons.check_rounded, size: 16, color: tinta),
                        const SizedBox(width: 4),
                      ],
                      Text(
                        texto,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: tinta,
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

/// "Tu día en números": Gastaste, Comida y Entreno, tocables.
class TuDiaEnNumeros extends ConsumerWidget {
  const TuDiaEnNumeros({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ocultas = ref.watch(areasOcultasProvider);
    final hoy = hoyLima();
    final movs = ocultas.contains(AreaMatix.finanzas)
        ? null
        : ref.watch(movimientosListProvider).valueOrNull;
    final comida = ocultas.contains(AreaMatix.nutricion)
        ? null
        : ref.watch(resumenDiaProvider(hoy)).valueOrNull;
    final entreno = ref.watch(entrenoDeHoyProvider).valueOrNull;
    // Sin plan fijo, lo de hoy lo dice la propuesta de Entreno.
    final propuesta = entreno?.sinPlan == true && !entreno!.hecho
        ? ref.watch(propuestaHoyProvider).valueOrNull?.propuesta
        : null;
    final vasoMl =
        ref.watch(perfilNutricionProvider).valueOrNull?.vasoMl ?? 250;
    final metaAgua = ref.watch(metasDeHoyProvider).valueOrNull?.aguaMl ?? 2000;
    final metaVasos = vasoMl <= 0 ? 0 : (metaAgua / vasoMl).round();

    void abrir(Widget w) =>
        Navigator.of(context).push(rutaDesdeTarjeta<void>(context, w));

    final cajas = <Widget>[
      if (movs != null)
        _Cajita(
          color: AreaMatix.finanzas.fg,
          icono: Icons.account_balance_wallet_outlined,
          titulo: 'Gastaste',
          numero: gastadoHoy(movs, hoy),
          formato: (v) => montoSoles(v.toDouble()),
          onTap: () => abrir(const FinanzasScreen()),
        ),
      if (comida != null)
        _Cajita(
          color: AreaMatix.nutricion.fg,
          // Boceto fila 7: toda la cajita suma un vaso en un toque; las
          // kcal quedan abajo (el detalle vive en Cuerpo > Comida).
          icono: Icons.water_drop_outlined,
          // Título corto: "Agua · toca +1" se cortaba en "Agua · to…". El
          // "+1" va abajo, en el pie.
          titulo: 'Agua',
          numero: vasoMl <= 0 ? 0 : comida.aguaMl ~/ vasoMl,
          formato: (v) => '${v.round()} / $metaVasos',
          pie: 'Toca +1 vaso\n${numeroMatix(comida.total.kcal)} kcal',
          onTap: () {
            Tacto.ligero();
            agregarVaso(context, ref, hoy);
          },
          onLongPress: () =>
              abrir(const CuerpoScreen(pestana: PestanaCuerpo.comida)),
        ),
      if (entreno != null)
        _Cajita(
          color: colorEntreno,
          icono: Icons.fitness_center_outlined,
          titulo: 'Entreno',
          texto: entreno.hecho
              ? 'Hecho'
              : entreno.toca
              ? 'Pendiente'
              : propuesta == null || propuesta.descanso
              ? (entreno.sinPlan && propuesta == null ? 'Libre' : 'Descanso')
              : '${propuesta.minutos} min',
          pie: propuesta != null && !propuesta.descanso
              ? propuesta.titulo
              : entreno.hecho || !entreno.toca
              ? null
              : entreno.textoCorto,
          onTap: () =>
              abrir(const CuerpoScreen(pestana: PestanaCuerpo.entreno)),
        ),
    ];
    if (cajas.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 8, left: 2),
            child: Text(
              'TU DÍA EN NÚMEROS',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.8,
                color: MatixColors.muted,
              ),
            ),
          ),
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var i = 0; i < cajas.length; i++) ...[
                  if (i > 0) const SizedBox(width: 8),
                  Expanded(child: cajas[i]),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Cajita extends StatelessWidget {
  const _Cajita({
    required this.color,
    required this.icono,
    required this.titulo,
    required this.onTap,
    this.onLongPress,
    this.numero,
    this.formato,
    this.texto,
    this.pie,
  });
  final Color color;
  final IconData icono;
  final String titulo;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;
  final num? numero;
  final String Function(num)? formato;
  final String? texto;
  final String? pie;

  @override
  Widget build(BuildContext context) {
    final estilo = TextStyle(
      fontSize: 16,
      fontWeight: FontWeight.w700,
      color: color,
    );
    // Colores OPACOS: con el tono translúcido la sombra se veía a través
    // (degradado oscuro cortado en diagonal en el iPhone). El fondo va en un
    // DecoratedBox con esquinas redondas y el toque se recorta igual.
    final tono = Color.alphaBlend(
      color.withValues(alpha: MatixColors.esOscuro ? 0.16 : 0.10),
      MatixColors.card,
    );
    return DecoratedBox(
      decoration: _cajaSuave().copyWith(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          stops: const [0, 0.7],
          colors: [tono, MatixColors.card],
        ),
      ),
      child: Material(
        type: MaterialType.transparency,
        borderRadius: BorderRadius.circular(16),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          onLongPress: onLongPress,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(icono, size: 15, color: color),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Text(
                        titulo,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          color: MatixColors.muted,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: numero != null
                      ? ContadorAnimado(
                          valor: numero!,
                          formato: formato!,
                          style: estilo,
                        )
                      : Text(texto ?? '', style: estilo),
                ),
                if (pie != null) const Spacer(),
                if (pie != null)
                  Row(
                    children: [
                      if (pie != null)
                        Expanded(
                          child: Text(
                            pie!,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11,
                              color: MatixColors.muted,
                            ),
                          ),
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
