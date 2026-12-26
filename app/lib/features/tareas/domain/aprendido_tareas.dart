/// A qué hora terminas de verdad cada tipo de tarea, con el motor común.
/// Cuenta tus tareas hechas, no guarda copia. (Cuánto te toman ya lo aprende
/// `asistente/conversar/habitos.dart` de lo que respondes.) Puro.
library;

import '../../../core/aprender/memoria.dart';
import '../../../core/aprender/motor.dart';
import '../../../core/aprender/sabido.dart';
import '../../../core/comandos/fechas_es.dart' show ahoraLima;
import '../../../core/formatos.dart';
import '../../asistente/conversar/asunto.dart';
import 'tarea.dart';

Tema temaHora(Asunto a) => Tema(AreaAprender.tareas, 'hora', a.name);

const _regla = Regla.hora();

/// Clasificar un título cuesta; se recuerda para no repetirlo en cada cambio.
final _asuntos = <String, Asunto>{};
Asunto _asunto(String titulo) {
  if (_asuntos.length > 2000) _asuntos.clear();
  return _asuntos[titulo] ??= asuntoDe(titulo);
}

/// Con las últimas alcanza de sobra: el motor mira ocho por tipo.
const _maxHechas = 400;

int _minutos(DateTime d) => d.hour * 60 + d.minute;

/// Una señal por tarea hecha. Si marcaste tres o más casi juntas estabas
/// poniéndote al día: esa no es la hora en que las hiciste.
List<Senal> senalesTareas(Iterable<Tarea> tareas) {
  var hechas = [
    for (final t in tareas)
      if (t.completada && t.completadaEn != null && t.eliminadoEn == null) t,
  ]..sort((a, b) => a.completadaEn!.compareTo(b.completadaEn!));
  if (hechas.length > _maxHechas) {
    hechas = hechas.sublist(hechas.length - _maxHechas);
  }
  final out = <Senal>[];
  var i = 0;
  while (i < hechas.length) {
    var j = i + 1;
    while (j < hechas.length &&
        hechas[j].completadaEn!.difference(hechas[j - 1].completadaEn!) <=
            const Duration(minutes: 2)) {
      j++;
    }
    if (j - i < 3) {
      for (final t in hechas.sublist(i, j)) {
        final pared = ahoraLima(t.completadaEn);
        out.add(
          Senal(
            temaHora(_asunto(t.titulo)),
            '${_minutos(pared)}',
            pared,
            anotada: t.completadaEn,
          ),
        );
      }
    }
    i = j;
  }
  return out;
}

/// La hora en que sueles terminar algo como [titulo], o null. Con [dia] mira
/// también si ese día de la semana tienes otra costumbre.
Conclusion? horaAprendida(
  String titulo,
  List<Senal> senales, {
  required Memoria memoria,
  required DateTime ahora,
  DateTime? dia,
}) {
  if (titulo.trim().length < 3) return null;
  return concluir(
    temaHora(asuntoDe(titulo)),
    senales,
    memoria: memoria,
    ahora: ahora,
    momento: dia == null ? null : Momento.de(dia, conFranja: false),
    regla: _regla,
  );
}

/// La hora de [c] sobre el día [dia] (misma marca UTC o local).
DateTime conHoraDe(Conclusion c, DateTime dia) {
  final m = int.parse(c.valor);
  return dia.isUtc
      ? DateTime.utc(dia.year, dia.month, dia.day, m ~/ 60, m % 60)
      : DateTime(dia.year, dia.month, dia.day, m ~/ 60, m % 60);
}

String horaDicha(String minutos) {
  final m = int.parse(minutos);
  return horaMatix(DateTime.utc(2000, 1, 1, m ~/ 60, m % 60));
}

/// "las 6:00 pm", "la 1:00 pm".
String lasHora(String minutos) =>
    '${int.parse(minutos) ~/ 60 % 12 == 1 ? 'la' : 'las'} ${horaDicha(minutos)}';

/// ¿Dejaste otra hora que la que puso Matix? Media hora de diferencia no
/// cuenta como corrección.
bool cambioLaHora(DateTime puesta, DateTime? final_) =>
    final_ != null && (_minutos(puesta) - _minutos(final_)).abs() > 30;

/// La hora que sueles ponerles, para contarla al lado de la real.
String? _laQuePones(Asunto a, Iterable<Tarea> suyas, DateTime ahora) {
  final t = temaHora(a);
  final c = concluir(
    t,
    [
      for (final x in suyas)
        if (x.venceEn != null && x.completada)
          Senal(t, '${_minutos(ahoraLima(x.venceEn))}', ahoraLima(x.venceEn)),
    ],
    memoria: const Memoria(),
    ahora: ahora,
    regla: _regla,
  );
  return c?.valor;
}

List<Sabido> sabidoTareas(
  List<Senal> senales,
  Iterable<Tarea> tareas, {
  required Memoria memoria,
  required DateTime ahora,
}) {
  final porAsunto = <Asunto, List<Tarea>>{};
  for (final t in tareas) {
    if (t.completada) (porAsunto[_asunto(t.titulo)] ??= []).add(t);
  }
  final out = <Sabido>[];
  for (final a in Asunto.values) {
    final c = concluir(
      temaHora(a),
      senales,
      memoria: memoria,
      ahora: ahora,
      regla: _regla,
    );
    if (c == null) continue;
    final h = lasHora(c.valor);
    final pones = c.dichoPorTi
        ? null
        : _laQuePones(a, porAsunto[a] ?? const [], ahora);
    final otra = pones != null && lasHora(pones) != h
        ? '. Sueles ponerles ${lasHora(pones)}'
        : '';
    out.add(
      Sabido(
        id: c.tema.clave,
        area: AreaAprender.tareas,
        texto: 'Tus ${a.plural} las terminas cerca de $h',
        porque: '${c.porque}$otra',
        nivel: c.nivel,
        tema: c.tema,
        valor: c.valor,
        esHora: true,
        pregunta: c.puesto
            ? 'Noté que terminas tus ${a.plural} cerca de $h. ¿Les pongo esa hora?'
            : null,
      ),
    );
  }
  return out;
}
