import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matix/api/matix_client.dart';
import 'package:matix/features/google/application/empuje_google.dart';
import 'package:matix/features/google/application/sync_auto.dart';
import 'package:matix/features/google/data/google_repository.dart';
import 'package:matix/features/google/presentation/indicador_sync_google.dart';
import 'package:matix/features/google/providers/google_providers.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Repo implements GoogleRepository {
  final respuestas = <Object>[]; // String o excepción, en orden
  int subidas = 0;

  @override
  Future<String> subir() async {
    subidas++;
    final r = respuestas.isEmpty ? 'subido' : respuestas.removeAt(0);
    if (r is String) return r;
    throw r;
  }

  @override
  Future<GoogleStatus> status() async => const GoogleStatus(conectado: true);

  @override
  Future<GoogleSyncResumen> sincronizar() => throw UnimplementedError();

  @override
  Future<String> obtenerUrlOAuth() async => '';

  @override
  Future<void> desconectar() async {}
}

Future<bool?> _marca() async =>
    (await SharedPreferences.getInstance()).getBool('google_empuje_pendiente');

void main() {
  late _Repo repo;
  late ProviderContainer c;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    EmpujeGoogle.agrupar = Duration.zero;
    repo = _Repo();
    c = ProviderContainer(
      overrides: [googleRepositoryProvider.overrideWithValue(repo)],
    );
  });
  tearDown(() => c.dispose());

  EmpujeGoogle n() => c.read(empujeGoogleProvider.notifier);
  EstadoEmpuje estado() => c.read(empujeGoogleProvider);

  test('esperaReintento crece y tiene tope de 10 min', () {
    expect(esperaReintento(1), const Duration(seconds: 15));
    expect(esperaReintento(2), const Duration(seconds: 30));
    expect(esperaReintento(4), const Duration(minutes: 2));
    expect(esperaReintento(20), const Duration(minutes: 10));
  });

  test('estadoTrasSubir', () {
    expect(estadoTrasSubir('subido'), EstadoEmpuje.quieto);
    expect(estadoTrasSubir('sin_cuenta'), EstadoEmpuje.quieto);
    expect(estadoTrasSubir('en_cola'), EstadoEmpuje.pendiente);
    expect(estadoTrasSubir('solo_lectura'), EstadoEmpuje.soloLectura);
  });

  test('un cambio se sube al toque y limpia la marca', () async {
    n().programar();
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(repo.subidas, 1);
    expect(estado(), EstadoEmpuje.quieto);
    expect(await _marca(), isNull);
  });

  test('sin red queda en cola (marca persistente) y se reintenta al volver',
      () async {
    repo.respuestas.add(Exception('SocketException: sin red'));
    await n().intentarAhora();
    expect(estado(), EstadoEmpuje.pendiente);
    expect(await _marca(), isTrue);
    // Vuelve a la app con red.
    await n().reintentarSiHayPendiente();
    expect(repo.subidas, 2);
    expect(estado(), EstadoEmpuje.quieto);
    expect(await _marca(), isNull);
  });

  test('sin nada pendiente, volver a la app no llama a Google', () async {
    await n().reintentarSiHayPendiente();
    expect(repo.subidas, 0);
  });

  test('solo lectura avisa y no insiste', () async {
    repo.respuestas.add('solo_lectura');
    await n().intentarAhora();
    expect(estado(), EstadoEmpuje.soloLectura);
    expect(await _marca(), isNull);
  });

  test('token vencido (409) pide reconectar y deja la marca', () async {
    repo.respuestas.add(MatixApiException(409, 'venció'));
    n().programar();
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(estado(), EstadoEmpuje.reconectar);
    expect(await _marca(), isTrue);
  });

  test('Google ocupado con un sync: queda pendiente', () async {
    repo.respuestas.add('en_cola');
    await n().intentarAhora();
    expect(estado(), EstadoEmpuje.pendiente);
    expect(await _marca(), isTrue);
  });

  group('avisoGoogle', () {
    test('reconectar gana y lleva a Ajustes', () {
      final a = avisoGoogle(EstadoSyncGoogle.listo, EstadoEmpuje.reconectar)!;
      expect(a.aAjustes, isTrue);
      expect(a.texto, contains('vuelvas a conectar'));
    });
    test('solo lectura y pendiente tienen su línea', () {
      expect(
        avisoGoogle(EstadoSyncGoogle.quieto, EstadoEmpuje.soloLectura)!.texto,
        contains('solo para leer'),
      );
      expect(
        avisoGoogle(EstadoSyncGoogle.quieto, EstadoEmpuje.pendiente)!.texto,
        contains('apenas vuelva la conexión'),
      );
    });
    test('sin nada que decir, nada', () {
      expect(avisoGoogle(EstadoSyncGoogle.listo, EstadoEmpuje.quieto), isNull);
      expect(
        avisoGoogle(EstadoSyncGoogle.sincronizando, EstadoEmpuje.quieto)!
            .girando,
        isTrue,
      );
    });
  });
}
