import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/comandos/fechas_es.dart';
import '../../metas/domain/resumen_meta.dart';
import '../domain/alimento.dart';
import '../domain/habito.dart';
import '../domain/meta_peso.dart';
import '../domain/metas_dia.dart';
import '../domain/perfil.dart';
import '../domain/peso.dart';
import '../domain/registro.dart';
import '../domain/resumen_dia.dart';
import '../presentation/nutricion_screen.dart';
import '../presentation/peso_screen.dart';
import '../providers/nutricion_providers.dart';

/// Las metas de Nutrición para "Mis metas" (Vida) y "Tus metas" (Hoy), en el
/// formato común `ResumenMeta` de METAS: la meta de peso, las metas del día y
/// cada hábito.

/// Meta de peso. null si no pusiste peso meta o aún no te pesas.
ResumenMeta? resumenMetaPeso({
  required PerfilNutricion perfil,
  required List<RegistroPeso> pesos,
  required DateTime hoy,
  WidgetBuilder? abrir,
}) {
  final meta = perfil.pesoMetaKg;
  if (meta == null || pesos.isEmpty) return null;
  final tendencia = tendenciaPeso(pesos);
  final actual = tendencia.last.kg;
  final inicio = tendencia.first.kg;
  final falta = (meta - actual).abs();
  final total = (meta - inicio).abs();
  final cumplida = falta < 0.5;
  final progreso = cumplida
      ? 1.0
      : total < 0.5
      ? 0.0
      : (1 - falta / total).clamp(0.0, 1.0);
  final ritmo = ritmoSemanal(pesos);
  final llegada = llegadaAlRitmoActual(
    pesoActual: actual,
    pesoMeta: meta,
    ritmoKgSemana: ritmo,
    hoy: hoy,
  );
  final fecha = perfil.fechaMeta;
  final EstadoAvanceMeta estado;
  if (cumplida) {
    estado = EstadoAvanceMeta.cumplida;
  } else if (fecha == null) {
    estado = llegada == null && ritmo != null
        ? EstadoAvanceMeta.atrasada
        : EstadoAvanceMeta.sinRitmo;
  } else if (soloDia(hoy).isAfter(fecha)) {
    estado = EstadoAvanceMeta.enRiesgo;
  } else if (ritmo == null) {
    estado = EstadoAvanceMeta.enCamino; // aún sin una semana de pesos
  } else if (llegada == null) {
    estado = EstadoAvanceMeta.enRiesgo;
  } else if (!llegada.isAfter(fecha)) {
    estado = EstadoAvanceMeta.enCamino;
  } else if (llegada.difference(fecha).inDays <= 14) {
    estado = EstadoAvanceMeta.atrasada;
  } else {
    estado = EstadoAvanceMeta.enRiesgo;
  }
  final kg = _kg(meta);
  final detalle = cumplida
      ? 'Llegaste a $kg kg. Ahora toca mantener.'
      : 'Vas en ${_kg(actual)} kg; te faltan ${_kg(falta)} kg.'
            '${llegada == null ? '' : ' A tu ritmo llegas hacia el ${fechaCorta(llegada)}.'}';
  return ResumenMeta(
    id: 'peso',
    titulo: fecha == null
        ? 'Llegar a $kg kg'
        : 'Llegar a $kg kg el ${fechaCorta(fecha)}',
    area: AreaMeta.nutricion,
    progreso: progreso,
    estado: estado,
    detalle: detalle,
    siguientePaso: tocaPesarse(pesos, hoy) ? 'Pésate hoy en ayunas.' : null,
    abrir: abrir,
  );
}

/// Las metas del día (kcal en rango, proteína, agua y verduras).
ResumenMeta resumenMetasDelDia({
  required ResumenDia dia,
  required MetasNutricion metas,
  required Map<String, Alimento> catalogo,
  required int? metaVerduras,
  required DateTime ahoraLimaPared,
  int racha = 0,
  WidgetBuilder? abrir,
}) {
  final c = cumplimientoDia(dia, metas, catalogo, metaVerduras: metaVerduras);
  final t = dia.total;
  double f(double v, num m) => m <= 0 ? 0 : (v / m).clamp(0.0, 1.0);
  final partes = [
    f(t.kcal, metas.kcal),
    f(t.proteina, metas.proteina),
    f(dia.aguaMl.toDouble(), metas.aguaMl),
    if (metaVerduras != null)
      f(verdurasDelDia(dia.registros, catalogo).toDouble(), metaVerduras),
  ];
  final progreso = partes.reduce((a, b) => a + b) / partes.length;
  final hora = ahoraLimaPared.hour;
  final estado = c.todo
      ? EstadoAvanceMeta.cumplida
      : hora >= 20
      ? EstadoAvanceMeta.atrasada
      : EstadoAvanceMeta.enCamino;
  final faltaProt = (metas.proteina - t.proteina).round();
  final faltaVasos = metas.aguaMl - dia.aguaMl;
  final String? siguiente;
  if (dia.registros.isEmpty) {
    siguiente = 'Registra tu primera comida del día.';
  } else if (faltaProt >= 15) {
    siguiente = 'Te faltan $faltaProt g de proteína.';
  } else if (faltaVasos > 0) {
    siguiente = 'Toma agua: te faltan ${faltaVasos.round()} ml.';
  } else {
    siguiente = null;
  }
  return ResumenMeta(
    id: 'dia',
    titulo: 'Metas de hoy',
    area: AreaMeta.nutricion,
    progreso: progreso,
    estado: estado,
    detalle:
        'Llevas ${t.kcal.round()} de ${metas.kcal} kcal y '
        '${t.proteina.round()} de ${metas.proteina} g de proteína'
        '${racha >= 2 ? '; $racha días seguidos cumpliendo' : ''}.',
    siguientePaso: c.todo ? null : siguiente,
    abrir: abrir,
  );
}

/// Un hábito de nutrición.
ResumenMeta resumenHabito({
  required HabitoNutri h,
  required List<CheckHabito> checks,
  required DateTime hoy,
  required DateTime ahoraLimaPared,
  WidgetBuilder? abrir,
}) {
  final aplica = h.dias.aplica(hoy);
  final veces = vecesDe(h, checks, hoy);
  final racha = rachaHabito(h, checks, hoy);
  final listo = veces >= h.vecesDia;
  final EstadoAvanceMeta estado;
  if (!aplica) {
    estado = EstadoAvanceMeta.sinRitmo;
  } else if (listo) {
    estado = EstadoAvanceMeta.cumplida;
  } else if (ahoraLimaPared.hour >= 20) {
    estado = EstadoAvanceMeta.atrasada;
  } else {
    estado = EstadoAvanceMeta.enCamino;
  }
  final hoyTxt = !aplica
      ? 'Hoy no toca (${h.dias.etiqueta.toLowerCase()})'
      : h.vecesDia > 1
      ? 'Hoy $veces de ${h.vecesDia}'
      : (listo ? 'Hoy cumplido' : 'Hoy pendiente');
  return ResumenMeta(
    id: 'habito:${h.id}',
    titulo: h.nombre,
    area: AreaMeta.nutricion,
    progreso: aplica ? (veces / h.vecesDia).clamp(0.0, 1.0) : 0,
    estado: estado,
    detalle: '$hoyTxt${racha >= 2 ? '; $racha días seguidos' : ''}.',
    siguientePaso: aplica && !listo ? 'Márcalo en Nutrición.' : null,
    abrir: abrir,
  );
}

/// Todas las metas de Nutrición para Mis metas. Lanza si algo no carga (Mis
/// metas lo avisa y muestra las demás).
final resumenMetasDeNutricionProvider = FutureProvider<List<ResumenMeta>>((
  ref,
) async {
  final hoy = hoyLima();
  final perfil = await ref.watch(perfilNutricionProvider.future);
  final pesos = await ref.watch(pesosProvider.future);
  final metas = await ref.watch(metasDeHoyProvider.future);
  final base = await ref.watch(metasNutricionProvider.future);
  final dia = await ref.watch(resumenDiaProvider(hoy).future);
  final cat = await ref.watch(catalogoPorIdProvider.future);
  final historial = await ref.watch(historialNutricionProvider.future);
  final habitos = await ref.watch(habitosNutriProvider.future);
  final checks = await ref.watch(checksHabitosProvider(hoy).future);
  final pared = ahoraLima();
  Widget nutricion(BuildContext _) => const NutricionScreen();
  return [
    ?resumenMetaPeso(
      perfil: perfil,
      pesos: pesos,
      hoy: hoy,
      abrir: (_) => const PesoScreen(),
    ),
    resumenMetasDelDia(
      dia: dia,
      metas: metas,
      catalogo: cat,
      metaVerduras: perfil.metaVerduras,
      ahoraLimaPared: pared,
      racha: rachaNutricion(historial, base, hoy),
      abrir: nutricion,
    ),
    for (final h in habitos)
      resumenHabito(
        h: h,
        checks: checks,
        hoy: hoy,
        ahoraLimaPared: pared,
        abrir: nutricion,
      ),
  ];
});

String _kg(double v) => v.toStringAsFixed(1).replaceAll('.', ',');
