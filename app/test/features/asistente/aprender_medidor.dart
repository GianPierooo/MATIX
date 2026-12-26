// Mide si aprender de las correcciones ayuda o empeora: cada secuencia son
// varios días (un chat nuevo por paso) con la misma memoria. Lo oído, la
// corrección y, al final, la misma palabra en otra frase.
import 'dart:convert';
import 'dart:io';

import 'package:matix/features/asistente/aprendizaje/aprendizaje_repository.dart';
import 'package:matix/features/asistente/aprendizaje/palabras.dart';
import 'package:matix/features/asistente/entender/ruido.dart';

import 'dictado_medidor.dart';
import 'voz_chat.dart';

class PasoMedido {
  PasoMedido(this.id, this.clase, this.oye, this.sin, this.con, this.sabe);
  final String id, clase, oye, sabe;

  /// La misma frase sin haber aprendido nada, y con lo aprendido.
  final FilaDictado sin, con;

  bool get mejoro => sin.nota != NotaDictado.bien && con.nota == NotaDictado.bien;
  bool get empeoro => con.nota.index > sin.nota.index;

  /// Monto, fecha o persona mal guardados por culpa de lo aprendido.
  bool get grave =>
      empeoro &&
      RegExp('MONTO|FECHA|HORA|PERSONA|AL REVÉS|silencio').hasMatch(con.por.split('\n').first);
}

NombresPropios _suyos(Map<String, dynamic> s) {
  List<String> l(String k) => ((s[k] as List?) ?? const []).cast<String>();
  return NombresPropios(
    personas: l('personas'),
    cosas: [...l('proyectos'), ...l('metas'), ...l('cuentas')],
  );
}

Future<List<PasoMedido>> medirAprender(String ruta) async {
  final out = <PasoMedido>[];
  final secs = (jsonDecode(File(ruta).readAsStringSync()) as List).cast<Map<String, dynamic>>();
  for (final s in secs) {
    final suyos = _suyos((s['suyos'] as Map?)?.cast<String, dynamic>() ?? {});
    final repo = AprendizajeRepository(remoto: MemAprendizaje(), almacen: MemAlmacen());
    await repo.preparar();
    for (final p in (s['pasos'] as List).cast<Map<String, dynamic>>()) {
      final oye = p['oye'] as String;
      if (p['juzga'] == true) {
        final caso = {
          'frase': oye,
          'dudosa': false,
          'trampa': false,
          'cosas': [
            for (final c in p['cosas'] as List)
              {'tambien': <String>[], 'falta': <String>[], ...(c as Map).cast<String, dynamic>()},
          ],
        };
        out.add(
          PasoMedido(
            s['id'] as String,
            s['clase'] as String,
            oye,
            await revisarDictado(caso, suyos: suyos),
            await revisarDictado(caso, suyos: suyos, aprendizaje: repo),
            '${palabrasDe(repo)}',
          ),
        );
        continue;
      }
      final c = (p['corrige'] as Map?)?.cast<String, dynamic>();
      final m = MundoVoz(
        conversa: true,
        conFijos: false,
        confirma: true,
        aprende: repo,
        suyos: suyos,
      );
      if (c?['como'] == 'texto') {
        // Lo que hace la hoja de anotar al guardar.
        aprenderPalabras(
          palabrasCorregidas(oye, c!['queda'] as String, suyos: suyos),
          repo,
        );
        await m.correr(c['queda'] as String);
      } else {
        await m.correr(oye);
        if (c != null) await m.correr(c['queda'] as String);
      }
      await Future<void>.delayed(Duration.zero);
    }
  }
  return out;
}

String resumenAprender(List<PasoMedido> ps) {
  int n(bool Function(PasoMedido) f) => ps.where(f).length;
  final b = StringBuffer(
    'bien sin aprender ${n((p) => p.sin.nota == NotaDictado.bien)} de ${ps.length}, '
    'aprendiendo ${n((p) => p.con.nota == NotaDictado.bien)}; '
    'mejoró ${n((p) => p.mejoro)}, empeoró ${n((p) => p.empeoro)}, graves ${n((p) => p.grave)}\n',
  );
  for (final c in {for (final p in ps) p.clase}) {
    final q = ps.where((p) => p.clase == c);
    b.writeln(
      '  $c: sin ${q.where((p) => p.sin.nota == NotaDictado.bien).length}, '
      'con ${q.where((p) => p.con.nota == NotaDictado.bien).length} de ${q.length}',
    );
  }
  return '$b';
}

String detalleAprender(List<PasoMedido> ps) => [
  for (final p in ps)
    if (p.con.nota != NotaDictado.bien)
      '${p.empeoro ? 'EMPEORÓ' : p.con.nota.name} [${p.clase} ${p.id}] ${p.oye}\n'
          '      ${p.con.por}\n      sabe ${p.sabe} | sin aprender: ${p.sin.nota.name}',
].join('\n');
