import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matix/features/ejercicio/domain/entreno_hoy.dart';
import 'package:matix/features/widgets_inicio/data/almacen_widgets.dart';
import 'package:matix/features/widgets_inicio/domain/foto_widgets.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('fundirFoto suma lo nuevo, respeta lo demás y avisa si nada cambió', () {
    final a = fundirFoto(null, {'x': '1', 'y': '2'});
    expect(leerFoto(a), {'x': '1', 'y': '2'});
    final b = fundirFoto(a, {'y': '3'});
    expect(leerFoto(b), {'x': '1', 'y': '3'});
    expect(fundirFoto(b, {'x': '1', 'y': '3'}), isNull);
    expect(leerFoto('{roto'), isEmpty);
    expect(leerFoto('[1]'), isEmpty);
  });

  test('guardarFoto escribe una vez, y ninguna si no cambió', () async {
    final guardado = <String, Object?>{};
    var escrituras = 0;
    const canal = MethodChannel('home_widget');
    final m = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    m.setMockMethodCallHandler(canal, (c) async {
      final id = (c.arguments as Map)['id'] as String;
      if (c.method == 'getWidgetData') return guardado[id];
      if (c.method == 'saveWidgetData') {
        escrituras++;
        guardado[id] = (c.arguments as Map)['data'];
      }
      return true;
    });
    addTearDown(() => m.setMockMethodCallHandler(canal, null));
    final foto = {for (var i = 0; i < 90; i++) 'k$i': '$i'};
    expect(await guardarFoto(foto), isTrue);
    expect(await guardarFoto(foto), isFalse);
    expect(escrituras, 1);
    expect(await guardarFoto({'k1': 'otro'}), isTrue);
    expect(escrituras, 2);
    expect(leerFoto(guardado[kClaveFoto] as String).length, 90);
  });

  // Viernes 12 de marzo de 2027, 10:00 en Lima.
  final ahora = DateTime.utc(2027, 3, 12, 15);

  test('fotoEntreno: lo que toca, la racha y la semana de lunes a domingo', () {
    final f = fotoEntreno(
      hoy: const EntrenoDeHoy(
        toca: true,
        titulo: 'Empuje',
        hora: 7,
        minutosEstimados: 45,
      ),
      racha: 6,
      dias: {DateTime(2027, 3, 8), DateTime(2027, 3, 10), DateTime(2027, 3, 7)},
      ahora: ahora,
    );
    expect(f['ent_estado'], 'toca');
    expect(f['ent_titulo'], 'Empuje');
    expect(f['ent_sub'], endsWith('45 min'));
    expect(f['ent_racha'], 'Racha 6');
    expect(f['ent_semana'], 'x.x....');
  });

  test('fotoEntreno: hecho, descanso y sin plan', () {
    String estado(EntrenoDeHoy h) => fotoEntreno(
      hoy: h,
      racha: 1,
      dias: const {},
      ahora: ahora,
    )['ent_estado']!;
    expect(estado(const EntrenoDeHoy(toca: true, hecho: true)), 'hecho');
    expect(estado(const EntrenoDeHoy()), 'descanso');
    expect(estado(const EntrenoDeHoy(sinPlan: true)), 'sinplan');
  });
}
