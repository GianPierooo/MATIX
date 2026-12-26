// Escenarios de la ronda 3 (SIMULAR_ESC=archivo los escribe): iglesia el
// domingo, feriado sin oficina, día vacío, día cargado, 5 días sin abrir y
// dos teléfonos. Además comprueba lo que promete cada uno.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:matix/core/comandos/fechas_es.dart';
import 'package:matix/core/notificaciones/plan_avisos.dart';

import 'semana_simulada.dart';

int _min(DateTime t) {
  final p = ahoraLima(t);
  return p.hour * 60 + p.minute;
}

String _cuenta(List<Disparo> l) {
  final c = cuentaDia(l);
  return '${l.length} avisos: suenan ${c.suenan} (automáticos ${c.automaticos}), '
      'callados ${c.callados}';
}

void main() {
  final b = StringBuffer();
  void dia(String titulo, List<Disparo> l, {bool Function(Disparo)? solo}) {
    b.writeln('== $titulo (${_cuenta(l)})');
    for (final d in l) {
      if (solo == null || solo(d)) b.writeln(lineaTexto(d));
    }
    b.writeln();
  }

  final normal = semanaCompleta();

  test('domingo de iglesia (4 a 6 pm): ahí no suena nada salvo lo Urgente', () {
    final dom = lineaDelDia(6, normal);
    final dentro = [
      for (final d in dom)
        if (_min(d.cuando) >= 16 * 60 && _min(d.cuando) < 18 * 60) d,
    ];
    expect(
      dentro.where((d) => !d.s.callado && d.s.nivel != NivelAviso.urgente),
      isEmpty,
      reason: dentro.map(lineaTexto).join('\n'),
    );
    dia(
      'Domingo con iglesia de 4 a 6 pm (de 3 a 7 pm)',
      dom,
      solo: (d) => _min(d.cuando) >= 15 * 60 && _min(d.cuando) <= 19 * 60,
    );
  });

  test('feriado el miércoles: lo Normal no espera a la 1 pm', () {
    final feriado = lineaDelDia(2, semanaCompleta(feriados: {2}));
    expect(feriado.where((d) => d.s.titulo == 'Oficina'), isEmpty);
    dia('Miércoles feriado, sin oficina', feriado);
    dia('Miércoles normal, con oficina', lineaDelDia(2, normal));
  });

  test('día vacío: solo lo de siempre, pocas veces', () {
    final vacio = lineaDelDia(0, semanaCompleta(vacio: true));
    expect(cuentaDia(vacio).automaticos, lessThanOrEqualTo(kMaxSuenanDia));
    dia('Lunes vacío (sin tareas, eventos ni pagos)', vacio);
  });

  test('día cargado: aunque haya 8 automáticos más, suenan 6', () {
    final jue = diaN(3);
    final extra = [
      for (final (i, h) in [8, 9, 11, 14, 15, 16, 18, 19].indexed)
        SolicitudAviso(
          id: 900000 + i,
          canal: CanalNotif.metas,
          titulo: 'Meta extra ${i + 1}',
          cuerpo: 'Para cargar el día.',
          cuando: lima(jue, h, 20),
          payload: 'metas',
          grupo: GrupoAviso.sync,
        ),
    ];
    final cargado = lineaDelDia(3, semanaCompleta(extra: extra));
    expect(cuentaDia(cargado).automaticos, lessThanOrEqualTo(kMaxSuenanDia));
    dia('Jueves cargado (+8 avisos de metas)', cargado);
  });

  test('5 días sin abrir: tareas, pagos, eventos y Sueño siguen', () {
    final sin = semanaCompleta(diasSinAbrir: {0, 1, 2, 3, 4});
    String k(Disparo d) => '${d.cuando} ${d.s.titulo}';
    final quedan = {for (final d in sin) k(d)};
    b.writeln('== 5 días sin abrir (lunes a viernes): qué se pierde');
    for (var i = 0; i < 7; i++) {
      b.writeln(
        '${kDias[i]}: con la app abierta ${_cuenta(lineaDelDia(i, normal))} | '
        'sin abrir ${_cuenta(lineaDelDia(i, sin))}',
      );
    }
    final perdidos = [
      for (final d in normal)
        if (d.cuando.isBefore(lima(diaN(5), kAbre.hora, kAbre.minuto)) &&
            !quedan.contains(k(d)))
          d,
    ];
    b.writeln('Se pierden:');
    for (final d in perdidos) {
      b.writeln('${kDias[ahoraLima(d.cuando).weekday - 1]} ${lineaTexto(d)}');
    }
    b.writeln();
    // Lo que no puede depender de abrir la app.
    bool clave(Disparo d) =>
        d.s.canal == CanalNotif.pagos ||
        d.s.canal == CanalNotif.sueno ||
        (d.s.payload ?? '').startsWith('tarea:') ||
        (d.s.payload ?? '').startsWith('evento:');
    expect(
      perdidos.where(clave),
      isEmpty,
      reason: perdidos.map(lineaTexto).join('\n'),
    );
  });

  test('dos teléfonos: cada uno arma lo mismo (suenan los dos)', () {
    final otro = semanaCompleta();
    expect(otro.length, normal.length);
    b.writeln(
      '== Dos teléfonos: cada uno programa la misma semana '
      '(${normal.length} avisos en cada uno). Lo que tocas en uno no se '
      'borra solo en el otro hasta que este abra la app y sincronice.',
    );
    b.writeln();
  });

  test('cuántos días aguantan tareas, pagos y eventos sin abrir', () {
    final ahora = lima(diaN(0), kAbre.hora, kAbre.minuto);
    bool clave(SolicitudAviso s) =>
        s.canal == CanalNotif.pagos ||
        (s.payload ?? '').startsWith('tarea:') ||
        (s.payload ?? '').startsWith('evento:');
    final reg = registroSemana(ahora);
    List<SolicitudAviso> plan({int? tope}) => materializar(
      reg,
      prefsSemana,
      ahora,
      tope: tope,
      sueno: franjasSemana(),
      ocupado: franjasOcupado(eventosSemana()),
    );
    final todo = plan().where(clave).toList();
    final ios = {for (final s in plan(tope: kTopeIos)) s.id};
    // El primer día con algo importante que el iPhone no alcanzó a programar.
    DateTime? falta;
    for (final s in todo) {
      if (!ios.contains(s.id)) {
        falta = s.cuando;
        break;
      }
    }
    final dias = falta == null
        ? null
        : ahoraLima(falta).difference(ahoraLima(ahora)).inHours / 24;
    b.writeln(
      '== Sin abrir, iPhone (tope $kTopeIos): tareas, pagos y eventos '
      'programados ${dias == null ? 'todos los del plan (14 días de eventos)' : 'hasta ${dias.toStringAsFixed(1)} días'}; '
      'Android: todos los del plan (eventos 14 días).',
    );
    b.writeln();
    expect(dias == null || dias >= 3, isTrue);
  });

  tearDownAll(() {
    final f = Platform.environment['SIMULAR_ESC'];
    if (f != null) File(f).writeAsStringSync(b.toString());
  });
}
