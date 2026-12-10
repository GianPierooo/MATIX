import 'package:flutter_test/flutter_test.dart';
import 'package:matix/features/nutricion/domain/alimento.dart';
import 'package:matix/features/nutricion/domain/busqueda.dart';
import 'package:matix/features/nutricion/domain/perfil.dart';
import 'package:matix/features/nutricion/domain/registro.dart';
import 'package:matix/features/nutricion/domain/resumen_dia.dart';

Alimento _a(String id, String nombre,
        {List<String> sin = const [], double kcal = 100, bool fav = false}) =>
    Alimento(
      id: id,
      nombre: nombre,
      kcal: kcal,
      proteina: 10,
      carbos: 10,
      grasa: 5,
      sinonimos: sin,
      favorito: fav,
    );

RegistroComida _r(String id, String? alimentoId, DateTime en,
        {Comida comida = Comida.almuerzo, double kcal = 500}) =>
    RegistroComida(
      id: id,
      comidoEn: en,
      comida: comida,
      alimentoId: alimentoId,
      nombre: 'x',
      porcion: '1 plato',
      macros: Macros(kcal: kcal, proteina: 20),
    );

void main() {
  group('metas (Mifflin-St Jeor)', () {
    test('TMB hombre y mujer', () {
      expect(tmbMifflin(kg: 70, cm: 175, edad: 30, hombre: true), 1648.75);
      expect(tmbMifflin(kg: 60, cm: 165, edad: 30, hombre: false), 1320.25);
    });

    test('edad cumplida respeta el cumpleaños', () {
      expect(edadEn(DateTime(1996, 6, 15), DateTime(2026, 6, 14)), 29);
      expect(edadEn(DateTime(1996, 6, 15), DateTime(2026, 6, 15)), 30);
    });

    test('meta para ganar: mantenimiento + 300 y reparto de macros', () {
      final p = PerfilNutricion(
        sexo: 'hombre',
        nacimiento: DateTime(1996, 1, 1),
        tallaCm: 175,
      );
      final m = calcularMetas(p, pesoKg: 70, hoy: DateTime(2026, 12, 10));
      expect(m.calculada, isTrue);
      expect(m.mantenimiento, 2267);
      expect(m.kcal, 2567);
      expect(m.proteina, 126);
      expect(m.grasa, 71);
      expect(m.carbos, 356);
      expect(m.aguaMl, 2450);
    });

    test('sin perfil completo usa respaldo pero respeta lo manual', () {
      const p = PerfilNutricion(metaKcalManual: 2800);
      final m = calcularMetas(p, pesoKg: null, hoy: DateTime(2026, 12, 10));
      expect(m.calculada, isFalse);
      expect(m.kcal, 2800);
      expect(m.proteina, MetasNutricion.porDefecto.proteina);
    });

    test('rango de kcal ±10 %', () {
      expect(estadoKcal(1700, 2000), EstadoKcal.faltaMucho);
      expect(estadoKcal(1800, 2000), EstadoKcal.enRango);
      expect(estadoKcal(2200, 2000), EstadoKcal.enRango);
      expect(estadoKcal(2201, 2000), EstadoKcal.pasado);
    });

    test('perfil ida y vuelta por la fila', () {
      final p = PerfilNutricion(
        sexo: 'hombre',
        nacimiento: DateTime(2000, 3, 9),
        tallaCm: 170,
        actividad: Actividad.moderado,
        vasoMl: 300,
      );
      final otra = PerfilNutricion.fromJson(p.toFila());
      expect(otra.nacimiento, DateTime(2000, 3, 9));
      expect(otra.actividad, Actividad.moderado);
      expect(otra.vasoMl, 300);
      expect(p.toFila()['nacimiento'], '2000-03-09');
    });
  });

  group('registros', () {
    test('la fila del catálogo guarda copia de kcal y macros', () {
      const a = Alimento(
        id: 'a1',
        nombre: 'Lomo saltado con arroz',
        kcal: 147,
        proteina: 5.1,
        carbos: 19.3,
        grasa: 5.4,
      );
      const p = Porcion(id: 'p1', nombre: '1 plato', gramos: 450);
      final f = filaRegistroDesdeAlimento(
        alimento: a,
        porcion: p,
        cantidad: 1.5,
        comida: Comida.almuerzo,
        comidoEn: DateTime.utc(2026, 12, 10, 18),
      );
      expect(f['gramos'], 675);
      expect(f['kcal'], 992.3);
      expect(f['proteina'], 34.4);
      expect(f['comida'], 'almuerzo');
      expect(f['comido_en'], '2026-12-10T18:00:00.000Z');
    });

    test('registro rápido sin nombre', () {
      final f = filaRegistroRapido(
        nombre: '  ',
        kcal: 350,
        comida: Comida.snack,
        comidoEn: DateTime.utc(2026, 12, 10),
      );
      expect(f['nombre'], 'Registro rápido');
      expect(f['kcal'], 350);
    });

    test('fromJson de un registro', () {
      final r = RegistroComida.fromJson({
        'id': 'r1',
        'comido_en': '2026-12-10T13:00:00+00:00',
        'comida': 'desayuno',
        'alimento_id': null,
        'nombre': 'Pan francés',
        'porcion': '1 unidad',
        'cantidad': 2,
        'gramos': 70,
        'kcal': 203,
        'proteina': 6.3,
        'carbos': 39.9,
        'grasa': 1.8,
      });
      expect(r.comida, Comida.desayuno);
      expect(r.descripcionPorcion, '2 × 1 unidad');
      expect(r.macros.kcal, 203);
    });

    test('comida según la hora de Lima', () {
      expect(comidaPorHora(DateTime.utc(2026, 1, 1, 8)), Comida.desayuno);
      expect(comidaPorHora(DateTime.utc(2026, 1, 1, 13)), Comida.almuerzo);
      expect(comidaPorHora(DateTime.utc(2026, 1, 1, 17)), Comida.snack);
      expect(comidaPorHora(DateTime.utc(2026, 1, 1, 20)), Comida.cena);
      expect(comidaPorHora(DateTime.utc(2026, 1, 1, 2)), Comida.snack);
    });

    test('el día de Lima va de 05:00 a 05:00 UTC', () {
      final r = rangoDiaLima(DateTime.utc(2026, 12, 10));
      expect(r.desde, DateTime.utc(2026, 12, 10, 5));
      expect(r.hasta, DateTime.utc(2026, 12, 11, 5));
    });

    test('cantidades legibles', () {
      expect(cantidadLegible(0.5), '½');
      expect(cantidadLegible(1.5), '1½');
      expect(cantidadLegible(2), '2');
      expect(cantidadLegible(2.25), '2.3');
    });
  });

  group('resumen del día', () {
    test('totales por día y por comida, y agua', () {
      final d = ResumenDia(
        dia: DateTime.utc(2026, 12, 10),
        registros: [
          _r('1', 'a', DateTime.utc(2026, 12, 10, 13),
              comida: Comida.desayuno, kcal: 400),
          _r('2', 'b', DateTime.utc(2026, 12, 10, 18), kcal: 700),
        ],
        agua: [
          RegistroAgua(id: 'w', registradoEn: DateTime.utc(2026), ml: 250),
          RegistroAgua(id: 'w2', registradoEn: DateTime.utc(2026), ml: 500),
        ],
      );
      expect(d.total.kcal, 1100);
      expect(d.total.proteina, 40);
      expect(d.totalDe(Comida.almuerzo).kcal, 700);
      expect(d.de(Comida.cena), isEmpty);
      expect(d.aguaMl, 750);
    });

    test('recientes: frecuencia, franja horaria y sin registros rápidos', () {
      final ahora = DateTime.utc(2026, 12, 10, 13); // 8:00 en Lima
      final h = [
        // Avena: 2 veces en la mañana.
        _r('1', 'avena', DateTime.utc(2026, 12, 9, 13)),
        _r('2', 'avena', DateTime.utc(2026, 12, 8, 13)),
        // Lomo: 2 veces al almuerzo (lejos de la hora actual).
        _r('3', 'lomo', DateTime.utc(2026, 12, 9, 18)),
        _r('4', 'lomo', DateTime.utc(2026, 12, 8, 18)),
        _r('5', null, DateTime.utc(2026, 12, 9, 13)),
      ];
      expect(recientesOrdenados(h, ahora: ahora), ['avena', 'lomo']);
    });

    test('última porción usada', () {
      final h = [
        _r('1', 'a', DateTime.utc(2026, 12, 1)),
        RegistroComida(
          id: '2',
          comidoEn: DateTime.utc(2026, 12, 5),
          comida: Comida.cena,
          alimentoId: 'a',
          nombre: 'x',
          porcion: '1 taza',
          cantidad: 2,
          macros: Macros.cero,
        ),
      ];
      final u = ultimaPorcion(h, 'a')!;
      expect(u.porcion, '1 taza');
      expect(u.cantidad, 2);
      expect(ultimaPorcion(h, 'b'), isNull);
    });
  });

  group('búsqueda tolerante', () {
    final catalogo = [
      _a('1', 'Ceviche de pescado', sin: ['cebiche']),
      _a('2', 'Palta', sin: ['aguacate']),
      _a('3', 'Arroz blanco cocido', sin: ['arroz']),
      _a('4', 'Arroz chaufa de pollo', sin: ['chaufa']),
      _a('5', 'Ají de gallina con arroz'),
      _a('6', 'Pollo a la brasa cuarto pecho'),
    ];

    List<String> nombres(String q) =>
        buscarAlimentos(catalogo, q).map((a) => a.nombre).toList();

    test('sin tildes ni mayúsculas', () {
      expect(nombres('AJI'), ['Ají de gallina con arroz']);
    });

    test('por sinónimo', () {
      expect(nombres('cebiche'), ['Ceviche de pescado']);
      expect(nombres('aguacate'), ['Palta']);
    });

    test('aguanta un error de tipeo', () {
      expect(nombres('chaufq'), ['Arroz chaufa de pollo']);
      expect(nombres('pollo brasa'), ['Pollo a la brasa cuarto pecho']);
    });

    test('la coincidencia exacta y el nombre corto van primero', () {
      expect(nombres('arroz').first, 'Arroz blanco cocido');
    });

    test('consulta vacía no devuelve nada', () {
      expect(nombres('  '), isEmpty);
    });

    test('normalizar', () {
      expect(normalizar('  Ají  de GALLINA! '), 'aji de gallina');
    });
  });
}
