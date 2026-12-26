import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/comandos/fechas_es.dart' show normFecha;
import '../../finanzas/domain/catalogo_finanzas.dart';
import '../../finanzas/domain/movimiento.dart';
import '../../tareas/providers/tareas_providers.dart';
import '../../universidad/providers/universidad_providers.dart';
import '../entender/entender_providers.dart';
import 'aprendizaje_providers.dart';
import 'palabras.dart';

/// iOS recomienda no pasar de cien; con menos, cada una pesa más.
const maxPalabrasParaOir = 80;

/// Sus palabras, de la más útil a la menos, sin repetir. Las que ya oyó mal
/// van primero; lo demás viene ordenado por uso.
List<String> ordenarParaOir(List<Iterable<String>> grupos) {
  final ya = <String>{}, out = <String>[];
  for (final g in grupos) {
    for (final crudo in g) {
      final s = crudo.replaceAll(RegExp(r'\s+'), ' ').trim();
      // Un monto o una frase larga no ayuda a oír un nombre.
      if (s.length < 3 || s.split(' ').length > 4 || RegExp(r'\d').hasMatch(s)) {
        continue;
      }
      if (ya.add(normFecha(s))) out.add(s);
      if (out.length == maxPalabrasParaOir) return out;
    }
  }
  return out;
}

/// Lo que el reconocedor debería esperar oír. Usa solo lo ya cargado: abrir
/// el micrófono no espera a la red.
final palabrasParaOirProvider = Provider<List<String> Function()>(
  (ref) => () {
    try {
      final d = ref.read(datosAreasYaProvider);
      final movs = [...d.movimientos]
        ..sort((a, b) => b.fecha.compareTo(a.fecha));
      return ordenarParaOir([
        [for (final p in palabrasDe(ref.read(aprendizajeRepoProvider))) p.es],
        [for (final x in d.deudas) x.persona],
        d.nombres,
        [for (final c in d.cuentas) c.nombre],
        [
          for (final c
              in ref.read(cursosListProvider).valueOrNull ?? const [])
            c.nombre,
        ],
        [for (final m in movs.take(60)) m.nota],
        [
          for (final t in ref.read(tareasProvider).valueOrNull ?? const [])
            if (!t.completada) t.titulo,
        ],
        [
          for (final t in const [TipoMovimiento.gasto, TipoMovimiento.ingreso])
            for (final c in d.arbol?.principales(t) ?? const <CategoriaFin>[])
              c.nombre,
        ],
      ]);
    } catch (_) {
      // Es una ayuda: sin ella se dicta igual.
      return const [];
    }
  },
);
