import 'package:flutter/foundation.dart' show kIsWeb;
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';

import '../../../theme/matix_colors.dart';
import '../../../theme/matix_spacing.dart';
import '../../matix/providers/matix_chat_providers.dart';
import '../../matix/providers/navegacion_matix_provider.dart';
import '../../../core/notificaciones_service.dart';
import '../application/avisos_programados.dart';
import '../domain/catalogo_finanzas.dart';
import '../domain/medidores_finanzas.dart';
import '../domain/planificacion.dart';
import '../domain/movimiento.dart';
import '../providers/movimientos_providers.dart';
import 'captura_rapida_finanzas.dart';
import 'gasto_rapido_sheet.dart';
import 'resumen_tope_mes.dart';
import '../../captura_camara/presentation/captura_camara_screen.dart';
import 'deudas_screen.dart';
import 'medidores_finanzas_widgets.dart';
import 'movimientos_filtrados_screen.dart';
import 'presupuestos_screen.dart';
import 'programados_screen.dart';
import 'categorias_finanzas_screen.dart';
import 'cuentas_screen.dart';
import 'dashboard_finanzas_screen.dart';
import 'editor_movimiento_screen.dart';
import 'formato_finanzas.dart';
import 'iconos_finanzas.dart';
import 'tu_mes_screen.dart';
import '../../../config.dart';
import '../../../widgets/estados.dart';
import '../../../core/comandos/fechas_es.dart' show ahoraLima;
import 'metas_screen.dart';
import 'pagos_widgets.dart';

/// Sección de Finanzas (Finanzas-1): la lista de movimientos del mes y un
/// resumen claro (ingresos, gastos, balance), con corte por mes. Vive
/// fuera de la barra inferior; se abre desde la tarjeta de Inicio.
class FinanzasScreen extends ConsumerStatefulWidget {
  const FinanzasScreen({super.key});

  @override
  ConsumerState<FinanzasScreen> createState() => _FinanzasScreenState();
}

class _FinanzasScreenState extends ConsumerState<FinanzasScreen> {
  late DateTime _mes;

  @override
  void initState() {
    super.initState();
    final hoy = ahoraLima();
    _mes = DateTime(hoy.year, hoy.month);
    // Avisos locales de los pagos programados: se reprograman cada vez que
    // llega la lista (idempotente).
    ref.listenManual<AsyncValue<List<Programado>>>(programadosProvider, (
      _,
      next,
    ) {
      next.whenData(
        (lista) => aplicarAvisosProgramados(
          ref.read(notificacionesServiceProvider),
          lista,
          soles: montoSoles,
        ),
      );
    }, fireImmediately: true);
  }

  void _cambiarMes(int delta) {
    setState(() => _mes = DateTime(_mes.year, _mes.month + delta));
  }

  Future<void> _abrirEditor({String? id}) async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => EditorMovimientoScreen(movimientoId: id),
      ),
    );
  }

  /// Escanear un recibo: cámara o galería → manda la foto a Matix (visión)
  /// con la instrucción de finanzas, y abre el chat para ver la clasificación
  /// y confirmar el gasto. Reutiliza el flujo de finanzas desde imagen (no
  /// pasa por la cámara inteligente con OCR).
  Future<void> _escanearRecibo() async {
    final origen = await showModalBottomSheet<ImageSource>(
      context: context,
      backgroundColor: MatixColors.card,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 12),
            ListTile(
              leading: Icon(
                Icons.photo_camera_outlined,
                color: MatixColors.accent,
              ),
              title: const Text('Tomar foto del recibo'),
              onTap: () => Navigator.pop(ctx, ImageSource.camera),
            ),
            ListTile(
              leading: Icon(
                Icons.photo_library_outlined,
                color: MatixColors.accent,
              ),
              title: const Text('Elegir de la galería'),
              onTap: () => Navigator.pop(ctx, ImageSource.gallery),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (origen == null) return;

    final XFile? foto;
    try {
      foto = await ImagePicker().pickImage(
        source: origen,
        imageQuality: 70,
        maxWidth: 1280,
        maxHeight: 1280,
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
              content: Text('No pude abrir la cámara ni la galería. '
                  'Revisa los permisos de Matix en Ajustes del teléfono.')),
        );
      }
      return;
    }
    if (foto == null || !mounted) return;

    final bytes = await File(foto.path).readAsBytes();
    if (bytes.length > 4 * 1024 * 1024) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('La foto es muy pesada (máx 4 MB).')),
        );
      }
      return;
    }
    final dataUrl = 'data:image/jpeg;base64,${base64Encode(bytes)}';

    // Disparamos el turno (el provider del chat es global) con la instrucción
    // de finanzas, y abrimos la pestaña de Matix para ver la clasificación y
    // confirmar.
    ref
        .read(chatMatixProvider.notifier)
        .enviar(
          'Te paso la foto de un recibo. Léelo y dime qué gasto registrarías '
          '(monto y categoría); espera mi confirmación antes de guardarlo.',
          imagenesDataUrl: [dataUrl],
          imagenPaths: [foto.path],
        );
    if (!mounted) return;
    // Volvemos a la cáscara y abrimos la pestaña de Matix.
    Navigator.of(context).popUntil((r) => r.isFirst);
    ref.read(objetivoNavegacionProvider.notifier).state = SeccionMatix.matix;
  }

  @override
  Widget build(BuildContext context) {
    final movimientosAsync = ref.watch(movimientosListProvider);
    final arbol = ref.watch(arbolCategoriasProvider);
    final cuentas = ref.watch(cuentasFinProvider).valueOrNull ?? const [];
    final nombreCuenta = {for (final c in cuentas) c.id: c.nombre};

    return Scaffold(
      appBar: AppBar(
        title: const Text('Finanzas'),
        actions: [
          // Lectura con IA (foto al chat del cerebro): solo con cerebro.
          // Sin cerebro, el botón "Leer recibo o Yape" lee en el teléfono.
          if (MatixConfig.cerebroActivo)
            IconButton(
              tooltip: 'Escanear recibo con Matix',
              icon: const Icon(Icons.receipt_long_outlined),
              onPressed: _escanearRecibo,
            ),
          IconButton(
            tooltip: 'Buscar',
            icon: const Icon(Icons.search),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) =>
                    MovimientosFiltradosScreen(rango: RangoFiltro.tresMeses),
              ),
            ),
          ),
          IconButton(
            tooltip: 'Dashboard',
            icon: const Icon(Icons.insights_outlined),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => const DashboardFinanzasScreen(),
              ),
            ),
          ),
          PopupMenuButton<Widget Function()>(
            tooltip: 'Más',
            onSelected: (crear) => Navigator.of(
              context,
            ).push(MaterialPageRoute(builder: (_) => crear())),
            itemBuilder: (_) => [
              PopupMenuItem(
                value: () => const ProgramadosScreen(),
                child: const ListTile(
                  leading: Icon(Icons.event_repeat),
                  title: Text('Pagos por hacer'),
                ),
              ),
              PopupMenuItem(
                value: () => const MetasScreen(),
                child: const ListTile(
                  leading: Icon(Icons.flag_outlined),
                  title: Text('Metas de compra'),
                ),
              ),
              PopupMenuItem(
                value: () => const PresupuestosScreen(),
                child: const ListTile(
                  leading: Icon(Icons.donut_large),
                  title: Text('Presupuestos'),
                ),
              ),
              PopupMenuItem(
                value: () => const DeudasScreen(),
                child: const ListTile(
                  leading: Icon(Icons.handshake_outlined),
                  title: Text('Deudas'),
                ),
              ),
              PopupMenuItem(
                value: () => const CuentasScreen(),
                child: const ListTile(
                  leading: Icon(Icons.account_balance_wallet_outlined),
                  title: Text('Cuentas'),
                ),
              ),
              PopupMenuItem(
                value: () => const CategoriasFinanzasScreen(),
                child: const ListTile(
                  leading: Icon(Icons.category_outlined),
                  title: Text('Categorías'),
                ),
              ),
            ],
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        backgroundColor: MatixColors.accent,
        foregroundColor: Colors.white,
        tooltip: 'Anotar gasto',
        // Dos toques: monto + categoría sugerida. "Más detalles" abre el
        // editor completo (ingreso, transferencia, otra fecha).
        onPressed: () =>
            abrirGastoRapido(context, masDetalles: () => _abrirEditor()),
        child: const Icon(Icons.add),
      ),
      body: movimientosAsync.when(
        loading: () => const Esqueleto(),
        error: (_, _) => EstadoError(
          texto: 'No pude cargar tus movimientos. Revisa tu internet.',
          onReintentar: () => ref.invalidate(movimientosListProvider),
        ),
        data: (todos) {
          final delMes = movimientosDeMes(todos, _mes.year, _mes.month);
          final resumen = resumenDeMes(todos, _mes.year, _mes.month);
          return RefreshIndicator(
            color: MatixColors.accent,
            onRefresh: () async {
              ref.invalidate(movimientosListProvider);
              ref.invalidate(cuentasFinProvider);
              ref.invalidate(categoriasFinProvider);
              ref.invalidate(programadosProvider);
              ref.invalidate(presupuestosProvider);
              ref.invalidate(topeMesProvider);
              ref.invalidate(metasCompraProvider);
              ref.invalidate(deudasProvider);
            },
            child: ListView(
              padding: const EdgeInsets.fromLTRB(
                MatixSpacing.xl,
                MatixSpacing.l,
                MatixSpacing.xl,
                96,
              ),
              children: [
                // Lo primero: cuánto llevas este mes contra tu tope.
                const ResumenTopeMesCard(),
                const SizedBox(height: MatixSpacing.l),
                const CapturaRapidaFinanzas(),
                if (!kIsWeb) ...[
                  const SizedBox(height: MatixSpacing.m),
                  OutlinedButton.icon(
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => const CapturaCamaraScreen(),
                      ),
                    ),
                    icon: const Icon(Icons.document_scanner_outlined),
                    label: const Text('Leer recibo o Yape'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: MatixColors.green,
                      side: BorderSide(color: MatixColors.hairline),
                      padding: const EdgeInsets.symmetric(vertical: 12),
                    ),
                  ),
                ],
                const SizedBox(height: MatixSpacing.l),
                const PagosSemanaCard(),
                const SizedBox(height: MatixSpacing.s),
                const MetasResumenCard(),
                const SizedBox(height: MatixSpacing.l),
                const PorPagarCard(),
                _SelectorMes(
                  mes: _mes,
                  onAnterior: () => _cambiarMes(-1),
                  onSiguiente: () => _cambiarMes(1),
                ),
                const SizedBox(height: MatixSpacing.l),
                _ResumenCard(resumen: resumen),
                if (_mes.year == ahoraLima().year &&
                    _mes.month == ahoraLima().month) ...[
                  const SizedBox(height: MatixSpacing.l),
                  // La tarjeta de saldo abre "Tu mes" (entró, salió, topes).
                  GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute(builder: (_) => const TuMesScreen()),
                    ),
                    child: const MedidoresMesCard(),
                  ),
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton(
                      onPressed: () => Navigator.of(context).push(
                        MaterialPageRoute(builder: (_) => const TuMesScreen()),
                      ),
                      child: const Text('Ver tu mes'),
                    ),
                  ),
                ],
                if (cuentas.any((c) => !c.archivada)) ...[
                  const SizedBox(height: MatixSpacing.l),
                  _CuentasCard(
                    cuentas: cuentas.where((c) => !c.archivada).toList(),
                    saldos: ref.watch(saldosCuentasProvider),
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute(builder: (_) => const CuentasScreen()),
                    ),
                  ),
                ],
                const SizedBox(height: MatixSpacing.l),
                const PresupuestosCard(),
                const SizedBox(height: MatixSpacing.l),
                if (delMes.isEmpty)
                  const _VacioMes()
                else
                  for (final m in delMes)
                    MovimientoTile(
                      movimiento: m,
                      titulo: etiquetaCategoria(m, arbol),
                      icono: arbol.porId(m.categoriaId)?.icono,
                      cuenta: m.tipo.esTransferencia
                          ? '${nombreCuenta[m.cuentaId] ?? '?'} → '
                                '${nombreCuenta[m.cuentaDestinoId] ?? '?'}'
                          : nombreCuenta[m.cuentaId],
                      onTap: () => _abrirEditor(id: m.id),
                    ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _SelectorMes extends StatelessWidget {
  const _SelectorMes({
    required this.mes,
    required this.onAnterior,
    required this.onSiguiente,
  });
  final DateTime mes;
  final VoidCallback onAnterior;
  final VoidCallback onSiguiente;

  @override
  Widget build(BuildContext context) {
    final etiqueta = DateFormat.yMMMM('es').format(mes);
    return Row(
      children: [
        IconButton(
          icon: Icon(Icons.chevron_left, color: MatixColors.text),
          onPressed: onAnterior,
          tooltip: 'Mes anterior',
        ),
        Expanded(
          child: Text(
            // Capitaliza el mes ("mayo de 2026" → "Mayo de 2026").
            etiqueta.isEmpty
                ? etiqueta
                : etiqueta[0].toUpperCase() + etiqueta.substring(1),
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: MatixColors.text,
            ),
          ),
        ),
        IconButton(
          icon: Icon(Icons.chevron_right, color: MatixColors.text),
          onPressed: onSiguiente,
          tooltip: 'Mes siguiente',
        ),
      ],
    );
  }
}

class _ResumenCard extends StatelessWidget {
  const _ResumenCard({required this.resumen});
  final ResumenFinanzas resumen;

  @override
  Widget build(BuildContext context) {
    final balance = resumen.balance;
    final colorBalance = balance >= 0 ? MatixColors.green : MatixColors.red;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(MatixSpacing.xl2),
      decoration: BoxDecoration(
        color: MatixColors.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: MatixColors.hairline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'BALANCE DEL MES',
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              letterSpacing: 1.0,
              color: MatixColors.muted,
            ),
          ),
          const SizedBox(height: MatixSpacing.m),
          Text(
            montoSoles(balance),
            style: TextStyle(
              fontSize: 30,
              fontWeight: FontWeight.w800,
              color: colorBalance,
              letterSpacing: -0.5,
            ),
          ),
          const SizedBox(height: MatixSpacing.xl),
          Row(
            children: [
              Expanded(
                child: _TotalMini(
                  etiqueta: 'Ingresos',
                  monto: resumen.ingresos,
                  color: MatixColors.green,
                  icono: Icons.north_east,
                ),
              ),
              const SizedBox(width: MatixSpacing.l),
              Expanded(
                child: _TotalMini(
                  etiqueta: 'Gastos',
                  monto: resumen.gastos,
                  color: MatixColors.red,
                  icono: Icons.south_west,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _TotalMini extends StatelessWidget {
  const _TotalMini({
    required this.etiqueta,
    required this.monto,
    required this.color,
    required this.icono,
  });
  final String etiqueta;
  final double monto;
  final Color color;
  final IconData icono;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(icono, size: 14, color: color),
            const SizedBox(width: MatixSpacing.s),
            Text(
              etiqueta,
              style: TextStyle(fontSize: 12, color: MatixColors.muted),
            ),
          ],
        ),
        const SizedBox(height: MatixSpacing.xs),
        Text(
          montoSoles(monto),
          style: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w700,
            color: color,
          ),
        ),
      ],
    );
  }
}

class MovimientoTile extends StatelessWidget {
  const MovimientoTile({
    super.key,
    required this.movimiento,
    required this.titulo,
    this.icono,
    this.cuenta,
    required this.onTap,
  });
  final Movimiento movimiento;
  final String titulo;
  final String? icono;
  final String? cuenta;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final esIngreso = movimiento.tipo.esIngreso;
    final esTransf = movimiento.tipo.esTransferencia;
    final color = esTransf
        ? MatixColors.muted
        : esIngreso
        ? MatixColors.green
        : MatixColors.red;
    final detalle = [
      DateFormat("d MMM", 'es').format(movimiento.fecha),
      if (cuenta != null && cuenta!.isNotEmpty) cuenta!,
      if (movimiento.nota.trim().isNotEmpty) movimiento.nota.trim(),
      for (final e in movimiento.etiquetas) '#$e',
    ].join(' · ');
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: MatixSpacing.xs),
      child: Material(
        color: MatixColors.card,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(MatixSpacing.lg),
            child: Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(
                    esTransf
                        ? Icons.swap_horiz
                        : icono != null
                        ? iconoCategoria(icono)
                        : esIngreso
                        ? Icons.north_east
                        : Icons.south_west,
                    size: 18,
                    color: color,
                  ),
                ),
                const SizedBox(width: MatixSpacing.l),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        titulo,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: MatixColors.text,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        detalle,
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
                const SizedBox(width: MatixSpacing.l),
                Text(
                  esTransf
                      ? montoSoles(movimiento.monto)
                      : montoConSigno(movimiento.monto, esIngreso: esIngreso),
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: color,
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

class _VacioMes extends StatelessWidget {
  const _VacioMes();
  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(MatixSpacing.xl3),
      decoration: BoxDecoration(
        color: MatixColors.card,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: MatixColors.hairline),
      ),
      child: Column(
        children: [
          Icon(
            Icons.account_balance_wallet_outlined,
            color: MatixColors.muted,
            size: 28,
          ),
          SizedBox(height: MatixSpacing.l),
          Text(
            'No hay movimientos este mes.\nToca + para registrar un ingreso o un gasto.',
            textAlign: TextAlign.center,
            style: TextStyle(color: MatixColors.muted, height: 1.4),
          ),
        ],
      ),
    );
  }
}

/// Saldo de cada cuenta y el total, como el medidor de balance de Wallet.
class _CuentasCard extends StatelessWidget {
  const _CuentasCard({
    required this.cuentas,
    required this.saldos,
    required this.onTap,
  });
  final List<Cuenta> cuentas;
  final Map<String, double> saldos;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final total = cuentas.fold<double>(0, (t, c) => t + (saldos[c.id] ?? 0));
    final faltan = cuentas.any((c) => faltaSaldo(c, saldos[c.id] ?? 0));
    return Material(
      color: MatixColors.card,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(MatixSpacing.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text(
                    'Tus cuentas',
                    style: TextStyle(fontSize: 12, color: MatixColors.muted),
                  ),
                  const Spacer(),
                  Text(
                    '${total < 0 ? '− ' : ''}${montoSoles(total)}',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: total < 0 && !faltan
                          ? MatixColors.red
                          : MatixColors.text,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: MatixSpacing.m),
              for (final c in cuentas)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 3),
                  child: Row(
                    children: [
                      Icon(
                        iconoCuenta(c.tipo),
                        size: 16,
                        color: MatixColors.muted,
                      ),
                      const SizedBox(width: MatixSpacing.m),
                      Expanded(
                        child: Text(
                          c.nombre,
                          style: TextStyle(
                            fontSize: 13,
                            color: MatixColors.text,
                          ),
                        ),
                      ),
                      if (faltaSaldo(c, saldos[c.id] ?? 0))
                        Text(
                          'Poner saldo',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: MatixColors.accent,
                          ),
                        )
                      else
                        Text(
                          '${(saldos[c.id] ?? 0) < 0 ? '− ' : ''}'
                          '${montoSoles(saldos[c.id] ?? 0)}',
                          style: TextStyle(
                            fontSize: 13,
                            color: (saldos[c.id] ?? 0) < 0
                                ? MatixColors.red
                                : MatixColors.text,
                          ),
                        ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
