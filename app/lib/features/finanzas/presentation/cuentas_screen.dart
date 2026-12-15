import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/movimiento.dart' show Aparecer, Tacto;

import '../../../theme/matix_colors.dart';
import '../../../theme/matix_spacing.dart';
import '../domain/catalogo_finanzas.dart';
import '../domain/medidores_finanzas.dart';
import '../domain/deudas.dart';
import '../domain/movimiento.dart';
import '../providers/movimientos_providers.dart';
import 'formato_finanzas.dart';
import 'iconos_finanzas.dart';
import '../domain/captura_rapida.dart' show saldoDeCampo;
import '../../../widgets/estados.dart';

/// Tus cuentas (efectivo, Yape, banco…) con su saldo. Al crear o editar una
/// cuenta escribes cuánto tiene HOY y Matix calcula el saldo inicial que
/// cuadra con los movimientos ya registrados.
class CuentasScreen extends ConsumerWidget {
  const CuentasScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cuentasAsync = ref.watch(cuentasFinProvider);
    final movimientos =
        ref.watch(movimientosListProvider).valueOrNull ?? const [];

    return Scaffold(
      appBar: AppBar(title: const Text('Cuentas')),
      floatingActionButton: FloatingActionButton(
        backgroundColor: MatixColors.accent,
        foregroundColor: Colors.white,
        tooltip: 'Nueva cuenta',
        onPressed: () => _editar(context, ref, null, movimientos),
        child: const Icon(Icons.add),
      ),
      body: cuentasAsync.when(
        loading: () => const Esqueleto(filas: 3),
        error: (_, _) => EstadoError(
          texto: 'No pude cargar tus cuentas. Revisa tu internet.',
          onReintentar: () => ref.invalidate(cuentasFinProvider),
        ),
        data: (cuentas) {
          if (cuentas.isEmpty) {
            return EstadoVacio(
              texto: 'Aún no tienes cuentas. Agrega dónde tienes tu plata: '
                  'Yape, tu banco, efectivo.',
              accion: 'Agregar una cuenta',
              onAccion: () => _editar(context, ref, null, movimientos),
            );
          }
          final saldos = sumarAjuste(saldosPorCuenta(cuentas, movimientos),
              ajusteSaldosPorDeudas(ref.watch(deudasProvider).valueOrNull ?? const []));
          final apartados = ref.watch(apartadoCuentasProvider);
          final activas = cuentas.where((c) => !c.archivada).toList();
          final archivadas = cuentas.where((c) => c.archivada).toList();
          return ListView(
            padding: const EdgeInsets.fromLTRB(
                MatixSpacing.xl, MatixSpacing.l, MatixSpacing.xl, 96),
            children: [
              for (final (i, c) in activas.indexed)
                Aparecer(
                  orden: i < 8 ? i : 8,
                  child: _CuentaTile(
                    cuenta: c,
                    saldo: saldos[c.id] ?? 0,
                    apartado: apartados[c.id] ?? 0,
                    onTap: () => _editar(context, ref, c, movimientos),
                    onArchivar: () => _archivar(context, ref, c, true),
                  ),
                ),
              if (archivadas.isNotEmpty) ...[
                const SizedBox(height: MatixSpacing.xl),
                Text('Archivadas',
                    style: TextStyle(fontSize: 12, color: MatixColors.muted)),
                for (final c in archivadas)
                  _CuentaTile(
                    cuenta: c,
                    saldo: saldos[c.id] ?? 0,
                    onTap: () => _editar(context, ref, c, movimientos),
                    onArchivar: () => _archivar(context, ref, c, false),
                  ),
              ],
            ],
          );
        },
      ),
    );
  }

  Future<void> _archivar(
      BuildContext context, WidgetRef ref, Cuenta c, bool archivar) async {
    try {
      await ref
          .read(catalogoFinanzasRepoProvider)
          .archivarCuenta(c.id, archivada: archivar);
      ref.invalidate(cuentasFinProvider);
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(errorLegible(e))));
      }
    }
  }

  Future<void> _editar(BuildContext context, WidgetRef ref, Cuenta? c,
      List<Movimiento> movimientos) async {
    // Sin movimientos ni deudas cargados el saldo de hoy saldría mal y el
    // saldo inicial calculado descuadraría la cuenta.
    if (c != null &&
        (!ref.read(movimientosListProvider).hasValue ||
            !ref.read(deudasProvider).hasValue)) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Aún no cargan tus movimientos. Revisa tu internet '
              'e inténtalo en un momento.')));
      ref.invalidate(movimientosListProvider);
      ref.invalidate(deudasProvider);
      return;
    }
    final resultado = await showDialog<_DatosCuenta>(
      context: context,
      builder: (_) => _DialogoCuenta(
        cuenta: c,
        saldoActual: c == null
            ? 0
            : (ref.read(saldosCuentasProvider)[c.id] ?? 0),
      ),
    );
    if (resultado == null) return;
    // saldo inicial = lo que tiene hoy − lo que movieron los movimientos.
    final movido = c == null
        ? 0.0
        : (ref.read(saldosCuentasProvider)[c.id] ?? 0) - c.saldoInicial;
    try {
      await ref.read(catalogoFinanzasRepoProvider).guardarCuenta(
            id: c?.id,
            nombre: resultado.nombre,
            tipo: resultado.tipo,
            saldoInicial: saldoInicialPara(resultado.saldoHoy, movido),
          );
      ref.invalidate(cuentasFinProvider);
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(errorLegible(e, accion: 'guardarla'))));
      }
    }
  }
}

/// Saldo inicial que hace que la cuenta muestre [saldoHoy], dado lo que ya
/// [movido] sus movimientos. Redondeado a céntimos.
double saldoInicialPara(double saldoHoy, double movido) =>
    ((saldoHoy - movido) * 100).roundToDouble() / 100;

class _CuentaTile extends StatelessWidget {
  const _CuentaTile({
    required this.cuenta,
    required this.saldo,
    required this.onTap,
    required this.onArchivar,
    this.apartado = 0,
  });
  final Cuenta cuenta;
  final double saldo;

  /// Reservado para metas de compra (sigue dentro del saldo).
  final double apartado;
  final VoidCallback onTap;
  final VoidCallback onArchivar;

  @override
  Widget build(BuildContext context) {
    return Card(
      color: MatixColors.card,
      child: ListTile(
        leading: Icon(iconoCuenta(cuenta.tipo), color: MatixColors.accent),
        title: Text(cuenta.nombre),
        subtitle: Text(
            apartado > 0
                ? '${cuenta.tipo.label} · ${montoSoles(apartado)} apartado, '
                    'libre ${montoSoles(saldo - apartado)}'
                : cuenta.tipo.label,
            style: TextStyle(fontSize: 12, color: MatixColors.muted)),
        onTap: () {
          Tacto.ligero();
          onTap();
        },
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (faltaSaldo(cuenta, saldo))
              Text(
                'Poner saldo',
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  color: MatixColors.accent,
                ),
              )
            else
              Text(
                '${saldo < 0 ? '− ' : ''}${montoSoles(saldo)}',
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  color: saldo < 0 ? MatixColors.red : MatixColors.text,
                ),
              ),
            IconButton(
              tooltip: cuenta.archivada ? 'Desarchivar' : 'Archivar',
              icon: Icon(cuenta.archivada
                  ? Icons.unarchive_outlined
                  : Icons.archive_outlined),
              onPressed: onArchivar,
            ),
          ],
        ),
      ),
    );
  }
}

class _DatosCuenta {
  const _DatosCuenta(this.nombre, this.tipo, this.saldoHoy);
  final String nombre;
  final TipoCuenta tipo;
  final double saldoHoy;
}

class _DialogoCuenta extends StatefulWidget {
  const _DialogoCuenta({this.cuenta, required this.saldoActual});
  final Cuenta? cuenta;
  final double saldoActual;

  @override
  State<_DialogoCuenta> createState() => _DialogoCuentaState();
}

class _DialogoCuentaState extends State<_DialogoCuenta> {
  late final _nombre = TextEditingController(text: widget.cuenta?.nombre);
  late final _saldo = TextEditingController(
      text: widget.cuenta == null ? '' : widget.saldoActual.toStringAsFixed(2));
  late TipoCuenta _tipo = widget.cuenta?.tipo ?? TipoCuenta.efectivo;
  String? _error;

  @override
  void dispose() {
    _nombre.dispose();
    _saldo.dispose();
    super.dispose();
  }

  void _aceptar() {
    final nombre = _nombre.text.trim();
    final saldo = saldoDeCampo(_saldo.text);
    if (nombre.isEmpty || saldo == null) {
      setState(() => _error = 'Pon un nombre y un saldo válido.');
      return;
    }
    Navigator.pop(context, _DatosCuenta(nombre, _tipo, saldo));
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: MatixColors.card,
      title: Text(widget.cuenta == null ? 'Nueva cuenta' : 'Editar cuenta'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: _nombre,
            autofocus: widget.cuenta == null,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(labelText: 'Nombre'),
          ),
          const SizedBox(height: MatixSpacing.l),
          DropdownButtonFormField<TipoCuenta>(
            initialValue: _tipo,
            decoration: const InputDecoration(labelText: 'Tipo'),
            items: [
              for (final t in TipoCuenta.values)
                DropdownMenuItem(value: t, child: Text(t.label)),
            ],
            onChanged: (t) => setState(() => _tipo = t ?? _tipo),
          ),
          const SizedBox(height: MatixSpacing.l),
          TextField(
            controller: _saldo,
            keyboardType: const TextInputType.numberWithOptions(
                decimal: true, signed: true),
            inputFormatters: [
              FilteringTextInputFormatter.allow(RegExp(r'[-0-9.,]')),
            ],
            decoration: const InputDecoration(
              labelText: '¿Cuánto tiene hoy?',
              prefixText: 'S/ ',
            ),
          ),
          if (_error != null) ...[
            const SizedBox(height: MatixSpacing.m),
            Text(_error!, style: TextStyle(color: MatixColors.red)),
          ],
        ],
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancelar')),
        TextButton(onPressed: _aceptar, child: const Text('Guardar')),
      ],
    );
  }
}
