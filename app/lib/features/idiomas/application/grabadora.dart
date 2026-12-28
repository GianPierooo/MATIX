import 'dart:io';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';

import '../../matix/data/dictado_nativo_service.dart';

/// Graba y reproduce "Tu minuto". El audio vive SOLO en este teléfono.
abstract class Grabadora {
  /// `false` si falta el permiso del micrófono.
  Future<bool> empezar(String archivo);
  Future<void> parar();

  /// Para y borra lo grabado.
  Future<void> descartar();
  Future<bool> existe(String archivo);
  Future<void> reproducir(String archivo, {VoidCallback? alTerminar});
  Future<void> callar();
  Future<void> borrar(String archivo);
  Future<void> soltar();
}

class GrabadoraTelefono implements Grabadora {
  AudioRecorder? _r;
  AudioPlayer? _p;
  VoidCallback? _fin;

  Future<String> _ruta(String archivo) async {
    final d = Directory(
      '${(await getApplicationDocumentsDirectory()).path}/ingles',
    );
    if (!await d.exists()) await d.create(recursive: true);
    return '${d.path}/$archivo';
  }

  @override
  Future<bool> empezar(String archivo) async {
    if (kIsWeb) return false;
    final r = _r ??= AudioRecorder();
    if (!await r.hasPermission()) return false;
    await callar();
    // Avisa a toda la app: con el micrófono abierto nada suena.
    DictadoNativoService.microfonoAbierto.value = true;
    try {
      await r.start(
        const RecordConfig(numChannels: 1, bitRate: 64000),
        path: await _ruta(archivo),
      );
      return true;
    } catch (_) {
      DictadoNativoService.microfonoAbierto.value = false;
      rethrow;
    }
  }

  @override
  Future<void> parar() async {
    try {
      await _r?.stop();
    } finally {
      DictadoNativoService.microfonoAbierto.value = false;
    }
  }

  @override
  Future<void> descartar() async {
    try {
      await _r?.cancel();
    } finally {
      DictadoNativoService.microfonoAbierto.value = false;
    }
  }

  @override
  Future<bool> existe(String archivo) async =>
      !kIsWeb && await File(await _ruta(archivo)).exists();

  @override
  Future<void> reproducir(String archivo, {VoidCallback? alTerminar}) async {
    await callar();
    var p = _p;
    if (p == null) {
      p = _p = AudioPlayer(playerId: 'matix-ingles');
      p.onPlayerComplete.listen((_) => _terminar());
    }
    _fin = alTerminar;
    await p.play(DeviceFileSource(await _ruta(archivo)));
  }

  void _terminar() {
    final f = _fin;
    _fin = null;
    f?.call();
  }

  @override
  Future<void> callar() async {
    await _p?.stop();
    _terminar();
  }

  @override
  Future<void> borrar(String archivo) async {
    final f = File(await _ruta(archivo));
    if (await f.exists()) await f.delete();
  }

  @override
  Future<void> soltar() async {
    _fin = null;
    final r = _r, p = _p;
    _r = null;
    _p = null;
    if (r != null) {
      if (await r.isRecording()) await r.cancel();
      DictadoNativoService.microfonoAbierto.value = false;
      await r.dispose();
    }
    await p?.dispose();
  }
}

final grabadoraProvider = Provider.autoDispose<Grabadora>((ref) {
  final g = GrabadoraTelefono();
  ref.onDispose(g.soltar);
  return g;
});
