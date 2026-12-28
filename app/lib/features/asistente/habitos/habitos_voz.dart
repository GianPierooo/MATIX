/// Los hábitos diarios de Metas, para marcarlos y moverles la hora desde el
/// chat. Marca como lo hace la pantalla: un avance por día, "Lo mínimo" en la
/// nota. No anota qué tipo de práctica de inglés fue: eso no lo dijo.
library;

import '../../metas/data/metas_repository.dart';
import '../../metas/domain/meta.dart';
import 'habito_dicho.dart';

class HabitosVoz {
  HabitosVoz({required this.metas, required this.repo, this.alCambiar});
  final Future<List<MetaCompleta>> Function() metas;
  final MetasGeneralesRepository Function() repo;

  /// Lo que se ve en pantalla se vuelve a leer.
  final void Function()? alCambiar;

  List<MetaCompleta> _hay = const [];

  /// Los que tiene en marcha. Sin plan de inglés viene uno sin id: así se le
  /// puede decir que todavía no lo empieza.
  Future<List<HabitoSuyo>> listar() async {
    try {
      _hay = [
        for (final m in await metas())
          if (m.meta.tipo == TipoMeta.habito && m.meta.activa) m,
      ];
    } catch (_) {
      return const [];
    }
    final hs = [
      for (final m in _hay)
        HabitoSuyo(
          id: m.meta.id,
          titulo: m.meta.titulo,
          clave: m.meta.clave,
          minima: m.meta.versionMinima,
          avisoMinuto: m.meta.avisoMinuto,
        ),
    ];
    return [
      ...hs,
      if (!hs.any((h) => h.esIngles))
        HabitoSuyo(id: '', titulo: 'Inglés', clave: 'ingles'),
    ];
  }

  /// El avance de ese día, o null.
  String? avanceDe(HabitoSuyo h, DateTime dia) => _hay
      .where((m) => m.meta.id == h.id)
      .expand((m) => m.avances)
      .where((a) => soloDiaMeta(a.fecha) == soloDiaMeta(dia))
      .firstOrNull
      ?.id;

  Future<String> marcar(HabitoSuyo h, DateTime dia, {bool minimo = false}) async {
    final id = await repo().registrarAvance(
      h.id,
      dia: dia,
      nota: minimo ? 'Lo mínimo' : null,
    );
    alCambiar?.call();
    return id;
  }

  Future<void> quitar(String avance) async {
    await repo().borrarAvance(avance);
    alCambiar?.call();
  }

  Future<void> cambiarHora(HabitoSuyo h, int? minuto) async {
    await repo().actualizar(h.id, {'aviso_hora': horaDesdeMinuto(minuto)});
    alCambiar?.call();
  }
}
