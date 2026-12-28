import 'dart:async';

import 'package:matix/features/modo_cama/application/conversacion_cama.dart';

class FakeVoz implements VozCama {
  final dichos = <String>[];
  bool hablando = false;

  @override
  Future<void> decir(String texto) async {
    hablando = true;
    dichos.add(texto);
    await Future<void>.delayed(Duration.zero);
    hablando = false;
  }

  @override
  Future<void> detener() async {
    hablando = false;
    detenida++;
  }

  int detenida = 0;
  final ajustes = <String>[];

  @override
  Future<void> masBajo() async => ajustes.add('bajo');

  @override
  Future<void> masAlto() async => ajustes.add('alto');

  @override
  Future<void> masDespacio() async => ajustes.add('despacio');
}

class FakeOido implements OidoCama {
  FakeOido(this.voz, this.cola);

  final FakeVoz voz;
  final List<Object> cola; // Oido o Completer<Oido>
  final limites = <Duration>[];
  int cancelados = 0;
  bool escuchoMientrasHablaba = false;

  @override
  Future<Oido> escuchar(
    Duration limite, {
    void Function()? alAbrir,
    void Function(String texto)? alOir,
  }) {
    alAbrir?.call();
    if (voz.hablando) escuchoMientrasHablaba = true;
    limites.add(limite);
    if (cola.isEmpty) return Future.value(const OidoTexto(''));
    final x = cola.removeAt(0);
    return x is Completer<Oido> ? x.future : Future.value(x as Oido);
  }

  @override
  Future<void> cancelar() async => cancelados++;
}
