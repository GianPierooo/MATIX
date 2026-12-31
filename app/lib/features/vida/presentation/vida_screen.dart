import 'package:matix/core/formatos.dart';
import '../../semana/presentation/tu_semana_screen.dart';
import '../../../widgets/estados.dart' show Esqueleto;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/areas_visibles.dart';
import '../../../core/comandos/fechas_es.dart';
import '../../../theme/area_colors.dart';
import '../../../theme/matix_colors.dart';
import '../../../theme/matix_spacing.dart';
import '../../apuntes/presentation/apuntes_list_screen.dart';
import '../../apuntes/providers/apuntes_providers.dart';
import '../../finanzas/providers/plata_providers.dart'
    show disponibleHoyProvider;
import '../../finanzas/domain/medidores_finanzas.dart';
import '../../finanzas/domain/pagos.dart' show resumenPagosSemana;
import '../../finanzas/presentation/finanzas_screen.dart';
import '../../finanzas/presentation/formato_finanzas.dart';
import '../../finanzas/providers/movimientos_providers.dart';
import '../../nutricion/domain/perfil.dart';
import '../../nutricion/providers/nutricion_providers.dart';
import '../../proyectos/providers/proyectos_providers.dart';
import '../../idiomas/presentation/tarjeta_ingles.dart';
import '../../metas/presentation/tarjetas_metas.dart';
import '../domain/resumen_vida.dart';
import '../../../core/universidad_activa.dart';
import '../../../screens/universidad_screen.dart';
import '../../universidad/providers/universidad_providers.dart';
import '../../../widgets/refresco_matix.dart';
import '../../../core/movimiento.dart';
import '../../../widgets/animados.dart';
import '../../../widgets/tarjeta_matix.dart';
import '../../cuerpo/presentation/cuerpo_screen.dart';
import '../../ejercicio/providers/ejercicio_providers.dart';
import '../../sueno/providers/sueno_providers.dart';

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
                  'Todo a un toque',
                  style: TextStyle(fontSize: 14, color: MatixColors.muted),
                ),
                const SizedBox(height: 16),
                // Tarjetas grandes (Revision_Apartados §6): Plata, Cuerpo,
                // Metas, Inglés y Apuntes. Proyectos y Habilidades viven
                // dentro de Metas.
                if (ver(AreaMatix.finanzas)) ...[
                  const Aparecer(child: _TarjetaFinanzas()),
                  const SizedBox(height: 12),
                ],
                const Aparecer(orden: 1, child: _TarjetaCuerpo()),
                const SizedBox(height: 12),
                const Aparecer(orden: 2, child: TarjetaMetasVida()),
                const SizedBox(height: 12),
                const Aparecer(orden: 3, child: TarjetaInglesVida()),
                const SizedBox(height: 12),
                // Apuntes y Tu semana, lado a lado.
                Aparecer(
                  orden: 4,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (ver(AreaMatix.apuntes)) ...[
                        const Expanded(child: _TarjetaApuntes()),
                        const SizedBox(width: 12),
                      ],
                      const Expanded(child: _TarjetaSemana()),
                    ],
                  ),
                ),
                if (ref.watch(universidadActivaProvider))
                  const _TarjetaUniversidad(),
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
  const _Cabecera(this.area, this.titulo);
  final AreaMatix area;
  final String titulo;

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
      ],
    );
  }
}

Widget _cargando() => const Padding(
  padding: EdgeInsets.only(top: 10),
  child: Esqueleto(filas: 2, alto: 28, dentro: true),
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
    final saldos = ref.watch(saldosSolesProvider);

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
            // Bloque 1 de Plata: lo que puedes gastar hoy hasta tu cobro.
            if (ref.watch(disponibleHoyProvider) case final d?)
              Text(
                d.porDia < 0
                    ? 'Hoy ya te pasaste por ${montoSoles(-d.porDia)}'
                    : 'Hoy puedes gastar ${montoSoles(d.porDia)}',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: d.porDia < 0 ? MatixColors.red : MatixColors.green,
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
          const _Cabecera(AreaMatix.finanzas, 'Plata'),
          const SizedBox(height: 10),
          cuerpo,
        ],
      ),
    );
  }

  static String _signo(double v) => v < 0 ? '-${montoSoles(v)}' : montoSoles(v);
}

/// Cuerpo (boceto fila 7): tres anillos que se llenan, Entreno, Comida y
/// Sueño. Abre la carcasa con sus pestañas.
class _TarjetaCuerpo extends ConsumerWidget {
  const _TarjetaCuerpo();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hoy = hoyLima();
    final comida = ref.watch(resumenDiaProvider(hoy)).valueOrNull;
    final metas =
        ref.watch(metasDeHoyProvider).valueOrNull ?? MetasNutricion.porDefecto;
    final entreno = ref.watch(entrenoDeHoyProvider).valueOrNull;
    final propuesta = entreno?.sinPlan == true && !entreno!.hecho
        ? ref.watch(propuestaHoyProvider).valueOrNull?.propuesta
        : null;
    final noches = ref.watch(nochesSuenoProvider).valueOrNull;
    final p = ahoraLima();
    final anoche = DateTime.utc(
      p.year,
      p.month,
      p.day,
    ).subtract(const Duration(days: 1));
    final dormido = noches
        ?.where((n) => n.noche == anoche)
        .firstOrNull
        ?.dormido;

    final kcalFrac = comida == null || metas.kcal <= 0
        ? 0.0
        : comida.total.kcal / metas.kcal;
    final String entrenoTxt;
    final double entrenoFrac;
    if (entreno == null) {
      (entrenoTxt, entrenoFrac) = ('...', 0);
    } else if (entreno.hecho) {
      (entrenoTxt, entrenoFrac) = ('1/1', 1);
    } else if (entreno.toca) {
      (entrenoTxt, entrenoFrac) = ('0/1', 0);
    } else if (propuesta != null && !propuesta.descanso) {
      (entrenoTxt, entrenoFrac) = ('${propuesta.minutos}\nmin', 0);
    } else {
      (entrenoTxt, entrenoFrac) = ('Libre', 1);
    }
    // "7 h\n20 min" (antes "7:20", que parecía una hora).
    final suenoTxt = dormido == null
        ? '--'
        : duracionMatix(dormido).replaceFirst(' h ', ' h\n');
    final suenoFrac = dormido == null ? 0.0 : dormido.inMinutes / (8 * 60);

    return TarjetaVida(
      area: AreaMatix.nutricion,
      onTap: () => _abrir(context, const CuerpoScreen()),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const _Cabecera(AreaMatix.nutricion, 'Cuerpo'),
          const SizedBox(height: 14),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              _AnilloVida(
                valor: entrenoFrac,
                color: colorEntreno,
                centro: entrenoTxt,
                pie: 'Entreno',
              ),
              _AnilloVida(
                valor: kcalFrac,
                color: AreaMatix.nutricion.fg,
                centro: comida == null ? '...' : '${(kcalFrac * 100).round()}%',
                pie: 'Comida',
              ),
              _AnilloVida(
                valor: suenoFrac,
                color: colorSueno,
                centro: suenoTxt,
                pie: 'Sueño',
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _AnilloVida extends StatelessWidget {
  const _AnilloVida({
    required this.valor,
    required this.color,
    required this.centro,
    required this.pie,
  });
  final double valor;
  final Color color;
  final String centro;
  final String pie;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      AnilloAnimado(
        valor: valor.clamp(0.0, 1.0),
        color: color,
        size: 62,
        grosor: 7,
        child: Padding(
          padding: const EdgeInsets.all(9),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              centro,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13,
                height: 1.1,
                fontWeight: FontWeight.w700,
                color: MatixColors.text,
              ),
            ),
          ),
        ),
      ),
      const SizedBox(height: 6),
      Text(pie, style: TextStyle(fontSize: 12, color: MatixColors.muted)),
    ],
  );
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

/// Tu semana (el repaso del domingo), chica junto a Apuntes.
class _TarjetaSemana extends StatelessWidget {
  const _TarjetaSemana();

  @override
  Widget build(BuildContext context) => _TarjetaChica(
    area: AreaMatix.matix,
    titulo: 'Tu semana',
    linea: 'Repaso del domingo',
    onTap: () => _abrir(context, const TuSemanaScreen()),
  );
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
