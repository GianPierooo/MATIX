import 'package:flutter_riverpod/flutter_riverpod.dart';


import '../data/planificador_prefs.dart';
import '../domain/disponibilidad.dart';

/// Preferencias locales del planificador (hoy solo guardan la
/// disponibilidad por día).
final planificadorPrefsProvider = Provider((_) => PlanificadorPrefs());

/// Estado de la disponibilidad por día: cuándo estás libre cada día. Lee de
/// prefs al arrancar y persiste cada cambio, solo en el teléfono. La usan el
/// ajuste de Disponibilidad y el planificador local (mover lo atrasado al
/// siguiente hueco libre).
class DisponibilidadController extends StateNotifier<DisponibilidadSemanal> {
  DisponibilidadController(this._prefs)
    : super(DisponibilidadSemanal.porDefecto) {
    _ready = _cargar();
  }
  final PlanificadorPrefs _prefs;
  late final Future<void> _ready;
  Future<void> get ready => _ready;

  Future<void> _cargar() async {
    state = await _prefs.leerDisponibilidad();
  }

  /// Cambia la disponibilidad de un día ISO (1=lun … 7=dom) y persiste.
  Future<void> cambiarDia(int weekday, DisponibilidadDia dia) async {
    await _ready;
    state = state.conDia(weekday, dia);
    await _prefs.guardarDisponibilidad(state);
  }

}

final disponibilidadProvider =
    StateNotifierProvider<DisponibilidadController, DisponibilidadSemanal>((
      ref,
    ) {
      return DisponibilidadController(
        ref.watch(planificadorPrefsProvider),
      );
    });
