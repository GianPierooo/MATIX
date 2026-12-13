import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/comandos/fechas_es.dart';
import '../../../core/notificaciones_service.dart';
import '../../../theme/matix_colors.dart';
import '../../../widgets/pantalla_scroll.dart';
import '../application/recordatorios_nutricion.dart';
import '../domain/meta_peso.dart';
import '../domain/motivo_error.dart';
import '../domain/peso.dart';
import '../domain/perfil.dart';
import '../providers/nutricion_providers.dart';
import 'peso_screen.dart';
import 'widgets_nutricion.dart';

/// Perfil y metas de Nutrición. Los datos se guardan solo en Supabase
/// (tabla `nutri_perfil`), nunca en el repo.
class PerfilNutricionScreen extends ConsumerWidget {
  const PerfilNutricionScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final perfilAsync = ref.watch(perfilNutricionProvider);
    return perfilAsync.when(
      loading: () => Scaffold(
        appBar: AppBar(title: const Text('Perfil y metas')),
        body: Center(
          child: CircularProgressIndicator(color: MatixColors.accent),
        ),
      ),
      error: (e, _) => Scaffold(
        appBar: AppBar(title: const Text('Perfil y metas')),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'No pude cargar tu perfil. ${motivoError(e)}',
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 12),
                FilledButton(
                  onPressed: () => ref.invalidate(perfilNutricionProvider),
                  child: const Text('Reintentar'),
                ),
              ],
            ),
          ),
        ),
      ),
      data: (p) => _Formulario(inicial: p),
    );
  }
}

class _Formulario extends ConsumerStatefulWidget {
  const _Formulario({required this.inicial});
  final PerfilNutricion inicial;

  @override
  ConsumerState<_Formulario> createState() => _FormularioState();
}

class _FormularioState extends ConsumerState<_Formulario> {
  late String? _sexo = widget.inicial.sexo;
  late DateTime? _nacimiento = widget.inicial.nacimiento;
  late Actividad _actividad = widget.inicial.actividad;
  late Objetivo _objetivo = widget.inicial.objetivo;
  late final _talla = TextEditingController(
    text: widget.inicial.tallaCm?.toStringAsFixed(0) ?? '',
  );
  late final _ajuste = TextEditingController(
    text: '${widget.inicial.ajusteKcal}',
  );
  late final _protKg = TextEditingController(
    text: widget.inicial.proteinaGKg.toString(),
  );
  late final _vaso = TextEditingController(text: '${widget.inicial.vasoMl}');
  late final _ritmo = TextEditingController(
    text: widget.inicial.ritmoKgSemana.toString().replaceAll('.', ','),
  );
  late bool _recComidas = widget.inicial.recordatorioComidas;
  late bool _recAgua = widget.inicial.recordatorioAgua;
  late final _kcalManual = TextEditingController(
    text: widget.inicial.metaKcalManual?.toString() ?? '',
  );
  late final _protManual = TextEditingController(
    text: widget.inicial.metaProteinaManual?.toString() ?? '',
  );
  late final _aguaManual = TextEditingController(
    text: widget.inicial.metaAguaMlManual?.toString() ?? '',
  );
  late final _pesoMeta = TextEditingController(
    text:
        widget.inicial.pesoMetaKg?.toStringAsFixed(1).replaceAll('.', ',') ??
        '',
  );
  late DateTime? _fechaMeta = widget.inicial.fechaMeta;
  late final _verduras = TextEditingController(
    text: widget.inicial.metaVerduras?.toString() ?? '',
  );
  bool _guardando = false;

  @override
  void dispose() {
    for (final c in [
      _pesoMeta,
      _verduras,
      _talla,
      _ajuste,
      _protKg,
      _vaso,
      _ritmo,
      _kcalManual,
      _protManual,
      _aguaManual,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  double? _d(TextEditingController c) =>
      double.tryParse(c.text.trim().replaceAll(',', '.'));
  int? _i(TextEditingController c) => _d(c)?.round();

  PerfilNutricion _armar() => PerfilNutricion(
    sexo: _sexo,
    nacimiento: _nacimiento,
    tallaCm: _d(_talla),
    actividad: _actividad,
    objetivo: _objetivo,
    ajusteKcal: _i(_ajuste) ?? _objetivo.ajustePorDefecto,
    proteinaGKg: _d(_protKg) ?? 1.8,
    grasaPct: widget.inicial.grasaPct,
    metaKcalManual: _i(_kcalManual),
    metaProteinaManual: _i(_protManual),
    metaAguaMlManual: _i(_aguaManual),
    vasoMl: _i(_vaso) ?? 250,
    ritmoKgSemana: _d(_ritmo) ?? 0.25,
    ajusteRevisadoEn: widget.inicial.ajusteRevisadoEn,
    recordatorioComidas: _recComidas,
    recordatorioAgua: _recAgua,
    pesoMetaKg: _d(_pesoMeta),
    fechaMeta: _fechaMeta,
    metaVerduras: _i(_verduras),
  );

  String? _validar(PerfilNutricion p) {
    final t = p.tallaCm;
    if (t != null && (t <= 100 || t >= 250)) {
      return 'La talla va en cm (100 a 250).';
    }
    if (p.ajusteKcal < -1000 || p.ajusteKcal > 1000) {
      return 'El ajuste va entre -1000 y +1000 kcal.';
    }
    if (p.proteinaGKg < 0.8 || p.proteinaGKg > 3) {
      return 'La proteína va entre 0,8 y 3 g por kilo.';
    }
    if (p.ritmoKgSemana < 0 || p.ritmoKgSemana > 1) {
      return 'El ritmo va entre 0 y 1 kg por semana.';
    }
    if (p.vasoMl < 100 || p.vasoMl > 1000) {
      return 'El vaso va entre 100 y 1000 ml.';
    }
    final k = p.metaKcalManual;
    if (k != null && (k < 1000 || k > 6000)) {
      return 'La meta de kcal va entre 1000 y 6000.';
    }
    final pr = p.metaProteinaManual;
    if (pr != null && (pr < 30 || pr > 400)) {
      return 'La meta de proteína va entre 30 y 400 g.';
    }
    final pm = p.pesoMetaKg;
    if (pm != null && (pm < 25 || pm > 300)) {
      return 'El peso meta va entre 25 y 300 kg.';
    }
    final v = p.metaVerduras;
    if (v != null && (v < 1 || v > 10)) {
      return 'Las verduras van entre 1 y 10 porciones al día.';
    }
    final a = p.metaAguaMlManual;
    if (a != null && (a < 500 || a > 6000)) {
      return 'La meta de agua va entre 500 y 6000 ml.';
    }
    return null;
  }

  Future<void> _guardar() async {
    final p = _armar();
    final error = _validar(p);
    if (error != null) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(error)));
      return;
    }
    setState(() => _guardando = true);
    try {
      await ref.read(nutricionRepoProvider).guardarPerfil(p);
      ref.invalidate(perfilNutricionProvider);
      final notis = ref.read(notificacionesServiceProvider);
      if (p.recordatorioComidas || p.recordatorioAgua) {
        await notis.pedirPermisos();
      }
      await aplicarRecordatoriosNutricion(notis, p);
      if (!mounted) return;
      Navigator.of(context).pop();
    } catch (e) {
      if (!mounted) return;
      setState(() => _guardando = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('No pude guardar. ${motivoError(e)}')),
      );
    }
  }

  Future<void> _elegirNacimiento() async {
    final hoy = ahoraLima();
    final f = await showDatePicker(
      context: context,
      initialDate: _nacimiento ?? DateTime(hoy.year - 25),
      firstDate: DateTime(hoy.year - 100),
      lastDate: DateTime(hoy.year - 10),
    );
    if (f != null) setState(() => _nacimiento = f);
  }

  Future<void> _elegirFechaMeta() async {
    final hoy = ahoraLima();
    final f = await showDatePicker(
      context: context,
      initialDate: _fechaMeta ?? DateTime(hoy.year, hoy.month + 3, hoy.day),
      firstDate: DateTime(hoy.year, hoy.month, hoy.day + 7),
      lastDate: DateTime(hoy.year + 5),
    );
    if (f != null) {
      setState(() => _fechaMeta = DateTime.utc(f.year, f.month, f.day));
    }
  }

  /// Pasa el plan al formulario (objetivo, ritmo, ajuste y proteína). Quita
  /// la meta de kcal a mano, que si no taparía el cálculo.
  void _usarPlan(PlanMetaPeso plan) {
    setState(() {
      _objetivo = plan.objetivo;
      _ritmo.text = plan.ritmoKgSemana.toString().replaceAll('.', ',');
      _ajuste.text = '${plan.ajusteKcal}';
      _protKg.text = plan.proteinaGKg.toString();
      _kcalManual.text = '';
    });
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Listo, ajusté tu objetivo y tu ritmo. Toca Guardar.'),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final pesos = ref.watch(pesosProvider).valueOrNull ?? const [];
    final peso = pesos.isEmpty ? null : pesos.first.kg;
    final perfil = _armar();
    final metas = calcularMetas(perfil, pesoKg: peso, hoy: ahoraLima());
    final tendencia = pesos.isEmpty ? null : tendenciaPeso(pesos).last.kg;
    final pesoMeta = perfil.pesoMetaKg;
    final plan = tendencia == null || pesoMeta == null
        ? null
        : planMetaPeso(
            pesoActual: tendencia,
            pesoMeta: pesoMeta,
            fechaMeta: _fechaMeta,
            hoy: ahoraLima(),
            mantenimiento: metas.mantenimiento,
            sexo: _sexo,
          );

    return PantallaScroll(
      appBar: AppBar(
        title: const Text('Perfil y metas'),
        actions: [
          TextButton(
            onPressed: _guardando ? null : _guardar,
            child: const Text('Guardar'),
          ),
        ],
      ),
      children: [
        TarjetaNutri(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                metas.calculada ? 'Tu meta diaria' : 'Meta de referencia',
                style: TextStyle(fontSize: 12, color: MatixColors.muted),
              ),
              const SizedBox(height: 4),
              Text(
                '${metas.kcal} kcal · ${metas.proteina} g proteína',
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                ),
              ),
              Text(
                'Carbos ${metas.carbos} g · grasa ${metas.grasa} g · '
                'agua ${metas.aguaMl} ml',
                style: TextStyle(fontSize: 12, color: MatixColors.muted),
              ),
              if (metas.mantenimiento != null)
                Text(
                  'Tu mantenimiento: ${metas.mantenimiento} kcal',
                  style: TextStyle(fontSize: 12, color: MatixColors.muted),
                ),
              if (peso == null) ...[
                const SizedBox(height: 8),
                TextButton.icon(
                  onPressed: () => registrarPeso(context, ref),
                  icon: const Icon(Icons.monitor_weight_outlined),
                  label: const Text('Registra tu peso para calcularla'),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 20),
        const _Titulo('Tu meta de peso'),
        Row(
          children: [
            Expanded(
              child: TextField(
                key: const Key('peso-meta'),
                controller: _pesoMeta,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: const InputDecoration(
                  labelText: 'Quiero llegar a',
                  suffixText: 'kg',
                ),
                onChanged: (_) => setState(() {}),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: ListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Para el'),
                subtitle: Text(
                  _fechaMeta == null ? 'Sin fecha' : fechaCorta(_fechaMeta!),
                ),
                trailing: _fechaMeta == null
                    ? const Icon(Icons.edit_calendar_outlined)
                    : IconButton(
                        tooltip: 'Quitar fecha',
                        icon: const Icon(Icons.close),
                        onPressed: () => setState(() => _fechaMeta = null),
                      ),
                onTap: _elegirFechaMeta,
              ),
            ),
          ],
        ),
        if (pesoMeta != null && tendencia == null)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              'Registra tu peso y te digo a qué ritmo ir.',
              style: TextStyle(fontSize: 12, color: MatixColors.muted),
            ),
          ),
        if (plan != null) ...[
          const SizedBox(height: 8),
          TarjetaNutri(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(plan.texto, style: const TextStyle(height: 1.35)),
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerRight,
                  child: FilledButton.tonal(
                    onPressed: () => _usarPlan(plan),
                    child: const Text('Usar este plan'),
                  ),
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 20),
        const _Titulo('Tus datos'),
        SegmentedButton<String>(
          segments: const [
            ButtonSegment(value: 'hombre', label: Text('Hombre')),
            ButtonSegment(value: 'mujer', label: Text('Mujer')),
          ],
          emptySelectionAllowed: true,
          selected: {?_sexo},
          onSelectionChanged: (s) =>
              setState(() => _sexo = s.isEmpty ? null : s.first),
        ),
        const SizedBox(height: 8),
        ListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Fecha de nacimiento'),
          subtitle: Text(
            _nacimiento == null
                ? 'Sin poner'
                : DateFormat("d 'de' MMMM yyyy", 'es').format(_nacimiento!),
          ),
          trailing: const Icon(Icons.edit_calendar_outlined),
          onTap: _elegirNacimiento,
        ),
        TextField(
          controller: _talla,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(
            labelText: 'Talla',
            suffixText: 'cm',
          ),
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 20),
        const _Titulo('Actividad'),
        RadioGroup<Actividad>(
          groupValue: _actividad,
          onChanged: (v) => setState(() => _actividad = v!),
          child: Column(
            children: [
              for (final a in Actividad.values)
                RadioListTile<Actividad>(
                  contentPadding: EdgeInsets.zero,
                  value: a,
                  title: Text(a.etiqueta),
                  subtitle: Text(
                    a.detalle,
                    style: TextStyle(color: MatixColors.muted),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        const _Titulo('Objetivo'),
        SegmentedButton<Objetivo>(
          segments: [
            for (final o in Objetivo.values)
              ButtonSegment(value: o, label: Text(o.etiqueta)),
          ],
          selected: {_objetivo},
          onSelectionChanged: (s) => setState(() {
            _objetivo = s.first;
            _ajuste.text = '${_objetivo.ajustePorDefecto}';
          }),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _ajuste,
                keyboardType: const TextInputType.numberWithOptions(
                  signed: true,
                ),
                decoration: const InputDecoration(
                  labelText: 'Ajuste sobre mantenimiento',
                  suffixText: 'kcal',
                ),
                onChanged: (_) => setState(() {}),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: TextField(
                controller: _protKg,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: const InputDecoration(
                  labelText: 'Proteína',
                  suffixText: 'g/kg',
                ),
                onChanged: (_) => setState(() {}),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _ritmo,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: const InputDecoration(
            labelText: 'Ritmo por semana (para el ajuste semanal)',
            suffixText: 'kg',
            helperText:
                'Lo calcula tu meta de peso; para ganar músculo, 0,25 a 0,5 kg.',
          ),
        ),
        const SizedBox(height: 20),
        const _Titulo('Recordatorios'),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Comidas'),
          subtitle: const Text('8:30, 13:30 y 20:30'),
          value: _recComidas,
          onChanged: (v) => setState(() => _recComidas = v),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Agua'),
          subtitle: const Text('10, 12, 15, 17 y 19 h'),
          value: _recAgua,
          onChanged: (v) => setState(() => _recAgua = v),
        ),
        const SizedBox(height: 20),
        const _Titulo('Agua'),
        TextField(
          controller: _vaso,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(
            labelText: 'Tamaño de tu vaso',
            suffixText: 'ml',
          ),
        ),
        const SizedBox(height: 20),
        const _Titulo('Verduras (opcional)'),
        TextField(
          controller: _verduras,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(
            labelText: 'Porciones de verduras al día',
            helperText: 'Déjalo vacío si no quieres seguirlo. Recomendado: 3.',
          ),
        ),
        const SizedBox(height: 20),
        const _Titulo('Metas a mano (opcional)'),
        Text(
          'Si pones algo aquí, gana sobre lo calculado. Déjalo vacío para usar '
          'el cálculo.',
          style: TextStyle(fontSize: 12, color: MatixColors.muted),
        ),
        TextField(
          controller: _kcalManual,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(
            labelText: 'kcal',
            suffixText: 'kcal',
          ),
          onChanged: (_) => setState(() {}),
        ),
        TextField(
          controller: _protManual,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(
            labelText: 'Proteína',
            suffixText: 'g',
          ),
          onChanged: (_) => setState(() {}),
        ),
        TextField(
          controller: _aguaManual,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(
            labelText: 'Agua',
            suffixText: 'ml',
          ),
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 24),
        FilledButton(
          onPressed: _guardando ? null : _guardar,
          child: Text(_guardando ? 'Guardando...' : 'Guardar'),
        ),
      ],
    );
  }
}

class _Titulo extends StatelessWidget {
  const _Titulo(this.texto);
  final String texto;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Text(
      texto.toUpperCase(),
      style: TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w700,
        color: MatixColors.muted,
        letterSpacing: 0.8,
      ),
    ),
  );
}
