import 'package:flutter_test/flutter_test.dart';
import 'package:matix/features/finanzas/domain/disponible_hoy.dart';
import 'package:matix/features/finanzas/domain/pagos.dart';
import 'package:matix/features/hoy/domain/aviso_hoy.dart';
import 'package:matix/features/metas/domain/resumen_meta.dart';
import 'package:matix/features/sueno/domain/horario_sueno.dart';
import 'package:matix/features/sueno/domain/registro_sueno.dart';
import 'package:matix/features/widgets_inicio/domain/foto_widgets.dart';

String soles(double m) => 'S/ ${m.abs().toStringAsFixed(2)}';
String corto(double m) => 'S/ ${m.abs().round()}';

/// 16-dic-2026 15:00 en Lima (UTC-5).
final ahora = DateTime.utc(2026, 12, 16, 20);

DisponibleHoy disp(double porDia, {int dias = 14}) => DisponibleHoy(
  porDia: porDia,
  libre: porDia * dias,
  liquido: 1000,
  comprometido: 300,
  cobro: DateTime(2026, 12, 30),
  dias: dias,
  gastadoHoy: 0,
);

void main() {
  group('fotoPlata', () {
    test('sin datos: plata_hay en 0', () {
      final f = fotoPlata(
        disponible: null,
        avisosPlata: const [],
        pagos: const [],
        ahora: ahora,
        soles: soles,
        solesCorto: corto,
      );
      expect(f['plata_hay'], '0');
      expect(f['plata_tc'], '');
      expect(f['plata_tc_viejo'], '0');
    });

    test('con dólares: la línea del tipo de cambio y si es vieja', () {
      final f = fotoPlata(
        disponible: disp(20),
        avisosPlata: const [],
        pagos: const [],
        ahora: ahora,
        soles: soles,
        solesCorto: corto,
        tipoCambio: 'Sin internet: uso el tipo de cambio del 15 dic (S/ 3.700).',
        tipoCambioViejo: true,
      );
      expect(f['plata_tc'], contains('15 dic'));
      expect(f['plata_tc_viejo'], '1');
    });

    test('cuánto puedes gastar hoy y el pago con Ya pagué', () {
      final f = fotoPlata(
        disponible: disp(45.2),
        avisosPlata: [
          const AvisoHoy(
            id: 'tope',
            area: AreaAviso.plata,
            prioridad: 80,
            titulo: 'Tope al 80 %',
          ),
          AvisoHoy(
            id: 'pago:luz',
            area: AreaAviso.plata,
            prioridad: 90,
            titulo: 'Pagar la luz vence hoy',
            detalle: 'S/ 89.90 · BCP',
            accion: 'Ya pagué',
            ruta: 'pagos',
            alAccionar: () {},
          ),
        ],
        pagos: const [],
        ahora: ahora,
        soles: soles,
        solesCorto: corto,
      );
      expect(f['plata_hay'], '1');
      expect(f['plata_neg'], '0');
      expect(f['plata_eti'], 'Hoy puedes gastar');
      expect(f['plata_monto'], 'S/ 45.20');
      expect(f['plata_monto_corto'], 'S/ 45');
      expect(f['plata_sub'], '14 días al cobro');
      expect(f['plata_pago_id'], 'pago:luz');
      expect(f['plata_pago_accion'], 'Ya pagué');
      expect(f['plata_pago_titulo'], 'Pagar la luz vence hoy');
    });

    test('te pasaste: en rojo y con el monto en positivo', () {
      final f = fotoPlata(
        disponible: disp(-12),
        avisosPlata: const [],
        pagos: const [],
        ahora: ahora,
        soles: soles,
        solesCorto: corto,
      );
      expect(f['plata_neg'], '1');
      expect(f['plata_eti'], 'Te pasaste');
      expect(f['plata_monto_corto'], 'S/ 12');
    });

    test('sin pago urgente: el próximo del mes, sin botón', () {
      final f = fotoPlata(
        disponible: disp(30, dias: 1),
        avisosPlata: const [],
        pagos: [
          PagoPrevisto(
            origen: OrigenPago.values.first,
            id: 'b',
            nombre: 'Netflix',
            monto: 44.9,
            fecha: DateTime(2026, 12, 28),
            atrasado: false,
          ),
          PagoPrevisto(
            origen: OrigenPago.values.first,
            id: 'a',
            nombre: 'Internet',
            monto: 99,
            fecha: DateTime(2026, 12, 20),
            atrasado: false,
          ),
        ],
        ahora: ahora,
        soles: soles,
        solesCorto: corto,
      );
      expect(f['plata_sub'], '1 día al cobro');
      expect(f['plata_pago_titulo'], 'Próximo: Internet');
      expect(f['plata_pago_sub'], 'S/ 99.00 · 20 dic');
      expect(f['plata_pago_accion'], '');
    });
  });

  group('fotoSueno', () {
    final h = HorarioSueno.igual(
      const DiaSueno(dormir: 23 * 60, despertar: 6 * 60 + 30),
    );

    test('sin horario', () {
      expect(fotoSueno(horario: null, noches: const [], ahora: ahora), {
        'sueno_hay': '0',
      });
    });

    test('de tarde: la noche de hoy y lo que durmió anoche', () {
      final f = fotoSueno(
        horario: h,
        noches: [
          NocheSueno(
            noche: DateTime.utc(2026, 12, 15),
            acostado: DateTime.utc(2026, 12, 16, 4, 10), // 23:10 Lima
            despertado: DateTime.utc(2026, 12, 16, 11, 20), // 6:20 Lima
          ),
        ],
        ahora: ahora,
      );
      expect(f['sueno_hay'], '1');
      expect(f['sueno_hora_dormir'], '23:00');
      expect(f['sueno_alarma'], '06:30');
      expect(
        f['sueno_dormir_ms'],
        '${DateTime.utc(2026, 12, 17, 4).millisecondsSinceEpoch}',
      );
      // A las 15:00 la noche en curso es la de hoy, que aún no empieza.
      expect(f['sueno_acostado_ms'], '0');
      expect(f['sueno_anoche'], 'Anoche 7 h 10 min');
      expect(
        f['sueno_desp_hoy_ms'],
        '${DateTime.utc(2026, 12, 16, 11, 30).millisecondsSinceEpoch}',
      );
    });

    test('durmiendo: la noche en curso con acostado y sin despertado', () {
      final dosAm = DateTime.utc(2026, 12, 17, 7); // 2:00 Lima
      final acostado = DateTime.utc(2026, 12, 17, 4, 10);
      final f = fotoSueno(
        horario: h,
        noches: [NocheSueno(noche: DateTime.utc(2026, 12, 16), acostado: acostado)],
        ahora: dosAm,
      );
      expect(f['sueno_acostado_ms'], '${acostado.millisecondsSinceEpoch}');
      expect(f['sueno_despertado_ms'], '0');
    });
  });

  test('fotoAgua: metas por defecto si vienen en cero', () {
    final f = fotoAgua(
      aguaMl: 1250,
      metaAguaMl: 0,
      vasoMl: 0,
      kcal: 1340.4,
      metaKcal: 2100,
      proteina: 71.6,
      metaProteina: 120,
    );
    expect(f['agua_ml'], '1250');
    expect(f['agua_meta_ml'], '2000');
    expect(f['agua_vaso_ml'], '250');
    expect(f['kcal'], '1340');
    expect(f['prot'], '72');
  });

  group('fotoMeta', () {
    const meta = ResumenMeta(
      id: 'm1',
      titulo: 'Leer 20 minutos',
      area: AreaMeta.general,
      progreso: 0.4,
      estado: EstadoAvanceMeta.atrasada,
      detalle: 'Vas 2 de 5 esta semana',
      racha: 4,
    );

    test('sin meta', () {
      expect(fotoMeta(meta: null), {'meta_hay': '0'});
    });

    test('atrasada con Hoy sí y racha', () {
      final f = fotoMeta(
        meta: meta,
        avisoHoySi: AvisoHoy(
          id: 'meta:m1:hoy',
          area: AreaAviso.metas,
          prioridad: 40,
          titulo: 'Leer 20 minutos toca hoy',
          accion: 'Hoy lo hice',
          alAccionar: () {},
        ),
      );
      expect(f['meta_atrasada'], '1');
      expect(f['meta_progreso'], '40');
      expect(f['meta_estado'], 'Atrasada');
      expect(f['meta_aviso_id'], 'meta:m1:hoy');
      expect(f['meta_racha'], 'Racha 4 semanas');
    });
  });

  test('fotoImportante: solo los botones que corren solos llevan acción', () {
    final f = fotoImportante([
      AvisoHoy(
        id: 'pago:x',
        area: AreaAviso.plata,
        prioridad: 90,
        titulo: 'Pagar luz',
        accion: 'Ya pagué',
        alAccionar: () {},
      ),
      const AvisoHoy(
        id: 'entreno',
        area: AreaAviso.entreno,
        prioridad: 60,
        titulo: 'Hoy toca pecho',
        accion: 'Empezar',
        ruta: 'ejercicio',
      ),
      const AvisoHoy(
        id: 'tercero',
        area: AreaAviso.sueno,
        prioridad: 10,
        titulo: 'No entra',
      ),
    ]);
    expect(f['imp_count'], '2');
    expect(f['imp_0_accion'], 'Ya pagué');
    expect(f['imp_0_area'], 'plata');
    expect(f['imp_1_accion'], '');
    expect(f['imp_1_ruta'], 'ejercicio');
  });

  group('fotoNocheMatix', () {
    int ms(DateTime d) => d.millisecondsSinceEpoch;

    test('de día: la noche de hoy y la de mañana del horario', () {
      // 23:00 a 07:00 todos los días; 16-dic 15:00 Lima.
      final h = HorarioSueno.igual(
        const DiaSueno(dormir: 23 * 60, despertar: 7 * 60),
      );
      final f = fotoNocheMatix(horario: h, ahora: ahora);
      expect(f['noche_0_ini_ms'], '${ms(DateTime.utc(2026, 12, 17, 4))}');
      expect(f['noche_0_fin_ms'], '${ms(DateTime.utc(2026, 12, 17, 12))}');
      expect(f['noche_1_ini_ms'], '${ms(DateTime.utc(2026, 12, 18, 4))}');
      expect(f['noche_1_fin_ms'], '${ms(DateTime.utc(2026, 12, 18, 12))}');
    });

    test('de madrugada: la noche en curso va primero', () {
      final h = HorarioSueno.igual(
        const DiaSueno(dormir: 23 * 60, despertar: 7 * 60),
      );
      // 16-dic 03:00 Lima, dentro de la noche que empezó el 15.
      final f = fotoNocheMatix(horario: h, ahora: DateTime.utc(2026, 12, 16, 8));
      expect(f['noche_0_ini_ms'], '${ms(DateTime.utc(2026, 12, 16, 4))}');
      expect(f['noche_0_fin_ms'], '${ms(DateTime.utc(2026, 12, 16, 12))}');
    });

    test('sin horario usa el de por defecto', () {
      final f = fotoNocheMatix(horario: null, ahora: ahora);
      expect(f.keys, hasLength(4));
      expect(
        int.parse(f['noche_0_fin_ms']!) > int.parse(f['noche_0_ini_ms']!),
        isTrue,
      );
    });
  });
}
