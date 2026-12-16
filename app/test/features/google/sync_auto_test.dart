import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matix/api/matix_client.dart';
import 'package:matix/features/google/application/sync_auto.dart';
import 'package:matix/features/google/data/google_repository.dart';
import 'package:matix/features/google/providers/google_providers.dart';

class _Repo implements GoogleRepository {
  _Repo(this.estado);
  GoogleStatus estado;
  int syncs = 0;
  bool fallar = false;
  Object? error;

  @override
  Future<GoogleStatus> status() async => estado;

  @override
  Future<GoogleSyncResumen> sincronizar() async {
    syncs++;
    if (error != null) throw error!;
    if (fallar) throw Exception('sin red');
    return GoogleSyncResumen.fromJson(const {
      'email': 'x',
      'creados': 0,
      'actualizados': 0,
      'mandados_a_papelera': 0,
      'total_remoto': 0,
    });
  }

  @override
  Future<String> obtenerUrlOAuth() async => '';

  @override
  Future<void> desconectar() async {}

  @override
  Future<String> subir() async => 'subido';
}

void main() {
  final t = DateTime.utc(2026, 12, 12, 15);

  group('debeSincronizarGoogle', () {
    test('sin conexión no sincroniza', () {
      expect(debeSincronizarGoogle(conectado: false, ahora: t), isFalse);
    });
    test('conectado y sin sync previo sí', () {
      expect(debeSincronizarGoogle(conectado: true, ahora: t), isTrue);
    });
    test('sync reciente o intento reciente: espera', () {
      final hace5 = t.subtract(const Duration(minutes: 5));
      final hace20 = t.subtract(const Duration(minutes: 20));
      expect(
        debeSincronizarGoogle(conectado: true, ahora: t, ultimoSyncEn: hace5),
        isFalse,
      );
      expect(
        debeSincronizarGoogle(conectado: true, ahora: t, ultimoIntento: hace5),
        isFalse,
      );
      expect(
        debeSincronizarGoogle(conectado: true, ahora: t, ultimoSyncEn: hace20),
        isTrue,
      );
    });
  });

  test('alAbrir sincroniza una vez y no repite dentro del intervalo', () async {
    final repo = _Repo(const GoogleStatus(conectado: true));
    final c = ProviderContainer(
      overrides: [googleRepositoryProvider.overrideWithValue(repo)],
    );
    addTearDown(c.dispose);
    final n = c.read(syncGoogleAutoProvider.notifier);
    await n.alAbrir(ahora: t);
    expect(repo.syncs, 1);
    expect(c.read(syncGoogleAutoProvider), EstadoSyncGoogle.listo);
    await n.alAbrir(ahora: t.add(const Duration(minutes: 3)));
    expect(repo.syncs, 1);
    await n.alAbrir(ahora: t.add(const Duration(minutes: 11)));
    expect(repo.syncs, 2);
  });

  test('si falla queda en silencio (estado fallo, sin excepción)', () async {
    final repo = _Repo(const GoogleStatus(conectado: true))..fallar = true;
    final c = ProviderContainer(
      overrides: [googleRepositoryProvider.overrideWithValue(repo)],
    );
    addTearDown(c.dispose);
    await c.read(syncGoogleAutoProvider.notifier).alAbrir(ahora: t);
    expect(c.read(syncGoogleAutoProvider), EstadoSyncGoogle.fallo);
  });

  test('sin conexión no llama a sincronizar', () async {
    final repo = _Repo(const GoogleStatus(conectado: false));
    final c = ProviderContainer(
      overrides: [googleRepositoryProvider.overrideWithValue(repo)],
    );
    addTearDown(c.dispose);
    await c.read(syncGoogleAutoProvider.notifier).alAbrir(ahora: t);
    expect(repo.syncs, 0);
    expect(c.read(syncGoogleAutoProvider), EstadoSyncGoogle.quieto);
  });

  test('token vencido (409) muestra reconectar y se va al reconectar',
      () async {
    final repo = _Repo(const GoogleStatus(conectado: true))
      ..error = MatixApiException(409, 'La conexión con Google venció.');
    final c = ProviderContainer(
      overrides: [googleRepositoryProvider.overrideWithValue(repo)],
    );
    addTearDown(c.dispose);
    final n = c.read(syncGoogleAutoProvider.notifier);
    await n.alAbrir(ahora: t);
    expect(c.read(syncGoogleAutoProvider), EstadoSyncGoogle.reconectar);
    // Reconectó en Ajustes (el callback ya sincronizó hace 1 min): al volver
    // a la app se reintenta aunque esté dentro del intervalo.
    repo
      ..error = null
      ..estado = GoogleStatus(
        conectado: true,
        ultimoSyncEn: t.add(const Duration(minutes: 1)),
      );
    await n.alAbrir(ahora: t.add(const Duration(minutes: 2)));
    expect(repo.syncs, 2);
    expect(c.read(syncGoogleAutoProvider), EstadoSyncGoogle.listo);
  });

  test('estadoTrasFallo: solo el 409 pide reconectar', () {
    expect(estadoTrasFallo(MatixApiException(409, 'x')),
        EstadoSyncGoogle.reconectar);
    expect(estadoTrasFallo(MatixApiException(502, 'x')),
        EstadoSyncGoogle.fallo);
    expect(estadoTrasFallo(Exception('sin red')), EstadoSyncGoogle.fallo);
  });
}
