import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/movimiento.dart' show MovMatix, Tacto, duracionMov;
import '../../../theme/matix_colors.dart';
import '../../../widgets/animados.dart';
import '../../../widgets/estados.dart';
import '../application/plata_prefs.dart';
import '../domain/asistente_plata.dart';
import '../domain/captura_rapida.dart' show montoDeCampo;
import '../domain/catalogo_finanzas.dart';
import '../domain/medidores_finanzas.dart' show faltaSaldo;
import '../domain/movimiento.dart';
import '../domain/planificacion.dart';
import '../providers/movimientos_providers.dart';
import 'captura_rapida_finanzas.dart' show hoyLima;
import 'formato_finanzas.dart';

/// Abre el asistente de primer uso de Plata.
Future<void> abrirAsistentePlata(BuildContext context) => Navigator.of(context)
    .push(MaterialPageRoute(builder: (_) => const AsistentePlataScreen()));

/// Asistente de primer uso en 3 pasos que se pueden saltar: tus cuentas con
/// su saldo, el día que te pagan y tus pagos fijos. Cada paso guarda al
/// tocar «Siguiente»; «Saltar» pasa sin guardar.
class AsistentePlataScreen extends ConsumerStatefulWidget {
  const AsistentePlataScreen({super.key});

  @override
  ConsumerState<AsistentePlataScreen> createState() => _AsistentePlataState();
}

class _FilaCuenta {
  _FilaCuenta(this.nombre, this.tipo, {this.cuenta, String saldo = ''})
      : saldo = TextEditingController(text: saldo);
  final String nombre;
  final TipoCuenta tipo;
  final Cuenta? cuenta;
  final TextEditingController saldo;
}

class _FilaPagoFijo {
  _FilaPagoFijo(this.nombre, this.categoria);
  final String nombre;
  final String categoria;
  final monto = TextEditingController();
  int dia = 1;
}

class _AsistentePlataState extends ConsumerState<AsistentePlataScreen> {
  final _pagina = PageController();
  int _paso = 0;
  bool _guardando = false;
  String? _error;

  // Paso 1
  final _cuentas = <_FilaCuenta>[];
  bool _cuentasCargadas = false;
  // Paso 2
  ModoPago _modo = ModoPago.mensual;
  int? _diaPago;
  int? _diaPago2;
  final _sueldo = TextEditingController();
  // Paso 3
  final _pagos = <_FilaPagoFijo>[];

  @override
  void dispose() {
    _pagina.dispose();
    _sueldo.dispose();
    for (final c in _cuentas) {
      c.saldo.dispose();
    }
    for (final p in _pagos) {
      p.monto.dispose();
    }
    super.dispose();
  }

  void _cargarCuentas(List<Cuenta> existentes, Map<String, double> saldos) {
    if (_cuentasCargadas) return;
    _cuentasCargadas = true;
    for (final c in existentes.where((c) => !c.archivada)) {
      final s = saldos[c.id] ?? 0;
      _cuentas.add(_FilaCuenta(c.nombre, c.tipo,
          cuenta: c, saldo: faltaSaldo(c, s) ? '' : s.toStringAsFixed(2)));
    }
    final prefs = ref.read(prefsPlataProvider);
    _diaPago = prefs.diaPago;
    _diaPago2 = prefs.diaPago2;
    _modo = prefs.pagoIrregular
        ? ModoPago.irregular
        : prefs.diaPago2 != null
        ? ModoPago.quincena
        : ModoPago.mensual;
  }

  void _ir(int paso) {
    setState(() {
      _paso = paso;
      _error = null;
    });
    _pagina.animateToPage(paso,
        duration: duracionMov(context, MovMatix.media), curve: MovMatix.curva);
  }

  Future<void> _terminar() async {
    await ref.read(prefsPlataProvider.notifier).terminarAsistente();
    ref.invalidate(cuentasFinProvider);
    ref.invalidate(programadosProvider);
    if (!mounted) return;
    celebrar(context, texto: 'Listo, tu Plata ya está armada.');
    Navigator.of(context).pop();
  }

  Future<void> _guardarYSeguir() async {
    setState(() {
      _guardando = true;
      _error = null;
    });
    try {
      switch (_paso) {
        case 0:
          await _guardarCuentas();
        case 1:
          await _guardarDiaPago();
        case 2:
          await _guardarPagos();
      }
    } catch (e) {
      setState(() {
        _guardando = false;
        _error = e is _FaltaMonto ? e.texto : errorLegible(e);
      });
      return;
    }
    if (!mounted) return;
    setState(() => _guardando = false);
    Tacto.exito();
    if (_paso < 2) {
      _ir(_paso + 1);
    } else {
      await _terminar();
    }
  }

  Future<void> _guardarCuentas() async {
    final repo = ref.read(catalogoFinanzasRepoProvider);
    final saldos = ref.read(saldosCuentasProvider);
    for (final f in _cuentas) {
      final texto = f.saldo.text.trim();
      final deseado = texto.isEmpty ? null : (montoDeCampo(texto) ?? 0);
      final c = f.cuenta;
      if (c == null) {
        await repo.guardarCuenta(
            nombre: f.nombre, tipo: f.tipo, saldoInicial: deseado ?? 0);
      } else if (deseado != null) {
        final nuevo = saldoInicialPara(c, saldos[c.id] ?? 0, deseado);
        if (nuevo != c.saldoInicial) {
          await repo.guardarCuenta(
              id: c.id, nombre: c.nombre, tipo: c.tipo, saldoInicial: nuevo);
        }
      }
    }
    ref.invalidate(cuentasFinProvider);
  }

  /// Se guarda en la base (0122), no solo en el teléfono, con o sin monto.
  Future<void> _guardarDiaPago() async {
    final irregular = _modo == ModoPago.irregular;
    final dia = irregular ? null : _diaPago;
    final dia2 = _modo == ModoPago.quincena && dia != null ? _diaPago2 : null;
    if (!irregular && dia == null) return; // No lo dijo: se salta.
    await ref
        .read(prefsPlataProvider.notifier)
        .guardarPago((dia: dia, dia2: dia2, irregular: irregular));
    final monto = montoDeCampo(_sueldo.text);
    if (dia == null || monto == null) return;
    final arbol = ref.read(arbolCategoriasProvider);
    final hoy = hoyLima();
    // Por quincena, un ingreso fijo por cada día (lo que te pagan cada vez).
    for (final (i, d) in [dia, ?dia2].indexed) {
      await ref.read(planificacionRepoProvider).guardarProgramado(filaProgramado(
            nombre: dia2 == null ? 'Sueldo' : 'Sueldo (quincena ${i + 1})',
            tipo: TipoMovimiento.ingreso,
            monto: monto,
            proximaFecha: proximaFechaDelDia(d, hoy),
            categoriaId: arbol.buscar('Sueldo', TipoMovimiento.ingreso)?.id,
            avisarDiasAntes: 0,
          ));
    }
  }

  Future<void> _guardarPagos() async {
    // Un pago elegido sin monto no se descarta en silencio: se pide.
    final aviso = avisoPagosSinMonto([
      for (final p in _pagos)
        if (montoDeCampo(p.monto.text) == null) p.nombre,
    ]);
    if (aviso != null) throw _FaltaMonto(aviso);
    final arbol = ref.read(arbolCategoriasProvider);
    final repo = ref.read(planificacionRepoProvider);
    final hoy = hoyLima();
    for (final p in _pagos) {
      final monto = montoDeCampo(p.monto.text);
      if (monto == null) continue;
      final cat = arbol.buscar(p.categoria, TipoMovimiento.gasto) ??
          arbol.buscar('Otros', TipoMovimiento.gasto);
      await repo.guardarProgramado(filaProgramado(
        nombre: p.nombre,
        tipo: TipoMovimiento.gasto,
        monto: monto,
        proximaFecha: proximaFechaDelDia(p.dia, hoy),
        categoriaId: cat?.id,
      ));
    }
  }

  @override
  Widget build(BuildContext context) {
    final cuentasAsync = ref.watch(cuentasFinProvider);
    final saldos = ref.watch(saldosCuentasProvider);
    if (cuentasAsync.hasValue) _cargarCuentas(cuentasAsync.value!, saldos);
    const titulos = ['Tus cuentas', 'Tu día de pago', 'Tus pagos fijos'];
    return Scaffold(
      appBar: AppBar(
        // En dos líneas para que el título no se corte en pantallas chicas.
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Paso ${_paso + 1} de 3',
              style: TextStyle(fontSize: 12, color: MatixColors.muted),
            ),
            Text(titulos[_paso]),
          ],
        ),
        leading: _paso == 0
            ? const CloseButton()
            : BackButton(onPressed: () => _ir(_paso - 1)),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: BarraAnimada(valor: (_paso + 1) / 3, alto: 6),
          ),
          Expanded(
            child: PageView(
              controller: _pagina,
              physics: const NeverScrollableScrollPhysics(),
              children: [
                _pasoCuentas(cuentasAsync.isLoading && !_cuentasCargadas),
                _pasoDiaPago(),
                _pasoPagos(),
              ],
            ),
          ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Text(_error!, style: TextStyle(color: MatixColors.red)),
            ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
              child: Row(
                children: [
                  TextButton(
                    onPressed: _guardando
                        ? null
                        : () => _paso < 2 ? _ir(_paso + 1) : _terminar(),
                    child: const Text('Saltar'),
                  ),
                  const Spacer(),
                  FilledButton(
                    onPressed: _guardando ? null : _guardarYSeguir,
                    child: Text(_paso < 2 ? 'Siguiente' : 'Listo'),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _explica(String t) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Text(t, style: TextStyle(fontSize: 14, color: MatixColors.muted)),
      );

  Widget _campoMonto(TextEditingController c, {String? label, Key? key}) =>
      TextField(
        key: key,
        controller: c,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
        decoration: InputDecoration(
          prefixText: 'S/ ',
          labelText: label,
          isDense: true,
        ),
      );

  Widget _pasoCuentas(bool cargando) {
    if (cargando) return const Esqueleto(filas: 4);
    final elegidas = {for (final c in _cuentas) c.nombre.toLowerCase()};
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        _explica('¿Dónde tienes tu plata? Toca tus cuentas y pon cuánto hay '
            'hoy en cada una. Así Matix sabe cuánto tienes de verdad.'),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final (nombre, tipo) in cuentasSugeridas)
              if (!elegidas.contains(nombre.toLowerCase()))
                ActionChip(
                  avatar: const Icon(Icons.add, size: 18),
                  label: Text(nombre),
                  onPressed: () =>
                      setState(() => _cuentas.add(_FilaCuenta(nombre, tipo))),
                ),
            ActionChip(
              avatar: const Icon(Icons.edit_outlined, size: 18),
              label: const Text('Otra'),
              onPressed: _otraCuenta,
            ),
          ],
        ),
        const SizedBox(height: 16),
        for (final (i, f) in _cuentas.indexed)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Row(
              children: [
                Expanded(
                  flex: 3,
                  child: Text(f.nombre,
                      style: const TextStyle(
                          fontSize: 15, fontWeight: FontWeight.w600)),
                ),
                Expanded(
                  flex: 4,
                  child: _campoMonto(f.saldo,
                      label: 'Tienes hoy', key: Key('asistente-saldo-$i')),
                ),
                if (f.cuenta == null)
                  IconButton(
                    tooltip: 'Quitar',
                    icon: const Icon(Icons.close),
                    onPressed: () => setState(() => _cuentas.removeAt(i)),
                  )
                else
                  const SizedBox(width: 48),
              ],
            ),
          ),
      ],
    );
  }

  Future<void> _otraCuenta() async {
    final ctrl = TextEditingController();
    final nombre = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Otra cuenta'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          textCapitalization: TextCapitalization.words,
          decoration: const InputDecoration(hintText: 'Scotiabank, alcancía…'),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
              child: const Text('Agregar')),
        ],
      ),
    );
    ctrl.dispose();
    if (nombre == null || nombre.isEmpty) return;
    setState(() => _cuentas.add(_FilaCuenta(nombre, TipoCuenta.banco)));
  }

  Widget _pasoDiaPago() {
    final hoy = hoyLima();
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        _explica('¿Cuándo te pagan? Te digo cuánto falta y cuánto te tiene '
            'que durar la plata hasta entonces.'),
        SegmentedButton<ModoPago>(
          segments: const [
            ButtonSegment(value: ModoPago.mensual, label: Text('Al mes')),
            ButtonSegment(value: ModoPago.quincena, label: Text('Quincena')),
            ButtonSegment(value: ModoPago.irregular, label: Text('Irregular')),
          ],
          selected: {_modo},
          showSelectedIcon: false,
          onSelectionChanged: (s) => setState(() => _modo = s.first),
        ),
        const SizedBox(height: 16),
        if (_modo == ModoPago.irregular)
          Text(
            'Sin día fijo: calculo lo que puedes gastar hasta fin de mes y '
            'no te vuelvo a pedir el día.',
            style: TextStyle(fontSize: 14, color: MatixColors.muted),
          )
        else ...[
          if (_modo == ModoPago.quincena)
            _explica('Primer día de pago:'),
          _chipsDia(_diaPago, (d) => setState(() => _diaPago = d)),
          if (_modo == ModoPago.quincena && _diaPago != null) ...[
            const SizedBox(height: 12),
            _explica('Segundo día de pago:'),
            _chipsDia(_diaPago2, (d) => setState(() => _diaPago2 = d)),
          ],
          if (_diaPago != null) ...[
            const SizedBox(height: 12),
            Text(textoDiaPago(_diaPago!, hoy),
                style: TextStyle(color: MatixColors.accent, fontWeight: FontWeight.w600)),
            const SizedBox(height: 16),
            _campoMonto(
              _sueldo,
              label: _modo == ModoPago.quincena
                  ? '¿Cuánto te pagan cada quincena? (opcional)'
                  : '¿Cuánto te pagan? (opcional)',
            ),
            const SizedBox(height: 6),
            Text('Si lo pones, lo agrego como ingreso fijo.',
                style: TextStyle(fontSize: 12, color: MatixColors.muted)),
          ],
        ],
      ],
    );
  }

  Widget _chipsDia(int? elegido, ValueChanged<int?> alElegir) => Wrap(
        spacing: 6,
        runSpacing: 6,
        children: [
          for (var d = 1; d <= 31; d++)
            ChoiceChip(
              label: Text('$d'),
              selected: elegido == d,
              onSelected: (s) => alElegir(s ? d : null),
            ),
        ],
      );

  Widget _pasoPagos() {
    final usados = {for (final p in _pagos) p.nombre.toLowerCase()};
    final lleno = _pagos.length >= maxPagosAsistente;
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        _explica('¿Qué pagas todos los meses? Elige hasta $maxPagosAsistente. '
            'Te aviso un día antes y los marcas pagados de un toque.'),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final (nombre, cat) in pagosSugeridos)
              if (!usados.contains(nombre.toLowerCase()))
                ActionChip(
                  avatar: const Icon(Icons.add, size: 18),
                  label: Text(nombre),
                  onPressed: lleno
                      ? null
                      : () => setState(() => _pagos.add(_FilaPagoFijo(nombre, cat))),
                ),
          ],
        ),
        const SizedBox(height: 16),
        for (final (i, p) in _pagos.indexed)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Row(
              children: [
                Expanded(
                  flex: 3,
                  child: Text(p.nombre,
                      style: const TextStyle(
                          fontSize: 15, fontWeight: FontWeight.w600)),
                ),
                Expanded(
                    flex: 3,
                    child: _campoMonto(p.monto, key: Key('asistente-pago-$i'))),
                const SizedBox(width: 8),
                DropdownButton<int>(
                  value: p.dia,
                  underline: const SizedBox.shrink(),
                  items: [
                    for (var d = 1; d <= 31; d++)
                      DropdownMenuItem(value: d, child: Text('día $d')),
                  ],
                  onChanged: (v) => setState(() => p.dia = v ?? p.dia),
                ),
                IconButton(
                  tooltip: 'Quitar',
                  icon: const Icon(Icons.close),
                  onPressed: () => setState(() => _pagos.removeAt(i).monto.dispose()),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

/// Un pago fijo elegido sin monto (se le dice al usuario, no se descarta).
class _FaltaMonto implements Exception {
  const _FaltaMonto(this.texto);
  final String texto;
}
