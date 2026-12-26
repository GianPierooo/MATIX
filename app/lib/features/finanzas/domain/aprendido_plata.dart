/// Lo que Matix aprende de tus gastos con el motor común: en qué categoría y
/// con qué cuenta va cada comercio. Cuenta tus movimientos, no guarda copia.
/// Es Plata: solo ofrece, y lo que se guarda lo confirma tu toque. Puro.
library;

import '../../../core/aprender/memoria.dart';
import '../../../core/aprender/motor.dart';
import '../../../core/aprender/sabido.dart';
import 'avisos_cargos.dart' show claveComercio;
import 'catalogo_finanzas.dart';
import 'movimiento.dart';

const queCategoria = 'categoria';
const queCuenta = 'cuenta';

Tema temaPlata(String que, String comercio) =>
    Tema(AreaAprender.plata, que, comercio);

/// Los gastos con nota, por comercio: dos señales cada uno.
Map<String, List<Senal>> senalesPlata(Iterable<Movimiento> movimientos) {
  final out = <String, List<Senal>>{};
  for (final m in movimientos) {
    if (!m.tipo.esGasto) continue;
    final c = claveComercio(m);
    if (c.length < 3) continue;
    final l = out[c] ??= [];
    // El orden dentro del día sale de cuándo lo anotaste.
    final creado = m.creadoEn.toLocal();
    final f = m.fecha;
    final cuando = DateTime(
      f.year,
      f.month,
      f.day,
      creado.hour,
      creado.minute,
      creado.second,
    );
    void sumar(String que, String? v) {
      if (v == null) return;
      l.add(Senal(temaPlata(que, c), v, cuando, anotada: m.creadoEn));
    }

    sumar(queCategoria, m.categoriaId);
    sumar(queCuenta, m.cuentaId);
  }
  return out;
}

/// El comercio conocido que corresponde a lo escrito: el mismo, o el que más
/// se repite de los que empiezan con esas palabras. Null si no lo conoce.
String? comercioConocido(String escrito, Map<String, List<Senal>> senales) {
  final c = claveComercio(
    Movimiento(
      id: '',
      tipo: TipoMovimiento.gasto,
      monto: 0,
      categoria: '',
      fecha: DateTime(2000),
      nota: escrito,
      creadoEn: DateTime(2000),
      actualizadoEn: DateTime(2000),
    ),
  );
  if (c.length < 3) return null;
  if (senales.containsKey(c)) return c;
  String? mejor;
  for (final k in senales.keys) {
    if (!k.startsWith('$c ')) continue;
    if (mejor == null || senales[k]!.length > senales[mejor]!.length) mejor = k;
  }
  return mejor;
}

typedef AprendidoComercio = ({Conclusion? categoria, Conclusion? cuenta});

const _nada = (categoria: null, cuenta: null);

/// Qué ofrecer para un gasto en [comercio]. Solo categorías y cuentas que
/// siguen vigentes.
AprendidoComercio aprendidoDe(
  String comercio,
  Map<String, List<Senal>> senales, {
  required Memoria memoria,
  required DateTime ahora,
  required ArbolCategorias arbol,
  required Iterable<Cuenta> cuentas,
}) {
  final c = comercioConocido(comercio, senales);
  if (c == null) return _nada;
  Conclusion? de(String que) => concluir(
    temaPlata(que, c),
    senales[c]!,
    memoria: memoria,
    ahora: ahora,
  );
  final cat = de(queCategoria), cta = de(queCuenta);
  final catVale = !(arbol.porId(cat?.valor)?.archivada ?? true);
  final ctaVale = cuentas.any((x) => x.id == cta?.valor && !x.archivada);
  return (categoria: catVale ? cat : null, cuenta: ctaVale ? cta : null);
}

/// "Plaza Vea" para mostrar una clave normalizada.
String nombreComercio(String clave) => [
  for (final p in clave.split(' '))
    if (p.isNotEmpty) p[0].toUpperCase() + p.substring(1),
].join(' ');

/// Para "Lo que Matix sabe de ti", lo más visto primero.
List<Sabido> sabidoPlata(
  Map<String, List<Senal>> senales, {
  required Memoria memoria,
  required DateTime ahora,
  required ArbolCategorias arbol,
  required List<Cuenta> cuentas,
}) {
  final vivas = [
    for (final c in cuentas)
      if (!c.archivada) c,
  ];
  final nombreCuenta = {for (final c in vivas) c.id: c.nombre};
  final cats = {
    for (final p in arbol.principales(TipoMovimiento.gasto)) p.id: p.nombre,
  };
  final orden = senales.entries.toList()
    ..sort((a, b) => b.value.length.compareTo(a.value.length));
  final out = <Sabido>[];
  for (final e in orden) {
    final a = aprendidoDe(
      e.key,
      senales,
      memoria: memoria,
      ahora: ahora,
      arbol: arbol,
      cuentas: cuentas,
    );
    final n = nombreComercio(e.key);
    if (a.categoria case final c?) {
      final cat = arbol.porId(c.valor)!.nombre;
      out.add(
        Sabido(
          id: c.tema.clave,
          area: AreaAprender.plata,
          texto: '$n va en $cat',
          porque: c.porque,
          nivel: c.nivel,
          tema: c.tema,
          valor: c.valor,
          opciones: {c.valor: cat, ...cats},
          pregunta: c.veces >= 4
              ? 'Noté que $n casi siempre va en $cat. ¿Te lo sigo ofreciendo primero?'
              : null,
        ),
      );
    }
    // Con una sola cuenta no hay nada que aprender.
    if (a.cuenta case final c? when vivas.length > 1) {
      final cta = nombreCuenta[c.valor]!;
      out.add(
        Sabido(
          id: c.tema.clave,
          area: AreaAprender.plata,
          texto: 'En $n pagas con $cta',
          porque: c.porque,
          nivel: c.nivel,
          tema: c.tema,
          valor: c.valor,
          opciones: nombreCuenta,
          pregunta: c.veces >= 4
              ? 'Noté que en $n casi siempre pagas con $cta. ¿Te la sigo ofreciendo?'
              : null,
        ),
      );
    }
  }
  return out;
}
