import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/aprender/aprender_providers.dart';
import '../../../core/aprender/motor.dart';
import '../../../core/comandos/fechas_es.dart' show ahoraLima;
import '../domain/aprendizaje_cama.dart';

/// Ajustes del Modo cama, en el teléfono.
class PrefsCama {
  const PrefsCama({
    this.espejo = false,
    this.girar = false,
    this.mostrarPlata = false,
    this.paisaje = true,
  });

  /// Para proyectar: la imagen al revés de izquierda a derecha.
  final bool espejo;

  /// Para proyectar: girada 180°.
  final bool girar;

  /// La plata se oculta en pantalla salvo que lo pidas.
  final bool mostrarPlata;

  /// Estrellas, luna y lo que suena, detrás de Matix.
  final bool paisaje;

  PrefsCama copyWith({
    bool? espejo,
    bool? girar,
    bool? mostrarPlata,
    bool? paisaje,
  }) => PrefsCama(
    espejo: espejo ?? this.espejo,
    girar: girar ?? this.girar,
    mostrarPlata: mostrarPlata ?? this.mostrarPlata,
    paisaje: paisaje ?? this.paisaje,
  );
}

class PrefsCamaNotifier extends AsyncNotifier<PrefsCama> {
  static const _kEspejo = 'modo_cama_espejo';
  static const _kGirar = 'modo_cama_girar';
  static const _kPlata = 'modo_cama_mostrar_plata';
  static const _kPaisaje = 'modo_cama_paisaje';

  @override
  Future<PrefsCama> build() async {
    final p = await SharedPreferences.getInstance();
    return PrefsCama(
      espejo: p.getBool(_kEspejo) ?? false,
      girar: p.getBool(_kGirar) ?? false,
      mostrarPlata: p.getBool(_kPlata) ?? false,
      paisaje: p.getBool(_kPaisaje) ?? true,
    );
  }

  Future<void> guardar(PrefsCama n) async {
    state = AsyncData(n);
    final p = await SharedPreferences.getInstance();
    await p.setBool(_kEspejo, n.espejo);
    await p.setBool(_kGirar, n.girar);
    await p.setBool(_kPlata, n.mostrarPlata);
    await p.setBool(_kPaisaje, n.paisaje);
  }
}

final prefsCamaProvider = AsyncNotifierProvider<PrefsCamaNotifier, PrefsCama>(
  PrefsCamaNotifier.new,
);

/// Qué relato toca: uno distinto cada vez, hasta darles la vuelta a todos.
Future<int> turnoRelatoCama() async {
  const k = 'modo_cama_relato';
  final p = await SharedPreferences.getInstance();
  final n = p.getInt(k) ?? 0;
  await p.setInt(k, n + 1);
  return n;
}

/// El interruptor viejo "Aprender de lo que me pides" (antes de usar el
/// aprendizaje común). Solo se lee una vez, para migrar.
const kAprenderCamaViejo = 'modo_cama_aprender';
const kAprenderCamaMigrado = 'modo_cama_aprender_migrado';

/// Si lo había apagado en el Modo cama, Sueño queda en pausa en "Lo que Matix
/// sabe de ti", una sola vez y sin preguntar. Lo pedido se queda como estaba.
Future<void> migrarAprenderCama(Ref ref) async {
  try {
    final p = await SharedPreferences.getInstance();
    if (p.getBool(kAprenderCamaMigrado) ?? false) return;
    if (p.getBool(kAprenderCamaViejo) == false) {
      await ref
          .read(memoriaAprenderProvider.notifier)
          .pausar(AreaAprender.sueno, true);
    }
    await p.setBool(kAprenderCamaMigrado, true);
    await p.remove(kAprenderCamaViejo);
  } catch (_) {
    // Si falla, se intenta la próxima vez.
  }
}

/// Lo que pidió en el Modo cama. Solo en el teléfono; nunca a Supabase ni a
/// los logs. Es la evidencia; lo que se concluye sale del motor común.
class LoAprendidoNotifier extends AsyncNotifier<List<PedidoCama>> {
  static const _k = 'modo_cama_aprendido_v1';

  @override
  Future<List<PedidoCama>> build() async {
    await migrarAprenderCama(ref);
    try {
      final p = await SharedPreferences.getInstance();
      final s = p.getString(_k);
      if (s == null || s.isEmpty) return const [];
      return [
        for (final j in jsonDecode(s) as List)
          PedidoCama.fromJson(j as Map<String, dynamic>),
      ];
    } catch (_) {
      return const [];
    }
  }

  Future<void> _escribir(List<PedidoCama> l) async {
    state = AsyncData(l);
    final p = await SharedPreferences.getInstance();
    await p.setString(_k, jsonEncode([for (final x in l) x.toJson()]));
  }

  /// Solo si Sueño no está en pausa en "Lo que Matix sabe de ti".
  Future<void> anotar(String dicho) async {
    final m = ref.read(memoriaAprenderProvider.notifier);
    await m.listo;
    if (ref.read(memoriaAprenderProvider).estaPausada(AreaAprender.sueno)) {
      return;
    }
    final l = await future;
    await _escribir(anotarPedido(l, dicho, ahoraLima()));
  }

  Future<void> olvidar(String clave) async =>
      _escribir(olvidarPedido(await future, clave));

  Future<void> borrarTodo() => _escribir(const []);
}

final loAprendidoCamaProvider =
    AsyncNotifierProvider<LoAprendidoNotifier, List<PedidoCama>>(
      LoAprendidoNotifier.new,
    );
