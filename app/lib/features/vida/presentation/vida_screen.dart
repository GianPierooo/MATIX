import '../../semana/presentation/tu_semana_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/areas_visibles.dart';
import '../../../core/comandos/fechas_es.dart';
import '../../../theme/area_colors.dart';
import '../../../theme/matix_colors.dart';
import '../../../theme/matix_spacing.dart';
import '../../apuntes/presentation/apuntes_list_screen.dart';
import '../../apuntes/providers/apuntes_providers.dart';
import '../../finanzas/domain/medidores_finanzas.dart';
import '../../finanzas/domain/pagos.dart' show resumenPagosSemana;
import '../../finanzas/presentation/finanzas_screen.dart';
import '../../finanzas/presentation/formato_finanzas.dart';
import '../../finanzas/providers/movimientos_providers.dart';
import '../../nutricion/domain/perfil.dart';
import '../../nutricion/presentation/nutricion_screen.dart';
import '../../nutricion/providers/nutricion_providers.dart';
import '../../proyectos/presentation/proyectos_list_screen.dart';
import '../../proyectos/providers/proyectos_providers.dart';
import '../../metas/presentation/tarjetas_metas.dart';
import '../domain/resumen_vida.dart';
import '../../../core/universidad_activa.dart';
import '../../../screens/universidad_screen.dart';
import '../../universidad/providers/universidad_providers.dart';
import '../../../widgets/refresco_matix.dart';
import '../../../core/movimiento.dart';
import '../../../widgets/animados.dart';
import '../../../widgets/tarjeta_matix.dart';

/// Vida: ¿cómo voy en cada área? Una tarjeta por área con su número clave;
/// tocarla abre la pantalla propia del área.
class VidaScreen extends ConsumerWidget {
  const VidaScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ocultas = ref.watch(areasOcultasProvider);
    bool ver(AreaMatix a) => areaVisible(ocultas, a);
    return Scaffold(
      body: FondoMatix(
        color: MatixColors.teal,
        child: SafeArea(
          bottom: false,
          child: RefrescoMatix(
            onRefresh: () async {
              ref.invalidate(movimientosListProvider);
              ref.invalidate(cuentasFinProvider);
              ref.invalidate(programadosProvider);
              ref.invalidate(proyectosListProvider);
              ref.invalidate(apuntesListProvider);
              ref.invalidate(resumenDiaProvider(hoyLima()));
            },
            child: ListView(
              padding: EdgeInsets.fromLTRB(
                20,
                20,
                20,
                MatixLayout.scrollBottom(context),
              ),
              children: [
                Text(
                  'Vida',
                  style: TextStyle(
                    fontSize: 26,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.5,
                    color: MatixColors.text,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'Cómo vas en cada área',
                  style: TextStyle(fontSize: 14, color: MatixColors.muted),
                ),
                const SizedBox(height: 16),
                const Aparecer(child: TarjetaMetasVida()),
                const SizedBox(height: 12),
                if (ver(AreaMatix.finanzas)) ...[
                  const Aparecer(orden: 1, child: _TarjetaFinanzas()),
                  const SizedBox(height: 12),
                ],
                if (ver(AreaMatix.nutricion)) ...[
                  const Aparecer(orden: 2, child: _TarjetaNutricion()),
                  const SizedBox(height: 12),
                ],
                if (ver(AreaMatix.proyectos) || ver(AreaMatix.apuntes))
                  Aparecer(
                    orden: 3,
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (ver(AreaMatix.proyectos))
                          const Expanded(child: _TarjetaProyectos()),
                        if (ver(AreaMatix.proyectos) && ver(AreaMatix.apuntes))
                          const SizedBox(width: 12),
                        if (ver(AreaMatix.apuntes))
                          const Expanded(child: _TarjetaApuntes()),
                      ],
                    ),
                  ),
                if (ver(AreaMatix.proyectos)) const _FilaSkills(),
                if (ref.watch(universidadActivaProvider))
                  const _TarjetaUniversidad(),
                const _FilaSemana(),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Abre [pantalla] creciendo desde la tarjeta tocada.
void _abrir(BuildContext context, Widget pantalla) =>
    Navigator.of(context).push(rutaDesdeTarjeta<void>(context, pantalla));

/// Tarjeta de Vida: la [TarjetaMatix] común, teñida con su área.
class TarjetaVida extends StatelessWidget {
  const TarjetaVida({
    super.key,
    required this.onTap,
    required this.child,
    this.area,
  });
  final VoidCallback onTap;
  final Widget child;
  final AreaMatix? area;

  @override
  Widget build(BuildContext context) =>
      TarjetaMatix(onTap: onTap, area: area, child: child);
}

class _Cabecera extends StatelessWidget {
  const _Cabecera(this.area, this.titulo, {this.extra});
  final AreaMatix area;
  final String titulo;
  final String? extra;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        IconoArea(area),
        const SizedBox(width: 10),
        Flexible(
          child: Text(
            titulo,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: MatixColors.text,
            ),
          ),
        ),
        if (extra != null) ...[
          const Spacer(),
          Text(
            extra!,
            style: TextStyle(fontSize: 13, color: MatixColors.muted),
          ),
        ],
      ],
    );
  }
}

Widget _cargando() => Padding(
  padding: const EdgeInsets.symmetric(vertical: 10),
  child: LinearProgressIndicator(
    minHeight: 3,
    color: MatixColors.accent,
    backgroundColor: MatixColors.hairline,
  ),
);

Widget _errorTexto(String t) => Padding(
  padding: const EdgeInsets.only(top: 10),
  child: Text(t, style: TextStyle(fontSize: 13, color: MatixColors.muted)),
);

class _TarjetaFinanzas extends ConsumerWidget {
  const _TarjetaFinanzas();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cuentasAsync = ref.watch(cuentasFinProvider);
    final movs = ref.watch(movimientosListProvider);
    final prog = ref.watch(programadosProvider).valueOrNull ?? const [];
    final saldos = ref.watch(saldosCuentasProvider);

    Widget cuerpo;
    if (cuentasAsync.isLoading || movs.isLoading) {
      cuerpo = _cargando();
    } else if (cuentasAsync.hasError || movs.hasError) {
      cuerpo = _errorTexto(
        'No pude cargar tus finanzas. Desliza para reintentar.',
      );
    } else {
      final p = proyeccionMes(movs.value!, prog, ahoraLima());
      final r = resumenFinanzasVida(cuentasAsync.value!, saldos, p);
      // Plata (Revision_Apartados §2): saldo total y lo que pagas esta
      // semana; sin cuentas invita al asistente de 3 pasos.
      final semana = resumenPagosSemana(
        ref.watch(pagosPrevistosProvider),
        ahoraLima(),
      );
      final pagas = semana.estaSemana + semana.atrasado;
      final nCuentas = cuentasAsync.value!.where((c) => !c.archivada).length;
      if (!r.hayCuentas) {
        cuerpo = _errorTexto(
          'Arma tu Plata en 3 pasos: tus cuentas, tu día de pago y tus '
          'pagos fijos.',
        );
      } else {
        cuerpo = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (pagas > 0)
              Text(
                'Esta semana pagas ${montoSoles(pagas)}',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: semana.nAtrasados > 0
                      ? MatixColors.red
                      : MatixColors.amber,
                ),
              ),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: ContadorAnimado(
                valor: r.tienes,
                formato: (v) => _signo(v.toDouble()),
                style: TextStyle(
                  fontSize: 28,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.5,
                  color: MatixColors.text,
                ),
              ),
            ),
            Text(
              r.sinSaldo
                  ? 'Pon el saldo de tus cuentas para ver lo real'
                  : 'En $nCuentas ${nCuentas == 1 ? 'cuenta' : 'cuentas'}'
                        ' · cierras el mes con ${_signo(r.cierras)}',
              style: TextStyle(
                fontSize: 12.5,
                color: r.sinSaldo
                    ? AreaMatix.finanzas.fg
                    : r.cierras < 0
                    ? MatixColors.amber
                    : MatixColors.muted,
              ),
            ),
          ],
        );
      }
    }
    return TarjetaVida(
      area: AreaMatix.finanzas,
      onTap: () => _abrir(context, const FinanzasScreen()),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const _Cabecera(AreaMatix.finanzas, 'Finanzas'),
          const SizedBox(height: 10),
          cuerpo,
        ],
      ),
    );
  }

  static String _signo(double v) => v < 0 ? '-${montoSoles(v)}' : montoSoles(v);
}

class _TarjetaNutricion extends ConsumerWidget {
  const _TarjetaNutricion();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hoy = hoyLima();
    final resumen = ref.watch(resumenDiaProvider(hoy));
    final metas =
        ref.watch(metasNutricionProvider).valueOrNull ??
        MetasNutricion.porDefecto;
    final vasoMl =
        ref.watch(perfilNutricionProvider).valueOrNull?.vasoMl ?? 250;

    String? extra;
    Widget cuerpo;
    if (resumen.isLoading && !resumen.hasValue) {
      cuerpo = _cargando();
    } else if (resumen.hasError) {
      cuerpo = _errorTexto('No pude cargar tu día. Desliza para reintentar.');
    } else {
      final r = resumen.value!;
      final kcal = r.total.kcal.round();
      final meta = metas.kcal.round();
      final vasos = vasoMl <= 0 ? 0 : (r.aguaMl / vasoMl).floor();
      final metaVasos = vasoMl <= 0 ? 0 : (metas.aguaMl / vasoMl).round();
      extra = '$vasos de $metaVasos vasos';
      final frac = meta <= 0 ? 0.0 : (kcal / meta).clamp(0.0, 1.0);
      cuerpo = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(
                '$kcal',
                style: TextStyle(
                  fontSize: 28,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.5,
                  color: MatixColors.text,
                ),
              ),
              const Spacer(),
              Text(
                'de $meta kcal',
                style: TextStyle(fontSize: 14, color: MatixColors.muted),
              ),
            ],
          ),
          const SizedBox(height: 8),
          BarraAnimada(
            valor: frac,
            alto: 8,
            color: AreaMatix.nutricion.fg,
            fondo: AreaMatix.nutricion.bg,
          ),
        ],
      );
    }
    return TarjetaVida(
      area: AreaMatix.nutricion,
      onTap: () => _abrir(context, const NutricionScreen()),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _Cabecera(AreaMatix.nutricion, 'Nutrición', extra: extra),
          const SizedBox(height: 10),
          cuerpo,
        ],
      ),
    );
  }
}

class _TarjetaChica extends StatelessWidget {
  const _TarjetaChica({
    required this.area,
    required this.titulo,
    required this.linea,
    required this.onTap,
  });
  final AreaMatix area;
  final String titulo;
  final String linea;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return TarjetaVida(
      onTap: onTap,
      child: SizedBox(
        height: 116,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            IconoArea(area),
            const SizedBox(height: 10),
            Text(
              titulo,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: MatixColors.text,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              linea,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 13,
                height: 1.35,
                color: MatixColors.muted,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TarjetaProyectos extends ConsumerWidget {
  const _TarjetaProyectos();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final a = ref.watch(proyectosListProvider);
    final linea = a.when(
      loading: () => 'Cargando…',
      error: (_, _) => 'No pude cargarlos',
      data: (l) => resumenProyectosVida(l).linea,
    );
    return _TarjetaChica(
      area: AreaMatix.proyectos,
      titulo: 'Proyectos',
      linea: linea,
      onTap: () => _abrir(context, const ProyectosListScreen()),
    );
  }
}

class _TarjetaApuntes extends ConsumerWidget {
  const _TarjetaApuntes();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final a = ref.watch(apuntesListProvider);
    final linea = a.when(
      loading: () => 'Cargando…',
      error: (_, _) => 'No pude cargarlos',
      data: (l) => resumenApuntesVida(l).linea,
    );
    return _TarjetaChica(
      area: AreaMatix.apuntes,
      titulo: 'Apuntes',
      linea: linea,
      onTap: () => _abrir(context, const ApuntesListScreen()),
    );
  }
}

/// Abre Tu semana (el repaso del domingo).
class _FilaSemana extends StatelessWidget {
  const _FilaSemana();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: TarjetaVida(
        area: AreaMatix.matix,
        onTap: () => _abrir(context, const TuSemanaScreen()),
        child: Row(
          children: [
            Icon(Icons.insights_outlined, color: AreaMatix.matix.fg),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                'Tu semana',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: MatixColors.text,
                ),
              ),
            ),
            Icon(Icons.chevron_right, color: MatixColors.muted),
          ],
        ),
      ),
    );
  }
}

class _FilaSkills extends ConsumerWidget {
  const _FilaSkills();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = ref.watch(proyectosListProvider).valueOrNull;
    if (l == null) return const SizedBox.shrink();
    final skills = resumenProyectosVida(l).skills;
    if (skills.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: TarjetaVida(
        onTap: () => _abrir(context, const ProyectosListScreen()),
        child: Row(
          children: [
            Expanded(
              child: Text(
                'Habilidades: ${skills.join(', ')}',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: MatixColors.text,
                ),
              ),
            ),
            Icon(Icons.chevron_right, color: MatixColors.muted),
          ],
        ),
      ),
    );
  }
}

class _TarjetaUniversidad extends ConsumerWidget {
  const _TarjetaUniversidad();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cursos = ref.watch(cursosListProvider);
    final n = cursos.valueOrNull?.length;
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: TarjetaVida(
        area: AreaMatix.universidad,
        onTap: () => _abrir(context, const UniversidadScreen()),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const _Cabecera(AreaMatix.universidad, 'Universidad'),
            const SizedBox(height: 8),
            Text(
              n != null
                  ? (n == 1 ? '1 curso' : '$n cursos')
                  : (cursos.hasError
                        ? 'No pude cargar tus cursos'
                        : 'Cargando…'),
              style: TextStyle(fontSize: 13, color: MatixColors.muted),
            ),
          ],
        ),
      ),
    );
  }
}
